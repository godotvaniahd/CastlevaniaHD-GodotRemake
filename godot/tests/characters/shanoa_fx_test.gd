# suite-timeout: 200
# Headless test: godot --headless --path godot --script res://tests/characters/shanoa_fx_test.gd
# 2026-11-18: DLC glyphs Globus / Acerbatus / Luminatio (GL-1..3, AC-1..3, LU-1..3) and the Grando shards (GR-S1), every effect freed with its owner.
# Shanoa 2026-11-17: IG-S1 Ignis sparks (every 3rd tick, stop after the fade counter 76.5, free in 0.43 s), GR-C1 Grando trail crystals (<= 20, each <= 30 frames), GR-P1 palette ping-pong.
extends SceneTree
var th := TestHarness.new(self)

var checks := 0

func _sparks(w: Node) -> Array:
	return w.get_children().filter(func(c): return c is ShanoaSpark and not c.is_queued_for_deletion())

func _init() -> void:
	var world := Node2D.new()
	root.add_child(world)
	# Both glyphs store the velocity before the speed changes (Ignis 0x824ddbe8..0x824ddcbc: 400 - 15 per update, Grando 0x824d470c: 60 + 5 per update)
	var fly := ShanoaGlyphShot.new()
	fly.setup_glyph(ShanoaGlyphShot.IGNIS, 1, 5.0, Vector2(100, 400), 3, 1)
	world.add_child(fly)
	fly.set_physics_process(false)
	await physics_frame
	var x0 := fly.position.x
	for i in 42:
		fly._physics_process(1.0 / 60.0)
	th.check_near("Ignis flies 92.2 px (400 + 385 + .. + 10 - 5, / 60)", fly.position.x - x0, 5530.0 / 60.0, 0.05)
	fly.free()
	fly = ShanoaGlyphShot.new()
	fly.setup_glyph(ShanoaGlyphShot.GRANDO, 1, 5.0, Vector2(100, 400))
	world.add_child(fly)
	fly.set_physics_process(false)
	await physics_frame
	x0 = fly.position.x
	for i in 60:
		if fly.state < 2:
			fly._physics_process(1.0 / 60.0)
	for i in 4:
		fly._physics_process(1.0 / 60.0)
	th.check_near("Grando starts at 60 px/s: 60 + 65 + 70 + 75 in four updates", fly.position.x - x0, 270.0 / 60.0, 0.05)
	fly.free()
	var ig := ShanoaGlyphShot.new()
	ig.setup_glyph(ShanoaGlyphShot.IGNIS, 1, 5.0, Vector2(100, 400), 3, 1)
	world.add_child(ig)
	await physics_frame
	var made := 0
	var seen := []
	var stop_fade := -1.0
	for i in 120:
		ig._physics_process(1.0 / 60.0)
		for s in _sparks(world):
			if not seen.has(s):
				seen.append(s)
				if ig.fade >= 76.5 + 20.0 and stop_fade < 0.0:
					stop_fade = ig.fade
	th.check_eq("IG-S1 sparks appeared in state 2", seen.size() > 5, true)
	th.check_eq("IG-S1 no spark after the fade counter passed 76.5 (+ 1 frame of slack)", stop_fade, -1.0)
	var s0: ShanoaSpark = seen[0]
	th.check_eq("IG-S1 spark frame / speed / rate in range", [s0.speed >= 50.0 and s0.speed <= 100.0, s0.rate >= 600.0 and s0.rate <= 1000.0], [true, true])
	for i in 40:   # > 0.43 s
		for s in seen:
			if is_instance_valid(s):
				s._physics_process(1.0 / 60.0)
	await physics_frame
	await physics_frame
	th.check_eq("IG-S1 all sparks freed within 0.43 s of their start", seen.filter(func(s): return is_instance_valid(s) and not s.is_queued_for_deletion()).size(), 0)
	# GR-C1 / GR-P1
	var gr := ShanoaGlyphShot.new()
	gr.setup_glyph(ShanoaGlyphShot.GRANDO, 1, 5.0, Vector2(100, 400))
	world.add_child(gr)
	await physics_frame
	var max_vis := 0
	var vis_frames := {}
	var worst := 0
	var palettes := []
	var cmax := 0
	for i in 200:
		gr._physics_process(1.0 / 60.0)
		var vis := 0
		for k in gr.crystals.size():
			var c: Dictionary = gr.crystals[k]
			if c.on:
				vis += 1
				vis_frames[k] = vis_frames.get(k, 0) + 1
				worst = maxi(worst, vis_frames[k])
			else:
				vis_frames[k] = 0
		max_vis = maxi(max_vis, vis)
		cmax = maxi(cmax, gr._crystal_counter)
		if i < 30:
			palettes.append(int(gr.glow_mat.get_shader_parameter("palette_offset")))
	th.check_eq("GR-C1 20 slots, never more than 20 visible", [gr.crystals.size(), max_vis <= 20, max_vis > 5], [20, true, true])
	th.check_eq("GR-C2 counter period 41 (c runs 1..41, slot 20 never starts)", cmax, 41)
	th.check_eq("GR-C1 each crystal visible <= 31 frames", worst <= 31, true)
	th.check_eq("GR-P1 palette offsets stay in 16..29 and ping-pong", [palettes.all(func(p): return p >= 16 and p <= 29), palettes.has(29), palettes.has(16) or palettes.has(17)], [true, true, true])
	var cr0: Sprite2D = gr.crystals[0].spr
	gr.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("GR-C1 crystals freed with the lance", is_instance_valid(cr0), false)
	await _dlc_tests(world)
	await _grando_shards(world)
	await _nitesco(world)
	_lapiste_thrust(world)
	await _pneuma(world)
	await _fulgur(world)
	await _fulgur_rooms(world)
	await _grando_tip(world)
	world.queue_free()
	th.finish()

func _stage(floor_row := 30, wall_col := -1) -> StageHit:
	var h := StageHit.new()
	h.w = 80; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[(floor_row * h.w + tx) * 2 + 1] = 3
	if wall_col >= 0:
		for ty in h.h:
			h.data[(ty * h.w + wall_col) * 2 + 1] = 3
	return h

func _wire(s: ShanoaDlcShot, h: StageHit) -> void:
	s.is_solid = h.point
	s.stage_hit = h
	s.type_at = func(p: Vector2) -> int: return h.type_at(int(floor(p.x)) >> 4, int(floor(p.y)) >> 4)

func _alive(n) -> bool:
	return is_instance_valid(n) and not n.is_queued_for_deletion()

