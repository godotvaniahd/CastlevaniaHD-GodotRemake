# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/treasure_pickup_test.gd
# Hidden treasures (docs/loot/README.md): LOOT-1 names, LOOT-2 Konami Man / Vic Viper fly across the map (0x82374bb8), LOOT-3 used on touch, not stored.
extends SceneTree
var th := TestHarness.new(self)
const NAMES := {7321: "Konami Man", 7322: "Crown", 7323: "Bell", 7324: "Twin Bee", 7325: "Vic Viper", 7326: "Moai", 7327: "Lucky Cat", 7328: "Goemon", 7329: "Vick13", 7331: "R. Moai", 7332: "Facade Card"}
const DT := 1.0 / 60.0

func _map(w_px: int) -> StageHit:
	var h := StageHit.new()
	h.w = w_px / 16
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	for ty in h.h:
		h.set_type(100, ty, 3)   # a wall in the way: terrain is ignored
	return h

func _treasure(id: int, at: Vector2, h: StageHit) -> Pickup:
	var pk := Pickup.new()
	pk.id = id
	pk.persistent = true
	pk.flags = 0x11
	pk.position = at
	pk.hit = h
	root.add_child(pk)
	pk.set_physics_process(false)
	return pk

func _init() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	# --- LOOT-1
	var got := {}
	for id in NAMES:
		var d := ItemDef.of(id)
		got[id] = d.item_name if d != null else ""
	th.check_eq("treasure names", got, NAMES)
	# --- LOOT-2
	for c in [[7321, Vector2(3728, 472), 3712], [7325, Vector2(4048, 180), 3968]]:
		var pk := _treasure(c[0], c[1], _map(c[2]))
		var t := 0.0
		var crossed := -1.0
		var level := true
		while is_instance_valid(pk) and not pk.done and t < 15.0:
			pk._physics_process(DT)
			t += DT
			level = level and pk.position.y == c[1].y
			if crossed < 0.0 and pk.position.x < c[1].x - 2112.0:
				crossed = t
			if pk._state == 5 and pk._t == 0.0:
				th.check("%s: leaves past x = -32" % NAMES[c[0]], pk.position.x < -32.0 and pk.position.x > -41.0, str(pk.position.x))
		th.check("%s: flies in from the right at one height, 2112 px in about 5.2 s" % NAMES[c[0]], level and absf(crossed - 5.2) < 0.15, str(crossed))
		th.check("%s: gone after crossing the map" % NAMES[c[0]], pk.done, str(t))
	var left := _treasure(7321, Vector2(100, 472), _map(3712))
	for i in 60:
		left._physics_process(DT)
	th.check("from the left half it flies right", left.position.x > 200.0 and left.position.y == 472.0, str(left.position))
	left.free()
	var fall := _treasure(7323, Vector2(200, 100), _map(3712))
	for i in 30:
		fall._physics_process(DT)
	th.check("the others still fall", fall.position.x == 200.0 and fall.position.y > 100.0)
	fall.free()
	# --- collected in flight; LOOT-3
	var p := Player.new()
	p.hit = _map(3712)
	p.use_script = true
	p.position = Vector2(3000, 476)
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(3000, 476)
	var scored := []
	Pickup.on_collect = func(id: int, _who: Object) -> void: scored.append(StageSession.item_value(id))
	SePlayer.recent.clear()
	var hp := p.hp
	var pk := _treasure(7321, Vector2(3728, 472), p.hit)
	pk.players = [p]
	for i in 400:
		if pk.done:
			break
		pk._physics_process(DT)
	Pickup.on_collect = Callable()
	th.check("a player in its way collects it", pk.done and absf(pk.position.x - 3000.0) < 30.0, str(pk.position))
	th.check_eq("5000 points once", scored, [5000])
	th.check("seen, but neither stored nor counted as owned", p.save.seen(7321) and p.save.count(7321) == 0 and not p.save.owned_once(7321) and p.hp == hp, str(p.save.item_byte(7321)))
	th.check("its use sound plays", SePlayer.recent.any(func(r: Array) -> bool: return r[0] == SePlayer.cue(0xb7)), str(SePlayer.recent))
	th.finish()
