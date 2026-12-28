# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/compendium_test.gd
# Compendiums (M3/06, M3/14 MN-monster-compendium-1..6, MN-item-compendium-1..5): kill counter / held bits, list rows (EnemyParam index order, `???`), the exe widget tables
# (menu_tables.mjs json), rate formulas (LCK + ring passes, star thresholds), the page graph (A / B / LB / RB, `???` refusal, the list kept after the riffle),
# item tabs / default order / sort keys / stat block / rarity, the chooser, and the Grimoire opening both screens.
extends SceneTree
var th := TestHarness.new(self)

func _id(kind: int, name: String) -> int:
	var t := ItemCatalog.table(kind)
	for i in t.size():
		if t[i].name == name:
			return ItemCatalog.THRESHOLDS[kind - 1] + i
	return -1

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	_counters()
	await _monster_pages()
	_formulas()
	_tables()
	await _item_pages()
	await _grimoire()
	th.finish()

func _counters() -> void:
	var s := SaveData.new_game()
	th.check_eq("counter starts at 0", s.monster_kills(0), 0)
	s.add_monster_kill(0)
	s.add_monster_kill(0)
	th.check_eq("counter +1 per kill", s.monster_kills(0), 2)
	s._w32(SaveData.O_MONSTER_KILLS + 4 * 5, 999999)
	s.add_monster_kill(5)
	th.check_eq("counter clamps at 999 999", s.monster_kills(5), 999999)
	th.check_eq("round trip through the file bytes", SaveData.from_bytes(s.to_bytes()).monster_kills(0), 2)
	var s2 := SaveData.new_game()
	var sess := StageSession.new()
	sess.save = s2
	var stub := GDScript.new()
	stub.source_code = "extends Node2D\nvar stats := {\"record\": {\"index\": 7, \"o18\": 0, \"o1a\": 10}}\n"
	stub.reload()
	sess._on_enemy_died(stub.new())
	th.check_eq("enemy death bumps counter 7", s2.monster_kills(7), 1)

func _zombie() -> Dictionary:
	for r in MonsterEntry.bestiary():
		if r.name == "zombi":
			return r
	return {}

