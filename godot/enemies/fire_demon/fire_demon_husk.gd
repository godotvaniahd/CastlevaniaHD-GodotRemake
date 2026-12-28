# Fire Demon husk (docs/enemies/frdm.md "Death"): the frame part +0xf8[0] = OPD frame 30, drawn by the draw slot 0x8231d0e8 in husk mode
# (+0xf464) as the part's 1 x 2 grid (vt+0x14 -> 0x823d4ef8 -> 0x823d46c8: two quads, rows top / middle / bottom, uv 0..1 per part) whose
# vertices it then rewrites every frame from the husk timer t (CONFIRMED from the listing and the grid writer, 2026-11-01):
# - top row: y = top - h t / 3 (the quad's top rises), colour alpha 0;
# - middle row: y = top + h t / 3 (sweeps from the top to the bottom over 3 s), colour alpha int((1 - t / 3) x 255);
# - both rows sample texture row v = t / 3; the bottom row keeps its place, uv 1 and the part colour (opaque).
# So the husk burns away from the top: the rows below t / 3 stay in place, above them that one row is smeared upward into a fading flame.
class_name FireDemonHusk extends Node2D

var tex: Texture2D
var rect := Rect2()     # frame rect against the pivot (part x - pivot x, part y - pivot y, w, h)
var flip := false       # facing > 0: mirrored (part vt+0x70 2)
var t := 0.0            # husk timer +0xf3bc

func setup(frame: Dictionary, dir: String, mat: Material) -> void:
	if frame.png != null:
		tex = OpdLoader.held(dir + "/" + frame.png)
	rect = Rect2(float(frame.ox) - float(frame.get("px", 0)), float(frame.oy) - float(frame.get("py", 0)), float(frame.w), float(frame.h))
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_time(p_t: float) -> void:
	t = p_t
	queue_redraw()

func _draw() -> void:
	if tex == null:
		return
	var k := t / 3.0                                   # 0x821df680 = 1/3
	var x0 := -rect.position.x - rect.size.x if flip else rect.position.x
	var x1 := x0 + rect.size.x
	var u0 := 1.0 if flip else 0.0
	var u1 := 1.0 - u0
	var top := rect.position.y
	var h := rect.size.y
	var yt := top - h * k
	var ym := top + h * k
	var yb := top + h
	var am := float(int((1.0 - k) * 255.0)) / 255.0   # 0x821ddf30 = 255, fctiwz
	var c_top := Color(1, 1, 1, 0)
	var c_mid := Color(1, 1, 1, am)
	var c_bot := Color(1, 1, 1, 1)
	draw_polygon(PackedVector2Array([Vector2(x0, yt), Vector2(x1, yt), Vector2(x1, ym), Vector2(x0, ym)]),
		PackedColorArray([c_top, c_top, c_mid, c_mid]),
		PackedVector2Array([Vector2(u0, k), Vector2(u1, k), Vector2(u1, k), Vector2(u0, k)]), tex)
	draw_polygon(PackedVector2Array([Vector2(x0, ym), Vector2(x1, ym), Vector2(x1, yb), Vector2(x0, yb)]),
		PackedColorArray([c_mid, c_mid, c_bot, c_bot]),
		PackedVector2Array([Vector2(u0, k), Vector2(u1, k), Vector2(u1, 1.0), Vector2(u0, 1.0)]), tex)
