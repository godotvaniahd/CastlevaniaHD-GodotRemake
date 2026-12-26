# Part integrator of the exe base class (vt+0xac 0x82247fd0, called every update by 0x82241300; docs/ENEMY_AI.md "Part integrator and the part-contact hook").
# One slot step: pos += v dt; a point inside terrain is pushed out (`push_out`, 0x822486b0) and the velocity component
# is reflected; restitution x |v| < 1 -> v = 0 and spin = 0, else v and spin x restitution; no contact -> v.y += gravity dt. Every contact (both branches,
# also a resting piece pushed out again each update) counts +1 and calls the class's part-contact hook vt+0xa4 after it (`contact` in the result): the
# caller owns the slot table (sprite, alpha, fade, delay) and runs its hook, so the classes that bounce, stop, vanish or smoke share this one resolver.
class_name EnemyParts
extends RefCounted

# Returns {pos, vel, spin, contact}. hit == null: no terrain (free fall under `gravity`).
static func step(hit: StageHit, pos: Vector2, vel: Vector2, spin: float, rest: float, gravity: float, dt: float) -> Dictionary:
	var q := pos + vel * dt
	if hit != null and hit.floor_ofs(int(q.x), int(q.y), false, true) != 0:
		return _contact(hit, q, vel, spin, rest)
	return {"pos": q, "vel": vel + Vector2(0.0, gravity * dt), "spin": spin, "contact": false}

static func _contact(hit: StageHit, q: Vector2, vel: Vector2, spin: float, rest: float) -> Dictionary:
	var r := push_out(hit, q, vel)
	var v := r[1]
	var rest_v := rest * v.length() >= 1.0
	return {"pos": r[0], "vel": v * rest if rest_v else Vector2.ZERO, "spin": spin * rest if rest_v else 0.0, "contact": true}

## 0x822486b0: the cell 16 px back in x is solid -> the point came from above or below: pushed and reflected in y; the cell 16 px back in y is solid -> in x; both solid -> pushed
## in both, reflected in y; both free (a lone cell, a corner) -> the smaller push, x on a tie. Cell types 0 and 8 count as free. Returns [point, velocity].
static func push_out(hit: StageHit, q: Vector2, v: Vector2) -> Array[Vector2]:
	var x: int = int(q.x)
	var y: int = int(q.y)
	var dx: int = -int(signf(v.x)) if absf(v.x) > 0.00001 else 0
	var dy: int = -int(signf(v.y)) if absf(v.y) > 0.00001 else 0
	var px: int = 0
	var py: int = 0
	var blocked_x: bool = false
	var blocked_y: bool = false
	if dx != 0:
		px = hit.edge_r(x, y, true) if dx < 0 else hit.edge_l(x, y, true)
		blocked_x = hit.tile_px(x + 16 * dx, y) not in [0, 8]
	if dy != 0:
		py = hit.floor_ofs(x, y, false, true) if dy < 0 else hit.ceil_ofs(x, y, true)
		blocked_y = hit.tile_px(x, y + 16 * dy) not in [0, 8]
	if blocked_x or blocked_y:
		if blocked_x and py * dy > 0:
			q.y += py
		if blocked_y and px * dx > 0:
			q.x += px
		if blocked_x and dy != 0:
			v.y = -v.y
		elif not blocked_x and dx != 0:
			v.x = -v.x
	elif px == 0 or (py != 0 and absi(py) < absi(px)):
		q.y += py
		if dy != 0:
			v.y = -v.y
	else:
		q.x += px
		v.x = -v.x
	return [q, v]
