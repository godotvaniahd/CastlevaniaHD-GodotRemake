# Headless test: godot --headless --path godot --script res://tests/gimmicks/turn_floor_test.gd   (docs/gimmicks/turnFloor.md fix list 1-6)
extends SceneTree
var th := TestHarness.new(self)


func _run(f: GimmickTurnFloor, secs: float, contact := false) -> void:
	for i in int(secs * 60.0 + 0.5):
		f.step_state(1.0 / 60.0, contact)

func _init() -> void:
	await th.setup()
	# ---- placements Normal / Hard ----
	var hit := StageHit.load_bin("res://assets/stage00_01/stage00_01_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	for hard in [false, true]:
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, "00_01", [p], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		var n := 0
		var first: GimmickTurnFloor = null
		for c in so.get_children():
			if c is GimmickTurnFloor:
				n += 1
				first = first if first != null else c
		th.check("%s: 8 turnFloors in 00_01" % ("Hard" if hard else "Normal"), n == 8, str(n))
		th.check("%s: delay %.1f" % ["Hard" if hard else "Normal", first.delay], absf(first.delay - (0.1 if hard else 0.2)) < 0.001)
		th.check("plank at (1376, 2256), rect 32 x 8, one-way", first.rect() == Rect2(1360, 2256, 32, 8) and not first.solid_kind())
	var so5 := StageObjects.new()
	root.add_child(so5)
	so5.setup(StageHit.load_bin("res://assets/stage00_05/stage00_05_hit.bin"), "00_05", [p], false)
	so5.process_mode = Node.PROCESS_MODE_DISABLED
	var n5 := 0
	for c in so5.get_children():
		if c is GimmickTurnFloor:
			n5 += 1
			th.check("00_05 delay 0.2", absf(c.delay - 0.2) < 0.001) if n5 == 1 else null
	th.check("13 turnFloors in 00_05", n5 == 13, str(n5))

	# ---- behaviour on a synthetic world ----
	var w := StageHit.new()
	w.w = 40
	w.h = 20
	w.data.resize(40 * 20 * 2)
	var so := StageObjects.new()
	so.hit = w
	root.add_child(so)
	so.process_mode = Node.PROCESS_MODE_DISABLED
	var f := GimmickTurnFloor.add_to(so, {"x": 160, "y": 160, "params": [0]})
	th.check("p0 = 0 -> default delay 0.15", f.delay == 0.15)
	th.check("one-way floor row at the plank top", w.oneway_floor(160, 160) and not w.solid(160, 164))
	th.check("no hit region / not breakable (rule 9)", not f.has_method("hit_rects") and not f.has_method("take_player_hit"))
	_run(f, 1.0)
	th.check("idle without contact", f.state == 1 and f.floor_on)
	_run(f, 0.02, true)
	th.check("contact starts the delay", f.state == 2)
	_run(f, 0.1)
	th.check("stepping off does not cancel; floor still on before the delay", f.state == 2 and f.floor_on)
	_run(f, 0.06)
	th.check("after 0.15 s: turning, floor off, SE 0xf6", f.state == 3 and not f.floor_on and not w.oneway_floor(160, 160))
	_run(f, 0.8)
	th.check("floor still off at 0.8 s of the turn", not f.floor_on and f.turning)
	_run(f, 0.05)
	th.check("floor back after 0.833 s", f.floor_on and f.state == 1 and w.oneway_floor(160, 160))
	_run(f, 0.02, true)
	th.check("re-arms on the next contact", f.state == 2)
	var dur := 0
	for d in GimmickTurnFloor.DURS:
		dur += d
	th.check("anim 50 ticks", dur == 50)
	var frames_ok := true
	var sf := OpdLoader.load_object(GimmickTurnFloor.DIR)
	frames_ok = sf.get_frame_count(&"a000") == 14
	th.check("woody0 has 14 steps", frames_ok)
	# a real player stands on it: _riding sees him, and when it turns he falls
	p.set_physics_process(false)
	var f2 := GimmickTurnFloor.add_to(so, {"x": 320, "y": 160, "params": [1036831949]})
	p.hit = w
	p.fx = 320.0
	p.fy = 160.0
	p.position = Vector2(320, 160)
	p.on_ground = true
	th.check("player standing on the plank is a rider", f2._riding(p))
	f2.update(1.0 / 60.0, [p])
	th.check("update with a rider starts the delay", f2.state == 2)
	# effects: none; free with owner
	th.check("no effect nodes: only the sprite child", f.get_child_count() == 1)
	th.check("layer 3, depth 5065.536 (0x823ab3b8)", GimmickTurnFloor.add_to(so, {"x": 0, "y": 0, "params": []}).z_index == DrawOrder.layer_depth(3, 5065.536))
	th.finish()
