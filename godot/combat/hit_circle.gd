# Round hit region: the exe's shape kind 2 (0x823c7228; Holy Sword region 0x825683c0, AL-I-5). Circle-vs-box pair 0x823c59c8, CONFIRMED 2026-11-27 (AL-I-5b): the circle's bounding
# square must pass the inclusive box-box test (0x823c58c0 -> 0x826005e8), then it hits when the centre is inside the box (inclusive) or the distance to the clamped nearest box point
# is <= r. HitCheck.overlap accepts it on either side.
class_name HitCircle extends RefCounted
var center := Vector2.ZERO
var radius := 0.0

func _init(c := Vector2.ZERO, r := 0.0) -> void:
	center = c
	radius = r

func bounds() -> Rect2:
	return Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)

func get_center() -> Vector2:
	return center

func intersects(r: Rect2) -> bool:
	var sq := bounds()
	if sq.position.x > r.end.x or r.position.x > sq.end.x or sq.position.y > r.end.y or r.position.y > sq.end.y:   # inclusive box-box on the bounding square
		return false
	var q := Vector2(clampf(center.x, r.position.x, r.end.x), clampf(center.y, r.position.y, r.end.y))
	return center.distance_squared_to(q) <= radius * radius   # centre inside gives q = centre: distance 0

# 0x823c5b58: circle against quad: the centre inside, or a side within the radius.
func intersects_quad(q: HitQuad) -> bool:
	if Geometry2D.is_point_in_polygon(center, q.pts):
		return true
	for i in q.pts.size():
		if Geometry2D.get_closest_point_to_segment(center, q.pts[i], q.pts[(i + 1) % q.pts.size()]).distance_squared_to(center) <= radius * radius:
			return true
	return false
