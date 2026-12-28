# Headless: godot --headless --path godot --script res://tests/gimmicks/opd_object_test.gd   (docs/gimmicks/opdObject.md build list 2-5)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	call_deferred("_run")

func _props(so: Node) -> Array:
	var out := []
	for c in so.get_children():
		if c is GimmickOpdObject:
			out.append(c)
	return out

func _run() -> void:
	await th.setup()
	var p1 := Player.new()
	root.add_child(p1)
	p1.set_physics_process(false)
	var want := {"00_03": 24, "00_09": 2, "00_10": 5}
	var seen := 0
	for sid in want:
		var hit := StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [sid, sid])
		p1.hit = hit
		for hard in [false, true]:
			var so := StageObjects.new()
			so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
			root.add_child(so)
			so.setup(hit, sid, [p1], hard)
			so.process_mode = Node.PROCESS_MODE_DISABLED
			var ps := _props(so)
			seen += ps.size()
			var ok := true
			for g in ps:
				ok = ok and g.sprite != null and g.state == 1 and FileAccess.file_exists(g.dir_path() + "/object.json")
			th.check("%s %s: %d opdObjects spawned with a loaded sprite" % [sid, "Hard" if hard else "Normal", want[sid]], ps.size() == want[sid] and ok, str(ps.size()))
			if sid == "00_03" and not hard:
				var n := {}
				for g in ps:
					n[g.anim] = n.get(g.anim, 0) + 1
				th.check("00_03: anims 0 x 12 / 1 x 2 / 2 x 3 / 3 x 7, p_opdobj02_00", n == {0: 12, 1: 2, 2: 3, 3: 7} and ps[0].dir_path().ends_with("p_opdobj02_00"), str(n))
				var l2 := 0
				var l5 := 0
				for g in ps:
					if g.layer == 2 and g.anim == 0:
						l2 += 1
					elif g.layer == 5 and g.anim != 0:
						l5 += 1
				th.check("00_03: anim 0 on layer 2 (code 1), anims 1..3 on layer 5 (code 2: FRONT)", l2 == 12 and l5 == 12 and ps[0].depth == 20000.0 and ps[0].prop_scale == 1.0 and ps[0].flip == 0 and ps[0].angle == 0.0)
				th.check("draw z: layer 2 depth 20000 = just behind the candles (above the fg tiles), layer 5 = FRONT", ps[0].z_index == DrawOrder.BG_OBJECT - 1 and ps[0].z_index > DrawOrder.STAGE_FG and ps[ps.size() - 1].z_index == DrawOrder.FRONT, "%d %d" % [ps[0].z_index, ps[ps.size() - 1].z_index])
			if sid == "00_09" and not hard:
				th.check("00_09: p_opdobj03_00 anim 0 at (3584, 2804) / (4032, 2804), offsets 0 / 0.15 s", ps[0].dir_path().ends_with("p_opdobj03_00") and ps[0].position == Vector2(3584, 2804) and ps[1].position == Vector2(4032, 2804) and ps[0].start_offset == 0.0 and absf(ps[1].start_offset - 0.15) < 0.001)
				var a: GimmickOpdObject = ps[0]
				var b: GimmickOpdObject = ps[1]
				th.check("phase offset: clocks start at 0 / 0.15 s (step 0 lasts 37 ticks = 0.617 s, so both still show frame 0 at t = 0)", a.clock == 0.0 and absf(b.clock - 0.15) < 0.001 and a.step_index == 0 and b.step_index == 0, "%d vs %d (anim %.3f s)" % [a.step_index, b.step_index, a.total])
				for i in 10:
					a.step(0.05)
					b.step(0.05)
				th.check("after 0.5 s the props are out of phase: a (0.5 s) still on step 0, b (0.65 s) already on step 1", absf(a.clock - b.clock - -0.15) < 0.001 and a.step_index == 0 and b.step_index == 1, "%d vs %d" % [a.step_index, b.step_index])
			if sid == "00_10" and not hard:
				th.check("00_10: p_opdobj04_00 at (368, 560) depth 30000 (in front of the candles), 4 x p_opdobj04_01 depth 12000 (between bg and fg)", ps[0].dir_path().ends_with("p_opdobj04_00") and ps[0].position == Vector2(368, 560) and ps[0].depth == 30000.0 and ps[0].z_index == DrawOrder.BG_OBJECT + 1 and ps[1].dir_path().ends_with("p_opdobj04_01") and ps[1].depth == 12000.0 and ps[1].z_index > DrawOrder.STAGE_BG and ps[1].z_index < DrawOrder.STAGE_FG, "%d %d" % [ps[0].z_index, ps[1].z_index])
				th.check("00_10 anims 0 / 0 / 1 / 0 for the 04_01 props", ps[1].anim == 0 and ps[2].anim == 0 and ps[3].anim == 1 and ps[4].anim == 0)
			so.queue_free()
	th.check("31 placements in all (normal + Hard each)", seen == 62, str(seen))
	# the Init rules
	th.check("layer code: 0 -> 0, 2 -> 5, else 2", GimmickOpdObject.layer_of(0) == 0 and GimmickOpdObject.layer_of(2) == 5 and GimmickOpdObject.layer_of(1) == 2 and GimmickOpdObject.layer_of(7) == 2)
	var holder := Node2D.new()
	root.add_child(holder)
	var o := {"x": 100, "y": 200, "params": [2, 0, 1, 1, 1184645120, 1041865114, 3, 1075838976, 1065353216]}
	var g := GimmickOpdObject.add_to(holder, o)
	th.check("flip code 1 / 2 / 3 kept, scale and angle from the params (f32)", g.flip == 3 and absf(g.prop_scale - 2.5) < 1e-6 and absf(g.angle - 1.0) < 1e-6 and absf(g.rotation + 1.0) < 1e-6 and g.sprite.flip_h and g.sprite.flip_v)
	var g2 := GimmickOpdObject.add_to(holder, {"x": 0, "y": 0, "params": [2, 0, 0, 1, 1184645120, 0, 5, 1065353216, 0]})
	th.check("flip code other than 1..3 -> 0", g2.flip == 0 and not g2.sprite.flip_h and not g2.sprite.flip_v)
	var g3 := GimmickOpdObject.add_to(holder, {"x": 0, "y": 0, "params": [2, 0, 0, 1, 1184645120, 0xbf800000, 0, 1065353216, 0]})
	th.check("negative start offset -> clock starts at 0 (max(p5, 0))", g3.clock == 0.0)
	var g4 := GimmickOpdObject.add_to(holder, {"x": 0, "y": 0, "params": [9, 9, 0, 1, 1184645120, 0, 0, 1065353216, 0]})
	th.check("a missing OPD spawns an inert node (no crash)", g4.sprite == null)
	# looped anim: wraps one tick before its total length (0x823d3330)
	g = GimmickOpdObject.add_to(holder, {"x": 0, "y": 0, "params": [2, 0, 3, 2, 1184645120, 0, 0, 1065353216, 0]})
	var loop_s: float = g.total - 1.0 / OpdLoader.TICK_RATE
	th.check("anim 3 of p_opdobj02_00 loops: 12 steps, 1.2 s, step at t and t + (total - 1 tick) match", g.steps_s.size() == 12 and absf(g.total - 1.2) < 0.001 and g.step_at(0.31) == g.step_at(0.31 + loop_s) and g.step_at(0.0) == 0 and g.step_at(loop_s - 0.001) == 11 and g.step_at(loop_s + 0.001) == 0, "%d %.3f" % [g.steps_s.size(), g.total])
	var seen_steps := {}
	for i in 30:
		g.step(0.05)
		seen_steps[g.step_index] = true
	th.check("the anim actually advances through its steps", seen_steps.size() >= 10, str(seen_steps.keys()))
	# rule 9: pure decoration
	th.check("not breakable / no hurt box / no collision (rule 9)", not g.has_method("take_player_hit") and not g.has_method("hurt_rect") and not g.has_method("update") and not g.has_method("rect"))
	th.finish()
