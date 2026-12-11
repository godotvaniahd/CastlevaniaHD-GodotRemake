# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_fuma_dokugan_test.gd   (docs/enemies/DLL_FuDokugan.md "Shots", docs/DLC_ENEMIES.md "Shot (0, 0x56)")
# DllShotFumaDokugan = dllshotSoulFumaDokugan (0, 0x56): modes 0 head, 1 aimed ball (burst by sub), 2 fragment, 3 fire pillar, 4 rain skull.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var kids: Array = []
var wall_x := 1.0e9
var floor_y := 1.0e9

func _solid(p: Vector2) -> bool:
	return p.x >= wall_x or p.y >= floor_y

func _spawn(spec: Dictionary) -> DllShotFumaDokugan:
	var s := DllShotFumaDokugan.make(spec, RandomNumberGenerator.new())
	s.is_solid = _solid
	s.spawn_shot = func(c) -> void:
		c.set_meta("p0", c.position)
		root.add_child(c)
		kids.append(c)
	root.add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if s.dead:
			return
		s._physics_process(DT)
		for k in kids.duplicate():
			if not k.dead:
				k._physics_process(DT)

func _until_dead(s: DllShotFumaDokugan, max_frames := 2000) -> int:
	var n := 0
	while not s.dead and n < max_frames:
		_step(s, 1)
		n += 1
	return n

func _burst(word: int, floor_hit := false) -> DllShotFumaDokugan:   # a ball that flies into a wall (or onto a floor) and bursts
	kids.clear()
	wall_x = 1.0e9 if floor_hit else 40.0
	floor_y = 30.0 if floor_hit else 1.0e9
	var b := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 1 if floor_hit else 0), "mode": word, "flags": 0x40001102, "power": 20.0})
	var g := 0
	while b.state == 2 and g < 400:
		_step(b, 1)
		g += 1
	return b

