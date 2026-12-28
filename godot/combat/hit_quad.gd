# Quad hit region: the exe's region class 0x821e1948 (type 3, four corners). The overlap test 0x823c4410 checks the quad as two triangles
# (p0 p1 p2) and (p2 p3 p0) (0x825ffc58); for the convex quads enemies register (a frame box turned by the body angle, Spittle Bone vt+0x9c
# 0x822f9c18) that is the convex polygon itself, tested here by separating axes against an axis-aligned Rect2. Edges that
# only touch do not count, but a corner of the quad on the edge of the box does (0x823c5aa8 run in the emulator, 2026-12-28, hit_pair_test). Enemies hand these out from hurt_shapes() / contact_shapes() (EnemyBase); HitCheck accepts them.
class_name HitQuad extends RefCounted
var pts := PackedVector2Array()

func _init(p: PackedVector2Array = PackedVector2Array()) -> void:
	pts = p

func bounds() -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	return Rect2(lo, hi - lo)

func get_center() -> Vector2:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	return c / maxf(1.0, pts.size())

func intersects(r: Rect2) -> bool:
	for p in pts:
		if p.x >= r.position.x and p.x <= r.end.x and p.y >= r.position.y and p.y <= r.end.y:
			return true
	var b := bounds()
	if b.end.x <= r.position.x or r.end.x <= b.position.x or b.end.y <= r.position.y or r.end.y <= b.position.y:
		return false   # the rect's own axes
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in pts.size():
		var e := pts[(i + 1) % pts.size()] - pts[i]
		var n := Vector2(-e.y, e.x)
		if n.length_squared() < 1e-12:
			continue
		var qa := INF
		var qb := -INF
		for p in pts:
			var d := n.dot(p)
			qa = minf(qa, d)
			qb = maxf(qb, d)
		var ra := INF
		var rb := -INF
		for c in corners:
			var d := n.dot(c)
			ra = minf(ra, d)
			rb = maxf(rb, d)
		if qb <= ra or rb <= qa:
			return false
	return true

# 0x823c5d00: two quads (convex): apart when one side of either has the whole other quad beyond it or on it (quads that only touch do not hit).
func intersects_quad(o: HitQuad) -> bool:
	return not _apart(pts, o.pts) and not _apart(o.pts, pts)

static func _apart(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i in a.size():   # a triangle is allowed (Ice Fang's spikes)
		var n := (a[(i + 1) % a.size()] - a[i]).orthogonal()
		var lo := INF
		var hi := -INF
		for p in a:
			lo = minf(lo, n.dot(p))
			hi = maxf(hi, n.dot(p))
		var blo := INF
		var bhi := -INF
		for p in b:
			blo = minf(blo, n.dot(p))
			bhi = maxf(bhi, n.dot(p))
		if blo >= hi or bhi <= lo:
			return true
	return false

func distance_to(p: Vector2) -> float:   # 0 inside
	if Geometry2D.is_point_in_polygon(p, pts):
		return 0.0
	var d := INF
	for i in pts.size():
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()]).distance_to(p))
	return d
