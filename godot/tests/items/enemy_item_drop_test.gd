# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/enemy_item_drop_test.gd
# Enemy item drop on kill (0x82242f18, docs/COMBAT.md): rare then common roll, LCK / Thief Ring, the spawned Pickup (flags 4), chapter 1 table.
extends SceneTree
var th := TestHarness.new(self)

class Body extends Node2D:
	var lck := 5.0
	var lck_bonus := 0.0
	var equip_stat := {}
	var dead := false

# word with b0 = a, b2 = c, b3 = d: roll = ((a + d) * c) % 1000
func _w(a: int, c: int, d := 0) -> int:
	return a | (c << 16) | (d << 24)

func _init() -> void:
	GameInput.setup()
	# zombie: common o1c/o1e = cat 4 idx 199 (id 750) rate 40; rare item 0 rate 20
	var z := {"o1c": 4, "o1e": 199, "o20": 0, "o22": 0, "o46": 40, "o48": 20}
	th.check("zombie common item id 750", StageSession._packed_item(z, "o1c", "o1e") == 750)
	th.check("common hit: roll 10 < 40 + 5", StageSession.item_drop(z, _w(50, 1), _w(10, 1), 5, 0, 1) == 750)
	th.check("common miss: roll 45 >= 45", StageSession.item_drop(z, _w(50, 1), _w(45, 1), 5, 0, 1) == 0)
	th.check("LCK moves the threshold: roll 45 at LCK 6", StageSession.item_drop(z, _w(50, 1), _w(45, 1), 6, 0, 1) == 750)
	th.check("rare item 0 hit: nothing, common not tried", StageSession.item_drop(z, _w(10, 1), _w(10, 1), 5, 0, 1) == 0)
	# Thief Ring: adj(45) = trunc((45 + 5) * 1.5) = 75
	th.check("adj 1 ring", StageSession._adj(45, 1) == 75 and StageSession._adj(45, 0) == 45 and StageSession._adj(45, 2) == 120)
	th.check("Thief Ring turns a miss into a hit", StageSession.item_drop(z, _w(200, 1), _w(60, 1), 5, 1, 1) == 750
		and StageSession.item_drop(z, _w(200, 1), _w(60, 1), 5, 0, 1) == 0)
	# Rare with an item: cat 13 idx 0 (id 2323?) packed from base table; rate 100
	var r := {"o1c": 4, "o1e": 199, "o20": 13, "o22": 3, "o46": 40, "o48": 100}
	var rare_id := GimmickChest.BASE[13] + 3
	th.check("rare hit drops the rare item", StageSession.item_drop(r, _w(10, 1), _w(10, 1), 5, 0, 1) == rare_id)
	th.check("rare miss falls to common", StageSession.item_drop(r, _w(200, 1), _w(10, 1), 5, 0, 1) == 750)
	var m1 := {"o1c": 4, "o1e": 199, "o20": -1, "o22": -1, "o46": 40, "o48": 100}
	th.check("rare -1 hit: nothing", StageSession.item_drop(m1, _w(10, 1), _w(10, 1), 5, 0, 1) == 0)
	th.check("rate 0 never drops", StageSession.item_drop({"o1c": 4, "o1e": 199, "o46": 0, "o48": 0}, 0, 0, 5, 0, 1) == 0)
	# DLC item row: drops like a base row. The first DLC use item is index 0x3e, which 0x823c98b0 gives to kinds 8 / 9 only.
	var dlc_at := ItemCatalog.base_count(ItemDef.KIND_USE)
	var dlc_rec := {"o1c": 13, "o1e": dlc_at, "o46": 40, "o48": 0}
	th.check("DLC use items installed", ItemCatalog.table(ItemDef.KIND_USE).size() > dlc_at + 1)
	th.check("DLC use item 0x3e: Yoko gets it, Soma does not", StageSession.item_drop(dlc_rec, 0, _w(10, 1), 5, 0, 8) == GimmickChest.BASE[13] + dlc_at
		and StageSession.item_drop(dlc_rec, 0, _w(10, 1), 5, 0, 1) == 0)
	dlc_rec.o1e = dlc_at + 1
	th.check("a DLC common item drops", StageSession.item_drop(dlc_rec, 0, _w(10, 1), 5, 0, 1) == GimmickChest.BASE[13] + dlc_at + 1)

	# Session: a kill spawns a Pickup with flags 4 at the enemy
	var world := Node2D.new()
	root.add_child(world)
	var p := Body.new()
	world.add_child(p)
	var s := StageSession.new()
	world.add_child(s)
	s.players = [p]
	var e := Node2D.new()
	e.position = Vector2(300, 200)
	world.add_child(e)
	p.lck = 1000.0   # every roll passes
	await physics_frame
	s.call("_drop_item", e, {"o1c": 4, "o1e": 199, "o46": 40, "o48": 0})
	var pks := world.get_children().filter(func(n): return n is Pickup)
	th.check("kill spawns a pickup", pks.size() == 1)
	if pks.size() == 1:
		var pk: Pickup = pks[0]
		th.check("flags 4, at the enemy, id 750", pk.flags == 4 and pk.position == e.position and pk.id == 750 and pk.players == [p])
	for n in pks: n.free()
	s.call("_drop_item", e, {"o46": 0, "o48": 0})
	th.check("no rate: no pickup", world.get_children().filter(func(n): return n is Pickup).is_empty())

	# Chapter 1 table
	var names := {"zombi": "zombi", "armc02": "armc02", "ya_skl": "ya_skl", "axe_am": "axe_am", "eye": "eye", "sf_bor": "sf_bor",
		"amala": "amala", "nirus": "nirus", "fm68": "fm68", "boosk": "boosk", "honeb": "honeb", "minoHD": "mino_hd"}
	for n in names:
		var path := "res://assets/enemies/%s/enemy.json" % names[n]
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if d == null:
			th.check(n + " record found", false)
			continue
		var rec: Dictionary = d.stats.record
		var line: String = n.rpad(8)
		for k in [["common", "o1c", "o1e", "o46"], ["rare", "o20", "o22", "o48"]]:
			var id := StageSession._packed_item(rec, k[1], k[2])
			var rate := int(rec.get(k[3], 0))
			var nm := "-"
			var ok := true
			if id > 0:
				var def := ItemDef.of(id)
				ok = def != null
				nm = "%d %s%s" % [id, def.item_name if def else "?", ("" if GimmickChest.allowed(id, 1) else " [Soma: not allowed, never drops]") if ok else " (unresolved)"]
			elif id < 0:
				nm = "(-1: nothing)"
			line += " | %s rate %d (%s)" % [k[0], rate, nm]
			th.check("%s %s item resolves" % [n, k[0]], ok)
		print(line)
	th.finish()
