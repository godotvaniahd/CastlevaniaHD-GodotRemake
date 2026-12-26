# The game's joined ribbon mesh (0x823d75f8): n segments along n + 1 centre points. Each joint is shared by its two segments; its direction is the plain average of their unit
# directions (0x825c1108 normalises each one, the average is not normalised again, so the ribbon narrows a little in a bend). Users: the mummy's bandage, the Cave Troll tongue.
class_name RibbonStrip extends RefCounted

## [side A, side B] of the ribbon: A = point + (dy, -dx) x half (above for a ribbon going right), B = point - that.
static func sides(pts: PackedVector2Array, half: float) -> Array:
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	var last := pts.size() - 1
	for i in pts.size():
		var d := Vector2.ZERO
		if i == 0:
			d = (pts[1] - pts[0]).normalized()
		elif i == last:
			d = (pts[i] - pts[i - 1]).normalized()
		else:
			d = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()) * 0.5
		var n := Vector2(d.y, -d.x) * half
		a.append(pts[i] + n)
		b.append(pts[i] - n)
	return [a, b]

## [vertices, UVs, triangle indices]. `u` gives each segment its two texture columns (start, end); v is 0 on side A and 1 on side B.
static func mesh(a: PackedVector2Array, b: PackedVector2Array, u: PackedVector2Array) -> Array:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in u.size():
		var k := v.size()
		v.append_array([a[i], a[i + 1], b[i + 1], b[i]])
		uv.append_array([Vector2(u[i].x, 0), Vector2(u[i].y, 0), Vector2(u[i].y, 1), Vector2(u[i].x, 1)])
		idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	return [v, uv, idx]

## Draws the ribbon on `item` (call it from `_draw`): `strip` = [side A, side B, u].
static func draw(item: CanvasItem, strip: Array, tex: Texture2D) -> void:
	var m := mesh(strip[0], strip[1], strip[2])
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), m[2], m[0], PackedColorArray([Color.WHITE]), m[1], PackedInt32Array(), PackedFloat32Array(), tex.get_rid())
