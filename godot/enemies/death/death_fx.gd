# Death's death presentation (state 10 sub 4, docs/enemies/death.md "Death dissolve" / "Wisps"; draw 0x822c4040, wisps 0x822c4368). One node under the boss, drawn on top of him.
# Dissolve: frame 7 ("die", 80 x 80) as 80 one-pixel rows; row i (0 = top: the grid builder 0x823d46c8 fills rows from the frame top, RE pass 7): a = clamp(t - i x 0.033367, 0, 1),
# alpha (1 - a), x shift (i even ? +80 : -80) x (1 - cos(pi/2 a)): the rows peel away left / right one after another from the top, each over 1 s (the last row starts at 2.64 s).
# Facing right (f = 1) the frame part has flip mode 2: the image is mirrored, the shift is added after the flip (even rows still go right).
# Wisps: up to 16, base B = P + (r, 37.5 t - 42), path f(u) = Rot(angle) (-16 side sin(pi u), -192 (1 - cos(pi/2 u / 3))), alpha 255 sin(pi s / 3), life 3.0 s, three points
# (head f(s), mid f(s - 0.5) from 0.5 s, tail f(s - 1) from 1 s) drawn as a 16-point ribbon along the quadratic Bezier (head, mid, tail) (CONFIRMED 2026-11-10), anim 0x22 frames. Ribbon writer 0x823d7ff0 (RE pass 7): quad i spans points i -> i + 1, vertices point +- w x n with
# n = (-d.y, d.x), w = 4.0 (half width: 8 px across); d = the unit segment direction at the two ends, inside = (d_in + d_out) x 0.5 (not renormalised); grid UVs kept:
# v = i / 16 (head v = 0), column 0 (u = 0) on the +n side; flip mode 2 (f = 1) swaps u.
class_name DeathFx extends Node2D

const ROW_STEP := 0.033367
const ROWS := 80
const SHIFT := 80.0
const WISP_LIFE := 3.0
const WISP_W := 4.0
const WISPS := 16

var sf: SpriteFrames = null
var dis_active := false
var dis_t := 0.0
var dis_tex: Texture2D = null
var dis_off := Vector2.ZERO        # frame 7 origin offset (already mirrored)
var dis_mirror := false            # f = 1: the frame image is drawn mirrored
var wisp_flip := false             # f = 1: wisp parts in flip mode 2 (u swapped)
var wisps: Array = []              # {start, base, side, angle, clock}
var ribbon: DeathPart = null
var clock := 0.0
var wisp_layer := Node2D.new()     # wisp parts #11..26: depth 25001 (Init 0x822bb094), behind the dissolving frame part (25003)

func setup(frames: SpriteFrames, mat: Material) -> void:
	sf = frames
	material = mat
	z_index = 3
	ribbon = DeathPart.make(sf, mat, 1.0, 0)
	ribbon.visible = false
	add_child(ribbon)
	wisp_layer.material = mat
	wisp_layer.z_index = -2
	wisp_layer.draw.connect(_draw_wisps)
	add_child(wisp_layer)
	ribbon.play_anim(0x22, true, true)

func start_dissolve(tex: Texture2D, off: Vector2, mirrored := false) -> void:
	dis_tex = tex
	dis_off = off
	dis_mirror = mirrored
	dis_t = 0.0
	dis_active = true

func add_wisp(base: Vector2, side: float, angle: float) -> bool:
	if wisps.size() >= WISPS:
		return false
	wisps.append({"start": clock, "base": base, "side": side, "angle": angle})
	return true

func _f(w: Dictionary, u: float) -> Vector2:
	var p := Vector2(-16.0 * w.side * sin(PI * u), -192.0 * (1.0 - cos(PI * 0.5 * u / 3.0)))
	return w.base + p.rotated(w.angle)

