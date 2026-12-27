# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_fuma_ryukotsu_test.gd   (docs/enemies/DLL_Ryukotsu.md "Shots", docs/DLC_ENEMIES.md "Shot (0xb, 4)")
# DllShotFumaRyukotsu = dllshotFumaRyukotsushot (0xb, 4): forms 0 / 1 straight 150 px/s, 2 straight (unbreakable), 3 / 4 / 5 bouncing at an angle, pop, frees with its owner.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var kids: Array = []
var wall_x := 1.0e9
var floor_y := 1.0e9
var ceil_y := -1.0e9

func _solid(p: Vector2) -> bool:
	return p.x >= wall_x or p.y >= floor_y or p.y <= ceil_y

func _spawn(word: int, flags := 0x4000100a, left := false, pos := Vector2.ZERO) -> DllShotFumaRyukotsu:
	var s := DllShotFumaRyukotsu.make({"pos": pos, "mode": word, "flags": flags, "power": 20.0, "face_left": left}, RandomNumberGenerator.new())
	s.is_solid = _solid
	s.spawn_shot = func(c) -> void:
		root.add_child(c)
		c._build()
		kids.append(c)
	root.add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if not is_instance_valid(s) or s.dead:
			return
		s._physics_process(DT)

func _until_dead(s: DllShotFumaRyukotsu, max_frames := 3000) -> int:
	var n := 0
	while not s.dead and n < max_frames:
		_step(s, 1)
		if s.state == 1 and s._popping:
			s._fx_done = true   # the headless sprite clock is not driven here
		n += 1
	return n

