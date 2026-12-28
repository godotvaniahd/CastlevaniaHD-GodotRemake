## Weapon art row 1, Gungner spear thrust and ground beam (docs/attacks/art/weapon-art-01-gungner.md, ctor 0x82561ba8, update 0x825621e8, boxes 0x825633a0): p_wp68 anim 1 (the thrusting
## spear, its own frame boxes) for 0.29 s; then a horizontal beam from (x, y - 31) runs forward to the first wall tile or enemy body (8 px probe steps, up to 10000 px) until 0.6 s.
## Beam length L = max(0, |end - x| - 68 + 2), the smaller of the last two updates' values; box x from x + 68 f - 20 f to x + 68 f + (L + 4) f, y - 31 +- 10. SE 0x1e at 0.2 s, 0xcf at 0.29 s.
## Beam draw (0x82562e78, CONFIRMED pass 8, SO-P8-4): from 0.29 s the spear is clipped at x = 68 and the spear's CURRENT frame picture is drawn additive in front of it as slices: a
## fade quad (x 48..68, frame-x 149..169, alpha 0 -> 0xbb), 94 px tiles (frame-x 75..169) and a remainder; p_com00 anim 0xf sparks at the end. Follows the owner.
class_name GungnerArt extends AlucardCastObject

const THRUST := 0.29
const LIFE_END := 0.6
const BEAM_Y := -31.0
const PROBE := 8.0
const MAX_REACH := 10000.0
const LAST_SE_1 := 0.2

var terrain: StageHit = null
var enemies_of: Callable = Callable()   # () -> Array of enemies (hurt boxes) for the beam end
var length := 0.0
var _len_prev := 0.0   # +0x188 / +0x18c: the lengths of the last two updates, both 0 at the start
var _se1 := false
var _se2 := false
const NET_SKIP := ["part", "spark", "spark_b"]   # online replica (NetVisuals): it needs only the step of its own part
var net_step: int:
	get:
		return part.step
	set(v):
		part.step = v
var part := WeaponArtPart.new()
var spark := WeaponArtPart.new()     # part 1: always mirrored (flip 2)
var spark_b := WeaponArtPart.new()   # part 2: never mirrored
var beam_on := false
var _tex_png := ""             # the spear frame texture is loaded here (update), never inside a draw callback
var _tex: Texture2D = null
var beam_rect := Rect2()
var _end_flag := false   # host removal flag (+0x16d): the object ends at the end of its next update

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point)

func _ready() -> void:
	part.play(self, WeaponArtPart.WP, "wp68", 1, dir)
	_make_layers()
	for sp: WeaponArtPart in [spark, spark_b]:   # 0x82561f68: both turned by the angle -f x pi/2 (counter-clockwise), whatever the facing; the start 0x8225cec0 gives part 1 a random clock (0..1 s)
		sp.blend = OpdLoader.BLEND_ADD   # vt+0xb8(1)
		sp.play(self, WeaponArtPart.COM, "com00", 0xf, -1 if sp == spark else 1, true)
		sp.set_visible(false)
		if sp.pivot != null:
			sp.pivot.rotation = dir * PI / 2.0
	spark.advance(randf())

func _beam_origin() -> Vector2:
	return position + Vector2(0.0, BEAM_Y)

## Distance to the face of the first blocking cell along the beam (0x825626d0, every 8 px from the origin, up to MAX_REACH): any floor or wall bit counts, so a jump-through floor
## stops it too (half cells do not), and room objects.
func _wall_distance(o: Vector2) -> float:
	if terrain == null:
		return MAX_REACH
	var d := 0.0
	var y := int(o.y + 0.5)
	while d < MAX_REACH:
		var x := int(o.x + d * dir)
		var t := terrain.tile_px(x, y)
		if ((t & 0xc4) != 0 or (t & 0x20) == 0) and ((t & 3) != 0 or terrain.floor_ofs(x, y, false, true) != 0 or terrain.edge_r(x, y, true) != 0):
			var face := x + (terrain.edge_r(x, y, true) if dir > 0 else terrain.edge_l(x, y, true))
			return maxf((face - o.x) * dir, 0.0)
		d += PROBE
	return MAX_REACH

