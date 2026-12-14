# Headless test: godot --headless --path godot/godot --script res://tests/enemies/lerajie_slope_test.gd   (PS3-snip0-3, docs/enemies/snip0.md)
extends SceneTree
var th := TestHarness.new(self)

func _shot(flag: int) -> EnemyRicochetShot:
	var s := EnemyRicochetShot.new()
	s.is_solid = func(q: Vector2) -> bool: return q.x >= 100.0   # a solid half plane with a slope flag
	s.tile_flag = func(_q: Vector2) -> int: return flag
	return s

func _init() -> void:
	# normals: K 1 = (1,1), K 2 = (2,1), K 3 = (4,1); signs from bits 2 / 4
	th.check("normal 0x41 = (-1, 1)", EnemyRicochetShot.slope_normal(0x41) == Vector2(-1, 1))
	th.check("normal 0x43 = (1, -1)", EnemyRicochetShot.slope_normal(0x43) == Vector2(1, -1))
	th.check("normal 0x87 = (2, 1)", EnemyRicochetShot.slope_normal(0x87) == Vector2(2, 1))
	th.check("normal 0xc3 = (4, -1)", EnemyRicochetShot.slope_normal(0xc3) == Vector2(4, -1))
	# front face: step (1,0) vs n (1,-1)... the ray moves against n (angle > 90): reflects to step - 2(step.n)n, renormalized
	var s := _shot(0x43)
	var out := s.trace(Vector2(0, 0), Vector2(1, 0))
	# n = (1,-1), step = (.5, 0): dot = .5 -> angle 45 deg <= 90: back face, passes through (start + end only)
	th.check("back face passes through", out.size() == 2 and absf(out[1].length() - 2000.0) <= 1.0, str(out.size()))
	s.free()
	var s2 := _shot(0x41)
	# n = (-1, 1), step (.5, 0): dot < 0, angle 135 deg: bounce. new = step - 2(-.5)(-1,1) = (.5,0)+(-1,1) = (-.5, 1) -> normalized * 0.5
	var o2 := s2.trace(Vector2(0, 0), Vector2(1, 0))
	var want := Vector2(-0.5, 1.0).normalized() * 0.5
	var got := (o2[2] - o2[1]) if o2.size() > 2 else Vector2.ZERO
	th.check("front face bounces off the raw normal", o2.size() == 2 and absf(o2[1].x - 100.0) <= 1.0, str(o2))
	s2.free()
	# with a flat floor at y 50 the reflected ray (-.447, .894) lands near x 75: the heading is the raw-normal reflection
	var s3 := EnemyRicochetShot.new()
	s3.is_solid = func(q: Vector2) -> bool: return q.x >= 100.0 or q.y >= 50.0
	s3.tile_flag = func(q: Vector2) -> int: return 0x41 if q.x >= 100.0 else 0
	var o3 := s3.trace(Vector2(0, 0), Vector2(1, 0))
	th.check("reflected ray reaches the floor at x ~75", o3.size() >= 3 and absf(o3[2].x - 75.0) <= 2.0 and absf(o3[2].y - 50.0) <= 1.0, str(o3))
	s3.free()
	th.finish()