func _init() -> void:
	# --- mode 1 aimed ball: 170 px/s along the unit vector, not breakable, no gravity, palette cycle
	var ball := _spawn({"pos": Vector2.ZERO, "vel": Vector2(30, 0), "mode": 1, "flags": 0x40001102, "power": 20.0})
	th.check("ball: state 2, speed 170, hit box on", ball.state == 2 and ball.harmful and is_equal_approx(ball.vel.length(), 170.0), str(ball.vel))
	th.check("ball: not breakable (no take_player_hit, flags bit 3 clear)", not ball.has_method("take_player_hit") and (ball.flags & 8) == 0)
	th.check("ball: part speed 2.0 (post-init)", ball.spr.speed_scale == 2.0)
	_step(ball, 30)
	th.check("ball: straight, no gravity", absf(ball.vel.y) < 0.01 and ball.position.x > 80.0 and absf(ball.position.y) < 0.01, str(ball.position))
	th.check("ball: palette row cycles", ball.pal_idx == 30 % 7)
	var n := _until_dead(ball)
	th.check("ball: removed 3 s + 2 updates after the spawn", absf((n + 30) * DT - 3.0) < 3.0 * DT + 0.02 and ball.dead, "%d" % n)
	var ba := _spawn({"pos": Vector2.ZERO, "vel": Vector2(-1, -1), "mode": 1, "flags": 0x40001102, "power": 20.0})
	th.check("ball going up-left: flip bits 1 and 0 (mirrored, vertical)", ba._mirror and ba._flip_v)

	# --- burst sub 0: only the explosion (anim 4 once, speed 0.5, rotated to the normal)
	var b0 := _burst(0x01)
	th.check("sub 0: no children, state 3 (explosion), v = 0", kids.is_empty() and b0.state == 3 and b0.vel == Vector2.ZERO and not b0.harmful, str(kids.size()))
	th.check("sub 0: explosion anim a004 at speed 0.5, wall normal (-1, 0): angle pi/2", b0.spr.animation == "a004" and b0.spr.speed_scale == 0.5 and absf(b0.angle - PI / 2.0) < 0.001)
	b0._on_boom_done()
	_until_dead(b0)
	th.check("sub 0: freed after the explosion", b0.dead)

	# --- sub 1: four mode 2 fragments at +-36 / +-72 deg, 200 px/s, breakable
	var b1 := _burst(0x11)
	th.check("sub 1: four fragments, no pillar", kids.size() == 4 and kids.all(func(k): return k.mode == 2), str(kids.size()))
	if kids.size() == 4:
		var angs := kids.map(func(k): return snappedf(absf(k._spec_vel.angle_to(Vector2.LEFT)), 0.01))
		angs.sort()
		th.check("fragments at 36, 36, 72, 72 deg around the normal", angs == [0.63, 0.63, 1.26, 1.26] and absf(kids[0]._spec_vel.length() - 200.0) < 0.1, str(angs))
		var fr: DllShotFumaDokugan = kids[0]
		th.check("fragment breakable: flags | 8, hurt_rect + take_player_hit", (fr.flags & 8) != 0 and fr.has_method("take_player_hit") and fr.has_method("hurt_rect"))
		fr.vel = Vector2(0, 0)
		_step(fr, 30)
		th.check("fragment: gravity 460 (always down; stepped twice per frame here: 1 s)", absf(fr.vel.y - 460.0) < 1.0, str(fr.vel))
		fr.take_player_hit(5.0, 1, Vector2.ZERO)
		th.check("fragment hit: stops, hit box off", not fr.harmful and fr.vel == Vector2.ZERO)
		_until_dead(fr)
		th.check("broken fragment freed", fr.dead)
	for k in kids: k.queue_free()

	# --- sub 2 on a floor: four fragments + a mode 3 pillar standing up (angle 0); sub 3: the short variant
	var b2 := _burst(0x21, true)
	th.check("sub 2: four fragments and one pillar", kids.size() == 5 and kids.filter(func(k): return k.mode == 3).size() == 1, str(kids.size()))
	var pil: DllShotFumaDokugan = null
	for k in kids:
		if k.mode == 3:
			pil = k
	if pil != null:
		th.check("pillar: state 5, hit box on, angle 0 (floor normal up), anim 1 (hibashira 50)", pil.state == 5 and pil.harmful and pil.angle == 0.0 and pil.spr.animation == "a001")
		th.check("pillar: three flames at the base", pil.flames.size() == 3)
		th.check("pillar: not breakable (flags bit 3 clear, no take_player_hit)", not pil.has_method("take_player_hit") and (pil.flags & 8) == 0)
		pil.spr.frame = 5
		var r: Array = pil.hit_rects()
		th.check("pillar: hit box = the grown frame box above the base", r.size() == 1 and r[0].size.y > 30.0 and r[0].end.y <= pil.position.y + 0.01, str(r))
		pil._on_boom_done()
		_step(pil, 3)
		th.check("pillar: anim end stops it, parts hidden", pil.state >= 7 and not pil.spr.visible)
		_until_dead(pil)
		th.check("pillar freed", pil.dead)
	for k in kids: k.queue_free()
	var b3 := _burst(0x31, true)
	var pv: DllShotFumaDokugan = null
	for k in kids:
		if k.mode == 3:
			pv = k
	th.check("sub 3: pillar variant 0x13 -> hibashira anim 2 (30)", pv != null and pv.sub == 1 and pv.spr.animation == "a002")
	for k in kids: k.queue_free()
	# pillar rotations by the normal: left pi/2, right 3 pi/2, down pi
	for c in [[Vector2(-1, 0), PI / 2.0], [Vector2(1, 0), PI * 1.5], [Vector2(0, 1), PI], [Vector2(0, -1), 0.0]]:
		var p := DllShotFumaDokugan.make({"pos": Vector2.ZERO, "vel": c[0], "mode": 3, "flags": 0x40000042, "power": 1.0}, null)
		th.check("pillar angle for normal %s" % str(c[0]), absf(p.angle - c[1]) < 0.001, str(p.angle))
		p.free()
	var pp := _spawn({"pos": Vector2.ZERO, "vel": Vector2(0, -1), "mode": 3, "flags": 0x40000042, "power": 1.0})
	pp.on_player_hit()
	th.check("pillar: a player body contact does nothing (vt+0x44 acts in mode 4 only, AL-P2-3)", pp.harmful)
	pp.on_guarded()
	th.check("pillar: the guard stops it (vt+0x40)", not pp.harmful)
	_until_dead(pp)

	# --- mode 4 rain skull: falls, breakable, a splash effect appears where it ends
	wall_x = 1.0e9
	floor_y = 60.0
	var rain := _spawn({"pos": Vector2(0, 0), "vel": Vector2(0, 40), "mode": 4, "flags": 0x40001042, "power": 20.0})
	th.check("rain: breakable (flags | 8)", (rain.flags & 8) != 0 and rain.has_method("take_player_hit"))
	_step(rain, 20)
	th.check("rain: vy = 40 + 460 t, mirrored (dir > 0 = flip 2)", absf(rain.vel.y - (40.0 + 460.0 * 20.0 * DT)) < 1.0 and rain._mirror, str(rain.vel))
	n = _until_dead(rain)
	th.check("rain: ends on the floor and splashes (fumacom anim 5 effect)", rain.dead and rain._splashed and rain.position.y >= 60.0 and rain.position.y < 70.0, "%d" % n)
	var rain2 := _spawn({"pos": Vector2(0, 0), "vel": Vector2(0, 40), "mode": 4, "flags": 0x40001042, "power": 20.0})
	_step(rain2, 2)
	rain2.take_player_hit(5.0, 1, Vector2.ZERO)
	_until_dead(rain2)
	th.check("rain broken by an attack: splashes too", rain2._splashed and rain2.dead)
	floor_y = 1.0e9

	# --- mode 0 head: two aimed 0x21 balls at 1 s and 2 s, velocity = its unit direction, position (x + dir 10, y + 16), then removed (~3 s)
	kids.clear()
	var h := _spawn({"pos": Vector2(100, 100), "vel": Vector2(-3, 4), "mode": 0, "flags": 0x4000100a, "power": 15.0})
	th.check("head: dir -1, no hit box, not mirrored", h.dir == -1.0 and not h.harmful and not h._mirror)
	var t := 0
	while kids.is_empty() and t < 200:
		_step(h, 1)
		t += 1
	th.check("head: first ball at 1.0 s", absf(t * DT - 1.0) < 3.0 * DT and kids.size() == 1, "%d frames" % t)
	if kids.size() == 1:
		var k0: DllShotFumaDokugan = kids[0]
		th.check("head ball: mode 0x21 (sub 2), pos (x - 10, y + 16), direction = the head's unit (-0.6, 0.8), flags inherited", k0.mode == 1 and k0.sub == 2 and k0.get_meta("p0").is_equal_approx(Vector2(90, 116)) and k0.unit.is_equal_approx(Vector2(-0.6, 0.8)) and k0.flags == 0x4000100a, "%s %s" % [k0.get_meta("p0"), k0.unit])
	n = _until_dead(h)
	th.check("head: second ball, removed at about 3 s", kids.size() == 2 and absf((t + n) * DT - 3.0) < 0.15, "%d kids %.2f s" % [kids.size(), (t + n) * DT])
	for k in kids: k.queue_free()
	kids.clear()

	# --- the spec's int word 14 (5) is the draw layer, not a life: a ball lives by its own 3 s clock (PS3-dll-ryukotsu-1); every mode ends (no leaked shot)
	var lf := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "mode": 1, "flags": 0x40001102, "power": 20.0})
	_step(lf, 150)
	th.check("ball alive at 2.5 s (no host cap)", not lf.dead)
	n = 150 + _until_dead(lf)
	th.check("ball removed by its own 3 s clock", absf(n * DT - 3.0) < 0.15, "%d" % n)
	for m in [0, 1, 2, 3, 4]:
		var sx := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0.2), "mode": m, "flags": 0x40001102, "power": 1.0})
		var nn := _until_dead(sx, 3000)
		th.check("mode %d ends and frees itself" % m, sx.dead and nn < 3000, "%d frames" % nn)
	for k in kids: k.queue_free()
	th.finish()
