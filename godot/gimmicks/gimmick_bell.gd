# bell (church bell platform, class 4, vtable 0x821e5a08), docs/gimmicks/bell.md. No params.
# 3 static solid polygons (table 0x821d7798, offsets from x, y): crown and two lips. A new contact (landing) while idle starts a swing:
# dir = side of the contact vs the bell centre, SE 0x104, t += 1.25 dt (0.8 s), draw angle = sin(pi t) * dir * 5 deg.
# Contact = a player standing on one of the polygons (INFERRED); contact x > bell x -> exe dir -1 (clockwise on screen) = Godot dir +1; equal -> counter-clockwise (fix 3, strict compare). SE 0x104 SE_GM_CHURCH_CHIME at (x, y) when a swing starts.
# Draw: layer 3, depth [0x82921b18] = 20000.0 (read 2026-11-16): in front of the players (15000+) and enemies (10000), DrawOrder.layer_depth(3, 20000.0).
class_name GimmickBell extends StageMover
const POLYS := [[Vector2(-18, -33), Vector2(-32, -19), Vector2(30, -19), Vector2(17, -33)],
	[Vector2(-48, 30), Vector2(-48, 38), Vector2(-32, 38), Vector2(-32, 14)],
	[Vector2(48, 30), Vector2(48, 38), Vector2(32, 38), Vector2(32, 14)]]
const DIR := "res://assets/gimmicks/bell"
const SE_CHIME := 0x104
var swinging := false
var touched := false        # +0xfc
var t := 0.0
var dir := 1
var rings := 0
var spr: Sprite2D = null
var _polys: Array = []

static func add_to(so: Node, o: Dictionary) -> GimmickBell:
	var b := GimmickBell.new()
	b.position = Vector2(int(o.x), int(o.y))
	b.solid = true
	b.z_index = DrawOrder.layer_depth(3, 20000.0)
	for poly in POLYS:
		var pp := PackedVector2Array()
		for v in poly:
			pp.append(b.position + v)
		b._polys.append(pp)
	so.add_child(b)
	if so.hit:
		so.hit.movers.append(b)
	so.movers.append(b)
	if FileAccess.file_exists(DIR + "/object.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
		var f = d.frames[0]
		b.spr = Sprite2D.new()
		b.spr.centered = false
		b.spr.texture = load(DIR + "/" + f.png)
		b.spr.material = OpdLoader.make_material(DIR)
		b.spr.offset = Vector2(f.ox, f.oy)
		b.add_child(b.spr)
	return b

func rect() -> Rect2:
	return Rect2(position + Vector2(-48, -33), Vector2(96, 71))

func contains(p: Vector2) -> bool:
	for pp in _polys:
		if Geometry2D.is_point_in_polygon(p, pp):
			return true
	return false

func _standing(p) -> bool:
	return ("fx" in p) and p.on_ground and not p.dead and contains(Vector2(p.fx, p.fy + 1))

func update(dt: float, players: Array) -> void:
	var on := players.filter(_standing)
	if not swinging:
		if not on.is_empty() and not touched:
			swinging = true
			t = 0.0
			dir = 1 if on[0].fx > position.x else -1
			rings += 1
			SePlayer.play(SE_CHIME, position)   # SE_GM_CHURCH_CHIME 0x104 at the bell
		touched = not on.is_empty()
	else:
		t += 1.25 * dt
		if t >= 1.0:
			t = 0.0
			swinging = false
			touched = not on.is_empty()
	if spr:
		spr.rotation = sin(PI * t) * dir * deg_to_rad(5.0) if swinging else 0.0
