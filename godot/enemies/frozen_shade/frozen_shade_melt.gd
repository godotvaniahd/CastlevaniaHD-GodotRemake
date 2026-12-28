# Frozen Shade death melt: Think state 6 sub 1 (0x82340ec8, read 2026-11-09). Every frame the death frame part +0xf8[0] (OPD frame 0, one part
# 16 x 56) is drawn through part vt+0x14(1, 2) = 0x8225bc58 -> 0x823d46c8: a 1 x 2 grid (two quads, 8 vertices, stride 0x28: x +0, y +4,
# colour +0x1c, uv +0x20 / +0x24, D3D y-up mesh; per quad v0 TL, v1 TR, v2 BR, v3 BL as for the Sniper ribbon / Fire Demon husk), rebuilt on
# each call; the Think then edits the fresh vertices with t (+0xf56c, += 60 dt) and k (+0xf574, += 0.01 per frame), F = t + k, quad 0
# height h0 and v span 0.5 (read off the fresh grid: v0.y - v2.y, v2.v - v0.v):
#   quad 1 top (v4, v5): y up by h0 x 0.01 F, v -= 0.5 x 0.01 F, colour 0xffffffff; bottom (v6, v7): y up by 2 h0 x 0.01 F, v -= 2 x 0.5 x 0.01 F,
#   colour alpha 0; x waves: v6 / v7 += 10 sin(0.15 t) (0x821c448c, 0x82103b00), v2 / v3 / v4 / v5 += 10 sin(0.105 t) (0x821dfe94);
#   quad 0's bottom (v3, v2) copies quad 1's top (v4, v5) y and v. Quad 0 keeps the part colour (white, opaque: the death part does not
#   shimmer). At t > 100 (0x821c4464) state 7 hides it.
class_name FrozenShadeMelt extends Node2D

var tex: Texture2D
var rect := Rect2()     # frame rect against the pivot (part x - pivot x, part y - pivot y, w, h)
var flip := false
var t := 0.0
var k := 0.0

func setup(frame: Dictionary, dir: String, mat: Material) -> void:
	if frame.png != null:
		tex = OpdLoader.held(dir + "/" + frame.png)
	rect = Rect2(float(frame.ox) - float(frame.get("px", 0)), float(frame.oy) - float(frame.get("py", 0)), float(frame.w), float(frame.h))
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func step(dt: float) -> void:   # one Think frame of sub 1
	t += dt * 60.0
	k += 0.01 * dt * 60.0
	queue_redraw()

func verts() -> Array:   # [positions (8), uvs (8), colours (8)] in screen space (y down), v0..v7
	var x0 := -rect.position.x - rect.size.x if flip else rect.position.x
	var x1 := x0 + rect.size.x
	var u0 := 1.0 if flip else 0.0
	var u1 := 1.0 - u0
	var top := rect.position.y
	var h0 := rect.size.y * 0.5
	var f := t + k
	var w1 := 10.0 * sin(0.105 * t)
	var w2 := 10.0 * sin(0.15 * t)
	var y_mid := top + h0 - h0 * 0.01 * f
	var y_bot := top + 2.0 * h0 - 2.0 * h0 * 0.01 * f
	var v_mid := 0.5 - 0.5 * 0.01 * f
	var v_bot := 1.0 - 2.0 * 0.5 * 0.01 * f
	var white := Color(1, 1, 1, 1)
	var clear := Color(1, 1, 1, 0)
	var pos := [Vector2(x0, top), Vector2(x1, top), Vector2(x1 + w1, y_mid), Vector2(x0 + w1, y_mid),
		Vector2(x0 + w1, y_mid), Vector2(x1 + w1, y_mid), Vector2(x1 + w2, y_bot), Vector2(x0 + w2, y_bot)]
	var uv := [Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, v_mid), Vector2(u0, v_mid),
		Vector2(u0, v_mid), Vector2(u1, v_mid), Vector2(u1, v_bot), Vector2(u0, v_bot)]
	var col := [white, white, white, white, white, white, clear, clear]
	return [pos, uv, col]

func _draw() -> void:
	if tex == null:
		return
	var v := verts()
	for q in 2:
		var i := q * 4
		draw_polygon(PackedVector2Array(v[0].slice(i, i + 4)), PackedColorArray(v[2].slice(i, i + 4)), PackedVector2Array(v[1].slice(i, i + 4)), tex)
