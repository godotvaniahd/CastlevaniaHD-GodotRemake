# Dracula morph vertex grid (docs/enemies/x1dr00.md "RE pass 5" + fix list pass 5 items 3-5; docs/enemies/x1dr01.md RE pass 5). Form 1: 0x82276f68, form 2: 0x8227e6c8.
# A = the old form's frame (8 x 5 grid, y-up pivot-relative local space, row 0 = top), B = the new form's frame (same grid, only its vertices are read as targets). Every update the
# moved A grid is rebuilt from the un-morphed grid with the per-row Bezier rules (Bez(P0, C, E) = (1-k)^2 P0 + 2k(1-k) C + k^2 E, 0x825c1e60), drawn additively with the part
# alpha; snapshots of the moved grid (every other update while k < 1, max 64) are redrawn as afterimages. Vertex layout per cell: v0 top-left, v1 top-right, v2 bottom-right,
# v3 bottom-left. A flipped part (flip bit 2) keeps the columns in SCREEN order (grid builder 0x823d46c8: left edge -left - w, x_c = left + c w / 8, u table 0x821d4808 + 16 flip
# = (1, 0): u_c = 1 - c / 8), so column 0 is always the leftmost on screen (RE pass 8 2026-11-14). The glow (constcolor shader, additive) is done by the owner (it is a plain frame part).
class_name DraculaMorphGrid extends Node2D

const COLS := 8
const ROWS := 5
const MAX_SNAPS := 64

var tex: Texture2D = null
var a_org := Vector2.ZERO
var snaps: Array = []           # stored moved grids (Array of 40 PackedVector2Array(4), Godot-space after conversion)
var snap_alpha: Array = []      # stored alpha bytes
var grid_now: Array = []        # the current moved A grid (y-up)
var alpha_now := 255.0
var floor_a := 16.0
var fade := 1.0
var toggle := false
var mirror := false
var form2 := false
var active := false
var snap_draw: Array = []       # draw alpha (0..255) per snapshot this update

# ---- grid of a frame: cells[r * COLS + c] = PackedVector2Array(v0, v1, v2, v3), y-up (x from the pivot, y up)
static func build_grid(frames: SpriteFrames, fid: int, p_mirror: bool) -> Array:
	var f = frames.get_meta("frames")[fid]
	var t := OpdLoader.held(frames.get_meta("asset_dir") + "/" + f.png) as Texture2D
	var left := float(f.ox)
	var top := -float(f.oy)
	var w := float(t.get_width())
	var h := float(t.get_height())
	var cells := []
	for r in ROWS:
		for c in COLS:
			var l := (-left - w) if p_mirror else left   # 0x823d46c8: flip bit 2 -> left edge = -left - w, columns still left to right
			var x0 := l + w * c / COLS
			var x1 := l + w * (c + 1) / COLS
			var y0 := top - h * r / ROWS
			var y1 := top - h * (r + 1) / ROWS
			cells.append(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]))
	return cells

static func bez(p0: Vector2, c: Vector2, e: Vector2, k: float) -> Vector2:
	var m := 1.0 - k
	return p0 * (m * m) + c * (2.0 * k * m) + e * (k * k)

static func _cell(g: Array, r: int, c: int) -> PackedVector2Array:
	return g[r * COLS + c]