func _dlc_tests(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	var h := _stage()
	var open := _stage(39)   # floor far below: nothing in the way
	# ---- Globus GL-1 / GL-2 / GL-3
	var pair := ShanoaDlcShot.make_cast(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 200), 0)
	th.check_eq("GL-1 two balls at cast + (28, -10)", [pair.size(), pair[0].position, pair[1].position], [2, Vector2(128, 190), Vector2(128, 190)])
	for g: ShanoaGlobus in pair:
		_wire(g, open)
		world.add_child(g)
	await physics_frame
	var g0: ShanoaGlobus = pair[0]
	var g1: ShanoaGlobus = pair[1]
	th.check_eq("GL-1 directions 15 deg below / above", [snappedf(g0.direction.y, 0.0001), snappedf(g1.direction.y, 0.0001), snappedf(g0.direction.x, 0.0001)], [snappedf(sin(PI / 12.0), 0.0001), snappedf(-sin(PI / 12.0), 0.0001), snappedf(cos(PI / 12.0), 0.0001)])
	th.check_eq("GL-1 state 0 (the first update) does not move", [g0.state, g0.vel, g0.position], [1, Vector2.ZERO, Vector2(128, 190)])
	g0._physics_process(tick)
	th.check_eq("GL-1 velocity 400 px/s from the second update, box 16 x 16", [snappedf(g0.vel.length(), 0.001), g0.hit_rects().size(), (g0.hit_rects()[0] as Rect2).size], [400.0, 1, Vector2(16, 16)])
	for i in 8:
		g0._physics_process(tick)
	th.check_eq("GL-4a afterimage = AfterimageTrail of the anim part (0.3 / 0.8 / 0.02, colour 0xFFFFFF7F), recording", [g0.trail != null, g0.trail.shown, g0.trail.life, g0.trail.scale0, g0.trail.interval, g0.trail.colour.a8, g0.trail.anim, g0.trail.samples.size() >= 3], [true, true, 0.3, 0.8, 0.02, 0x7f, "a001", true])
	th.check_eq("GL-4c index 0 only: p_ram13 anim 0 partic at the throw point, in front of the ball", [is_instance_valid(g0.partic), g1.partic == null, g0.partic.position if is_instance_valid(g0.partic) else Vector2.ZERO, g0.partic.z_index > g0.z_index if is_instance_valid(g0.partic) else false], [true, true, Vector2(128, 190), true])
	var trail: Array = [g0.trail]
	th.check_eq("GL-1 alpha 127 on all three parts", g0.parts.all(func(p): return absf(p.modulate.a - 127.0 / 255.0) < 0.01), true)
	var lp := ShanoaDlcShot.make_cast(ShanoaDlcShot.GLOBUS, -1, 7.0, Vector2(100, 200), 0)
	_wire(lp[0], open)
	world.add_child(lp[0])
	await physics_frame
	th.check_eq("GL-1 left cast starts at (72, 190) heading left", [lp[0].position, lp[0].direction.x < 0.0], [Vector2(72, 190), true])
	lp[0].queue_free()
	# GL-2 bounce: floor at row 30 (y 480): the ball reflects (vy flips), 400 px/s, one spark
	var bg := ShanoaGlobus.new()
	bg.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 440), 0, 0)   # starts at (128, 430)
	_wire(bg, h)
	world.add_child(bg)
	await physics_frame
	var bounced := false
	var vy_before := 0.0
	for i in 60:
		vy_before = bg.vel.y
		bg._physics_process(tick)
		if bg.sparks > 0:
			bounced = true
			break
	th.check_eq("GL-2 bounce off the floor: vy flips, speed 400, spark made", [bounced, vy_before > 0.0, bg.vel.y < 0.0, snappedf(bg.vel.length(), 0.01), bg.sparks], [true, true, true, 400.0, 1])
	var spark_n := world.get_children().filter(func(c): return c is HitSpark and c.animation == "a%03d" % 0x3f).size()
	th.check_eq("GL-4b the bounce spark is p_com00 anim 0x3f `hit` in the world", spark_n >= 1, true)
	var w := _stage(39, 12)
	var bw := ShanoaGlobus.new()
	bw.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(92, 300), 1, 0)   # heading right and up, wall at x 192
	_wire(bw, w)
	world.add_child(bw)
	await physics_frame
	for i in 60:
		bw._physics_process(tick)
		if bw.sparks > 0:
			break
	th.check_eq("GL-2 wall bounce: vx flips", [bw.sparks, bw.vel.x < 0.0], [1, true])
	# GL-2 stuck: the probe stays in a solid cell for more than 4 updates -> end
	var bs := ShanoaGlobus.new()
	bs.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(300, 300), 0, 0)
	_wire(bs, open)
	world.add_child(bs)
	await physics_frame
	bs._physics_process(tick)   # state 0 -> 1 with the open stage
	bs._physics_process(tick)   # first velocity
	bs.is_solid = func(_p: Vector2) -> bool: return true
	bs.type_at = func(_p: Vector2) -> int: return 3
	var n := 0
	while bs.state == 1 and n < 20:
		bs._physics_process(tick)
		n += 1
	th.check_eq("GL-2 more than 4 updates in a wall in a row -> end (state 2)", [bs.state, n <= 7], [2, true])
	# GL-3 life, level byte, guard, wall at the cast
	var lf := ShanoaGlobus.new()
	lf.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 200), 0, 0)
	_wire(lf, open)
	world.add_child(lf)
	var lf4 := ShanoaGlobus.new()
	lf4.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 200), 0, 4)
	_wire(lf4, open)
	world.add_child(lf4)
	await physics_frame
	th.check_eq("GL-3 life 4.5 s + 0.25 x level byte", [lf.max_life(), lf4.max_life()], [4.5, 5.5])
	var t_end := 0.0
	var t_end4 := 0.0
	for i in 400:
		lf._physics_process(tick)
		lf4._physics_process(tick)
		lf.position = Vector2(100, 100)
		lf4.position = Vector2(100, 100)
		if lf.state == 2 and t_end == 0.0:
			t_end = float(i) * tick
		if lf4.state == 2 and t_end4 == 0.0:
			t_end4 = float(i) * tick
	th.check_eq("GL-3 ends at 4.5 s / 5.5 s", [absf(t_end - 4.5) < 0.05, absf(t_end4 - 5.5) < 0.05], [true, true])
	for i in 70:
		lf._physics_process(tick)
	th.check_eq("GL-3 faded out and removed 1 s after the end", [lf.dead, lf.vel], [true, Vector2.ZERO])
	var gd := ShanoaGlobus.new()
	gd.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 200), 0, 0)
	_wire(gd, open)
	world.add_child(gd)
	await physics_frame
	gd._physics_process(tick)
	gd._physics_process(tick)
	gd._on_solid()
	th.check_eq("GL-3 guard region: end, hit off, alive for the fade", [gd.state, gd.hit_rects().size(), gd.dead], [2, 0, false])
	gd._physics_process(tick)
	th.check_eq("GL-3 end: velocity 0", gd.vel, Vector2.ZERO)
	var gp := ShanoaGlobus.new()
	gp.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(72, 452), 0, 0)   # cast point (100, 442): the wall probes behind it are in the floor row 28
	_wire(gp, _stage(27))
	world.add_child(gp)
	gp._physics_process(tick)
	th.check_eq("SH-P1-5 cast inside a wall within one room: not ended in state 0", gp.state, 1)
	var n2 := 0
	while gp.state == 1 and n2 < 40:
		gp._physics_process(tick)
		n2 += 1
	th.check_eq("SH-P1-5 ... it still ends within a few updates (first-velocity tile response / > 4 bounce-frames rule)", [gp.state, n2 < 40], [2, true])
	var rs := _stage(27)
	for tx in rs.w:
		for ty in rs.h:
			rs.data[(ty * rs.w + tx) * 2] = 1 if tx <= 6 else 2
	var gq := ShanoaGlobus.new()
	gq.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(80, 452), 0, 0)   # point (108, 442), probe point (118, 442): rooms 1 / 2
	_wire(gq, rs)
	world.add_child(gq)
	gq._physics_process(tick)
	th.check_eq("SH-P1-5 point and probe in two rooms with a wall probe blocked: ends at once", gq.state, 2)
	var gh := ShanoaGlobus.new()
	gh.setup_dlc(ShanoaDlcShot.GLOBUS, 1, 7.0, Vector2(100, 200), 0, 0)
	_wire(gh, open)
	world.add_child(gh)
	await physics_frame
	gh._physics_process(tick)
	gh._physics_process(tick)
	gh.on_hit(null)
	th.check_eq("GL-3 pierces enemies and breakable shots", [gh.state, gh.hit_rects().size()], [1, 1])
	var kids: Array = g0.get_children().duplicate()
	g0.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("GL freed with the ball: parts, afterimages, sparks", [kids.all(func(k): return not is_instance_valid(k)), trail.all(func(k): return not is_instance_valid(k))], [true, true])
	for s in [g1, bg, bw, bs, lf, lf4, gd, gp, gh]:
		if is_instance_valid(s):
			s.queue_free()
	# ---- Acerbatus AC-1 / AC-2 / AC-3
	var ac := ShanoaDlcShot.make_cast(ShanoaDlcShot.ACERBATUS, 1, 9.0, Vector2(100, 200), 0)[0] as ShanoaAcerbatus
	th.check_eq("AC-1 one object at cast + (24, -10)", ac.position, Vector2(124, 190))
	_wire(ac, open)
	world.add_child(ac)
	var seen_state := {}
	var box_ok := false
	var vmax := 0.0
	var vmin := 1e9
	var stop_seen := false
	var echo_scale := 1.0
	var echo_vis := 0
	var did_hit := false
	var vx_before := 0.0
	var vx_during := -1.0
	var vx_after := 0.0
	for i in 400:
		await physics_frame
		if not _alive(ac):
			break
		seen_state[ac.state] = true
		if ac.state == 1:
			vmax = maxf(vmax, ac.vx)
			vmin = minf(vmin, ac.vx)
			if ac.hit_rects().size() == 1 and (ac.hit_rects()[0] as Rect2).size == Vector2(64, 64):
				box_ok = true
			for e in ac.echoes:
				if e.node.visible:
					echo_vis += 1
					echo_scale = maxf(echo_scale, e.node.scale.x)
			if not did_hit and ac.t > 0.2:
				did_hit = true
				vx_before = ac.vx
				ac.on_hit(null)
				vx_during = ac.vx
				for k in 4:
					await physics_frame
				stop_seen = ac.stopped
				for k in 6:
					await physics_frame
				vx_after = ac.vx
	th.check_eq("AC-1 states 0..4 all seen", [0, 1, 2, 3, 4].all(func(k): return seen_state.has(k)), true)
	th.check_eq("AC-1 flight speed 246.154 -> braked, never below 8", [vmax >= 240.0, vmin >= 8.0], [true, true])
	th.check_eq("AC-3 box 64 x 64 while frames 6..8 show", box_ok, true)
	th.check_eq("AC-3 hit stop: vx 0 for 0.1 s, then restored (braked value)", [vx_during, stop_seen, vx_after > 8.0 and vx_after <= vx_before], [0.0, true, true])
	th.check_eq("AC-2 echoes expand up to 1.5 and show", [echo_vis > 0, echo_scale > 1.2 and echo_scale <= 1.5001], [true, true])
	th.check_eq("AC-1 the object removes itself at the end", not _alive(ac), true)
	var ac2 := ShanoaAcerbatus.new()
	ac2.setup_dlc(ShanoaDlcShot.ACERBATUS, -1, 9.0, Vector2(300, 200), 0, 0)
	_wire(ac2, open)
	world.add_child(ac2)
	for i in 50:
		await physics_frame
	var echo_nodes: Array = ac2.echoes.map(func(e): return e.node)
	th.check_eq("AC-1 left cast flies left (vx < 0)", [ac2.state, ac2.vx < 0.0], [1, true])
	ac2.is_solid = func(_p: Vector2) -> bool: return true
	ac2.type_at = func(_p: Vector2) -> int: return 3
	await physics_frame
	await physics_frame
	th.check_eq("AC-3 tile: ended, hit off, past state 1", [ac2.ended, ac2.hit_on, ac2.state >= 2], [true, false, true])
	var vx_a := ac2.vx
	await physics_frame
	th.check_eq("AC-3 end decay vx -= vx x 4 dt", absf(ac2.vx) < absf(vx_a), true)
	ac2.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("AC-2 echoes freed with the owner", echo_nodes.all(func(nn): return not is_instance_valid(nn)), true)
	# SH-P1-4: spin 4 pi dir dt in states 1 and 2 only, echoes are children of the shot, rotation = the arming angle, frame 8, body keeps the last angle
	for d in [1, -1]:
		var a3 := ShanoaAcerbatus.new()
		a3.setup_dlc(ShanoaDlcShot.ACERBATUS, d, 9.0, Vector2(300, 200), 0, 0)
		_wire(a3, open)
		world.add_child(a3)
		var spin0 := -1.0
		var rots: Array = []
		var spin_stop_ok := true
		var last_arm := 0.0
		var did_stop := false
		var pos_ok := true
		var frame_ok := true
		for i in 400:
			await physics_frame
			if not _alive(a3):
				break
			if a3.state == 0 and spin0 < 0.0:
				th.check_eq("SH-P1-4 no spin in state 0", a3.spin, 0.0)
			if a3.state == 1:
				if spin0 < 0.0:
					spin0 = a3.spin
				for e in a3.echoes:
					if e.node.visible:
						if e.node.global_position.distance_to(a3.global_position) > 0.01:
							pos_ok = false
						if a3.sf.get_meta("steps")[e.spr.animation][e.spr.frame] != 8:
							frame_ok = false
						if not rots.has(e.node.rotation):
							rots.append(e.node.rotation)
				if not did_stop and a3.t > 0.3:
					did_stop = true
					var sp := a3.spin
					a3.on_hit(null)
					for k in 4:
						await physics_frame
					spin_stop_ok = is_equal_approx(a3.spin, sp)
					th.check_eq("SH-P1-4 spin = 4 pi dir t in state 1 (before the hit stop)", absf(sp - 4.0 * PI * float(d) * a3.t) < 0.2, true)
			if a3.state == 3:
				for e in a3.echoes:
					if e.node.visible and not rots.has(e.node.rotation):
						rots.append(e.node.rotation)
				last_arm = a3.body.rotation
				break
		th.check_eq("SH-P1-4 dir %d: echoes ride the body, frame 8, spin paused by the hit stop" % d, [pos_ok, frame_ok, spin_stop_ok], [true, true, true])
		th.check_eq("SH-P1-4 dir %d: first arming at spin 0, later ones 0.4 pi dir further" % d, [absf(rots[0]) < 0.01, rots.size() >= 3, absf(rots[1] - 0.4 * PI * float(d)) < 0.12], [true, true, true])
		th.check_eq("SH-P1-4 dir %d: the body keeps the last arming angle in state 3" % d, [last_arm != 0.0, rots.has(last_arm)], [true, true])
		a3.queue_free()
		await physics_frame
	# ---- Luminatio LU-1 / LU-2 / LU-3
	var lu := ShanoaDlcShot.make_cast(ShanoaDlcShot.LUMINATIO, 1, 8.0, Vector2(100, 200), 0)
	th.check_eq("LU-1 two lights at cast + (32, -8), start angles -pi / 0", [lu.size(), lu[0].position, lu[1].position, lu[0].index, lu[1].index], [2, Vector2(132, 192), Vector2(132, 192), 0, 1])
	for l: ShanoaLuminatio in lu:
		_wire(l, h)
		world.add_child(l)
	var l0: ShanoaLuminatio = lu[0]
	th.check_eq("LU-4 the disc is additive", l0.disc.material is CanvasItemMaterial and (l0.disc.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, true)
	var l1: ShanoaLuminatio = lu[1]
	var states := {}
	var hit_states := {}
	var opposite := true
	var max_r := 0.0
	var disc_max := 0.0
	var box_size_ok := true
	var frames_n := 0
	while _alive(l0) and frames_n < 600:
		await physics_frame
		frames_n += 1
		if not _alive(l0):
			break
		states[l0.state] = true
		if l0.hit_rects().size() == 1:
			hit_states[l0.state] = true
			if (l0.hit_rects()[0] as Rect2).size != Vector2(14, 14):
				box_size_ok = false
		if l0.state >= 2 and l0.state <= 4 and _alive(l1) and ((l0.position + l1.position) * 0.5).distance_to(l0.centre) > 0.01:
			opposite = false
		max_r = maxf(max_r, l0.radius)
		disc_max = maxf(disc_max, l0.disc_r)
	th.check_eq("LU-1 states 1..5 seen", [1, 2, 3, 4, 5].all(func(k): return states.has(k)), true)
	th.check_eq("LU-3 hit only in states 2..4, box 14 x 14", [hit_states.keys().all(func(k): return k >= 2 and k <= 4), hit_states.size() >= 2, box_size_ok], [true, true, true])
	th.check_eq("LU-1 the two lights stay opposite about the centre while orbiting", opposite, true)
	th.check_eq("LU-1 disc radius reaches 32, then the lights fly off beyond the 48 px orbit", [disc_max, max_r > 48.0], [32.0, true])
	th.check_eq("LU-1 removed after the burst", not _alive(l0), true)
	var lu2 := ShanoaLuminatio.new()
	lu2.setup_dlc(ShanoaDlcShot.LUMINATIO, 1, 8.0, Vector2(100, 200), 0, 0)
	world.add_child(lu2)
	for i in 5:
		await physics_frame
	var lk: Array = lu2.get_children().duplicate()
	lu2.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("LU freed with the light: sprite and disc", lk.all(func(k): return not is_instance_valid(k)), true)
	for l in lu:
		if is_instance_valid(l):
			l.queue_free()

func _grando_shards(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	var h := _stage(30)
	var gr := ShanoaGlyphShot.new()
	gr.setup_glyph(ShanoaGlyphShot.GRANDO, 1, 5.0, Vector2(100, 300))
	gr.is_solid = h.point
	world.add_child(gr)
	await physics_frame
	for i in 80:
		gr._physics_process(tick)   # growth 34 ticks / 0.5 s, then flight
	th.check_eq("GR-S1 lance in flight before the shatter", gr.state, 2)
	gr.speed = 200.0
	gr.on_hit(null)
	th.check_eq("GR-S1 six shards, burst state", [gr.shards.size(), gr.state], [6, 3])
	var r0: Dictionary = gr.shards[0]
	var sizes: Array = gr.shards.map(func(r): return r.spr.texture.get_size() if r.spr.texture != null else Vector2.ZERO)
	th.check_eq("GR-S2 pieces = the six chunks of ram02 frame 1 (16 x 16, 24 x 16 x 4, 24 x 8)", sizes, [Vector2(16, 16), Vector2(24, 16), Vector2(24, 16), Vector2(24, 16), Vector2(24, 8), Vector2(24, 16)])
	th.check_eq("GR-S2 chunk k drawn centred on its shard point; piece offsets = chunk centres", [r0.spr.centered, r0.spr.global_position == r0.pos, gr.shards.map(func(r): return r.off)], [true, true, [Vector2(8, 0), Vector2(42, -1), Vector2(30, -4), Vector2(26, 2), Vector2(20, -6), Vector2(15, 3)]])
	th.check_eq("GR-S2 the whole frames 0 / 1 are hidden at the shatter", [(gr.fx[0] as Sprite2D).visible, (gr.fx[1] as Sprite2D).visible], [false, false])
	th.check_eq("GR-S1 shards start at the lance, factor = the lance speed", [r0.pos == gr.global_position, r0.factor], [true, 200.0])
	for i in 60:
		gr._physics_process(tick)
	th.check_eq("GR-S1 shards fall (+300 px/s^2) and the factor decays 1.2 / s", [r0.settled or r0.fall > 250.0, absf(r0.factor - 198.8) < 0.5 or r0.settled], [true, true])
	for i in 60:
		gr._physics_process(tick)
	var settled := 0
	for r in gr.shards:
		if r.settled:
			settled += 1
	th.check_eq("GR-S1 pieces land in the floor and stay (settled)", settled >= 1, true)
	th.check_eq("GR-S2 a landing burst (ram02 anim 2 `jU`) per settled shard", gr.shards.filter(func(r): return r.settled).all(func(r): return r.burst != null and r.burst.animation == "a002"), true)
	await _frames_real(36)
	th.check_eq("GR-S2 each burst ends hidden after its anim and > 10 updates", gr.shards.filter(func(r): return r.settled and r.count > 30).all(func(r): return not r.burst.visible), true)
	var sp_nodes: Array = gr.shards.map(func(r): return r.spr)
	for i in 110:
		gr._physics_process(tick)
	th.check_eq("GR-S1 gone 3 s after the shatter", gr.dead, true)
	await physics_frame
	await physics_frame
	th.check_eq("GR-S1 shard sprites freed with the lance", sp_nodes.all(func(nn): return not is_instance_valid(nn)), true)

func _frames_real(n: int) -> void:
	for i in n:
		await physics_frame

class NiStub extends Node2D:
	func take_player_hit(_p, _f, _w) -> void:
		pass

## Two guard regions, with only the second one in reach of the beam.
class BeamGuard extends Node2D:
	var removed: bool = false
	var hp: float = 1.0
	var shield: HitCircle

	func guard_boxes() -> Array:
		return [Rect2(0, 0, 1, 1), shield]

	func hurt_shapes() -> Array:
		return guard_boxes()

	func receive_hit(_power: float, _flags: int) -> float:
		return 0.0

## NI-W1 / K1 / G1 / B1 / A1 / C1 / S1 (Nitesco pass 4, 2026-11-20): wall scan from 18 px behind, squeeze, box every update from 8 px behind, alpha, contact cut, sparkle.
func _nitesco(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	for dir in [1, -1]:
		var ox := 133.0 if dir > 0 else 67.0
		var ni := ShanoaGlyphShot.new()
		ni.setup_glyph(ShanoaGlyphShot.NITESCO, dir, 5.0, Vector2(100, 400), 1, 0, 0)
		ni.is_solid = func(q: Vector2) -> bool: return (q.x - ox) * float(dir) >= 30.0 - 18.0 + 18.0 and absf(q.y - 385.0) < 100.0   # wall pixel 30 px ahead of the origin
		world.add_child(ni)
		ni._physics_process(tick)
		ni._physics_process(tick)
		var b0: Array = ni.hit_rects()
		th.check_eq("NI-G1 box present on update 1 (dir %d)" % dir, b0.size(), 1)
		var r0: Rect2 = b0[0]
		th.check_eq("NI-B1 box starts 8 px behind the origin (dir %d)" % dir, (r0.position.x if dir > 0 else r0.end.x), ox - 8.0 * float(dir))
		th.check_eq("NI-A1 alpha = colour alpha only (not the ramp)", snappedf(ni.body_node.modulate.a, 0.01), 1.0)
		for i in 40:
			ni._physics_process(tick)
		th.check_eq("NI-W1 wall 30 px ahead: D = 48 counted from 18 px behind, blocked", [ni.wall, ni.unblocked], [48.0, false])
		var r1: Rect2 = ni.hit_rects()[0]
		var end_x: float = r1.end.x if dir > 0 else r1.position.x
		th.check_eq("NI-W1 box end = wall - 1.67 (dir %d)" % dir, absf(absf(end_x - ox) - (30.0 - 1.67)) < 0.3, true)
		th.check_eq("NI-S1 tip sparkles at origin + (D - 20) dir, one per 0.05 s", [ni.sparkle_count >= 10, ni.sparkle_count <= 14], [true, true])
		var sp: Array = world.get_children().filter(func(c): return c is ShanoaGlyphShot.TipSparkle)
		th.check_eq("NI-S1 sparkle x = 2 px before the wall pixel (dir %d)" % dir, [sp.size() > 0, snappedf((sp[0] as Node2D).position.x if sp.size() > 0 else -1.0, 0.01)], [true, ox + 28.0 * dir])
		ni.queue_free()
		await physics_frame
		for c in world.get_children().filter(func(c): return c is ShanoaGlyphShot.TipSparkle):
			c.queue_free()
		await physics_frame
	# squeeze k at three wall distances; D 12 / 30 / 42 (wall pixel at origin + D - 18)
	for d in [12, 30, 42, 60]:
		var nk := ShanoaGlyphShot.new()
		nk.setup_glyph(ShanoaGlyphShot.NITESCO, 1, 5.0, Vector2(100, 400), 1, 0, 0)
		nk.is_solid = func(q: Vector2) -> bool: return q.x >= 133.0 + float(d) - 18.0
		world.add_child(nk)
		for i in 4:
			nk._physics_process(tick)
		var want := maxf(1.0 + (float(d) - 42.67) / 30.0, 0.0) if d <= 42 else 1.0
		th.check_eq("NI-K1 D = %d: k = %.3f, start cap 42 k" % [d, want], [snappedf(nk.squeeze, 0.001), snappedf(nk.body_node.quads()[0][1], 0.1)], [snappedf(want, 0.001), snappedf(42.0 * want if d <= 42 else 42.67, 0.1)])
		nk.queue_free()
	# contact cut (NI-C1)
	var nc := ShanoaGlyphShot.new()
	nc.setup_glyph(ShanoaGlyphShot.NITESCO, 1, 5.0, Vector2(100, 400), 1, 0, 0)
	world.add_child(nc)
	for i in 30:
		nc._physics_process(tick)
	var stub := NiStub.new()
	stub.position = nc.position + Vector2(40.0, 0.0)
	world.add_child(stub)
	var beam: Rect2 = nc.hit_rects()[0]
	var cx: float = (beam.get_center().x + stub.position.x) * 0.5 - nc.position.x
	nc.on_hit(stub)
	th.check_near("NI-C1 shot contact changes current reach immediately", nc.reach, absf(cx) / 60.0, 0.0001)
	th.check_near("NI-C1 signed cut includes the forward offset", nc.scan_signed, cx + 30.0, 0.0001)
	nc._physics_process(tick)
	th.check_eq("NI-C1 blocked (D < len + 41.67) after the cut", nc.unblocked, false)
	for i in 10:
		nc._physics_process(tick)
	th.check_eq("NI-C1 the scan resumes after 0.1 s (open field: unblocked)", nc.unblocked, true)
	var guard := BeamGuard.new()
	guard.shield = HitCircle.new(nc.position + Vector2(12, 0), 6.0)
	world.add_child(guard)
	var spells := CharacterSpells.new()
	spells.enemies = [guard]
	spells.shots = [nc]
	beam = nc.hit_rects()[0]
	cx = HitCheck.contact_point(beam, guard.shield).x - nc.position.x
	var target: float = nc.reach_to
	spells._physics_process(tick)
	th.check_near("Nitesco guard cut uses the touched shield", nc.scan_signed, cx + 30.0, 0.0001)
	th.check_near("Guard changes current reach immediately", nc.reach, absf(cx) / 60.0, 0.0001)
	th.check_eq("Guard delays the next scan and leaves the target alone", [nc.block_t, nc.reach_to], [0.1, target])
	spells.free()
	guard.queue_free()
	nc.queue_free()
	stub.queue_free()
	await physics_frame
	for c in world.get_children().filter(func(c): return c is ShanoaGlyphShot.TipSparkle):
		c.queue_free()

## PN-V1 / A1 / P1 / S2 / S3 (Pneuma pass 4, 2026-11-20).
func _pneuma(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	var floor_fn := func(q: Vector2) -> bool: return q.y >= 130.0
	for dir in [1, -1]:
		# ground cast: feet (100, 129) -> the floor test at feet + (0, 3) is inside -> placed at feet + (6 dir, 3), slide, no flight
		var pg := ShanoaWeaponShot.new()
		pg.setup_shot(0x86, dir, 0, 10.0, Vector2(100, 111))
		pg.is_solid = floor_fn
		pg.set_feet(Vector2(100, 129))
		world.add_child(pg)
		await physics_frame
		th.check_eq("PN-V1 no body sprite: 30 wisp / companion parts, all hidden at first (dir %d)" % dir, [pg.get_children().filter(func(c): return c is Sprite2D).size(), pg.get_children().all(func(c): return not c.visible)], [30, true])
		pg._physics_process(tick)
		th.check_eq("PN-P1 ground cast: state 2 at feet + (6 dir, 3), tilt rising from -0.2 pi dir (dir %d)" % dir, [pg.state, pg.position.distance_to(Vector2(100.0 + 6.0 * dir, 132.0)) < 0.5, absf(pg.angle) < 0.2 * PI and pg.angle * dir > -0.2 * PI], [2, true, true])
		for i in 3:
			pg._physics_process(tick)
		th.check_eq("PN-V1 first wisp after 0.05 s: frame 9 / 10, companion shown (ground cast)", [pg.wisp_n, [9, 10].has(pg.wisps[0].frame), pg.wisps[0].c.visible], [1, true, true])
		for i in 8:
			pg._physics_process(tick)
		th.check_eq("PN-A1 state 2 tilt reaches pi / 6 dir within 0.16 s (dir %d)" % dir, snappedf(pg.angle, 0.0001), snappedf(PI / 6.0 * dir, 0.0001))
		for i in 30:
			pg._physics_process(tick)
		th.check_eq("PN-V1 at most 15 wisps; the companion scale is x 1.5, y / 3 of the wisp", [pg.wisp_n <= 15, absf(pg.wisps[0].c.scale.x - pg.wisps[0].w.scale.x * 1.5) < 0.01 or pg.wisps[0].state == 2], [true, true])
		var kids: Array = pg.get_children().duplicate()
		for i in 40:
			pg._physics_process(tick)
		th.check_eq("PN-V1 15 wisps started in total and none past t 1.6 (dir %d)" % dir, pg.wisp_n, 15)
		th.check_eq("PN-S3 state-3 scale = 1 - 0.5 t (merge factor dropped)", pg.state >= 3 and snappedf(pg.scale_f, 0.001) == snappedf(maxf(1.0 - 0.5 * pg.t, 0.0), 0.001), true)
		for i in 90:
			pg._physics_process(tick)
		th.check_eq("PN: removed after the state 4 timer, parts freed with it", pg.dead, true)
		await physics_frame
		await physics_frame
		th.check_eq("PN-V1 every wisp part freed with the object", kids.all(func(k): return not is_instance_valid(k)), true)
	# air cast: flight angle 0.3 pi, wisps start with y scale 0.5, no companion ever, landing snaps the tilt to pi / 6
	var pa := ShanoaWeaponShot.new()
	pa.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 60))
	pa.is_solid = floor_fn
	pa.set_feet(Vector2(100, 40))
	world.add_child(pa)
	await physics_frame
	pa._physics_process(tick)
	th.check_eq("PN-P1 air cast: state 1 from the cast point, angle 0.3 pi", [pa.state, pa.position.distance_to(Vector2(100, 60)) < 8.0, snappedf(pa.angle, 0.0001)], [1, true, snappedf(0.3 * PI, 0.0001)])
	for i in 4:
		pa._physics_process(tick)
	th.check_eq("PN-V1 flight wisp y scale starts at 0.5 and companions stay hidden once flown", [pa.wisp_n >= 1, pa.wisps[0].sy >= 0.5, pa.wisps[0].c.visible], [true, true, false])
	for i in 30:
		pa._physics_process(tick)
	th.check_eq("PN-A1 landing from flight snaps the tilt to pi / 6", [pa.state, snappedf(pa.angle, 0.0001)], [2, snappedf(PI / 6.0, 0.0001)])
	pa.queue_free()
	# slope: the slide speed is divided by 1.14 for the update
	var ps := ShanoaWeaponShot.new()
	ps.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 111))
	ps.is_solid = floor_fn
	ps.set_feet(Vector2(100, 129))
	ps.tile_at = func(_q: Vector2) -> int: return 0x41
	world.add_child(ps)
	for i in 14:
		ps._physics_process(tick)
	th.check_eq("PN-S2 slope tile: vel x = speed / 1.14", snappedf(ps.vel.x, 0.01), snappedf(ps.speed / 1.14, 0.01))
	ps.queue_free()
	var pf := ShanoaWeaponShot.new()
	pf.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 111))
	pf.is_solid = floor_fn
	pf.set_feet(Vector2(100, 129))
	pf.tile_at = func(_q: Vector2) -> int: return 0x01
	world.add_child(pf)
	for i in 14:
		pf._physics_process(tick)
	th.check_eq("PN-S2 flat tile: no divisor", snappedf(pf.vel.x, 0.01), snappedf(pf.speed, 0.01))
	pf.queue_free()
	# merged Pneuma: spent scale ignores the merge factor
	var pm := ShanoaWeaponShot.new()
	pm.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 111))
	pm.is_solid = floor_fn
	pm.set_feet(Vector2(100, 129))
	world.add_child(pm)
	for i in 4:
		pm._physics_process(tick)
	pm.base_bright = 2.0
	pm.ended = true
	for i in 3:
		pm._physics_process(tick)
	th.check_eq("PN-S3 merged then spent: scale = 1 - 0.5 t", snappedf(pm.scale_f, 0.001), snappedf(maxf(1.0 - 0.5 * pm.t, 0.0), 0.001))
	pm.queue_free()