func _monster_pages() -> void:
	var s := SaveData.new_game()
	s.add_monster_kill(0)
	s.add_monster_kill(0)
	var entries := MonsterEntry.bestiary()
	var rec := _zombie()
	var n_all := entries.size()
	th.check_eq("51 base bestiary entries (index < 0x38), the DLC rows after them", entries.filter(func(r): return int(r.index) < MonsterEntry.DLC_FIRST).size(), 51)
	var mum := entries.filter(func(r): return r.name == "mum")
	th.check_eq("DLC 01 Mummy listed after the base rows: index (1 - 1) x 10 + 1 + 0x38, textres01 name / description", [mum.size(), int(mum[0].index) if mum.size() > 0 else -1, mum[0].display_name if mum.size() > 0 else "", str(mum[0].get("desc", "")).begins_with("A mummified warrior") if mum.size() > 0 else false, entries.find(mum[0]) >= 51 if mum.size() > 0 else false], [1, 57, "Mummy", true, true])
	th.check_eq("zombie record index 0, No. 1", [int(rec.index), int(rec.o4e)], [0, 1])
	th.check_eq("list order = EnemyParam index order", entries.map(func(r): return int(r.index)), _sorted_idx(entries))
	var c := MonsterCompendium.create(s)
	root.add_child(c)
	await process_frame
	th.check_eq("one row per entry", c.list.rows.size(), n_all)
	th.check_eq("Zombie row shown after a kill", c.list.rows[0].text, "Zombie")
	th.check_eq("others are ???", c.list.rows.slice(1).all(func(r): return r.text == "???"), true)
	th.check_eq("11 visible rows, wrap on a fresh press only", [c.list.visible_rows, c.list.wrap_fresh_only], [11, true])
	th.check_eq("scroll margins top + 3 / top + 7", [c.list.scroll_up_row, c.list.scroll_down_row], [3, 7])
	var ls := MenuWidgetTable.load_page("monster_list")
	th.check_eq("list table: 15 widgets, title mlscv, rows arrab tracking -150", [ls.count(), int(ls.at(1).style), int(ls.at(2).style), int(ls.at(2).tracking)], [15, 0, 1, -150])
	th.check_near("rows: first text bottom 189.33 (list top + half row + 0.35 px)", c.list.position.y + c.list.row_h * 0.5 + c.list.font_size * 0.35, 189.33, 0.05)
	th.check_near("Back centre widget y 643.33", ls.pos(14).y, 643.33, 0.01)
	th.check_eq("up marker off at top, down on (> 11 rows)", [c.mk_up.enabled, c.mk_down.enabled], [false, true])
	# LT / RT
	c.list.index = 5
	c._on_button("menu_rt")
	th.check_eq("RT: cursor + 10, top + 10", [c.list.index, c.list.top], [15, 10])
	c._on_button("menu_lt")
	th.check_eq("LT: cursor - 10, top - 10 clamped", [c.list.index, c.list.top], [5, 0])
	c._on_button("menu_lt")
	th.check_eq("LT at the top: cursor 0", [c.list.index, c.list.top], [0, 0])
	# wrap up on a fresh press -> last row, top = count - 11; a repeat does not wrap
	c.list.handle("menu_up", false)
	th.check_eq("held repeat does not wrap", c.list.index, 0)
	c.list.handle("menu_up", true)
	th.check_eq("fresh press wraps to the last row", [c.list.index, c.list.top], [n_all - 1, n_all - 11])
	c._on_button("menu_lt")
	c.list.index = 0
	c.list.top = 0
	# A on ??? refuses (kind 3), nothing opens
	c.list.index = 1
	MenuList.record = true
	MenuList.recorded.clear()
	c.list.handle("menu_ok")
	th.check_eq("A on ???: kind 3 only", MenuList.recorded, [MenuList.SE_NG])
	th.check_eq("no riffle or spread after a refusal", [c.spread == null, c.get_children().any(func(n): return n is CompendiumRiffle)], [true, false])
	# A on the known row: kind 4 (+ 1), pen check, forward riffle -> spread
	c.list.index = 0
	MenuList.recorded.clear()
	c.list.handle("menu_ok")
	th.check_eq("A on a known row: kind 4", MenuList.recorded.has(MenuList.SE_OK), true)
	await th.wait_until(func(): return c.get_children().any(func(n): return n is CompendiumRiffle), 600, "forward riffle")
	await th.wait_until(func(): return c.spread != null, 1200, "spread after the riffle")
	th.check_eq("riffle plays kind 6 per period", MenuList.recorded.count(MenuList.SE_PAGE) >= 1, true)
	var sp: MonsterEntryPage = c.spread
	th.check_eq("spread opens on the even index of the entry (0)", sp.left, 0)
	th.check_eq("riffle page is gone, spread alive", c.get_children().any(func(n): return n is CompendiumRiffle and not n.is_queued_for_deletion()), false)
	var et := MenuWidgetTable.load_page("monster_entry")
	th.check_eq("entry table: 30 widgets, right monster +736", [et.count(), et.at(3).x, et.at(17).x], [30, 512.0, 1248.0])
	th.check_near("description pitch 26.67", MonsterEntryPage.DESC_PITCH, 26.67, 0.01)
	# no known neighbour: LB / RB do nothing
	th.check_eq("one known entry: no previous / next spread", [sp.prev_left, sp.next_left], [-1, -1])
	# B on the spread: kind 0 + 6, backward riffle, the list kept with its cursor
	c.list.index = 0
	MenuList.recorded.clear()
	sp.list.handle("menu_cancel")
	th.check_eq("spread B: kind 0 then 6", MenuList.recorded.slice(0, 2), [MenuList.SE_CANCEL, MenuList.SE_PAGE])
	await th.wait_until(func(): return c.spread == null and c.list.active, 1200, "back on the list")
	th.check_eq("list kept: same rows, cursor on the zombie", [c.list.rows.size(), c.list.index], [n_all, 0])
	MenuList.record = false
	c.queue_free()
	await process_frame
	await _spread_graph()

func _sorted_idx(entries: Array) -> Array:
	var a: Array = entries.map(func(r): return int(r.index))
	a.sort()
	return a