# The moved A grid for morph progress k (0..1); F = facing (+1 right). Returns a new grid.
static func morph_form1(a: Array, b: Array, k: float, f: float) -> Array:
	var out := []
	out.resize(ROWS * COLS)
	var q: PackedVector2Array = _cell(b, 0, 6) if f > 0.0 else _cell(b, 0, 1)
	var w1 := absf(_cell(b, 0, 0)[0].x - q[0].x)
	var w2 := absf(q[1].x - _cell(b, 0, 7)[1].x)
	for c in COLS:
		var pa: PackedVector2Array = _cell(a, 0, c)
		var nv := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		var t: PackedVector2Array
		var e0 := Vector2.ZERO
		var e1 := Vector2.ZERO
		var d := 16.0
		if f <= 0.0:
			if c <= 2:
				t = _cell(b, 0, 0)
				e0 = Vector2(t[0].x + 0.125 * c * w1, t[0].y - 16.0)
				e1 = Vector2(t[1].x + 0.125 * c * w1, t[1].y - 16.0)
			elif c == 3:
				t = _cell(b, 0, 1)
				e1 = Vector2(t[1].x, t[1].y - 8.0)
			else:
				t = _cell(b, 0, 2)
				e1 = Vector2(t[1].x + 0.33 * (c - 4) * w2, t[1].y + 16.0 - 12.0 * (c - 4))
		else:
			if c == 0:
				t = _cell(b, 0, 0)
				e0 = Vector2(t[0].x, t[0].y - 16.0)
				e1 = Vector2(t[1].x, t[1].y + 32.0)
			elif c <= 2:
				t = _cell(b, 0, 0)
				e1 = Vector2(t[1].x + 0.25 * c * w1, t[1].y + 32.0 * c - 16.0)
			elif c == 3:
				t = _cell(b, 0, 0)
				e1 = Vector2(t[1].x + 0.75 * w1, t[1].y - 8.0)
			elif c == 4:
				t = _cell(b, 0, 6)
				e1 = Vector2(t[1].x, t[1].y - 16.0)
				d = 24.0
			else:
				t = _cell(b, 0, 7)
				e1 = Vector2(t[1].x + 0.5 * (c - 5) * w2, t[1].y + 8.0)
		if c == 0:
			nv[0] = bez(pa[0], Vector2(0.5 * pa[0].x, 32.0), e0, k)
		else:
			nv[0] = _cell(out, 0, c - 1)[1]
		nv[1] = bez(pa[1], Vector2(0.5 * pa[1].x, 32.0), e1, k)
		nv[2] = Vector2((1.0 - 0.25 * k) * nv[1].x, (1.0 - k) * pa[2].y + k * (t[2].y - d))
		nv[3] = Vector2((1.0 - 0.25 * k) * nv[0].x, (1.0 - k) * pa[3].y + k * (t[3].y - d))
		out[c] = nv
	for r in range(1, ROWS):
		for c in COLS:
			var pa: PackedVector2Array = _cell(a, r, c)
			var up: PackedVector2Array = _cell(out, r - 1, c)
			var nv := PackedVector2Array([up[3], up[2], pa[2], pa[3]])
			if r >= 2:
				var tb: PackedVector2Array = _cell(b, r, c)
				var fr := float(r) / 4.0
				nv[2] = Vector2((1.0 - k) * pa[2].x + k * tb[2].x * fr, (1.0 - k) * pa[2].y + k * tb[2].y)
				nv[3] = Vector2((1.0 - k) * pa[3].x + k * tb[3].x * fr, (1.0 - k) * pa[3].y + k * tb[3].y)
			out[r * COLS + c] = nv
	return out

static func morph_form2(a: Array, b: Array, k: float, f: float) -> Array:
	var out := []
	out.resize(ROWS * COLS)
	var b30: PackedVector2Array = _cell(b, 3, 0)
	var b22: PackedVector2Array = _cell(b, 2, 2)
	var b24: PackedVector2Array = _cell(b, 2, 4)
	var b37: PackedVector2Array = _cell(b, 3, 7)
	var b40: PackedVector2Array = _cell(b, 4, 0)
	var ww := absf(b30[0].x - b22[1].x)
	var hh := absf(b30[0].y - b40[3].y)
	var x1 := b22[1].x + ww
	var c96 := Vector2(x1, b22[1].y + 96.0)
	var c40 := Vector2(x1, b22[1].y + 40.0)
	var dir := (b37[1] - b24[1]).normalized()
	for c in COLS:
		var pa: PackedVector2Array = _cell(a, 0, c)
		var nv := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		var e0 := Vector2.ZERO
		var e1 := Vector2.ZERO
		var ctl1 := Vector2(0.5 * pa[1].x, 32.0)
		var ctl0 := Vector2(0.5 * pa[0].x, 32.0)
		var t2 := 0.0
		var t3 := 0.0
		var first96 := false
		if f <= 0.0:
			if c == 0:
				first96 = true
			elif c <= 2:
				var tb: PackedVector2Array = _cell(b, 2, c + 1)
				e1 = tb[1]
				t2 = tb[2].y
				t3 = tb[3].y
			else:
				e1 = b24[1] + dir * (0.25 * (c - 3) * ww)
				ctl1 = c40
				t2 = b37[2].y
				t3 = b37[3].y
		else:
			if c <= 4:
				first96 = true
			elif c <= 6:
				var tb2: PackedVector2Array = _cell(b, 2, c + 1)
				e1 = tb2[1]
				t2 = tb2[2].y
				t3 = tb2[3].y
			else:
				e1 = b24[1] + dir * ww
				ctl1 = c40
				t2 = b37[2].y
				t3 = b37[3].y
		if first96:
			e0 = b30[0]
			e1 = b30[1]
			ctl1 = c96
			ctl0 = c96
			t2 = b30[2].y - 32.0
			t3 = b30[3].y - 32.0
		if c == 0:
			nv[0] = bez(pa[0], ctl0, e0, k)   # c = 0 is always the B[3][0] rule (both facings)
		else:
			nv[0] = _cell(out, 0, c - 1)[1]
		nv[1] = bez(pa[1], ctl1, e1, k)
		nv[2] = Vector2(nv[1].x, (1.0 - k) * pa[2].y + k * t2)
		nv[3] = Vector2(nv[0].x, (1.0 - k) * pa[3].y + k * t3)
		out[c] = nv
	for r in range(1, 4):
		for c in COLS:
			var pa2: PackedVector2Array = _cell(a, r, c)
			var up: PackedVector2Array = _cell(out, r - 1, c)
			var nv2 := PackedVector2Array([up[3], up[2], Vector2.ZERO, Vector2.ZERO])
			var rh := float(r) * hh / 7.0
			nv2[2] = Vector2((1.0 - k) * pa2[2].x + k * up[1].x, (1.0 - k) * pa2[2].y + k * (up[1].y - rh))
			nv2[3] = Vector2((1.0 - k) * pa2[3].x + k * up[0].x, (1.0 - k) * pa2[3].y + k * (up[0].y - rh))
			out[r * COLS + c] = nv2
	for c in COLS:
		var pa3: PackedVector2Array = _cell(a, 4, c)
		var up3: PackedVector2Array = _cell(out, 3, c)
		var tb4: PackedVector2Array = _cell(b, 4, c)
		out[4 * COLS + c] = PackedVector2Array([up3[3], up3[2], bez(pa3[2], tb4[1], tb4[2], k), bez(pa3[3], tb4[0], tb4[3], k)])
	return out