class FuStub extends Node2D:
	var removed := false
	var hp := 100.0
	var aim := Vector2.ZERO
	var box := Rect2()
	func hurt_boxes() -> Array:
		return [box]
	func aim_point() -> Vector2:
		return aim

func _fu_stub(world: Node2D, aim: Vector2, hp := 100.0) -> FuStub:
	var e := FuStub.new()
	e.position = aim
	e.aim = aim
	e.hp = hp
	e.box = Rect2(aim - Vector2(10, 10), Vector2(20, 20))
	world.add_child(e)
	return e

## FU-V1 / S1 / O1 / T1 / E1 (Fulgur pass 4, 2026-11-20).
func _fulgur(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	# straight bolt, no target: n = clamp(int(472 / 35), 3, 15) = 13 vertices, the last = the end point
	var fu := ShanoaGlyphShot.new()
	fu.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, Vector2(100, 400))
	fu.targets_fn = func() -> Array: return []
	world.add_child(fu)
	var p0: Vector2 = fu.position
	th.check_eq("FU-V1 n main vertices (13 for 472 px), the last = the end point, first = the cast point", [fu.pts.size(), fu.pts[12], fu.pts[0]], [13, Vector2(p0.x + 472.0, p0.y), p0])
	th.check_eq("FU-V1 no target: the interior jitter stays within 20 px of the straight line", fu.pts.slice(1, 12).all(func(p): return absf(p.y - p0.y) <= 20.5), true)
	th.check_eq("FU-S1 a second strand of n vertices within 10 px of the main one; ends equal", [fu.pts2.size(), fu.pts2[0] == fu.pts[0], fu.pts2[12] == fu.pts[12], range(1, 12).all(func(i): return absf(fu.pts2[i].x - fu.pts[i].x) <= 10.0 and absf(fu.pts2[i].y - fu.pts[i].y) <= 10.0)], [13, true, true, true])
	th.check_eq("FU-S1 one ram04 sprite per segment of both strands, frames 14..17, additive", [fu.segs.size(), fu.segs.all(func(sg): return ["014.png", "015.png", "016.png", "017.png"].has(sg.spr.texture.resource_path.get_file()))], [24, true])
	th.check_eq("FU-S1 the blue second strand colour 0x3333ff", ShanoaGlyphShot.FULGUR_SECOND, Color8(0x33, 0x33, 0xff))
	var start: Array = fu.pts.duplicate()
	var seen_orb2 := false
	var seen_impact := false
	var drift_max := 0.0
	var life := 0
	for i in 60:
		await physics_frame
		if not is_instance_valid(fu) or fu.dead:
			break
		life = i + 1
		seen_orb2 = seen_orb2 or fu.orb2.visible
		seen_impact = seen_impact or fu.impact.visible
		if i == 12:
			th.check_eq("FU-O1 the orb (part 0) is shown from 0.1 s, anim 0 or 2 (state %d)" % fu.state, [fu.state, fu.orb.animation == "a000" or fu.orb.animation == "a002"], [2, true])
		if i == 25:
			for k in range(1, 12):
				drift_max = maxf(drift_max, (fu.pts[k] as Vector2).distance_to(start[k]))
			th.check_eq("FU-V1 drift: every interior vertex slid 7.5 .. 12.6 px and stopped (brake 4 x speed)", [drift_max >= 7.0, drift_max <= 13.5, range(1, 12).all(func(k): return fu.drift[k].speed == 0.0)], [true, true, true])
			th.check_eq("FU-V1 the end vertices do not drift", [fu.pts[0] == start[0], fu.pts[12] == start[12]], [true, true])
	th.check_eq("FU-O1 the `pp` part was shown after the orb anim 0, the impact anim 4 at the end point", [seen_orb2, seen_impact], [true, true])
	th.check("FU-E1 the whole object ends when alpha reaches 0 (0x824fefd8: only alpha > 0 looks at the 2 s): 0.1 + 0.32 s", life >= 25 and life <= 29, str(life))
	# with a target: the aim point is the end, the vertices m .. n - 2 get the 40 px push
	var e := _fu_stub(world, Vector2(100.0 + 30.0 + 110.0, 390.0 + 5.0))
	var ft := ShanoaGlyphShot.new()
	ft.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, Vector2(100, 400))
	ft.targets_fn = func() -> Array: return [e]
	world.add_child(ft)
	th.check_eq("FU-T1 end point = the enemy aim point (EnemyAimPoint.of)", [ft.aimed, ft.target_pt, ft.pts.size()], [true, e.aim, 3])
	var off: float = absf(ft.pts[1].y - ((ft.pts[0].y + ft.pts[2].y) * 0.5 - 0.0))
	th.check_eq("FU-V1 with a target vertex 1 (m = 1 .. n - 2) is pushed 40 px (net 20 .. 36 after the jitter)", off >= 19.0 and off <= 37.0, true)
	ft.queue_free()
	# search rings: the smaller ring wins; a dying enemy gives a straight bolt; beyond 256 px none
	var near := _fu_stub(world, Vector2(100.0 + 30.0 + 60.0, 390.0))
	var far := _fu_stub(world, Vector2(100.0 + 30.0 + 200.0, 390.0))
	var fr := ShanoaGlyphShot.new()
	fr.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, Vector2(100, 400))
	fr.targets_fn = func() -> Array: return [far, near]
	world.add_child(fr)
	th.check_eq("FU-T1 the enemy whose box meets the smallest circle is the target", fr.target_pt, near.aim)
	fr.queue_free()
	near.hp = 0.0
	var fd := ShanoaGlyphShot.new()
	fd.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, Vector2(100, 400))
	fd.targets_fn = func() -> Array: return [far, near]
	world.add_child(fd)
	th.check_eq("FU-T1 the nearest enemy is dying: no target, straight bolt", fd.aimed, false)
	fd.queue_free()
	var out := _fu_stub(world, Vector2(100.0 + 30.0 + 400.0, 390.0))
	var fo := ShanoaGlyphShot.new()
	fo.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, Vector2(100, 400))
	fo.targets_fn = func() -> Array: return [out]
	world.add_child(fo)
	th.check_eq("FU-T1 an enemy beyond 256 px is not found", fo.aimed, false)
	# a left cast mirrors the orb parts, not the impact
	var fl := ShanoaGlyphShot.new()
	fl.setup_glyph(ShanoaGlyphShot.FULGUR, -1, 5.0, Vector2(300, 400))
	fl.targets_fn = func() -> Array: return []
	world.add_child(fl)
	for i in 12:
		await physics_frame
	th.check_eq("FU-O1 left cast: the orb part is mirrored, the end vertex lies to the left", [fl.orb.flip_h, fl.pts[fl.pts.size() - 1].x < fl.position.x], [true, true])
	for n in [near, far, out, e, fo, fl]:
		n.queue_free()
	await physics_frame

