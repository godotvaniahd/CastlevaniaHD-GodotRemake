# Headless test: godot --headless --path godot --script res://tests/ui/item_info_line_test.gd
# The info line under an item's description (0x823e4ab0; drawn by the gear pages 0x823f4090, the equipment list and the Shop 0x82434480): HP texts in the left widgets, MP texts
# in the right ones (x 536 / 806 at 1080p), a use item "HP%+d" / "MP%+d" (both for effect type 2) with "/TIME" for a period, gear bonuses as value + colour, "LV." + "MP".
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var by_type := {}   # [effect type, has a period] -> item id
	for id in SaveData.ITEM_COUNT:
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_USE and d.use_amount() != 0:
			by_type.get_or_add([d.use_type(), d.use_period() > 0], id)
	var g := Grimoire.new()
	g.save = SaveData.new()
	var seen := []
	for k: Array in by_type:
		var d := ItemDef.of(by_type[k])
		var t := "/TIME" if k[1] else ""
		var want := []
		if k[0] in [0, 2]: want.append([536.0, "HP%+d%s" % [d.use_amount(), t]])
		if k[0] in [1, 2]: want.append([806.0, "MP%+d%s" % [d.use_amount(), t]])
		if k[0] > 2: continue
		seen.append(k)
		th.check_eq("shop line of %s (type %d)" % [d.item_name, k[0]], Shop.use_line(by_type[k]).map(func(u: Array) -> Array: return [u[2], u[0]]), want)
		th.check_eq("gear page line of %s" % d.item_name, g.info_entries(by_type[k], 14).map(func(e: Dictionary) -> Array: return [536.0 if e.part == 0 else 806.0, e.label]), want)
	th.check("HP, MP and both-type items were found", [0, 1, 2].all(func(t: int) -> bool: return seen.any(func(k: Array) -> bool: return k[0] == t)), str(seen))
	# gear with an HP / MP bonus: the Shop shows it too, label + value
	for id in SaveData.ITEM_COUNT:
		var d := ItemDef.of(id)
		if d != null and d.kind in [ItemDef.KIND_GUARD, ItemDef.KIND_WEAPON] and d._f("o38" if d.kind == ItemDef.KIND_GUARD else "o18") != 0 and d.mp_cost() <= 0:
			var v := d._f("o38" if d.kind == ItemDef.KIND_GUARD else "o18")
			th.check_eq("shop line of %s: HP and its value, blue up / red down" % d.item_name, Shop.use_line(id).slice(0, 2).map(func(u: Array) -> Array: return [u[2], u[0], u[1]]), [[536.0, "HP", Shop.BLACK], [626.0, "%d" % absi(v), Color8(0, 64, 255) if v > 0 else Shop.PURE_RED]])
			break
	# a subweapon: "LV. n" left, "MP cost" right
	for id in SaveData.ITEM_COUNT:
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_SUBWEAPON and d.mp_cost() > 0:
			var l := Shop.use_line(id)
			th.check("shop line of %s: LV. left, MP cost right" % d.item_name, l.size() == 2 and String(l[0][0]).begins_with("LV. ") and l[0][2] == 536.0 and l[1][0] == "MP %d" % d.mp_cost() and l[1][2] == 806.0, str(l))
			break
	g.free()
	# the description (0x824340d8 tail, the same code on every item page): the text's own line breaks, first line at the table y (876), pitch (38 - 10) x 1.5 = 42 px at 1080p
	var sh := Shop.create(SaveData.new_game(), 1)
	root.add_child(sh)
	await process_frame
	sh._on_confirm(0)
	var got := {}
	for tab in 7:
		sh._on_confirm(tab)
		for i in sh.list.rows.size():
			sh.list.index = i
			sh._collect()
			var n: int = ItemDef.of(sh.current_id()).desc.split("\n").size()
			if got.has(n): continue
			got[n] = range(n).map(func(k: int) -> float: return snappedf(sh.widget("desc%d" % k).get("y", -1.0) * 1.5, 0.1))
		sh._on_back()
	sh.queue_free()
	th.check("descriptions with one and two lines were found", got.has(1) and got.has(2), str(got.keys()))
	for n: int in got:
		th.check_eq("a description of %d line(s): y 876 and 42 px apart" % n, got[n], range(n).map(func(k: int) -> float: return 876.0 + 42.0 * k))
	th.finish()