func wisp_points(w: Dictionary) -> Array:
	var s: float = clock - w.start
	var head := _f(w, s)
	var mid := _f(w, s - 0.5) if s >= 0.5 else head
	var tail := _f(w, s - 1.0) if s >= 1.0 else mid
	return [head, mid, tail]   # 0x822c42f4: 0x825c1e60(u, out, head, mid, tail) (listing 2026-11-10: r4 = base + head offset +0x28, r5 = mid +0x3c, r6 = tail +0x14); point 0 = head, 16 = tail = the part position

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	clock += dt
	if dis_active:
		dis_t += dt
	var i := wisps.size() - 1
	while i >= 0:
		if clock - wisps[i].start > WISP_LIFE:
			wisps.remove_at(i)
		i -= 1
	queue_redraw()
	wisp_layer.queue_redraw()

func _draw() -> void:
	if dis_active and dis_tex != null:
		var w := float(dis_tex.get_width())
		for i in mini(ROWS, dis_tex.get_height()):
			var a := clampf(dis_t - float(i) * ROW_STEP, 0.0, 1.0)
			if a >= 1.0:
				continue
			var sh := (SHIFT if i % 2 == 0 else -SHIFT) * (1.0 - cos(PI * 0.5 * a))
			var x0 := dis_off.x + sh
			if dis_mirror:   # mirror the row about its own rect, then the shift (already in x0)
				draw_set_transform(Vector2(2.0 * x0 + w, 0.0), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect_region(dis_tex, Rect2(Vector2(x0, dis_off.y + float(i)), Vector2(w, 1.0)), Rect2(0, i, w, 1), Color(1, 1, 1, 1.0 - a))
			if dis_mirror:
				draw_set_transform(Vector2.ZERO)

func _draw_wisps() -> void:
	if ribbon == null:
		return
	var tex: Texture2D = ribbon.sprite_frames.get_frame_texture(ribbon.animation, ribbon.frame)
	if tex == null:
		return
	for wi in wisps:
		var s: float = clock - wi.start
		var al := clampf(sin(PI * s / WISP_LIFE), 0.0, 1.0)
		var pts: Array = wisp_points(wi)
		var off := ribbon_offsets(ribbon_points(pts))
		var line: Array = off[0]
		var nrm: Array = off[1]
		var up := 1.0 if wisp_flip else 0.0   # u of the +n side
		for k in 16:
			var v0 := float(k) / 16.0
			var v1 := float(k + 1) / 16.0
			var c := Color(1, 1, 1, al)   # a plain 4-vertex quad (two triangles), no triangulation: zero-length or bent segments draw as the exe's vertex quads do
			wisp_layer.draw_primitive(PackedVector2Array([line[k] + nrm[k], line[k] - nrm[k], line[k + 1] - nrm[k + 1], line[k + 1] + nrm[k + 1]]), PackedColorArray([c, c, c, c]),
				PackedVector2Array([Vector2(up, v0), Vector2(1.0 - up, v0), Vector2(1.0 - up, v1), Vector2(up, v1)]), tex)

## The 17 ribbon points: 0x825c1e60 Bezier of (head, mid, tail) at u = i / 16 (point 0 = head, 16 = tail).
static func ribbon_points(pts: Array) -> Array:
	var out := []
	for k in 17:
		var u := float(k) / 16.0
		out.append((1.0 - u) * (1.0 - u) * pts[0] + 2.0 * u * (1.0 - u) * pts[1] + u * u * pts[2])
	return out

## 0x823d7ff0: per point the offset w x (-d.y, d.x); d = unit direction of the end segment at the ends, (d_in + d_out) x 0.5 inside (not renormalised); w = 4.
static func ribbon_offsets(line: Array) -> Array:
	var nrm := []
	var n := line.size()
	for k in n:
		var d := Vector2.ZERO
		if k == 0:
			d = (line[1] - line[0]).normalized()
		elif k == n - 1:
			d = (line[k] - line[k - 1]).normalized()
		else:
			d = ((line[k] - line[k - 1]).normalized() + (line[k + 1] - line[k]).normalized()) * 0.5
		nrm.append(Vector2(-d.y, d.x) * WISP_W)
	return [line, nrm]
