# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_soul_gergoth_draw_test.gd
# SO-G20 (docs/attacks/soul/gergoth.md "Draw"): the Gergoth soul beam draw passes: cap / body / rims (pass 1), pass 2 at alpha 0x40, streaks + muzzle patch,
# charge particles (state 1 only), after-glow dashes (once at state 6), wall sparks (every 0.1 s), everything freed with the soul.
extends SceneTree
var th := TestHarness.new(self)

func _beam(facing: int) -> SomaSoulGergoth:
	var g := SomaSoulGergoth.new()
	g.rng.seed = 7
	g.setup_soul(1, facing, 10.0)
	g.place(Vector2(100, 100) if facing > 0 else Vector2(500, 100))
	g.position = Vector2(132, 84) if facing > 0 else Vector2(468, 84)
	g.state = 4
	g.width = 0.5
	if facing > 0:   # wall at x 332, a step at y >= 84: rows 72, 80 long (199), rows 88, 96 short (99) -> 2 boxes
		g.is_solid = func(p): return p.x >= 332.0 or (p.y >= 84.0 and p.x >= 232.0)
	else:
		g.is_solid = func(p): return p.x <= 268.0 or (p.y >= 84.0 and p.x <= 368.0)
	return g


# AT-P1-2: box split y = the cell face, step rims on the face, last-row cases (gergoth.md "Step rims and box split y")
func _split_beam(wall: Callable, w := 0.5) -> SomaSoulGergoth:
	var g := SomaSoulGergoth.new()
	g.rng.seed = 7
	g.setup_soul(1, 1, 10.0)
	g.place(Vector2(100, 100))
	g.position = Vector2(132, 84)
	g.state = 4
	g.width = w
	g.is_solid = wall
	return g

func _split_tests() -> void:
	var args: Array = []
	# (a) wall ends going down: rows 72 / 80 short (99), rows 88 / 96 long (199): face = previous row y 80 + ceil push 3
	var g := _split_beam(func(p): return (p.y < 84.0 and p.x >= 232.0) or p.x >= 332.0)
	g.face_ceil = func(x, y): args.append([x, y]); return 3
	g.step(1.0 / 60.0)
	th.check("split longer: box 0 ends at the face 83, box 1 starts there", g.boxes.size() == 2 and g.boxes[0].end.y == 83.0 and g.boxes[1].position.y == 83.0, str(g.boxes))
	th.check("split longer: ceil probe at (prev hit x + 8, prev row y) = (239, 80)", args.size() > 0 and args[0] == [239, 80], str(args))
	th.check("split longer: one step rim 99..199, y 79..83, flag 1 (v 0 -> 1)", g.rims.size() == 1 and g.rims[0].l0 == 99.0 and g.rims[0].l1 == 199.0 and g.rims[0].y0 == 79.0 and g.rims[0].y1 == 83.0 and g.rims[0].flag == 1, str(g.rims))
	# (b) wall starts: rows 72 / 80 long, rows 88 / 96 short: face = row y 88 + floor push -2 = 86
	args = []
	g = _split_beam(func(p): return p.x >= 332.0 or (p.y >= 84.0 and p.x >= 232.0))
	g.face_floor = func(x, y): args.append([x, y]); return -2
	g.step(1.0 / 60.0)
	th.check("split shorter: box 0 ends at the face 86", g.boxes.size() == 2 and g.boxes[0].end.y == 86.0 and g.boxes[1].position.y == 86.0, str(g.boxes))
	th.check("split shorter: floor probe at (this hit x + 8, this row y) = (239, 88)", args.size() > 0 and args[0] == [239, 88], str(args))
	th.check("split shorter: step rim 99..199, y 86..90, flag 0 (v 1 -> 0)", g.rims.size() == 1 and g.rims[0].l0 == 99.0 and g.rims[0].l1 == 199.0 and g.rims[0].y0 == 86.0 and g.rims[0].y1 == 90.0 and g.rims[0].flag == 0, str(g.rims))
	th.check("split: rim quad is a pass-1 rim", g.count_quads("rim") == 3)
	# (c) last row at the band bottom (width 0.55: rows 70.8 .. 94.8, bottom 97.2)
	g = _split_beam(func(p): return p.x >= 332.0 or (p.y >= 96.0 and p.x >= 232.0), 0.55)
	g.face_floor = func(x, y): return -1
	g.step(1.0 / 60.0)
	th.check("last row shorter: closed box ends at the face 96.2, last box after it", g.boxes.size() == 2 and absf(g.boxes[0].end.y - 96.2) < 1e-3, str(g.boxes))
	th.check("last row shorter: rim along the WHOLE bottom 0..199, flag 0", g.rims.size() == 1 and g.rims[0].l0 == 0.0 and g.rims[0].l1 == 199.0 and g.rims[0].flag == 0 and absf(g.rims[0].y0 - 96.2) < 1e-3, str(g.rims))
	g = _split_beam(func(p): return (p.y < 96.0 and p.x >= 232.0) or p.x >= 332.0, 0.55)
	g.face_ceil = func(x, y): return 2
	g.step(1.0 / 60.0)
	th.check("last row longer: a new last box, no step rim", g.boxes.size() == 2 and g.rims.is_empty() and g.boxes[1].size.x == 199.0, str(g.boxes) + str(g.rims))

