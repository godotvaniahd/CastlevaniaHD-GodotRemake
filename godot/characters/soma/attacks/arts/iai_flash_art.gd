## Weapon art row 5, Kotetsu / Katana iai flash (docs/attacks/art/weapon-art-05-iai.md, ctor 0x82569c58, update 0x8256a0b0, box 0x8256a2e0): a flat slash line that grows in 0.15 s:
## k = clamp(6.667 t, 0, 1), half-height 3 cos(pi k), width 112 k; one box x [x, x + w f], y [y - h, y + h]. Position = body middle + (-16 f, -24), follows the owner.
## Draw 0x8256a4d0 (read 2026-11-22, AT-P1-1): triangle fan, centre 0xddddffff, rim 0x00009955, additive, layer 3 (see _draw).
class_name IaiFlashArt extends AlucardCastObject

const LIFE_T := 0.15
const WIDTH := 112.0
var width := 0.0
var half_h := 3.0

func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(-16.0 * (-1 if facing < 0 else 1), -24.0))
	life = LIFE_T + 0.0001
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, behind the layer-5 effects

func _update(dt: float) -> void:
	_follow()
	var k := clampf(age / LIFE_T, 0.0, 1.0)
	width = WIDTH if age >= LIFE_T else WIDTH * k
	half_h = 3.0 * cos(PI * k)
	queue_redraw()

func hit_rects() -> Array:
	if dead:
		return []
	var h := absf(half_h)
	var x1 := position.x + width * dir
	return [Rect2(minf(position.x, x1), position.y - h, absf(x1 - position.x), maxf(h * 2.0, 1.0))]

const CORE := Color8(221, 221, 255, 255)   # 0xddddffff, fan centre (RGBA, alpha low byte; weapon-art-05-iai.md "Draw")
const RIM := Color8(0, 0, 153, 85)         # 0x00009955, the 31 rim vertices
var _fan_pts := PackedVector2Array()
var _fan_cols := PackedColorArray()

## Triangle fan of 0x8256a4d0: centre (f w / 2, 0), rim i = (f w / 2 + (w / 2)(-sin a), h cos a), a = i 2 pi / 30 (i = 0..29) and (f w / 2, h) again; 32 vertices.
func fan_vertices(w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cx := float(dir) * w * 0.5
	pts.append(Vector2(cx, 0.0))
	for i in 30:
		var a := float(i) * TAU / 30.0
		pts.append(Vector2(cx + float(dir) * (w * 0.5) * cos(a), h * sin(a)))
	pts.append(Vector2(cx + float(dir) * w * 0.5, 0.0))
	return pts

func _draw() -> void:
	if width <= 0.5:
		return
	_fan_pts = fan_vertices(width, half_h)
	_fan_cols = PackedColorArray([CORE])
	for i in _fan_pts.size() - 1:
		_fan_cols.append(RIM)
	# position snapped to whole pixels (translation = int(position)): draw offset by the fraction
	var snap := Vector2(floorf(global_position.x), floorf(global_position.y)) - global_position
	draw_set_transform(snap, 0.0, Vector2.ONE)
	# a triangle fan as triangles (centre, rim i, rim i + 1): colours interpolate per vertex
	for i in range(1, _fan_pts.size() - 1):
		draw_polygon(PackedVector2Array([_fan_pts[0], _fan_pts[i], _fan_pts[i + 1]]), PackedColorArray([CORE, RIM, RIM]))