# ---- owner API
var base: Array = []
var target: Array = []

func setup(a_frames: SpriteFrames, a_fid: int, b_frames: SpriteFrames, b_fid: int, p_mirror: bool, p_form2: bool, a_material: Material) -> void:
	var f = a_frames.get_meta("frames")[a_fid]
	tex = OpdLoader.held(a_frames.get_meta("asset_dir") + "/" + f.png) as Texture2D
	mirror = p_mirror
	form2 = p_form2
	floor_a = 32.0 if p_form2 else 16.0
	base = build_grid(a_frames, a_fid, p_mirror)
	target = build_grid(b_frames, b_fid, p_mirror)
	material = a_material
	z_index = 2
	snaps.clear()
	snap_alpha.clear()
	toggle = false
	fade = 1.0
	active = true
	grid_now = base
	alpha_now = 255.0
	queue_redraw()

func clear() -> void:
	active = false
	snaps.clear()
	snap_alpha.clear()
	queue_redraw()

# One update with progress k < 1 (facing f). Returns the part alpha byte used.
func update(k: float, f: float) -> float:
	grid_now = morph_form2(base, target, k, f) if form2 else morph_form1(base, target, k, f)
	alpha_now = maxf(floor_a, 255.0 * (1.0 - 8.0 * k))
	fade = 1.0 if k <= 0.9 else maxf(0.0, 10.0 * (1.0 - k))
	toggle = not toggle
	if toggle and snaps.size() < MAX_SNAPS:
		snaps.append(grid_now.duplicate())
		snap_alpha.append(alpha_now)
	# the redraw alpha of snapshot i is the one computed for i - 1 (snapshot 0: the part's own alpha)
	var n := snaps.size()
	snap_draw.clear()
	var prev := alpha_now
	for i in n:
		snap_draw.append(prev)
		prev = maxf(floor_a, sqrt(maxf(0.0, float(i - n + 8) / 8.0)) * float(snap_alpha[i])) * fade
	queue_redraw()
	return alpha_now

func _quad(cells: Array, i: int, col: Color) -> void:
	var cv: PackedVector2Array = cells[i]
	var r := i / COLS
	var c := i % COLS
	var u0 := float(c) / COLS
	var u1 := float(c + 1) / COLS
	if mirror:   # u table 0x821d4808 + 16 x flip: flip bit 2 -> u runs 1 -> 0 across the columns
		u0 = 1.0 - u0
		u1 = 1.0 - u1
	var v0 := float(r) / ROWS
	var v1 := float(r + 1) / ROWS
	var pts := PackedVector2Array([Vector2(cv[0].x, -cv[0].y), Vector2(cv[1].x, -cv[1].y), Vector2(cv[2].x, -cv[2].y), Vector2(cv[3].x, -cv[3].y)])
	var cc := PackedColorArray([col, col, col])   # two triangles: the morphed quads can self-intersect (draw_polygon would fail to triangulate)
	var uv := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
	draw_primitive(PackedVector2Array([pts[0], pts[1], pts[2]]), cc, PackedVector2Array([uv[0], uv[1], uv[2]]), tex)
	draw_primitive(PackedVector2Array([pts[0], pts[2], pts[3]]), cc, PackedVector2Array([uv[0], uv[2], uv[3]]), tex)

func _draw() -> void:
	if not active or tex == null:
		return
	for s in snaps.size():
		var col := Color(1, 1, 1, snap_draw[s] / 255.0) if s < snap_draw.size() else Color(1, 1, 1, 0)
		if col.a <= 0.0:
			continue
		for i in ROWS * COLS:
			_quad(snaps[s], i, col)
	for i in ROWS * COLS:
		_quad(grid_now, i, Color(1, 1, 1, alpha_now / 255.0))
