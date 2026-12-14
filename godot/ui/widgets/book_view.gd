# Book compositor (exe draw 0x82417cf8, half-page mesh 0x823d9810 / 0x823d9968 / 0x823d9b40; docs/menus/shared-widgets.md section 1): every page is rendered
# into its own target (the MenuFrame's SubViewport) and shown ONLY through two half-page meshes of 16 strips, also at rest. The leaf's curve gives each vertex its
# depth; the UI perspective camera (layer 9: eye (960, 540, 1080), screen = (960, 540) + (P - (960, 540)) x 1080 / (1080 - z)) projects them.
# Coordinates in the helpers are 1080p (the exe's menu space); drawing scales x 2/3 to the 1280 x 720 canvas.
# Back-face culling is INFERRED (the doc builds it that way: a quad is drawn only when its projected winding is the rest winding).
class_name BookView extends Control
const SPINE_X := 1168.0
const TOP_Y := 144.0
const BOTTOM_Y := 1040.0
const HALF_W := 704.0
const EYE := 1080.0
const K := 2.0 / 3.0
const SORT_W := 3000.0
const PAGE_RECT := Rect2(464.0 * K, 144.0 * K, 1408.0 * K, 896.0 * K)   # 720p region of the page picture in the target
const TARGET := Vector2(1280.0, 720.0)
var pages: Array = []        # {tex, l, r, bias}, oldest first; the last one is the current page
var riffle: PageRiffle = null
var riffle_tex: Texture2D = null
var ready_fn := Callable()   # riffle owner "ready" (default: page time >= 0.75 s)
var time := 0.0              # page time (+0x90)
var auto_step := true        # false: the owner calls step() itself (tests, pages with their own advance())
var base_tex: Texture2D = null   # whole-screen picture of the current page, drawn outside the page region

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_process(auto_step)

func _process(dt: float) -> void:
	step(dt)

# ---- linking (page factory 0x82417e48)
# prev = {tex, l, r} of the page being left (null = fresh open); back = backward turn. tex = this page's texture.
func open(tex: Texture2D, prev, back: bool) -> void:
	var l: PageLeaf
	var r: PageLeaf
	if prev == null:
		if not back:
			l = PageLeaf.new(0)
			l.t = 0.99          # new leaf turned at once (t 0.99, dir 0)
			l.snap()
			r = PageLeaf.new(1)
		else:
			l = PageLeaf.new(0)
			r = PageLeaf.new(1)
			r.t = 0.01          # t 0.01, dir 1
			r.snap()
	else:
		var pl: PageLeaf = prev.l
		var pr: PageLeaf = prev.r
		if not back:
			pl.change_dir(0)
			pr.change_dir(0)
			l = pr              # the new left half shares the turning leaf (its back side)
			r = PageLeaf.new(1)
		else:
			pl.change_dir(1)
			pr.change_dir(1)
			r = pl              # the new right half shares the turning leaf
			l = PageLeaf.new(0)
		for e in pages:
			e.bias = -1.0       # the page being left (0x823d9fb0: byte +0x98 = 0)
		pages.append({"tex": prev.tex, "l": pl, "r": pr, "bias": -1.0, "old": true})
	pages.append({"tex": tex, "l": l, "r": r, "bias": 0.0})
	queue_redraw()

# the page currently shown (last entry)
func current() -> Dictionary:
	return pages.back() if not pages.is_empty() else {}

# snapshot of the current page for the next page's open()
func snapshot(tex: Texture2D) -> Dictionary:
	var c := current()
	return {"tex": tex, "l": c.l, "r": c.r}

# Page content hides while the page's left leaf is dir 0 with t >= 0.2, or its right leaf dir 1 with t <= 0.8 (exe 0x8241e3c8; PS3-results-3)
func content_hidden() -> bool:
	var c := current()
	if c.is_empty():
		return false
	return (c.l.dir == 0 and c.l.t >= 0.2) or (c.r.dir == 1 and c.r.t <= 0.8)

func leaves_unique() -> Array:
	var out: Array = []
	for e in pages:
		for lf in [e.l, e.r]:
			if not out.has(lf):
				out.append(lf)
	return out

func step(dt: float) -> void:
	time += dt
	for lf in leaves_unique():
		lf.advance(dt)
	# old pages go once they are not current and both their leaves rest
	var i := 0
	while i < pages.size() - 1:
		var e: Dictionary = pages[i]
		if e.l.at_rest() and e.r.at_rest():
			pages.remove_at(i)
		else:
			i += 1
	if riffle != null:
		var rd := time >= PageRiffle.READY_TIME
		if ready_fn.is_valid():
			rd = bool(ready_fn.call())
		riffle.step(dt, rd)
	queue_redraw()

# ---- mesh
# 17 vertices of one edge row (1080p, z = depth) of a half for the leaf's curve: sample i -> (1168 + sx x 704, y, sy x 704)
static func vertex(c: Vector2, y: float) -> Vector3:
	return Vector3(SPINE_X + c.x * HALF_W, y, c.y * HALF_W)

# layer 9 projection of (X, Y, Z) to 720p
static func project(v: Vector3) -> Vector2:
	var s := EYE / (EYE - v.z)
	return Vector2(960.0 + (v.x - 960.0) * s, 540.0 + (v.y - 540.0) * s) * K