# LB / RB between known spreads, the 0.15 s guard
func _spread_graph() -> void:
	var s := SaveData.new_game()
	for i in [0, 1, 6, 7, 8]:   # entries 0 / 1 (spread 0), 6 / 7 (spread 6), 8 (spread 8)
		s.add_monster_kill(int(MonsterEntry.bestiary()[i].index))
	var c := MonsterCompendium.create(s)
	root.add_child(c)
	await process_frame
	th.check_eq("next / previous known spreads (even indexes)", [MonsterEntryPage.neighbour(c.entries, s, 0, 1), MonsterEntryPage.neighbour(c.entries, s, 6, 1), MonsterEntryPage.neighbour(c.entries, s, 6, -1), MonsterEntryPage.neighbour(c.entries, s, 0, -1), MonsterEntryPage.neighbour(c.entries, s, 8, 1)], [6, 8, 0, -1, -1])
	c._show_spread(0, false)
	var sp: MonsterEntryPage = c.spread
	th.check_eq("spread 0: next 6, no previous", [sp.next_left, sp.prev_left], [6, -1])
	sp.age = 0.0
	var got := []
	sp.step.connect(func(d: int): got.append(d))
	sp.list.handle("menu_rb")
	th.check_eq("RB inside the 0.15 s page time guard does nothing", got, [])
	sp.age = 0.2
	sp.list.handle("menu_lb")
	th.check_eq("LB with no previous spread does nothing", got, [])
	sp.list.handle("menu_rb")
	th.check_eq("RB steps forward", got, [1])
	th.check_eq("the owner re-opened the page on the next known spread", (c.spread as MonsterEntryPage).left, 6)
	th.check_eq("the old spread is gone, the new one has a previous", [sp.is_queued_for_deletion(), (c.spread as MonsterEntryPage).prev_left], [true, 0])
	# RB through the REAL top-level input path (MenuFrame._input -> vp.push_input): the pushed event runs the list handler,
	# which steps the spread and frees THIS frame within the call, so back in _input get_viewport() is null -- it must not
	# crash ("set_input_as_handled on a null value", V 2026-12-08, menu_frame.gd:_input). Spread is at left 6, next 8.
	var sp6 := c.spread as MonsterEntryPage
	sp6.age = 1.0
	var rb := InputEventAction.new()
	rb.action = "menu_rb"
	rb.pressed = true
	sp6._input(rb)
	await process_frame
	th.check_eq("RB via the frame _input steps to the next spread with no null-viewport crash", (c.spread as MonsterEntryPage).left, 8)
	# and once more from the last spread (8): RB finds no neighbour, nothing is freed, still no crash
	var sp8 := c.spread as MonsterEntryPage
	sp8.age = 1.0
	sp8._input(rb)
	await process_frame
	th.check_eq("RB on the last spread does nothing and does not crash", (c.spread as MonsterEntryPage).left, 8)
	c.queue_free()
	await process_frame
	await _return_top()

# PS3-monster-compendium-1: B from the spread recentres the list top (0x823f95e0: top = clamp(cursor - 5, 0, count - 11)), it does not keep the old one
func _return_top() -> void:
	var s := SaveData.new_game()
	for i in [20, 30]:
		s.add_monster_kill(int(MonsterEntry.bestiary()[i].index))
	var c := MonsterCompendium.create(s)
	root.add_child(c)
	await process_frame
	c.list.index = 20
	c.list.top = 15
	c._show_spread(20, false)
	c._show_spread(30, false)   # LB / RB stepped the spread to entry 30
	c._on_spread_left(30)
	await th.wait_until(func(): return c.spread == null and c.list.active, 1200, "back on the list")
	th.check_eq("B back to index 30 recentres the top", [c.list.index, c.list.top], [30, 25])
	c.queue_free()
	await process_frame
	await _input_while_riffling()

