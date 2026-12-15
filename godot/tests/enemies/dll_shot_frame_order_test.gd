# AT-P3-3 (DLC_ENEMIES.md "Shell frame order, tile test and contact normal"): every DLC enemy shot = base tick 0x824823a0: pos += v_old dt first, then the class update
# (it may change v), then ONE point tile test at the final position (no sweep). godot --headless --path godot --script res://tests/enemies/dll_shot_frame_order_test.gd
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var wall: Rect2 = Rect2()

func _solid(p: Vector2) -> bool:
	return wall.has_point(p)

func _order(name: String, s, warm := 3) -> void:
	root.add_child(s)
	for i in warm:
		if s.dead:
			break
		s._physics_process(DT)
	if s.dead:
		th.check(name + ": alive after warm-up", false)
		return
	var p0: Vector2 = s.position
	var v0: Vector2 = s.vel
	s._physics_process(DT)
	var want := p0 + v0 * DT
	th.check(name + ": one step moves by the OLD v dt", s.position.is_equal_approx(want), "%s vs %s (v %s -> %s)" % [s.position, want, v0, s.vel])

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	# FCfireball: v (200, 40)
	var fb := DllShotFireball.make(Vector2(100, 100), Vector2(200, 40), false, 10.0, rng)
	_order("FCfireball", fb)
	# PSfishh
	var fh := DllShotPsFishh.make(Vector2(100, 100), false, 10.0, rng)
	_order("PSfishh", fh)
	# FCaxe in state 1 (the update decelerates vx)
	var ow := Node2D.new()
	ow.position = Vector2(100, 640)
	root.add_child(ow)
	var ax := DllShotAxe.make(Vector2(100, 600), false, 10.0, ow, func() -> bool: return false, rng)
	ax.state = 1
	ax.vel = Vector2(80, 5)
	root.add_child(ax)
	var ap: Vector2 = ax.position
	ax._physics_process(DT)
	th.check("FCaxe: one step moves by the OLD v dt although the update decelerates", ax.position.is_equal_approx(ap + Vector2(80, 5) * DT) and ax.vel.x < 80.0, "%s v %s" % [ax.position, ax.vel])
	# FcDra fire: accel changes v
	var fd := DllShotFcDraFire.make({"pos": Vector2(100, 100), "vel": Vector2(40, 0), "power": 10.0, "word8": 0x0200}, rng)
	_order("FcDra fire", fd)
	# Fuma soul jet (mode 1)
	var fj := DllShotFumaSoul.make({"pos": Vector2(100, 100), "vel": Vector2(1, 0), "mode": 0x11, "flags": 0x40001042, "power": 20.0}, rng)
	_order("Fuma soul jet", fj, 12)
	# Fcdeath scythe
	var sc := DllShotSoulFcDeath.make({"pos": Vector2(100, 100), "power": 26.0, "flags": 0x4000002a, "face_left": false}, null)
	sc.state = 5
	sc.vel = Vector2(60, 0)
	_order("Fcdeath scythe", sc, 0)
	# one-point tile test: a 16 px tile crossed between two frames is not hit when neither end point is inside it
	wall = Rect2(110, 90, 16, 40)
	var f1 := DllShotFireball.make(Vector2(100, 100), Vector2(2400, 0), false, 10.0, rng)
	f1.vel = Vector2(2400, 0)
	f1.is_solid = _solid
	root.add_child(f1)
	f1._physics_process(DT)   # spawn frame: state 0 -> 1, then moves
	var x0: float = f1.position.x
	f1._physics_process(DT)   # 100 -> 140: crosses 110..126 without an end point inside
	th.check("one-point test: crossing a 16 px tile between two frames is not a hit", not f1.dead and f1.position.x > 126.0, "x %.1f dead %s" % [f1.position.x, f1.dead])
	var f2 := DllShotFireball.make(Vector2(100, 100), Vector2(1200, 0), false, 10.0, rng)   # +20 px per frame: 100 -> 120 lands inside
	f2.vel = Vector2(1200, 0)
	f2.is_solid = _solid
	root.add_child(f2)
	f2._physics_process(DT)
	f2._physics_process(DT)
	th.check("one-point contact starts a harmless stationary pop", f2.state == 3 and not f2.dead and not f2.harmful and f2.vel == Vector2.ZERO and f2.position.x == 120.0)
	f2.fx.animation_finished.emit()
	f2._physics_process(DT)
	th.check("contact removes the fireball after the pop", f2.dead)
	# a shot that ends its life this step still moved (fireball: life ran out)
	var f3 := DllShotFireball.make(Vector2(100, 300), Vector2(300, 0), false, 10.0, rng)
	f3.vel = Vector2(300, 0)
	root.add_child(f3)
	f3._physics_process(DT)
	f3.life = DllShotFireball.LIFE
	var p3: Vector2 = f3.position
	f3._physics_process(DT)
	th.check("a shot whose life ends this step still moved by the old v", f3.position.is_equal_approx(p3 + Vector2(300, 0) * DT) and f3.state == 2, "%s state %d" % [f3.position, f3.state])
	# host_normal = the same rule as BelmontShot.normal_at (subweapon_normal_test cases)
	const FLOOR := 480
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	for ty in range(20, 30):
		h.data[(ty * h.w + 40) * 2 + 1] = 3
	var hs := DllShotFireball.make(Vector2(100, FLOOR + 2), Vector2(80, 50), false, 10.0, rng)
	hs.hit = h
	for c in [[Vector2(100, FLOOR + 2), Vector2(80, 50)], [Vector2(100, FLOOR + 2), Vector2(0, 50)], [Vector2(100, 200), Vector2(0, -50)], [Vector2(642, 400), Vector2(80, 1)], [Vector2(653, 400), Vector2(-80, 1)]]:
		th.check("host_normal %s v %s = BelmontShot.normal_at (every case with a horizontal velocity or a floor)" % [c[0], c[1]], hs.host_normal(c[0], c[1]) == BelmontShot.normal_at(h, c[0], c[1]), str(hs.host_normal(c[0], c[1])))
	th.check("host_normal: moving right into a wall (-1, 0), down onto a floor (0, 1), straight down in open air (1, 0)",
		hs.host_normal(Vector2(642, 400), Vector2(80, 1)) == Vector2(-1, 0) and hs.host_normal(Vector2(100, FLOOR + 2), Vector2(80, 50)) == Vector2(0, 1) and hs.host_normal(Vector2(100, 300), Vector2(0, 50)) == Vector2(1, 0))
	th.finish()