# half not drawn when its leaf rests where it is hidden: side 0 at t == 1, side 1 at t == 0
static func half_hidden(side: int, leaf: PageLeaf) -> bool:
	return (side == 0 and leaf.t >= 1.0) or (side == 1 and leaf.t <= 0.0)

# sort key: w x 3000 + bias + max z of the quad (larger = drawn later)
static func sort_key(side: int, leaf: PageLeaf, bias: float, max_z: float) -> float:
	var c := 0.85 if side == 0 else 0.15
	var e := 1.0 if leaf.t >= c else 0.0
	var w := clampf((leaf.t - e) / (c - e), 0.0, 1.0)
	return w * SORT_W + bias + max_z

# texture UVs of the half (page target = 1920 x 1080 in the exe, 1280 x 720 here), inset by half a texel
static func half_uv(side: int) -> Vector4:
	var x0 := 464.0 if side == 0 else 1168.0
	var x1 := 1168.0 if side == 0 else 1872.0
	var hx := 0.5 / TARGET.x
	var hy := 0.5 / TARGET.y
	return Vector4(x0 / 1920.0 + hx, x1 / 1920.0 - hx, 144.0 / 1080.0 + hy, 1040.0 / 1080.0 - hy)

# the 16 quads of one half: [{key, pts (4 x 720p), uvs (4), area}]; culled = back-facing quads dropped when cull
static func half_quads(side: int, leaf: PageLeaf, bias: float, cull := true) -> Array:
	var out: Array = []
	if half_hidden(side, leaf):
		return out
	var uv := half_uv(side)
	if leaf.at_rest():
		# A resting page is flat: one quad at z = 0, exact 1:1. Only a turning leaf curls (V, Xenia
		# 2026-12-14: the resting book is straight). Drawing the 16 curved strips at rest warped every
		# page -- long lines (gauge bars) bowed and notched at the spine, icons sheared near the gutter.
		var x0 := SPINE_X - HALF_W if side == 0 else SPINE_X
		var x1 := SPINE_X if side == 0 else SPINE_X + HALF_W
		var pts := PackedVector2Array([project(Vector3(x0, TOP_Y, 0.0)), project(Vector3(x0, BOTTOM_Y, 0.0)), project(Vector3(x1, BOTTOM_Y, 0.0)), project(Vector3(x1, TOP_Y, 0.0))])
		var uvs := PackedVector2Array([Vector2(uv.x, uv.z), Vector2(uv.x, uv.w), Vector2(uv.y, uv.w), Vector2(uv.y, uv.z)])
		out.append({"key": sort_key(side, leaf, bias, 0.0), "pts": pts, "uvs": uvs, "area": -1.0})
		return out
	var cv := leaf.curve()
	var tops: Array = []
	var bots: Array = []
	for c in cv:
		tops.append(vertex(c, TOP_Y))
		bots.append(vertex(c, BOTTOM_Y))
	for i in 16:
		var a := i if side == 0 else 16 - i
		var b := i + 1 if side == 0 else 15 - i
		var ua := lerpf(uv.x, uv.y, float(i) / 16.0)
		var ub := lerpf(uv.x, uv.y, float(i + 1) / 16.0)
		var pts := PackedVector2Array([project(tops[a]), project(bots[a]), project(bots[b]), project(tops[b])])
		var area := 0.0
		for j in 4:
			var p := pts[j]
			var q := pts[(j + 1) % 4]
			area += p.x * q.y - q.x * p.y
		if cull and area >= 0.0:   # home winding (top-left, bottom-left, bottom-right, top-right on y-down screen) has a negative area
			continue
		var mz := maxf(maxf(tops[a].z, bots[a].z), maxf(tops[b].z, bots[b].z))
		out.append({"key": sort_key(side, leaf, bias, mz), "pts": pts, "uvs": PackedVector2Array([Vector2(ua, uv.z), Vector2(ua, uv.w), Vector2(ub, uv.w), Vector2(ub, uv.z)]), "area": area})
	return out

# all quads to draw this frame, sorted by key (ascending): [{key, pts, uvs, tex}]
func frame_quads() -> Array:
	var all: Array = []
	for e in pages:
		for side in 2:
			var lf: PageLeaf = e.l if side == 0 else e.r
			for q in half_quads(side, lf, e.bias):
				q["tex"] = e.tex
				all.append(q)
	if riffle != null:
		for lf in riffle.leaves:
			if lf == null:
				continue
			for side in 2:
				for q in half_quads(side, lf, 0.0):
					q["tex"] = riffle_tex if riffle_tex != null else base_tex
					all.append(q)
	all.sort_custom(func(x, y): return x.key < y.key)
	return all

func _draw() -> void:
	if base_tex != null:   # everything outside the page region 1:1 (hint, side cards, wall slivers)
		var full := Rect2(Vector2.ZERO, TARGET)
		var pr := PAGE_RECT
		for r in [Rect2(0, 0, full.size.x, pr.position.y), Rect2(0, pr.end.y, full.size.x, full.size.y - pr.end.y), Rect2(0, pr.position.y, pr.position.x, pr.size.y), Rect2(pr.end.x, pr.position.y, full.size.x - pr.end.x, pr.size.y)]:
			draw_texture_rect_region(base_tex, r, r)
	for q in frame_quads():
		if q.tex != null:
			draw_colored_polygon(q.pts, Color.WHITE, q.uvs, q.tex)