# The back riffle is a page of its own (0x1b): the spread under it takes no more input. A second B started a second riffle whose callback ran after the
# spread was freed (error report 2026-12-24 "Lambda capture at index 0 was freed"); LB / RB opened a spread that nothing closed any more.
func _input_while_riffling() -> void:
	var s := SaveData.new_game()
	for i in [0, 6]:
		s.add_monster_kill(int(MonsterEntry.bestiary()[i].index))
	var riffles := func(c: MonsterCompendium) -> int: return c.get_children().filter(func(n): return n is CompendiumRiffle and not n.is_queued_for_deletion()).size()
	for action in ["menu_cancel", "menu_rb"]:
		var c := MonsterCompendium.create(s)
		root.add_child(c)
		await process_frame
		c._show_spread(0, false)
		var sp := c.spread as MonsterEntryPage
		sp.age = 1.0
		for a in ["menu_cancel", action]:
			var e := InputEventAction.new()
			e.action = a
			e.pressed = true
			sp._input(e)
			await process_frame
		th.check_eq("%s during the back riffle: one riffle, the same spread" % action, [riffles.call(c), c.spread == sp], [1, true])
		await th.wait_until(func(): return riffles.call(c) == 0, 1200, "riffle over")
		th.check_eq("%s during the back riffle: the list is back, no spread left over it" % action,
			[c.list.active, c.get_children().any(func(n): return n is MonsterEntryPage and not n.is_queued_for_deletion())], [true, false])
		c.queue_free()
		await process_frame

func _ctx_save() -> Array:
	var s := SaveData.new_game()
	s.add_monster_kill(0)
	return [s, MonsterEntry.Ctx.for_save(s)]

func _formulas() -> void:
	var cs := _ctx_save()
	var s: SaveData = cs[0]
	var c: MonsterEntry.Ctx = cs[1]
	var rec := _zombie()
	th.check_eq("LCK is the live stat total (Soma 5)", c.lck, 5)
	th.check_eq("no rings, no glasses", [c.thief, c.soul_eater, c.gambler], [0, 0, false])
	th.check_eq("common = (LCK + o46) x 10", MonsterEntry.common_value(c, rec), 450)
	th.check_eq("rare, no ring: (LCK + rate) x 10", MonsterEntry.rate_value(5, 20, 0), 250)
	th.check_eq("one ring pass: (25 + 5) x 1.5 = 45 -> 450", MonsterEntry.rate_value(5, 20, 1), 450)
	th.check_eq("two ring passes: (45 + 5) x 1.5 = 75 -> 750", MonsterEntry.rate_value(5, 20, 2), 750)
	th.check_eq("soul value uses rec o2c", MonsterEntry.soul_value(c, rec), 250)
	th.check_eq("rate text %6.2f%%", MonsterEntry.rate_text(450), "  4.50%")
	th.check_eq("stars: 0 below 1, 5 up to 1 %, 4 / 3 / 2 at 3 / 10 / 30 %, 1 above", [MonsterEntry.stars(0), MonsterEntry.stars(1), MonsterEntry.stars(100), MonsterEntry.stars(101), MonsterEntry.stars(300), MonsterEntry.stars(1000), MonsterEntry.stars(3000), MonsterEntry.stars(3001)], [0, 5, 5, 4, 4, 3, 2, 1])
	th.check_eq("resist rows: > 0 = 6, < 0 = 5, 0 = 0", [MonsterEntry.resist_row(5), MonsterEntry.resist_row(-100), MonsterEntry.resist_row(0)], [6, 5, 0])
	var rows := MonsterEntry.resist_rows(rec)
	th.check_eq("zombie: 11 resist icons, ice (o38 = 0) lit 0, fire / sword weak", [rows.size(), rows[4], rows[1]], [11, 0, 5])
	# live inventory: Thief Ring raises the rare rate, Gambler Glasses switch to numbers, a Ring slot
	var ring := _id(4, "Thief Ring")
	var gl := _id(4, "Gambler Glasses")
	s.acquire(ring, 1)
	s.acquire(gl, 1)
	s.set_equip(SaveData.SOMA, 2, gl)
	s.set_equip(SaveData.SOMA, 7, ring)
	var c2 := MonsterEntry.Ctx.for_save(s)
	th.check_eq("Gambler Glasses equipped: numbers shown", c2.gambler, true)
	th.check_eq("Thief Ring equipped: LCK + 10, one pass", [c2.lck, c2.thief], [15, 1])
	th.check_eq("rare value with the ring: ((15 + 20) + 5) x 1.5 = 60 -> 600", MonsterEntry.rare_value(c2, rec), 600)
	var f0 := MonsterEntry.fields(c, {"index": 99, "name": "x", "o4e": 3, "o18": 0, "o1a": 0, "o24": 0, "o26": 0, "o1c": 0, "o1e": 0, "o20": 0, "o22": 0, "o46": 0, "o48": 0, "o2c": 0, "o00": 0, "o02": 0})
	th.check_eq("unknown: ??? in every field, no icons", [f0.known, f0.score, f0.kills, f0.name, f0.common.name, f0.common.rate, f0.rare.name, f0.desc], [false, "???", "???", "???", "???", "???.??%", "???", "???"])
	var f1 := MonsterEntry.fields(c, rec)
	th.check_eq("killed: No., score, kills, name, desc", [f1.no, f1.score, f1.kills, f1.name, f1.desc], ["No. 1", "50", "1", "Zombie", "An animated corpse."])
	th.check_eq("soul rate hidden until the soul is owned", f1.soul, "???.??%")
	th.check_eq("common drop hidden until held once", [f1.common.name, f1.common.rate], ["???", "???.??%"])
	var drop := MonsterEntry.ref_id(rec, "o1c", "o1e")
	var soul := MonsterEntry.ref_id(rec, "o24", "o26")
	th.check_eq("zombie drops id 750, soul 1678", [drop, soul], [750, 1678])
	s.acquire(drop, 1)
	s.acquire(soul, 1)
	var f2 := MonsterEntry.fields(c, rec)
	th.check_eq("common drop name and rate (LCK 5 + 40 -> 4.50 %)", [f2.common.name, f2.common.rate], [ItemDef.of(drop).item_name, "  4.50%"])
	th.check_eq("soul rate once owned (LCK 5 + 20 -> 2.50 %), stars 4", [f2.soul, f2.soul_stars], ["  2.50%", 4])
	th.check_eq("no rare slot shows --------", [f2.rare.name, f2.rare.rate], ["--------", ""])
	th.check_eq("owned soul: count icons from the save", f2.soul_count, s.count(soul))

