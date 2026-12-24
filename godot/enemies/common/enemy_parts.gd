# Part integrator of the exe base class (vt+0xac 0x82247fd0, called every update by 0x82241300; docs/ENEMY_AI.md "Part integrator and the part-contact hook").
# One slot step: pos += v dt; a point inside terrain is pushed out along one axis (the smaller push, the vertical one on a tie) and the velocity component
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
	var v := vel
	var px := hit.edge_r(int(q.x), int(q.y), true) if v.x > 0.0 else hit.edge_l(int(q.x), int(q.y), true)
	var py := hit.floor_ofs(int(q.x), int(q.y), false, true) if v.y > 0.0 else hit.ceil_ofs(int(q.x), int(q.y), true)
	var vertical := py != 0 and (px == 0 or absi(py) <= absi(px))
	q += Vector2(0.0, py) if vertical else Vector2(px, 0.0)
	v *= Vector2(1.0, -1.0) if vertical else Vector2(-1.0, 1.0)
	var rest_v := rest * v.length() >= 1.0
	return {"pos": q, "vel": v * rest if rest_v else Vector2.ZERO, "spin": spin * rest if rest_v else 0.0, "contact": true}