## SH-P1-3 (fulgur.md pass 5): inside one search ring the pick is own room, then its .hit2 list, then room 0, then the list order; rooms outside the list are never found.
func _fulgur_rooms(world: Node2D) -> void:
	var h := StageHit.new()
	h.w = 40
	h.h = 4
	h.data.resize(40 * 4 * 2)
	for y in 4:
		for x in 40:
			h.data[(y * 40 + x) * 2] = 1 if x < 10 else (2 if x < 20 else (3 if x < 30 else 0))
	h.hit2 = {1: [2], 2: [1], 3: [2]}
	var cast := func(origin: Vector2, list: Array) -> ShanoaGlyphShot:
		var f := ShanoaGlyphShot.new()
		f.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 5.0, origin)
		f.hit = h
		f.targets_fn = func() -> Array: return list
		world.add_child(f)
		return f
	# A: two enemies in the same ring (k = 2) of room 1: the first in list order wins even though the second is nearer
	var a := _fu_stub(world, Vector2(60, 40))   # box 50..70: d = 30
	var b := _fu_stub(world, Vector2(70, 40))   # box 60..80: d = 20
	var f1: ShanoaGlyphShot = cast.call(Vector2(70, 50), [a, b])   # shot position = origin + (30, -10) = (100, 40), room 1
	th.check_eq("SH-P1-3 same ring, same room: list order wins", f1.target_pt, a.aim)
	f1.queue_free()
	# B: same ring (k = 4), one in the neighbour room 2 listed first, one in the own room: the own room wins
	var nb := _fu_stub(world, Vector2(160, 40))   # centre in room 2, d = 50
	var own := _fu_stub(world, Vector2(40, 40))   # room 1, d = 50
	var f2: ShanoaGlyphShot = cast.call(Vector2(70, 50), [nb, own])
	th.check_eq("SH-P1-3 own room before a neighbour room in the same ring", f2.target_pt, own.aim)
	f2.queue_free()
	# C: an enemy 8 px away in room 3 (outside room 2's list) is never found; the farther own-room one is
	var r3 := _fu_stub(world, Vector2(330, 40))   # box 320..340, room 3
	var r2 := _fu_stub(world, Vector2(260, 40))   # box 250..270, room 2
	var f3: ShanoaGlyphShot = cast.call(Vector2(282, 50), [r3, r2])   # position (312, 40): room 2
	th.check_eq("SH-P1-3 a room outside the list is not picked, a farther own-room enemy is", f3.target_pt, r2.aim)
	f3.queue_free()
	for n in [a, b, nb, own, r3, r2]:
		n.queue_free()
	await physics_frame

