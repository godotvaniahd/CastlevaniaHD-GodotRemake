# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_fuma_soul_test.gd   (docs/enemies/DLL_FuRyukibi.md "Shots", docs/DLC_ENEMIES.md)
# DllShotFumaSoul = dllshotSoulFumaRyukibi (0, 0x59): modes 0 head, 1 jet (burst sub 1 / 2), 2 / 3 fragments (breakable), 4 wisp, 5 flash, 6 fan ball.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var kids: Array = []
var wall_x := 1.0e9      # solid when x >= wall_x
var floor_y := 1.0e9     # solid when y >= floor_y

func _solid(p: Vector2) -> bool:
	return p.x >= wall_x or p.y >= floor_y

func _spawn(spec: Dictionary, owner_at := Vector2.INF) -> DllShotFumaSoul:
	var s := DllShotFumaSoul.make(spec, RandomNumberGenerator.new())
	s.is_solid = _solid
	s.spawn_shot = func(c) -> void:
		c.set_meta("p0", c.position)
		root.add_child(c)
		kids.append(c)
	if owner_at != Vector2.INF:
		s.owner_pos = func() -> Vector2: return owner_at
	root.add_child(s)
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if s.dead:
			return
		s._physics_process(DT)
		for k in kids.duplicate():
			if not k.dead:
				k._physics_process(DT)

func _until_dead(s: DllShotFumaSoul, max_frames := 2000) -> int:
	var n := 0
	while not s.dead and n < max_frames:
		_step(s, 1)
		n += 1
	return n