## Distance to the first enemy body (hurt box) crossing the beam line.
func _enemy_distance(o: Vector2) -> float:
	var best := MAX_REACH
	if not enemies_of.is_valid():
		return best
	for e in enemies_of.call():
		if not is_instance_valid(e) or e.removed or e.hp <= 0.0:
			continue
		var boxes: Array = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
		for b in boxes:
			if b is Rect2 and b.position.y <= o.y and b.end.y >= o.y:
				var d: float = (b.position.x - o.x) if dir > 0 else (o.x - b.end.x)
				if b.has_point(o):
					d = 0.0
				if d >= 0.0:
					best = minf(best, d)
	return best

func _update(dt: float) -> void:
	_follow()
	part.advance(dt)
	if not _se1 and age >= LAST_SE_1:
		_se1 = true
		Player.attack_se(self, 0x1e, position)
	if age >= THRUST:
		part.set_visible(false)
		if not _se2:
			_se2 = true
			Player.attack_se(self, 0xcf, position)
		beam_on = true
		_cache_tex()
		var o := _beam_origin()
		var end_d := minf(_wall_distance(o), _enemy_distance(o))
		var l := maxf(0.0, end_d - 68.0 + 2.0)
		length = minf(l, _len_prev)
		_len_prev = l
		var x0 := o.x + 68.0 * dir - 20.0 * dir
		var x1 := o.x + 68.0 * dir + (length + 4.0) * dir
		beam_rect = Rect2(minf(x0, x1), o.y - 10.0, absf(x1 - x0), 20.0)
		for sp: WeaponArtPart in [spark, spark_b]:
			sp.set_visible(true)
			if sp.pivot != null:
				sp.pivot.position = Vector2((68.0 + length) * dir, BEAM_Y)
				sp.advance(dt)
		_spear_layer.queue_redraw()
		_beam_layer.queue_redraw()
	if age >= LIFE_END or _end_flag:
		finish()

## Host removal (state 0x25 ended early: floor lost / state change; vt+0x5c sets +0x16d, the update `0x825621e8` ends with +0x17 = 1) and the blocked-state end (hurt, vt+0x58): freed at the end of the next update (SO-P5-3).
func host_remove() -> void:
	_end_flag = true

func host_blocked() -> void:
	_end_flag = true

func hit_rects() -> Array:
	if dead:
		return []
	if age < THRUST:
		var out := []
		for b in part.boxes:
			out.append(_world(b))
		return out
	return [beam_rect] if beam_on else []

func _world(b: Rect2) -> Rect2:
	var r := b
	if dir < 0:
		r = Rect2(-(b.position.x + b.size.x), b.position.y, b.size.x, b.size.y)
	return Rect2(position + r.position, r.size)

const CLIP_X := 68.0
const TILE := 94.0
const SLICE_U0 := 75.0
const SLICE_U1 := 169.0     # 0x8285a340: 94 + 75
const FADE_X0 := 48.0
const FADE_U0 := 149.0
const FADE_A := 0xbb

## The beam quads for a length L (frame-local px from the part point, u in frame-local px, vertex alpha bytes): the fade quad, n = int(L / 94) tiles, the remainder.
static func beam_quads(l: float) -> Array:
	var out: Array = [{"x0": FADE_X0, "x1": CLIP_X, "u0": FADE_U0, "u1": SLICE_U1, "a0": 0, "a1": FADE_A}]
	var n := int(l / TILE)
	for i in n:
		out.append({"x0": CLIP_X + TILE * i, "x1": CLIP_X + TILE * (i + 1), "u0": SLICE_U0, "u1": SLICE_U1, "a0": 255, "a1": 255})
	var r := l - TILE * float(n)
	if r > 0.0:
		out.append({"x0": CLIP_X + TILE * n, "x1": CLIP_X + TILE * n + r, "u0": SLICE_U0, "u1": SLICE_U0 + r, "a0": 255, "a1": 255})
	return out