## GR-T1 (Grando tip glow, 2026-11-20): six world-space chunks of ram02 frame 17 sprayed from the launch point, 4.5 px per update along the listed angles, freed with the lance.
func _grando_tip(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	for dir in [1, -1]:
		var gr := ShanoaGlyphShot.new()
		gr.setup_glyph(ShanoaGlyphShot.GRANDO, dir, 5.0, Vector2(300, 300))
		world.add_child(gr)
		await physics_frame
		th.check_eq("GR-T1 no tip chunks before the launch", gr.tip_chunks.size(), 0)
		for i in 80:
			gr._physics_process(tick)
			if gr.state == 2:
				break
		th.check_eq("GR-T1 six chunks at the launch, all at the lance position (dir %d)" % dir, [gr.tip_chunks.size(), gr.tip_chunks.all(func(r): return r.pos == gr.global_position)], [6, true])
		var p0: Array = gr.tip_chunks.map(func(r): return r.pos)
		for i in 10:
			gr._physics_process(tick)
		var ang := [-15.0, -50.0, -60.0, 30.0, 20.0, -10.0]
		var ok := true
		for k in 6:
			var want: Vector2 = p0[k] + Vector2(float(dir) * cos(deg_to_rad(ang[k])), sin(deg_to_rad(ang[k]))) * 45.0
			ok = ok and (gr.tip_chunks[k].pos as Vector2).distance_to(want) < 0.05
		th.check_eq("GR-T1 4.5 px per update along a_k, x mirrored for a left cast (dir %d)" % dir, ok, true)
		th.check_eq("GR-T1 chunk sprites: centred, world-space, 6 distinct textures sizes", [gr.tip_chunks.all(func(r): return r.spr.centered and r.spr.top_level), gr.tip_chunks.map(func(r): return r.spr.texture.get_size() if r.spr.texture != null else Vector2.ZERO)], [true, [Vector2(16, 16), Vector2(8, 16), Vector2(8, 16), Vector2(16, 16), Vector2(16, 8), Vector2(16, 8)]])
		th.check_eq("GR-T1 the frame-17 chunks are drawn mirrored with the lance (dir %d)" % dir, gr.tip_chunks.all(func(r): return r.spr.flip_h == (dir < 0)), true)
		var sps: Array = gr.tip_chunks.map(func(r): return r.spr)
		gr.queue_free()
		await physics_frame
		await physics_frame
		th.check_eq("GR-T1 chunks freed with the lance", sps.all(func(nn): return not is_instance_valid(nn)), true)

# Lapiste state 1 (0x8253aec8): the fist leaves the follow point at 300 px/s (+0x1ac, 0x8253b564), after t > 0.09 s (0x821efa68) slowed by 2000 px/s^2
# to 0 (0x8253b0f0..0x8253b11c); offset += v dt (0x8253b22c..0x8253b290). 1/60 s steps: five at 5 px, then 40 / 9, 35 / 9, .. 5 / 9.
func _lapiste_thrust(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	for d in [1, -1]:
		var la := ShanoaWeaponShot.new()
		la.setup_shot(ShanoaWeaponShot.LAPISTE, d, 0, 5.0, Vector2(300, 300))
		var at := [Vector2(300, 300)]
		la.follow = func() -> Vector2: return at[0]
		world.add_child(la)
		la.set_physics_process(false)
		la._physics_process(tick)
		var x0 := la.position.x
		var got := []
		for k in 20:
			if k == 14:
				at[0].x += 7.0   # the owner walks: the offset stays on top of the follow point
			la._physics_process(tick)
			got.append(snappedf((la.position.x - x0) * float(d), 0.01))
		th.check_eq("Lapiste's fist thrusts 45 px in 14 steps (dir %d)" % d, [got[0], got[4], got[5], got[13], got[19]], [5.0, 25.0, 29.44, 45.0, 45.0 + 7.0 * float(d)])
		la.queue_free()
