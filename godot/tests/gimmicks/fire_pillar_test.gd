# Headless test: godot --headless --path godot --script res://tests/gimmicks/fire_pillar_test.gd   (docs/roadmap/M1/58, docs/gimmicks/firePillar.md)
extends SceneTree
var th := TestHarness.new(self)


func _run(g: GimmickFirePillar, secs: float) -> void:
	for i in int(secs * 60.0 + 0.5):
		g.step(1.0 / 60.0)

# fixes 4 and 6: the exe box corners (0x82390eb0) and the length scan's tile test
func _box_and_scan(so: StageObjects) -> void:
	var b := GimmickFirePillar.new()
	b.state = 3
	b.origin = Vector2(100, 200)
	b.lo = 10.0
	b.hi = 50.0
	th.check("box up = Rect2(86, 150, 28, 40)", b.hit_rects()[0] == Rect2(86, 150, 28, 40), str(b.hit_rects()))
	b.d = GimmickFirePillar.DIRS[3]
	th.check("box right = Rect2(110, 186, 40, 28)", b.hit_rects()[0] == Rect2(110, 186, 40, 28), str(b.hit_rects()))
	b.free()
	var h := StageHit.new()
	h.w = 40
	h.h = 40
	h.data.resize(40 * 40 * 2)
	var keep := so.hit
	so.hit = h
	for type_byte in [0x21, 0x08]:   # one-way, water: the 6th tile above the origin tile (400, 392)
		h.set_grid_type(25, 18, type_byte)
		var p := GimmickFirePillar.add_to(so, {"x": 400, "y": 400, "params": [0, 0, 0, 1, 0, 0]})
		th.check("length scan stops on tile type 0x%02x" % type_byte, p.length == 8 + 5 * 16, str(p.length))
		so.bones.erase(p)
		p.free()
	so.hit = keep

func _init() -> void:
	GameInput.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var g: GimmickFirePillar = so.nodes_by_index[109]
	g.set_physics_process(false)
	th.check("params: type 0 up, mode 0, on 5.0 s / off 2.0 s", g.type == 0 and g.mode == 0 and g.t_on == 5.0 and g.t_off == 2.0 and g.on, "%d %d %s %s" % [g.type, g.mode, g.t_on, g.t_off])
	th.check("origin 8 px above the object", g.origin == Vector2(3552, 1928), str(g.origin))
	th.check("length scanned to the first solid tile (16 px steps from the 8 px offset)", g.length % 16 == 8 and g.length >= 8 and g.length < 520, str(g.length))
	th.check("segments = ceil(length / 20)", g.segs.size() == (g.length + 19) / 20, str(g.segs.size()))
	th.check("no damage before the 3 start frames", g.hit_rects().is_empty())
	_run(g, 0.1)
	th.check("ON after start; zone from 10 px to the full length", g.state == 3 and g.on and g.lo == 10.0 and absf(g.hi - g.length) < 70.0, "lo=%.1f hi=%.1f len=%d" % [g.lo, g.hi, g.length])
	var r: Rect2 = g.hit_rects()[0]
	th.check("zone is 28 px wide, rises from the base", r.size.x == 28.0 and r.end.y <= 1928.0 - 9.0 and r.position.x == 3552.0 - 14.0, str(r))
	_box_and_scan(so)
	th.check("percent attack 10, flags 0x30101", g.atk == 10.0 and g.flags == 0x30101 and g.harmful)
	_run(g, 5.0)
	th.check("off after 5 s on", g.state == 4 and not g.on, "state=%d t=%.2f" % [g.state, g.timer])
	_run(g, 0.05)
	th.check("trailing edge leaves the base while the flame drains (lo > 10)", g.lo > 11.0 and not g.hit_rects().is_empty(), "lo=%.1f hi=%.1f" % [g.lo, g.hi])
	_run(g, 1.0)
	th.check("flame gone: no zone", g.hit_rects().is_empty() or g.lo >= g.hi, "lo=%.1f hi=%.1f" % [g.lo, g.hi])
	_run(g, 1.0)
	th.check("on again after 2 s off", g.on and g.state == 3, "state=%d t=%.2f" % [g.state, g.timer])
	# mode 3 (stage 00_01): follows the switch, p5 = 1 s delay on, p4 = 0 off
	var o := {"x": 400, "y": 400, "params": [0, 160, 3, 1, 0, 1065353216]}
	var m := GimmickFirePillar.add_to(so, o)
	m.set_physics_process(false)
	th.check("mode 3 starts on, length 160", m.mode == 3 and m.on and m.length == 160 and m.t_on == 0.0 and m.t_off == 1.0)
	_run(m, 0.2)
	th.check("mode 3 stays on without a message", m.on and m.state == 3)
	m.message(true)   # switch pressed: differs from the start state -> off (p4 = 0 s)
	_run(m, 0.1)
	th.check("pressed -> off at once", not m.on and m.state == 4, "state=%d" % m.state)
	m.message(false)
	_run(m, 0.5)
	th.check("released -> back on only after p5 = 1 s", not m.on and m.state == 5, "state=%d" % m.state)
	_run(m, 0.6)
	th.check("on after 1 s", m.on and m.state == 3)
	g.message(true)
	th.check("mode 0 ignores messages", g.want == true)
	# draw layers: the base in FRONT, the particles in the layer-3 band in index order
	th.check("base frame 0 in layer 5 FRONT, particles in layer 3 / depth 20000", g.base_spr.z_index == DrawOrder.FRONT and g.segs[0].spr.z_index == DrawOrder.layer_depth(3, 20000.0) and g.segs[0].spr.get_index() < g.segs[1].spr.get_index())
	# SE loop 0x114 while ON, refreshed every 1.0 s, stopped when OFF
	var q := GimmickFirePillar.add_to(so, {"x": 600, "y": 400, "params": [0, 160, 0, 1, 1077936128, 1065353216]})
	q.set_physics_process(false)
	SePlayer.played.clear()
	_run(q, 0.1)
	th.check("loop SE 0x114 starts when ON", SePlayer.played.count(SePlayer.cue(0x114)) == 1, str(SePlayer.played))
	_run(q, 0.5)
	th.check("not retriggered inside the second", SePlayer.played.count(SePlayer.cue(0x114)) == 1)
	_run(q, 0.5)
	th.check("refreshed after 1 s (re-posted if the handle ended)", q.on and SePlayer.played.count(SePlayer.cue(0x114)) == 2, str(SePlayer.played.count(SePlayer.cue(0x114))))
	_run(q, 2.0)   # ON 3.0 s -> OFF
	th.check("OFF stops the loop", not q.on and q._loop == null and q._loop_t == 0.0)
	var w := GimmickFirePillar.add_to(so, {"x": 700, "y": 400, "params": [0, 160, 0, 1, 1077936128, 1065353216]})
	w.set_physics_process(false)
	w.started = false
	_run(w, 5.0)
	th.check("the on / off clock waits for the stage start (0x82390790)", w.on and w.state == 2, "state=%d" % w.state)
	w.stage_start()
	_run(w, 2.9)
	th.check("  then its full 3 s", w.on and w.state == 3)
	th.finish()
