class_name StatusLook extends Node2D
## The status look 0x8222c8f8 (ctor, update 0x8222cbe8, draw 0x8222d398; docs/PLAYER_AILMENTS.md 6, docs/ENEMY_AI.md "Ailment looks"): the owner's own picture drawn twice over
## it in a flat colour (sprite +0x5c = 3 dchd_opd_constcolor, +0x8c = 1 additive) whose strength runs round the four corners.
## Colour 0x821de410 + 3 x type. Life L (+0x78): fade-in 0.2 L, hold, fade-out from 0.8 L, then the object ends. PlayerStatusLook / EnemyStatusLook give the picture.
const COLOURS := {0: Color(0, 1, 0), 1: Color(1, 0, 1), 2: Color(1, 1, 0), 3: Color(0, 0, 1)}   # heal, poison, curse, MP
const FLAT := preload("res://formats/palette_sprite_constcolor.gdshader")
const ALPHA_HI := 192.0 / 255.0           # corner alpha 192 f
const ALPHA_LO := 16.0 / 255.0            # 16 f
const RATE0 := 0.1                        # +0x7c start; each corner step is 0.25 x +0x7c
const RATE_GROW := 0.3                    # +0x7c grows by 0.3 / s once t >= 0.5 L
const DRAWS := 2                          # 0x8222d398 submits the copy twice

var type := 1                             # +0x74
var life := 1.5                           # +0x78
var t := 0.0                              # +0x40
var f := 0.0                              # +0x50: fade factor 0..1
var corner := 0                           # +0x68: the bright corner k (0 top left, 1 bottom left, 2 bottom right, 3 top right)
var step_t := 0.0                         # +0x44
var rate := RATE0                         # +0x7c

## A new cause while the object lives (+0x74 = type, +0x48 = 1): the clock starts again, the fade-in goes on from the present strength; the life stays.
func restart(new_type: int) -> void:
	type = new_type
	t = 0.0

func flat_material(src: Material) -> Material:
	var from := src as ShaderMaterial
	if from == null:   # a picture without a palette (tests)
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		return m
	var mat := ShaderMaterial.new()
	mat.shader = FLAT
	for k: StringName in [&"palette", &"palette_offset", &"shift_all"]:
		var v: Variant = from.get_shader_parameter(k)
		if v != null:
			mat.set_shader_parameter(k, v)
	return mat

## One update. False once the life is over.
func step(dt: float) -> bool:
	t += dt
	if t >= life:
		return false
	if t < 0.2 * life:
		f = maxf(f, t / (0.2 * life))
	elif t < 0.8 * life:
		f = 1.0
	else:
		f = (life - t) / (0.2 * life)
	if t >= 0.5 * life:
		rate += RATE_GROW * dt
	step_t += dt
	var span := 0.25 * rate
	if step_t >= span:
		step_t -= span
		corner = (corner + 1) % 4
	return true

## Corner alphas (0x8223c638 = lerp(first, second, u)): the bright corner hands over from k to k + 1 during a step: k 192 -> 16, k + 1 16 -> 192, k + 2 0 -> 16, k + 3 16 -> 0.
func corner_alphas() -> Array:
	var u := clampf(step_t / (0.25 * rate), 0.0, 1.0)
	var a := [0.0, 0.0, 0.0, 0.0]
	a[corner % 4] = lerpf(ALPHA_HI, ALPHA_LO, u) * f
	a[(corner + 1) % 4] = lerpf(ALPHA_LO, ALPHA_HI, u) * f
	a[(corner + 2) % 4] = lerpf(0.0, ALPHA_LO, u) * f
	a[(corner + 3) % 4] = lerpf(ALPHA_LO, 0.0, u) * f
	return a

## The copy of `tex` at `o` in the present draw transform. Vertex order of the sprite quad 0x823d2648: top left, bottom left, bottom right, top right; a mirrored
## picture mirrors the UVs, the corners stay.
func draw_copy(tex: Texture2D, o: Vector2, flip_h: bool) -> void:
	var sz := tex.get_size()
	var pts := PackedVector2Array([o, o + Vector2(0, sz.y), o + sz, o + Vector2(sz.x, 0)])
	var l := 1.0 if flip_h else 0.0
	var uv := PackedVector2Array([Vector2(l, 0), Vector2(l, 1), Vector2(1.0 - l, 1), Vector2(1.0 - l, 0)])
	var base: Color = COLOURS.get(type, Color.WHITE)
	var cols := PackedColorArray()
	for a: float in corner_alphas():
		cols.append(Color(base, a))
	for i in DRAWS:
		draw_polygon(pts, cols, uv, tex)
