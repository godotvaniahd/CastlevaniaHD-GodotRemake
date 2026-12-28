# The homing shots' target search 0x82533fa0 + picker 0x82534460 / 0x82544108 (docs/attacks/glyph/fulgur.md "Exe read, pass 5", spell/holy-lightning.md "Target pick"):
# 16 circles of radius 16 k px (k = 1 .. 16) about a point, each meeting the regions of the point's room, then of that room's .hit2 list, then of room 0; inside a room in
# list order. The FIRST region a circle meets is its only candidate (distance = the nearest point of the box, not the centre).
class_name RingSearch extends RefCounted

const STEP := 16.0
const RINGS := 16

## `regions`: [[box, target], ...] in registration order. `launch_room` >= 0 (Holy Lightning, +0x38c): the candidate's room must be that one, else the NEXT CIRCLE is
## tried, not the next region: an enemy in another room hides one farther away. `radius` = the 4th argument of 0x82533fa0 (a rest under 16 px is one more circle). Returns the region's entry, [] when no circle gives one.
static func pick(at: Vector2, regions: Array, hit: StageHit, launch_room := -1, radius := STEP * RINGS) -> Array:
	var scoped: bool = hit != null and not hit.hit2.is_empty()
	var rooms: Array = hit.hit_rooms(hit.room_px(Vector2(int(at.x), int(at.y)))) if scoped else [-1]
	var near: Array = []   # [ring, room, entry] of every region the largest circle meets, list order
	for g: Array in regions:
		var hb: Rect2 = g[0] if g[0] is Rect2 else g[0].bounds()
		var d := Vector2(clampf(at.x, hb.position.x, hb.end.x), clampf(at.y, hb.position.y, hb.end.y)).distance_to(at)
		if g[0] is HitQuad:
			d = g[0].distance_to(at)
		if d <= radius:
			near.append([maxi(ceili(d / STEP), 1), hit.room_px(Vector2(int(hb.get_center().x), int(hb.get_center().y))) if scoped else -1, g])
	for k in range(1, ceili(radius / STEP) + 1):
		var c: Array = _first(near, rooms, k)
		if c.is_empty():
			continue
		if scoped and launch_room >= 0 and c[1] != launch_room:
			continue
		return c[2]
	return []

static func _first(near: Array, rooms: Array, k: int) -> Array:
	for r in rooms:
		for c: Array in near:
			if c[0] <= k and c[1] == r:
				return c
	return []

## The first living enemy of `list` the circles meet, null = none.
static func pick_enemy(at: Vector2, list: Array, hit: StageHit, radius := STEP * RINGS) -> Node2D:
	var regions: Array = []
	for e in list:
		if not is_instance_valid(e) or ("hp" in e and e.hp <= 0.0) or ("removed" in e and e.removed) or not (e as Node2D).visible:
			continue
		for hb in (e.hurt_shapes() if e.has_method("hurt_shapes") else (e.hurt_boxes() if e.has_method("hurt_boxes") else [])):
			regions.append([hb, e])
	var c := pick(at, regions, hit, -1, radius)
	return null if c.is_empty() else c[1]