func _init() -> void:
	var corner: DllShotFumaRyukotsu = _spawn(0x02_00_03)
	corner.hit = StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	corner.hit.set_type(199, 39, 0)
	corner.hit.set_type(199, 40, 1)
	corner.hit.set_type(200, 39, 3)
	corner.position = Vector2(3194, 634)
	corner.vel = Vector2(10, 20)
	corner._probe_contacts()
	corner._mover()
	th.check_eq("one-way floor and right wall share a bounce", [corner.vel, corner.bounces], [Vector2(-10, -20), 1])
	corner.free()
	# form 0: anim 8 list 1, v (150, 0), one companion (word 1, the ball's own flags vt+0x1c4, 4 px behind)
	var f0 := _spawn(0x1000000, 0x4000010a, false, Vector2(100, 50))
	th.check("form 0: 150 px/s, mirrored, fumacom anim 8", f0.vel == Vector2(150, 0) and f0.spr.flip_h and f0.spr.animation == &"a008")
	th.check("form 0: one companion form 1 4 px behind, same flags, breakable (0x85411ac8)", kids.size() == 1 and kids[0].form == 1 and kids[0].position.is_equal_approx(Vector2(96, 50)) and kids[0].flags == 0x4000010a and kids[0].breakable())
	th.check("form 0 breakable (flags bit 3, slot 0x48)", f0.breakable() and f0.has_method("take_player_hit") and f0.has_method("hurt_rect"))
	_step(f0, 30)
	th.check("form 0 flies straight", absf(f0.position.x - 175.0) < 2.0 and absf(f0.position.y - 50.0) < 0.01, str(f0.position))
	f0.take_player_hit(5.0, 1, Vector2.ZERO)
	th.check("form 0 hit: hit box off, pop", not f0.harmful and f0.state == 1)
	_step(f0, 2)
	th.check("pop plays anim 5, v 0", f0.spr.animation == &"a005" and f0.vel == Vector2.ZERO)
	_until_dead(f0)
	th.check("form 0 popped and removed", f0.dead)
	var fl := _spawn(1, 0x4000010a, true)
	th.check("form 1 facing left: v (-150, 0), not mirrored", fl.vel == Vector2(-150, 0) and not fl.spr.flip_h)
	wall_x = 60.0
	wall_x = 1.0e9
	var n := 0
	var ft := _spawn(1, 0x4000010a)
	wall_x = 40.0
	_step(ft, 60)
	th.check("tile contact pops form 1", ft.state == 1 or ft.dead, str(ft.position))
	wall_x = 1.0e9
	# life 5 s
	var lf := _spawn(1, 0x4000010a, false)
	var t := 0
	while lf.state == 0 and t < 600:
		_step(lf, 1)
		t += 1
	th.check("form 1: its own 5 s clock pops it", lf.state == 1 and absf(t * DT - 5.0) < 0.1, "%d" % t)
	# the spec's int word 14 (5) is the draw layer, not a life: the 10 s forms fly past 5 s and end by their own clock (PS3-dll-ryukotsu-1)
	var lb := _spawn(0x02_00_03, 0x4000100a, false, Vector2(0, 0))   # form 3, angle 0 (right), open room
	_step(lb, 360)
	th.check("form 3 ball alive at 6 s (no host cap)", not lb.dead and lb.state == 0)
	var nb := 360 + _until_dead(lb)
	th.check("form 3 ball gone by its own 10 s clock + pop", lb.dead and absf(nb * DT - 10.0) < 0.5, "%d" % nb)
	# form 2: unbreakable, removed at once on a hit
	var f2 := _spawn(0x1000002, 0x400040aa)
	th.check("form 2: ryukotsu anim 0, v 150, not breakable", f2.vel == Vector2(150, 0) and f2.spr.animation == &"a000" and not f2.breakable())
	f2.take_player_hit(5.0, 1, Vector2.ZERO)
	th.check("form 2: attack ignored", f2.state == 0 and f2.harmful)
	f2._pop_now()
	_step(f2, 1)
	th.check("form 2: removed at once (no pop)", f2.dead)
	# form 3: angle byte 105 = 210 deg, bounces off a floor, limit 2, pop after
	floor_y = 60.0
	var f3 := _spawn(0x02_69_03, 0x4000100a, false, Vector2(0, 0))   # form 3, angle 0x69 = 105 half-deg = 210 deg... bounce limit 2
	var ang := 105.0 * 0.03490658
	th.check("form 3: v = 150 (cos, sin)(210 deg), life 10", f3.vel.is_equal_approx(Vector2(cos(ang), sin(ang)) * 150.0) and f3.life == 10.0, str(f3.vel))
	th.check("form 3: not breakable before a bounce", not f3.breakable())
	ceil_y = -80.0
	var fd := _spawn(0x02_2d_03, 0x4000100a, false, Vector2(0, 0))
	th.check("angle byte 45 = 90 deg: straight down", absf(fd.vel.x) < 0.01 and absf(fd.vel.y - 150.0) < 0.01, str(fd.vel))
	n = 0
	while fd.bounces == 0 and n < 200:
		_step(fd, 1)
		n += 1
	th.check("floor contact reverses vy and counts a bounce (anim 9 -> 8), now breakable", fd.bounces == 1 and fd.vel.y < 0.0 and fd.spr.animation == &"a008" and fd.breakable(), "%s %d" % [fd.vel, fd.bounces])
	n = 0
	while fd.state == 0 and n < 800:
		_step(fd, 1)
		n += 1
	th.check("bounce limit 2 reached: v 0, hit box off, pop", fd.state == 1 and fd.bounces == 2 and not fd.harmful, "%d bounces" % fd.bounces)
	_until_dead(fd)
	th.check("form 3 removed after the pop", fd.dead)
	# form 5: slower (75), probes +-4
	var f5 := _spawn(0x01_2d_05)
	th.check("form 5: 75 px/s, probe 4, ryukotsu anim 0", absf(f5.vel.y - 75.0) < 0.01 and f5.probe == 4.0 and f5.spr.animation == &"a000" and f5.breakable())
	floor_y = 1.0e9
	ceil_y = -1.0e9
	# form > 5 removed; frees with its owner
	var bad := DllShotFumaRyukotsu.make({"mode": 6}, null)
	th.check("form 6 removes itself", bad.dead)
	bad.free()
	var stage := Node2D.new()
	root.add_child(stage)
	var o := DllShotFumaRyukotsu.make({"mode": 1, "flags": 0x4000010a, "power": 1.0}, null)
	stage.add_child(o)
	stage.free()
	th.check("shot frees with its owner node", not is_instance_valid(o))
	th.finish()