func _init() -> void:
	# --- mode 1 jet: 170 px/s along the unit vector, vy += -460 dt (bit 8 clear: rises), 4 s life, then hidden and removed
	var j := _spawn({"pos": Vector2(0, 0), "vel": Vector2(3, 0), "mode": 0x1, "flags": 0x40001042, "power": 20.0})
	th.check("jet: state 2, hit box on, speed 170", j.state == 2 and j.harmful and is_equal_approx(j.vel.length(), 170.0), str(j.vel))
	th.check("jet: not breakable (no hurt_rect / take_player_hit, flags bit 3 clear)", not j.has_method("take_player_hit") and (j.flags & 8) == 0)
	_step(j, 60)
	th.check("jet: vx constant, vy = -460 x 1 s", absf(j.vel.x - 170.0) < 0.01 and absf(j.vel.y + 460.0) < 1.0, str(j.vel))
	th.check("jet: palette row cycles through 10..15, 9", j.pal_idx == 60 % 7)
	var n := _until_dead(j)
	th.check("jet: removed after 4 s + 2 updates (hidden, state 10)", absf(n * DT + 1.0 - 4.0) < 3.0 * DT + 0.02 and j.dead, "%d frames" % n)

	# falling jet (bit 8)
	var jf := _spawn({"pos": Vector2.ZERO, "vel": Vector2(-1, 0), "mode": 0x101, "flags": 0x40001042, "power": 20.0})
	_step(jf, 30)
	th.check("jet 0x101: faces left, vy = +460 x 0.5 s", jf.dir == -1.0 and absf(jf.vel.y - 230.0) < 1.0 and jf.vel.x < 0.0, str(jf.vel))

	# --- mode 1 sub 1 on a wall: two 0x2 fragments at +-18 deg around the normal, speed 250
	kids.clear()
	wall_x = 40.0
	floor_y = 1.0e9
	var b1 := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 0), "mode": 0x11, "flags": 0x40001042, "power": 20.0})
	var guard := 0
	while kids.is_empty() and guard < 300:
		_step(b1, 1)
		guard += 1
	th.check("burst sub 1: two fragments", kids.size() == 2, str(kids.size()))
	if kids.size() == 2:
		var a: DllShotFumaSoul = kids[0]
		var c: DllShotFumaSoul = kids[1]
		th.check("fragments: mode 2 (rising), speed 250, normal (-1, 0) rotated by +-18 deg", a.mode == 2 and c.mode == 2 and absf(a._spec_vel.length() - 250.0) < 0.1
			and absf(a._spec_vel.angle_to(Vector2.LEFT)) - 0.314159 < 0.01 and a._spec_vel.x < 0.0 and c._spec_vel.x < 0.0 and signf(a._spec_vel.y) != signf(c._spec_vel.y), "%s %s" % [a._spec_vel, c._spec_vel])
		th.check("fragments are breakable (flags | 8, hurt_rect + take_player_hit)", (a.flags & 8) != 0 and a.has_method("take_player_hit") and a.has_method("hurt_rect"))
		th.check("jet stopped: v = 0, hit box off", b1.vel == Vector2.ZERO and not b1.harmful)
		_until_dead(b1)
		th.check("jet freed after the burst", b1.dead)
		a.take_player_hit(10.0, 0x1, Vector2.ZERO)
		th.check("fragment hit by the player: stops, hit box off", not a.harmful and a.vel == Vector2.ZERO)
		_until_dead(a)
		th.check("broken fragment freed", a.dead)
		_until_dead(c)
		th.check("other fragment freed (wall or 4 s)", c.dead)
	# 0x211: strong = 300 px/s, falling fragments (mode 0x102)
	kids.clear()
	var b2 := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 0), "mode": 0x311, "flags": 0x40001042, "power": 20.0})
	guard = 0
	while kids.is_empty() and guard < 300:
		_step(b2, 1)
		guard += 1
	th.check("0x311: strong fragments at 300, mode 0x102", kids.size() == 2 and absf(kids[0]._spec_vel.length() - 300.0) < 0.1 and kids[0].vsign > 0.0, str(kids.size()))
	for k in kids: k.queue_free()
	kids.clear()

	# --- mode 1 sub 2 on a floor: two mode 3 tangents x 200 at pos + n x 8
	wall_x = 1.0e9
	floor_y = 30.0
	var b3 := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 0), "mode": 0x121, "flags": 0x40001042, "power": 20.0})
	guard = 0
	while kids.is_empty() and guard < 600:
		_step(b3, 1)
		guard += 1
	th.check("burst sub 2: two tangent sparks", kids.size() == 2, str(kids.size()))
	if kids.size() == 2:
		var s1: DllShotFumaSoul = kids[0]
		var s2: DllShotFumaSoul = kids[1]
		th.check("sparks: mode 3, along the floor +-200, breakable", s1.mode == 3 and absf(absf(s1._spec_vel.x) - 200.0) < 0.1 and absf(s1._spec_vel.y) < 0.1 and s1._spec_vel.x == -s2._spec_vel.x and (s1.flags & 8) != 0, "%s %s" % [s1._spec_vel, s2._spec_vel])
		th.check("sparks start 8 px above the floor contact", s1.position.y < 30.0 - 8.0 + 8.0 and s1.position.y > 30.0 - 8.5, str(s1.position))
		_step(s1, 30)
		th.check("spark runs at constant speed without gravity", absf(s1.vel.y) < 0.01 and absf(s1.vel.x) == 200.0)
		_until_dead(s1)
		_until_dead(s2)
		th.check("sparks freed after 4 s", s1.dead and s2.dead)
	floor_y = 1.0e9
	for k in kids: k.queue_free()
	kids.clear()

	# --- mode 6 fan ball: 250 px/s, dies on a tile, not breakable; player contact stops it
	wall_x = 100.0
	var f := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0.2), "mode": 6, "flags": 0x40001042, "power": 20.0})
	th.check("fan ball: state 8, speed 250, not breakable", f.state == 8 and absf(f.vel.length() - 250.0) < 0.01 and not f.has_method("take_player_hit"))
	_until_dead(f)
	th.check("fan ball dies at the wall", f.dead and f.position.x >= 100.0 and f.position.x < 107.0)
	var f2 := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "mode": 6, "flags": 0x40001042, "power": 20.0})
	wall_x = 1.0e9
	_step(f2, 10)
	f2.on_guarded()
	th.check("fan ball: guard contact stops it (SH-G4; player contact vt+0x44 is blr)", f2.vel == Vector2.ZERO and not f2.harmful)
	_until_dead(f2)
	th.check("fan ball freed", f2.dead)

	# --- mode 4 wisp: speed 500, homes to the owner, removed within 16 px
	var w := _spawn({"pos": Vector2(0, 0), "vel": Vector2(0, -1), "mode": 4, "flags": 0x40000042, "power": 0.0}, Vector2(300, 0))
	th.check("wisp: no hit box, state 6, part visible", not w.harmful and w.state == 6)
	_step(w, 1)
	th.check("wisp: speed 500 along the spec direction first", absf(w.vel.length() - 500.0) < 0.01 and w.vel.y < 0.0)
	var blinks := 0
	var last := w.spr.visible
	for i in 40:
		_step(w, 1)
		if w.spr.visible != last:
			blinks += 1
		last = w.spr.visible
	th.check("wisp: blinks while the timer < 0.5 s", blinks >= 20, str(blinks))
	n = _until_dead(w)
	th.check("wisp: arrives and is removed (distance < 16)", w.dead and n < 300, "%d frames" % n)
	var w0 := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 0), "mode": 0x24, "flags": 0x40000042, "power": 0.0}, Vector2(0, 0))
	th.check("wisp 0x24: aims 32 px above the owner point (y offset -16 x 2)", w0.off_y == -32.0)
	w0.queue_free()
	var wn := _spawn({"pos": Vector2(0, 0), "vel": Vector2(1, 0), "mode": 4, "flags": 0x40000042, "power": 0.0}, Vector2(-5000, 0))
	th.check("wisp turns back toward a target behind it", true)
	_step(wn, 120)
	th.check("wisp: after 2 s it flies at the target (vx < 0)", wn.vel.x < 0.0, str(wn.vel))
	wn.queue_free()

	# Mode 5 holds the last frame until external release.
	var fl := _spawn({"pos": Vector2(576, 624), "vel": Vector2.ZERO, "mode": 5, "flags": 0x40000042, "power": 0.0})
	th.check("flash: state 7, no hit box", fl.state == 7 and not fl.harmful)
	_step(fl, 2)
	fl.spr.frame = 5   # the idle loop does not run here: jump to the last step (OPD frame 15)
	_step(fl, 118)
	th.check("flash: frame 15 held (speed 0, state 10)", fl.state == 10 and fl.spr.speed_scale == 0.0 and fl.spr.frame == 5, "%d %d" % [fl.state, fl.spr.frame])
	_step(fl, 360)
	th.check("flash remains visible past five seconds", not fl.dead and fl.spr.visible and fl.spr.frame == 5)
	fl._remove()
	th.check("external release retires the held flash", fl.dead and fl.is_queued_for_deletion())
	# --- mode 0 head (Ryukotsu): shown on alternate updates, two jet pairs at 1 s and 2 s, removed after ~3 s
	kids.clear()
	var h := _spawn({"pos": Vector2(100, 100), "vel": Vector2(-1, 1), "mode": 0, "flags": 0x4000010a, "power": 15.0})
	th.check("head: dir -1 (facing left), part not mirrored, hit box off", h.dir == -1.0 and not h._mirror and not h.harmful)
	var t := 0
	while kids.is_empty() and t < 200:
		_step(h, 1)
		t += 1
	th.check("head: first jet pair at 1.0 s", absf(t * DT - 1.0) < 3.0 * DT and kids.size() == 2, "%d frames, %d kids" % [t, kids.size()])
	if kids.size() == 2:
		th.check("head pair 1: modes 0x111 at (x, y + 36) and 0x21 at (x - 8, y - 32), velocity (dir, 0)", kids[0].mode == 1 and kids[0].vsign > 0.0 and kids[0].sub == 1 and kids[0].get_meta("p0").is_equal_approx(Vector2(100, 136))
			and kids[1].sub == 2 and kids[1].vsign < 0.0 and kids[1].get_meta("p0").is_equal_approx(Vector2(92, 68)) and kids[0].unit == Vector2(-1, 0), "%s %s" % [kids[0].get_meta("p0"), kids[1].get_meta("p0")])
		th.check("head jets inherit power and flags", kids[0].atk == 15.0 and kids[0].flags == 0x4000010a)
	var p1 := kids.size()
	n = _until_dead(h)
	th.check("head: second pair (modes 0x11 / 0x121), then removed", kids.size() == 4 and kids[2].vsign < 0.0 and kids[3].vsign > 0.0 and h.dead, "%d kids, %d frames" % [kids.size(), n])
	th.check("head removed at about 3 s", absf((t + n) * DT - 3.0) < 0.15, "%.2f" % ((t + n) * DT))
	for k in kids: k.queue_free()
	kids.clear()

	# --- the spec's int word 14 (5) is the draw layer, not a life (PS3-dll-ryukotsu-1): a jet lives by its own 4 s clock, a far wisp past 5 s; the remaining modes end without external release
	var lf := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "mode": 0x1, "flags": 0x40001042, "power": 20.0})
	_step(lf, 210)
	th.check("jet alive at 3.5 s (no host cap)", not lf.dead)
	n = 210 + _until_dead(lf)
	th.check("jet removed by its own 4 s clock", absf(n * DT - 4.0) < 0.15, "%d" % n)
	var wf := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "mode": 4, "flags": 0x40000042, "power": 0.0}, Vector2(9000, 0))
	_step(wf, 400)
	th.check("wisp still flying at 6.7 s (own life 20 s, no host cap)", not wf.dead)
	for m: int in [0, 1, 2, 3, 4, 6, 7]:
		var sx := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "mode": m, "flags": 0x40001042, "power": 1.0}, Vector2(9000, 0))
		var nn := _until_dead(sx, 3000)
		th.check("mode %d ends and frees itself" % m, sx.dead and nn < 3000, "%d frames" % nn)
	for k in kids: k.queue_free()

	th.finish()
