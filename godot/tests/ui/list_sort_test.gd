# The Buy / Sell lists (0x82435418, 0x8243b5a0, sort 0x8243c050, chooser 0x82436018 / 0x824361e0) and the Grimoire's equipment list (0x823eb2e0, chooser
# 0x823eb618 / 0x823eb730): base order = the records' order field (0x823caa58), one sort key per category, the chooser inside the list, scroll margins, sounds.
# godot --headless --path godot --script res://tests/ui/list_sort_test.gd
extends SceneTree

func _order(id: int) -> int:   # the order field straight from the rows: weapon o94, guard o4c, use item o38
	var d := ItemDef.of(id)
	return int(d.row[{3: "o94", 4: "o4c", 13: "o38"}[d.kind]]) & 0xffff

func _ordered(ids: Array) -> bool:
	for i in range(1, ids.size()):
		if _order(ids[i]) < _order(ids[i - 1]): return false
	return true

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var th := TestHarness.new(self)
	var s := SaveData.new_game()
	s.set_gold(999999)
	for id in range(51, 186):
		if ItemDef.of(id) != null: s.set_count(id, 3)
	var sh := Shop.create(s, 1)
	root.add_child(sh)
	await process_frame
	sh.selling = true   # as A on Sell; the top page itself follows its cursor
	sh.tab_index = 1
	sh._enter(Shop.Mode.LIST)
	var ids := sh.list.rows.map(func(r: Dictionary) -> int: return r.value)
	th.check("Sell weapons: %d rows in the order of the records' order field" % ids.size(), ids.size() > 40 and _ordered(ids))
	# scroll margins: down from row top + 8, up at row top + 3 (the cursor before the step)
	var tops := []
	for i in 10:
		sh.list.handle("menu_down")
		tops.append(sh.list.top)
	th.check_eq("down: the window moves from row 8 on", tops, [0, 0, 0, 0, 0, 0, 0, 0, 1, 2])
	tops.clear()
	for i in 8:
		sh.list.handle("menu_up")
		tops.append(sh.list.top)
	th.check_eq("up: the window moves at row top + 3", tops, [2, 2, 2, 2, 2, 1, 0, 0])
	# the chooser takes the place of the rows
	for i in 18: sh.list.handle("menu_down")
	var row := sh.list.index
	MenuList.record = true
	MenuList.recorded.clear()
	sh.list.handle("menu_x")
	th.check_eq("X: kind 4, the list shows the sort names", [MenuList.recorded, sh.list.rows[0].text, sh.list.rows[1].text, sh.list.rows[2].text, sh.list.rows.size() > 8], [[4, 1], "Alphabetical", "By Strength", "By Value", true])
	th.check("the item info stays", sh.text_of("name") == ItemDef.of(ids[row]).item_name)
	MenuList.recorded.clear()
	sh.list.handle("menu_rb")
	th.check_eq("RB does nothing in the chooser", [sh.tab_index, MenuList.recorded], [1, []])
	sh.list.handle("menu_cancel")
	th.check_eq("B: kind 0 only, back on the same row, top = row - 6", [MenuList.recorded, sh.list.index, sh.list.top, sh.list.rows[row].value], [[0], row, row - 6, ids[row]])
	sh.list.handle("menu_x")
	sh.list.handle("menu_down")
	sh.list.handle("menu_down")
	MenuList.recorded.clear()
	sh.list.handle("menu_ok")
	th.check_eq("A on By Value: kind 4 at once, the row number stays", [MenuList.recorded, sh.sort_label(), sh.list.index], [[4, 1], "By Value", row])
	var v := sh.list.rows.map(func(r: Dictionary) -> int: return r.value)
	var ties := true
	for i in range(1, v.size()):
		if Shop.price(v[i]) == Shop.price(v[i - 1]) and _order(v[i]) < _order(v[i - 1]): ties = false
	th.check("equal values keep the order field", ties)
	# a weapon type: the cursor goes to its first weapon, one row above it shown
	sh.list.handle("menu_x")
	var names := sh.list.rows.map(func(r: Dictionary) -> String: return r.text)
	th.check("the type rows say Type: ...", names.any(func(n: String) -> bool: return n == "Type: Axe"), str(names))
	for i in names.find("Type: Axe") - sh.list.index: sh.list.handle("menu_down")
	sh.list.handle("menu_ok")
	var first := sh.current_id()
	th.check_eq("Type: Axe: cursor on the first axe, top = row - 1", [ItemDef.of(first).weapon_type(), sh.list.top, sh.sort_label()], [9, sh.list.index - 1, "By Type"])
	# every category has its own key; the page starts afresh when it is opened again
	sh._on_tab(1)
	th.check_eq("another category: its own (default) key", sh.sort_label(), "")
	sh._on_tab(-1)
	th.check_eq("back: By Type kept", sh.sort_label(), "By Type")
	sh.list.check_on_confirm = false
	sh.list.handle("menu_cancel")
	sh._enter(Shop.Mode.LIST)
	th.check_eq("the page opened again: default order, row 0", [sh.sort_label(), sh.list.index], ["", 0])
	# Grimoire equipment list
	var g := Grimoire.create(s, false)
	root.add_child(g)
	await process_frame
	g.pick_slot = 0
	g.sort_mode = 1
	s.set_sort_choice(1, 0, 1)
	g._enter(Grimoire.Mode.PICK)
	var w := g.list.rows.map(func(r: Dictionary) -> int: return r.value)
	ties = true
	for i in range(1, w.size()):
		if ItemDef.of(w[i]).weapon_attack() == ItemDef.of(w[i - 1]).weapon_attack() and ItemDef.of(w[i]).weapon_type() != 14 and ItemDef.of(w[i - 1]).weapon_type() != 14 and _order(w[i]) < _order(w[i - 1]): ties = false
	th.check("Grimoire, By Strength: equal ATK in the order field's order", ties)
	th.check_eq("the equipped item: top = row - 5", g.list.top, clampi(g.list.index - 5, 0, w.size() - 11))
	g.list.index = 0; g.list.top = 0
	tops.clear()
	for i in 9:
		g.list.handle("menu_down")
		tops.append(g.list.top)
	th.check_eq("Grimoire list: the window moves from row 7 on", tops, [0, 0, 0, 0, 0, 0, 0, 1, 2])
	var at := [g.list.index, g.list.top]
	g.equip_current()
	th.check_eq("equipping leaves the window where it is", [g.list.index, g.list.top], at)
	g.unequip_current()
	th.check_eq("so does Y", [g.list.index, g.list.top], at)
	MenuList.recorded.clear()
	g.list.handle("menu_x")
	th.check_eq("Grimoire X: kind 4", [MenuList.recorded, g.choosing], [[4, 1], true])
	MenuList.recorded.clear()
	g.list.handle("menu_cancel")
	th.check_eq("Grimoire B in the chooser: kind 0 only", [MenuList.recorded, g.choosing], [[0], false])
	MenuList.record = false
	# a number that is no item in a slot (damaged save): the list still sorts by name
	s.set_equip(1, 0, 9999)
	s.set_sort_choice(1, 0, 0)
	var g2 := Grimoire.create(s, false)
	root.add_child(g2)
	await process_frame
	g2.open_slot(0)
	var nm := g2.list.rows.map(func(r: Dictionary) -> String: return r.text)
	var sorted_nm := nm.duplicate()
	sorted_nm.sort_custom(func(x: String, y: String) -> bool: return x < y)
	th.check("an unknown number in the slot: %d rows, by name" % nm.size(), nm.size() > 40 and nm == sorted_nm and "#9999" in nm, str(nm.slice(0, 4)))
	th.finish()