class BeamLayer extends Node2D:
	var art: GungnerArt = null
	var additive := false
	func _draw() -> void:
		if art != null:
			art.draw_layer(self, additive)

var _spear_layer: BeamLayer = null
var _beam_layer: BeamLayer = null

func _make_layers() -> void:
	_spear_layer = BeamLayer.new()
	_spear_layer.art = self
	_spear_layer.z_index = DrawOrder.FRONT   # layer 5 (0x82561f68)
	_spear_layer.material = OpdLoader.make_material(WeaponArtPart.WP + "wp68")
	add_child(_spear_layer)
	_beam_layer = BeamLayer.new()
	_beam_layer.art = self
	_beam_layer.additive = true
	_beam_layer.z_index = DrawOrder.FRONT + 1   # one depth step above the spear
	_beam_layer.material = OpdLoader.make_material(WeaponArtPart.WP + "wp68", OpdLoader.BLEND_ADD)
	add_child(_beam_layer)

func _current_frame() -> Dictionary:
	var o := BelmontShot.opd("wp68", WeaponArtPart.WP)
	if o.is_empty() or part.steps.is_empty():
		return {}
	var fi := int(part.steps[part.step].frame)
	return o.frames[fi] if fi < o.frames.size() else {}

## One textured quad between frame-x x0..x1 (u0..u1, frame-local px from the frame origin), the frame's own y extent, vertex alpha a0 / a1; x mirrored for dir < 0.
func _quad(c: CanvasItem, tex: Texture2D, f: Dictionary, q: Dictionary) -> void:
	var ox := float(f.ox)
	var oy := float(f.oy)
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var d := float(dir)
	var xs := [float(q.x0) * d, float(q.x1) * d]
	var us := [(float(q.u0) - ox) / tw, (float(q.u1) - ox) / tw]
	var pts := PackedVector2Array([Vector2(xs[0], oy), Vector2(xs[1], oy), Vector2(xs[1], oy + th), Vector2(xs[0], oy + th)])
	var uvs := PackedVector2Array([Vector2(us[0], 0.0), Vector2(us[1], 0.0), Vector2(us[1], 1.0), Vector2(us[0], 1.0)])
	var c0 := Color(1, 1, 1, float(q.a0) / 255.0)
	var c1 := Color(1, 1, 1, float(q.a1) / 255.0)
	c.draw_polygon(pts, PackedColorArray([c0, c1, c1, c0]), uvs, tex)

func draw_layer(c: CanvasItem, additive: bool) -> void:
	if not beam_on:
		return
	var f := _current_frame()
	if f.is_empty() or f.get("png") == null:
		return
	var tex: Texture2D = _tex if _tex_png == str(f.png) else null   # _update loaded it (_cache_tex)
	if tex == null:
		return
	if not additive:   # the spear itself, clipped at x = 68
		var x1 := minf(CLIP_X, float(f.ox) + float(f.w))
		if x1 > float(f.ox):
			_quad(c, tex, f, {"x0": float(f.ox), "x1": x1, "u0": float(f.ox), "u1": x1, "a0": 255, "a1": 255})
		return
	if float(f.ox) + float(f.w) < SLICE_U1:
		return   # the frame ends before frame-x 169 (not the case for frames 8..10; the exe's addressing outside the frame is unread)
	for q in beam_quads(length):
		_quad(c, tex, f, q)

func _draw() -> void:
	pass

func _cache_tex() -> void:
	var f := _current_frame()
	if f.is_empty() or f.get("png") == null or _tex_png == str(f.png):
		return
	_tex_png = str(f.png)
	_tex = OpdLoader.held(WeaponArtPart.WP + "wp68/" + _tex_png)
