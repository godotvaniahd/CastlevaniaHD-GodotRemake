# Headless test: godot --headless --path godot/godot --script res://tests/enemies/lerajie_slope_test.gd   (PS3-snip0-3, docs/enemies/snip0.md)
extends SceneTree
var th := TestHarness.new(self)

# tiles with tx >= 7 (x >= 112) carry the slope flag; the probe says solid there and, when floor_y > 0, below that row too
func _shot(flag: int, floor_y := 0) -> EnemyRicochetShot:
	var h := TestHarness.flat_floor(400, 200)
	for ty in h.h:
		for tx in range(7, h.w):
			h.data[(ty * h.w + tx) * 2 + 1] = flag
	var s := EnemyRicochetShot.new()
	s.hit = h
	s.is_solid = func(q: Vector2) -> bool: return q.x >= 112.0 or (floor_y > 0 and q.y >= float(floor_y))
	return s

func _init() -> void:
	# normals: K 1 = (1,1), K 2 = (2,1), K 3 = (4,1); signs from bits 2 / 4
	th.check("normal 0x41 = (-1, 1)", EnemyRicochetShot.slope_normal(0x41) == Vector2(-1, 1))
	th.check("normal 0x43 = (1, -1)", EnemyRicochetShot.slope_normal(0x43) == Vector2(1, -1))
	th.check("normal 0x87 = (2, 1)", EnemyRicochetShot.slope_normal(0x87) == Vector2(2, 1))
	th.check("normal 0xc3 = (4, -1)", EnemyRicochetShot.slope_normal(0xc3) == Vector2(4, -1))
	# 0x43: n = (1,-1), step (.5, 0): angle 45 deg <= 90: back face, passes through (start + end only)
	var s := _shot(0x43)
	var out := s.trace(Vector2(0, 0), Vector2(1, 0))
	th.check("back face passes through", out.size() == 2 and absf(out[1].length() - 2000.0) <= 1.0, str(out.size()))
	s.free()
	# 0x41: n = (-1, 1), angle 135 deg: bounce, new = step - 2(step.n)n = (-.5, 1) renormalized
	var s2 := _shot(0x41)
	var o2 := s2.trace(Vector2(0, 0), Vector2(1, 0))
	th.check("front face bounces off the raw normal", o2.size() == 2 and absf(o2[1].x - 112.0) <= 1.0, str(o2))
	s2.free()
	# with a flat floor at y 50 (flag 3 = flat) the reflected ray (-.447, .894) lands near x 87: the heading is the raw-normal reflection
	var s3 := _shot(0x41, 50)
	var h3 := s3.hit
	for tx in 7:
		h3.data[((50 >> 4) * h3.w + tx) * 2 + 1] = 3
	var o3 := s3.trace(Vector2(0, 0), Vector2(1, 0))
	th.check("reflected ray reaches the floor at x ~87", o3.size() >= 3 and absf(o3[2].x - 87.0) <= 2.0 and absf(o3[2].y - 50.0) <= 1.0, str(o3))
	s3.free()
	th.finish()
