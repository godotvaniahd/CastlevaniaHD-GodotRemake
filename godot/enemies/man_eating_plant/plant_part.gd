# One drawn part of the Man-eating Plant (docs/enemies/syoku.md "Draw"). The exe draws a part as a quad lattice (`0x823d46c8`, grid cols x rows over the
# frame, x lattice left -> right, y lattice top -> bottom, vertex = x, y, ..., colour word, stride 40 B) at the integer point (owner + part offset)
# with the frame drawn about its OPD pivot; the Man-eating Plant edits the lattice vertices every draw (draw `0x8235ac58`):
# - bulb (3 x 3): the four inner lattice points move out by f = 2 (1 - sin(clock x 0.2 pi))^2 + 0.5 (x -, y up / x +, y up / x -, y down / x +, y down);
# - death, head (1 x 1, t 1.5..2.0): left edge collapses to its midpoint by A, right edge by B (B lags A by 0.3 / 1.3), alphas (1 - A) / (1 - B);
# - death, stem (1 x 1, 0.1 s each from the top): top edge collapses to its midpoint by A, bottom edge by B;
# - death, bulb (1 x 1, t 2.8..3.1): top edge slides down by B x height, bottom edge widens by A x width / 2 each side, alphas (1 - A) / (1 - B).
# Vertex colours reach the palette shader as COLOR (palette_sprite.gdshader keeps it as `tint`).
class_name PlantPart extends Node2D

enum Mode { PLAIN, PULSE, PINCH_SIDES, PINCH_ENDS, FADE_BULB }

var tex: Texture2D = null
var origin := Vector2.ZERO      # canvas top-left relative to the part point (frame ox / oy with the pivot already subtracted)
var mirror := false             # mirrored about the part point (the exe's anim mode 2 when the set.dat facing x <= 0)
var tint := Color.WHITE
var mode := Mode.PLAIN
var pulse := 0.0                # PULSE: f
var edge_a := 0.0               # pinch / fade progress of the first edge
var edge_b := 0.0               # of the second edge
var under := false              # PULSE only: the plain frame is drawn first (death: the part loop and the mesh both draw the bulb)

var _shown := []                # the values of the last redraw

## Redraw only when a value the picture is made of has changed (all parts but the pulsing bulb stand still for most of the time).
func refresh() -> void:
	var now := [tex, origin, mirror, tint, mode, pulse if mode == Mode.PULSE else 0.0, edge_a if mode > Mode.PULSE else 0.0, edge_b if mode > Mode.PULSE else 0.0, under]
	if now != _shown:
		_shown = now
		queue_redraw()

func _quad(corners: Array, alphas: Array, uv0: Vector2, uv1: Vector2) -> void:
	var cs := PackedColorArray()
	for a in alphas:
		cs.append(Color(tint.r, tint.g, tint.b, floorf(tint.a * a * 255.0) / 255.0))   # (char)(x * 255) truncation
	var uvs := PackedVector2Array([Vector2(uv0.x, uv0.y), Vector2(uv1.x, uv0.y), Vector2(uv1.x, uv1.y), Vector2(uv0.x, uv1.y)])
	draw_primitive(PackedVector2Array(corners), cs, uvs, tex)

func _draw() -> void:
	if tex == null:
		return
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var x0 := -origin.x - w if mirror else origin.x
	var y0 := origin.y
	var u0 := 1.0 if mirror else 0.0
	var u1 := 0.0 if mirror else 1.0
	var tl := Vector2(x0, y0)
	var tr := Vector2(x0 + w, y0)
	var br := Vector2(x0 + w, y0 + h)
	var bl := Vector2(x0, y0 + h)
	var one := [1.0, 1.0, 1.0, 1.0]
	match mode:
		Mode.PLAIN:
			_quad([tl, tr, br, bl], one, Vector2(u0, 0), Vector2(u1, 1))
		Mode.PULSE:
			if under:
				_quad([tl, tr, br, bl], one, Vector2(u0, 0), Vector2(u1, 1))
			var p := []   # 4 x 4 lattice points, row-major from the top-left
			for r in 4:
				for c in 4:
					var q := Vector2(x0 + w * float(c) / 3.0, y0 + h * float(r) / 3.0)
					if r in [1, 2] and c in [1, 2]:
						q += Vector2(-pulse if c == 1 else pulse, -pulse if r == 1 else pulse)   # inner points out (0x8235ac58: groups at vertices 2 / 7 / 13 / 16 ...)
					p.append(q)
			for r in 3:
				for c in 3:
					var ua := lerpf(u0, u1, float(c) / 3.0)
					var ub := lerpf(u0, u1, float(c + 1) / 3.0)
					_quad([p[r * 4 + c], p[r * 4 + c + 1], p[(r + 1) * 4 + c + 1], p[(r + 1) * 4 + c]], one, Vector2(ua, float(r) / 3.0), Vector2(ub, float(r + 1) / 3.0))
		Mode.PINCH_SIDES:   # head: left edge (TL, BL) by A, right edge (TR, BR) by B
			var lm := (tl + bl) * 0.5
			var rm := (tr + br) * 0.5
			_quad([tl.lerp(lm, edge_a), tr.lerp(rm, edge_b), br.lerp(rm, edge_b), bl.lerp(lm, edge_a)],
				[1.0 - edge_a, 1.0 - edge_b, 1.0 - edge_b, 1.0 - edge_a], Vector2(u0, 0), Vector2(u1, 1))
		Mode.PINCH_ENDS:   # stem: top edge (TL, TR) by A, bottom edge (BL, BR) by B
			var tm := (tl + tr) * 0.5
			var bm := (bl + br) * 0.5
			_quad([tl.lerp(tm, edge_a), tr.lerp(tm, edge_a), br.lerp(bm, edge_b), bl.lerp(bm, edge_b)],
				[1.0 - edge_a, 1.0 - edge_a, 1.0 - edge_b, 1.0 - edge_b], Vector2(u0, 0), Vector2(u1, 1))
		Mode.FADE_BULB:
			var dy := h * edge_b
			var dx := w * 0.5 * edge_a
			_quad([tl + Vector2(0, dy), tr + Vector2(0, dy), br + Vector2(dx, 0), bl - Vector2(dx, 0)],
				[1.0 - edge_a, 1.0 - edge_a, 1.0 - edge_b, 1.0 - edge_b], Vector2(u0, 0), Vector2(u1, 1))