func _init() -> void:
	_split_tests()
	var dt := 1.0 / 60.0
	for facing in [1, -1]:
		var k := float(facing)
		var g := _beam(facing)
		g.step(dt)
		th.check("f%d: 2 boxes" % facing, g.boxes.size() == 2, str(g.boxes))
		th.check("f%d: pass 1: 1 cap, 2 bodies, 3 rims (top of box 0, bottom of the last, one step overhang)" % facing,
			g.count_quads("cap1") == 1 and g.count_quads("body1") == 2 and g.count_quads("rim") == 3, str(g.quads.size()))
		var cap: Dictionary = g.quads_of("cap1")[0]
		th.check("f%d: cap es10_00 x 0 .. -32 k, y +-32 w, u 1 -> 0" % facing, cap.x0 == 0.0 and cap.x1 == -32.0 * k and cap.y0 == -16.0 and cap.y1 == 16.0 and cap.u0 == 1.0 and cap.u1 == 0.0 and cap.a == 255.0)
		var b0: Dictionary = g.quads_of("body1")[0]
		var b1: Dictionary = g.quads_of("body1")[1]
		th.check("f%d: body quads: x 0 .. far end, u 0 .. len / 16" % facing, b0.x0 == 0.0 and b0.x1 == 199.0 * k and absf(b0.u1 - 199.0 / 16.0) < 1e-4 and b1.x1 == 99.0 * k and absf(b1.u1 - 99.0 / 16.0) < 1e-4, "%s %s" % [b0, b1])
		var rims: Array = g.quads_of("rim")
		var top: Dictionary = rims[0]
		th.check("f%d: top rim 8 w = 4 px above box 0, v 0 outside -> 1 at the body edge" % facing, top.y1 - top.y0 == 4.0 and top.y1 == b0.y0 and top.v0 == 0.0 and top.v1 == 1.0)
		var bot: Dictionary = rims[1]
		th.check("f%d: bottom rim below the last box, v 1 at the body edge" % facing, bot.y0 == b1.y1 and bot.y1 - bot.y0 == 4.0 and bot.v0 == 1.0 and bot.v1 == 0.0)
		var stp: Dictionary = rims[2]
		th.check("f%d: step rim only on the overhang (x 99 .. 199, below box 0)" % facing, stp.x0 == 99.0 * k and stp.x1 == 199.0 * k and stp.y0 == b0.y1)
		th.check("f%d: no rim on the covered faces (3 rims for 2 boxes, none at the shared edge of box 1's top)" % facing, rims.size() == 3)
		th.check("f%d: pass 2: cap + 2 bodies at alpha 0x40, no rims" % facing, g.count_quads("cap2") == 1 and g.count_quads("body2") == 2 and g.quads_of("cap2")[0].a == 64.0 and g.quads_of("body2")[1].a == 64.0)
		th.check("f%d: no streaks before the first update with boxes finished" % facing, g.streaks_ready)   # the update that traced set it
		th.check("f%d: streaks: 1 patch (64 px behind O, mask u 0.2 -> 1.0) + (3 full + 1 rem of 7) + (1 full + 1 rem of 35) = 6 quads" % facing, g.count_quads("patch") == 1 and g.count_quads("streak") == 6 and g.quads_of("patch")[0].x1 == -64.0 * k and g.quads_of("patch")[0].u0 == 0.2 and g.quads_of("patch")[0].u1 == 1.0)
		var sq: Array = g.quads_of("streak")
		var sk: Dictionary = sq[4]
		var sk0: Dictionary = sq[0]
		th.check("f%d: streak v sliced across stacked boxes (box 1 starts where box 0 ended, remainder quad shares the v range)" % facing, absf(sk.v0 - sq[3].v1) < 1e-5 and sk.v1 > sk.v0 and sk0.v0 < sk0.v1 and sq[3].v0 == sq[0].v0 and sq[3].v1 == sq[0].v1)
		var un: float = (1.0 - g.ph) if k >= 0.0 else -g.ph
		th.check("f%d: remainder quad: 7 px from the last full quad's far edge, same u range as the others (near 1 - ph / -ph, far = near - k)" % facing, absf(absf(sq[3].x1 - sq[3].x0) - 7.0) < 1e-4 and absf(sq[3].x0 - sq[2].x1) < 1e-4 and absf(sq[3].u0 - un) < 1e-5 and absf(sq[3].u1 - (un - k)) < 1e-5 and absf(sq[0].u0 - un) < 1e-5 and absf(sq[5].u1 - (un - k)) < 1e-5, "%s" % sq[3])
		var ph0: float = g.ph
		g.step(dt)
		th.check("f%d: scroll ph -= 5 k dt" % facing, absf(fposmod(g.ph - (ph0 - 5.0 * k * dt), 1.0)) < 1e-5 or absf(fposmod(g.ph - (ph0 - 5.0 * k * dt), 1.0) - 1.0) < 1e-5)
		# wall sparks: every 0.1 s, one per 16 px down each box's far end
		for i in 8:
			g.step(dt)
		th.check("f%d: wall sparks from the far ends (int(h/16 + 1) per box)" % facing, g.sparks.size() > 0 and g.count_quads("spark") == g.sparks.size(), str(g.sparks.size()))
		var sp0: Dictionary = g.quads_of("spark")[0]
		th.check("f%d: spark quad = es10_05, 24 px wide at scale 1" % facing, absf((sp0.x1 - sp0.x0) - 24.0 * g.sparks[0].sc) < 1e-4)
		# end of the fire: the after-glow dashes are made once, then fly and are freed
		g.state = 5
		g.width = 0.001
		g.step(dt)
		th.check("f%d: state 6 entered" % facing, g.state == 6)
		var nd := g.dashes.size()
		th.check("f%d: dashes made once at state 6: int(199 / 32) = 6" % facing, nd == 6 and g.count_quads("dash") == 6, str(nd))
		th.check("f%d: no beam quads in state 6 (pass 1 needs boxes)" % facing, g.count_quads("cap1") == 0 and g.count_quads("body1") == 0)
		var dq: Dictionary = g.quads_of("dash")[0]
		th.check("f%d: dash es10_04 64 px long toward dir, u 1 -> 0" % facing, absf(dq.x1 - dq.x0) == 64.0 and (dq.x1 - dq.x0) * k > 0.0 and dq.u0 == 1.0 and dq.u1 == 0.0)
		for i in 10:
			g.step(dt)
		th.check("f%d: dashes are not made again" % facing, g.dashes.size() == nd)
		for i in 100:
			g.step(dt)
		th.check("f%d: dashes freed after their life (<= 1.5 s)" % facing, g.dashes.is_empty() and g.count_quads("dash") == 0, str(g.dashes.size()))
		th.check("f%d: sparks freed with their life (no new ones without boxes)" % facing, g.sparks.is_empty())
		g.free()
	# SO-P5-9: the spark timer is reset to 0 at a burst (leftover dropped): dt 0.07 -> a burst every 2nd update
	var gs := _beam(1)
	gs.step(0.07)
	th.check("SO-P5-9 first update 0.07: no burst yet", gs.sparks.is_empty() and absf(gs.spark_t - 0.07) < 1e-6, str(gs.spark_t))
	gs.step(0.07)
	th.check("SO-P5-9 second update (0.14 > 0.1): burst and spark_t == 0.0", gs.sparks.size() > 0 and gs.spark_t == 0.0, str(gs.spark_t))
	gs.step(0.07)
	th.check("SO-P5-9 third update: spark_t 0.07 again (no leftover)", absf(gs.spark_t - 0.07) < 1e-6, str(gs.spark_t))
	gs.free()
	# charge: particles only in state 1
	var c := SomaSoulGergoth.new()
	c.rng.seed = 3
	c.setup_soul(5, 1, 10.0)
	c.place(Vector2(100, 100))
	th.check("charge: no particles before the cast starts", c.parts.is_empty())
	for i in 40:
		c.step(dt)
	th.check("charge: state 1, 32 particles, some spawned (delay 0 .. 0.5 s)", c.state == 1 and c.parts.size() == 32 and c.parts.filter(func(p): return p.on).size() > 0)
	var far_ok := true
	for p in c.parts:
		if p.on and (p.o.length() < 50.0 or absf(p.o.x) > 200.0 or absf(p.o.y) > 200.0):
			far_ok = false
	th.check("charge: spawn offsets 50 .. 200 per axis", far_ok)
	var zs_ok := true
	for p in c.parts:
		if p.on and (p.sc < 0.0 or p.sc > 0.4001):
			zs_ok = false
	th.check("charge: particle scale within (1 - k / 2)(z + 0.4) <= 0.4 (player-owned top 0)", zs_ok)
	th.check("charge: start sprite at the origin, scale c", c._start_spr != null and c._start_spr.visible and absf(c._start_spr.scale.x - c.c) < 1e-6)
	c.charge_t = 3.0
	c.step(dt)   # -> state 2
	c.step(dt)   # -> state 3
	th.check("charge: particles gone and sprite hidden after the charge", c.state == 3 and c.parts.is_empty() and not c._start_spr.visible)
	th.check("charge: no quads without boxes", c.quads.is_empty())
	# freed with Soma: the soul and every layer / sprite node of it go
	var layers: Array = [c._front, c._muzzle, c._plow, c._pfront, c._start_spr]
	c.free()
	var gone := true
	for n in layers:
		if is_instance_valid(n):
			gone = false
	th.check("everything freed when the soul is removed", gone)
	# 0x824b22b0: the charge sound's handle is stopped when the beam starts; the beam cue loops, has no point (0x82599468) and stops when the beam has shrunk
	SePlayer.enabled = true
	await process_frame
	SePlayer.play_loop(0xf1)   # makes the host
	for k0 in 3: await process_frame
	var sb := SomaSoulGergoth.new()
	sb.position = Vector2(300, 200)
	root.add_child(sb)
	sb.set_physics_process(false)
	sb.step(0.016)
	var h0: Variant = sb.get("loop_se")
	th.check("charge sound handle", h0 != null and h0.playing)
	while sb.state < 3: sb.step(0.016)
	var h1: Variant = sb.get("loop_se")
	th.check("  replaced by the looping beam sound without a point", (not is_instance_valid(h0) or h0.is_queued_for_deletion()) and h1 != null and h1.stream.get("loop") == true and h1.panning_strength == 0.0)
	while sb.state < 6: sb.step(0.016)
	th.check("  which stops with the beam", h1 != null and (not is_instance_valid(h1) or h1.is_queued_for_deletion()))
	sb.free()
	SePlayer.stop_loops()
	SePlayer.enabled = false
	th.finish()