func _tables() -> void:
	var il := MenuWidgetTable.load_page("item_compendium")
	th.check_eq("item table: 45 widgets", il.count(), 45)
	th.check_eq("item rows: arrab, tracking -100, x 1300", [int(il.at(31).style), int(il.at(31).tracking), float(il.at(31).x)], [1, -100, 1300.0])
	th.check_near("720p: row 0 bottom 242.67", il.pos(31).y - 0.0, 242.67, 0.01)
	th.check_near("spacing arrab -100 = -1 font px x text scale 1.0", il.tracking(31), -1.0, 0.001)
	th.check_near("tracking mlscv -100 = -1 px at 1080p", il.tracking(29), -2.0 / 3.0, 0.001)
	th.check_eq("fixed texts come from the text table", [il.text(0), il.text(29), il.text(30)], ["Item Compendium", "Back", "Sort"])
	var r := GuidFrame.rect(GuidFrame.GUID, 0, Vector2(1168, 144), GuidFrame.FLIP_H)
	th.check_near("corner vine flipped horizontally extends left of the point: x 1168 - 288 at 720p", r.position.x, (1168.0 - 288.0) * 2.0 / 3.0, 0.01)

func _item_pages() -> void:
	var s3 := SaveData.new_game()
	var potion := _id(13, "Potion")
	var gl := _id(4, "Glasses")
	var ic := ItemCompendium.create(s3)
	root.add_child(ic)
	await process_frame
	var names := func(): return ic.list.rows.map(func(r): return r.text)
	th.check_eq("fresh save: Weapons tab lists the start weapon only", names.call(), ["Axe"])
	ic.set_tab(2)
	th.check_eq("Head tab empty before any head item", names.call(), [])
	ic.set_tab(7)
	th.check_eq("Items tab empty", names.call(), [])
	s3.acquire(potion, 1)
	s3.acquire(gl, 1)
	ic.set_tab(7)
	th.check_eq("a pickup makes the Potion appear", names.call(), ["Potion"])
	ic.set_tab(2)
	th.check_eq("Glasses appear on Head", names.call(), ["Glasses"])
	s3.acquire(potion, -1)
	ic.set_tab(7)
	th.check_eq("used-up item stays listed (bit 0x1 never clears)", names.call(), ["Potion"])
	ic.set_tab(3)
	th.check_eq("Tailcoat in Chest", names.call(), ["Tailcoat"])
	ic.set_tab(1)
	th.check_eq("Skills tab lists the Skeleton soul", names.call(), ["Skeleton"])
	th.check_eq("stat block: Glasses DEF", ItemCompendiumData.stat_block(ItemDef.of(gl)).DEF, ItemDef.of(gl).guard_def())
	th.check_eq("Accessory tab icon is frame 165 (not 24), dimmed 166", [ItemCompendium.TAB_FRAMES[6], ItemCompendium.TAB_FRAMES_DIM[6]], [165, 166])
	th.check_eq("12-row window, margins 3 / 8, fresh-press wrap", [ic.list.visible_rows, ic.list.scroll_up_row, ic.list.scroll_down_row, ic.list.wrap_fresh_only], [12, 3, 8, true])
	# default order = the record order field; weapon tab with the five known weapons
	for n in ["Alucart Sword", "Axe", "Book of Binding", "Vampire Killer", "Confodere"]:
		s3.acquire(_id(3, n), 1)
	ic.set_tab(0)
	th.check_eq("default order by the record order field", names.call().slice(0, 5), ["Alucart Sword", "Axe", "Book of Binding", "Vampire Killer", "Confodere"])
	th.check_eq("order values 1 / 64 / 133 / 134 / 135", [1, 64, 133, 134, 135].map(func(v): return v), ["Alucart Sword", "Axe", "Book of Binding", "Vampire Killer", "Confodere"].map(func(n): return ItemCompendiumData.order_of(_id(3, n))))
	th.check_eq("default key 0x16, empty label on the weapon tab", [ic.sort_key, ic.sort_label], [ItemCompendiumData.KEY_DEFAULT, ""])
	ic.set_tab(1)
	th.check_eq("tab 1 default = by type with the By Type label", ic.sort_label, "By Type")
	ic.set_tab(0)
	# sort keys per tab
	var ids0 := ic.ids
	var k0 := ItemCompendiumData.sort_keys(0, ids0)
	th.check_eq("tab 0 keys: Alphabetical, Strength, Value, then one type key per weapon type", [k0[0], k0[1], k0[2], k0.size() > 3], [0, 1, 2, true])
	th.check_eq("tab 1 keys: 0, 1, 2, 0x15", ItemCompendiumData.sort_keys(1, []), [0, 1, 2, 0x15])
	th.check_eq("tab 6 keys: 0, 2 (no strength)", ItemCompendiumData.sort_keys(6, []), [0, 2])
	th.check_eq("tab 7 keys: 0, 2", ItemCompendiumData.sort_keys(7, []), [0, 2])
	th.check_eq("key -> mode / label", [ItemCompendiumData.apply_key(0, 0).mode, ItemCompendiumData.apply_key(1, 0).label, ItemCompendiumData.apply_key(2, 0).mode, ItemCompendiumData.apply_key(5, 0).mode, ItemCompendiumData.apply_key(0x15, 1).mode], [2, "By Strength", 4, 1, 5])
	# chooser: X opens, A applies (cursor reset), B re-applies the old key
	MenuList.record = true
	MenuList.recorded.clear()
	ic.list.handle("menu_x")
	th.check_eq("X opens the chooser (kind 4)", [ic.choosing, MenuList.recorded.has(MenuList.SE_OK)], [true, true])
	th.check_eq("chooser rows are the key names", ic.list.rows[0].text, "Alphabetical")
	ic.list.index = 0
	ic.list.handle("menu_ok")
	th.check_eq("A takes Alphabetical: sorted by name, label, cursor 0", [ic.choosing, ic.sort_label, ic.list.index, names.call().slice(0, 2)], [false, "Alphabetical", 0, ["Alucart Sword", "Axe"]])
	ic.list.handle("menu_x")
	ic.list.handle("menu_cancel")
	th.check_eq("B closes the chooser and re-applies the key (kind 0, no 6)", [ic.choosing, MenuList.recorded.has(MenuList.SE_PAGE)], [false, false])
	MenuList.record = false
	# stat block of a weapon / guard / soul / use item, star clamp
	var axe := ItemDef.of(_id(3, "Axe"))
	var sb := ItemCompendiumData.stat_block(axe)
	th.check_eq("weapon: ATK = abs(o1c), DEF o20, five bonus columns", [sb.ATK, sb.DEF, sb.keys().size()], [absi(axe.weapon_attack()), int(axe.row.o20), 7])
	var gsb := ItemCompendiumData.stat_block(ItemDef.of(gl))
	th.check_eq("guard: DEF and bonuses, no ATK", [gsb.has("ATK"), gsb.has("DEF"), gsb.has("LCK")], [false, true, true])
	var usb := ItemCompendiumData.stat_block(ItemDef.of(potion))
	th.check_eq("use item: no ATK / DEF", [usb.has("ATK"), usb.has("DEF")], [false, false])
	var ssb := ItemCompendiumData.stat_block(ItemDef.of(_id(6, "Skeleton")))
	th.check_eq("soul: ATK + DEF block", [ssb.has("ATK"), ssb.has("DEF")], [true, true])
	th.check_eq("resist grid has 11 cells, zero for a weapon", ItemCompendiumData.resist_grid(axe), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	# left page as in the capture docs/ref/menus/menus_items_01.jpg: title fixed "Item Compendium" (id 0x100007), all 18 numbers always there
	var lp := ItemCompendium.create(SaveData.new_game())
	root.add_child(lp)
	var zeros := range(11).map(func(_k: int) -> String: return "+0")
	var la := lp.left_texts(axe)
	th.check_eq("left page title is the fixed text, not the item's name", la[1], "Item Compendium")
	th.check_eq("a weapon shows its ATK and +0 in all 11 resistances", [la[9], range(16, 27).map(func(w: int) -> String: return la[w])], ["%d" % int(ItemCompendiumData.stat_block(axe).ATK), zeros])
	th.check_eq("a use item without ATK shows 0", lp.left_texts(ItemDef.of(potion))[9], "0")
	var le := lp.left_texts(null)
	th.check_eq("an empty list shows 0 and +0 everywhere", [range(9, 16).map(func(w: int) -> String: return le[w]), range(16, 27).map(func(w: int) -> String: return le[w])], [["0", "0", "0", "0", "0", "0", "0"], zeros])
	lp.queue_free()
	var rr := [1, 5, 9].map(func(v): return v)
	th.check_eq("rarity clamps 1..5 (0 -> 1)", [ItemCompendiumData.rarity(ItemDef.of(potion)) >= 1, ItemCompendiumData.rarity(axe) <= 5, rr.size()], [true, true, 3])
	# LB / RB wrap 0..7
	ic.set_tab(0)
	ic.list.handle("menu_lb")
	th.check_eq("LB on tab 0 wraps to 7", ic.tab_index, 7)
	ic.list.handle("menu_rb")
	th.check_eq("RB on tab 7 wraps to 0", ic.tab_index, 0)
	th.check_eq("tab icons: current lit, the others dimmed", [ic.tab_lit[0].visible, ic.tab_dim[0].visible, ic.tab_lit[1].visible, ic.tab_dim[1].visible], [true, false, false, true])
	ic.queue_free()
	await process_frame

func _grimoire() -> void:
	var s3 := SaveData.new_game()
	var g := Grimoire.create(s3, false)
	root.add_child(g)
	await process_frame
	g.list.confirmed.emit(3)
	await process_frame
	th.check_eq("Monster Compendium opens in the Grimoire", [g.compendium is MonsterCompendium, g.list.active], [true, false])
	g.compendium.list.handle("menu_cancel")
	await process_frame
	th.check_eq("B returns to the Grimoire list", [g.compendium, g.list.active], [null, true])
	g.list.confirmed.emit(4)
	await process_frame
	th.check_eq("Item Compendium opens", g.compendium is ItemCompendium, true)
