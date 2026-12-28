# Dracula form 1 shared assets and the warp masks (docs/enemies/x1dr00.md "Warp masks", built 2026-11-10 from the Opus spec; quads per pass 4, fix list item 1).
# Sprite set boss_x1dr00 baked with the frame pivot subtracted (offsets / boxes relative to the exe position P); extra textures warp_mask / hibashira / es10_01 in
# assets/fx/dracula (tools/rebuild_assets.mjs). Warp mask records (two R + two N, draw 0x82276548, quad helper 0x82276bd8): per update with the fade clocks c1 / c2 the quads
# rise from the feet to 304 px, spread +-32 px and fade. R_i: one quad per side from the mask point to (half-width, height) with es10_01, UV (1, 1) at the point, (1, 0) top
# inner, (0, 0) top outer, (0, 1) bottom outer, vertex alphas 0xff / 0x80 / 0x00 / 0x00, NORMAL alpha blend, layer FRONT. N_i: the same quad shape with es10_01 masked by warp_mask
# through a second UV set ((1, 0.5), (0.5 - s, 0.5), (0.5 - s, 1 for N_0 / 0 for N_1), (1, 1 / 0), s = the N scale); the decoded dchd_mask pixel shader
# = es10_01 x colour cut out where warp_mask's alpha is 0 (decoded, RE pass 5). N x lanes = 0 .. half-width (not scaled, RE pass 5).
class_name DraculaFx extends Node2D

const DIR1 := "res://assets/enemies/boss_x1dr00"
const DIR2 := "res://assets/enemies/boss_x1dr01"
const DIR3 := "res://assets/enemies/boss_dra3"
static var _sf1: SpriteFrames = null
static var _mat1: ShaderMaterial = null
static var _sf2: SpriteFrames = null
static var _mat2: ShaderMaterial = null
static var _sf3: SpriteFrames = null
static var _mat3: ShaderMaterial = null

static func frames1() -> SpriteFrames:
	if _sf1 == null:
		_sf1 = OpdLoader.load_object(DIR1, true)
		_sf1.set_meta("asset_dir", DIR1)
		_mat1 = OpdLoader.make_material(DIR1)
	return _sf1

static func mat1() -> ShaderMaterial:
	frames1()
	return _mat1

static func frames2() -> SpriteFrames:
	if _sf2 == null:
		_sf2 = OpdLoader.load_object(DIR2, true)
		_sf2.set_meta("asset_dir", DIR2)
		_mat2 = OpdLoader.make_material(DIR2)
	return _sf2

static func mat2() -> ShaderMaterial:
	frames2()
	return _mat2

static var _mat2a: ShaderMaterial = null

static func mat2_add() -> ShaderMaterial:   # boss_x1dr01 sprites drawn additively (cast fireball)
	frames2()
	if _mat2a == null:
		_mat2a = OpdLoader.make_material(DIR2, OpdLoader.BLEND_ADD)
	return _mat2a

static func frames3() -> SpriteFrames:
	if _sf3 == null:
		_sf3 = OpdLoader.load_object(DIR3, true)
		_sf3.set_meta("asset_dir", DIR3)
		_mat3 = OpdLoader.make_material(DIR3)
	return _sf3

static func mat3() -> ShaderMaterial:
	frames3()
	return _mat3

static var _tex := {}

static func tex(name: String) -> Texture2D:   # cached: a load() inside _draw of a texture not seen before drew white rectangles
	if not _tex.has(name):
		_tex[name] = OpdLoader.held("res://assets/fx/dracula/%s.png" % name) as Texture2D
	return _tex[name]

static func add_material() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m

# ---- warp masks (two R records, two N records)
var pt := Vector2.ZERO
var r_on := false
var n_on := false
var r_h := [0.0, 0.0]
var r_hw := [0.0, 0.0]
var r_a := [255.0, 128.0, 0.0, 0.0]       # vertex alpha bytes
var n_h := [0.0, 0.0]
var n_hw := [0.0, 0.0]
var n_a := [255.0, 128.0, 0.0, 0.0]
var n_scale := 0.5
var n_started := false
var shown := false

const MASK_SHADER := """
shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform float s = 0.5;
uniform float ve = 1.0;
void fragment() {
	float xf = 1.0 - UV.x;   // the first UV set is affine over the quad: recover the quad fractions, then the second UV set
	float t = 1.0 - UV.y;
	vec2 muv = vec2(1.0 - (0.5 + s) * t, 0.5 + (ve - 0.5) * xf);
	// dchd_mask decoded (x1dr00.md RE pass 5): es10_01 x vertex colour, cut out (alpha 0) where warp_mask's alpha is 0 (not multiplied in)
	if (texture(mask, muv).a <= 0.0) {
		COLOR.a = 0.0;
	}
}
"""
static var _mat1a: ShaderMaterial = null
static var _mat3a: ShaderMaterial = null

## The two morph frames have different palettes. Share the program but bind each frame's own palette.
static func const_material(source: ShaderMaterial) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = preload("res://formats/palette_sprite_constcolor.gdshader")
	result.set_shader_parameter("palette", source.get_shader_parameter("palette"))
	return result

static func mat1_add() -> ShaderMaterial:   # boss_x1dr00 additive (the form 1 morph grid)
	frames1()
	if _mat1a == null:
		_mat1a = OpdLoader.make_material(DIR1, OpdLoader.BLEND_ADD)
	return _mat1a

static func mat3_add() -> ShaderMaterial:   # boss_dra3 additive (form 2 morph part [2])
	frames3()
	if _mat3a == null:
		_mat3a = OpdLoader.make_material(DIR3, OpdLoader.BLEND_ADD)
	return _mat3a

static var _mask_shader: Shader = null
var bands: Array = []   # the two N_i quads (own material: the mask UV constant ve differs)

class MaskBand extends Node2D:
	var fx: DraculaFx = null
	var idx := 0
	func _ready() -> void:
		z_index = 0   # the layer of the ripple it belongs to (its parent, front)
		if DraculaFx._mask_shader == null:
			DraculaFx._mask_shader = Shader.new()
			DraculaFx._mask_shader.code = DraculaFx.MASK_SHADER
		var m := ShaderMaterial.new()
		m.shader = DraculaFx._mask_shader
		m.set_shader_parameter("mask", DraculaFx.tex("warp_mask"))
		m.set_shader_parameter("ve", 1.0 if idx == 0 else 0.0)
		material = m
	func _draw() -> void:
		if fx == null or not fx.shown or not fx.n_on:
			return
		(material as ShaderMaterial).set_shader_parameter("s", fx.n_scale)
		fx.draw_quad(self, fx.n_hw[idx], fx.n_h[idx], fx.n_a, 1.0, "es10_01")   # x lanes 0 .. half-width, not scaled (RE pass 5)

func _ready() -> void:
	z_index = DrawOrder.FRONT   # R_i: normal alpha blend (0x82931b4c), layer 5
	z_as_relative = false   # an absolute layer (the host's own z is not added)
	for i in 2:
		var b := MaskBand.new()
		b.fx = self
		b.idx = i
		add_child(b)
		bands.append(b)

func _rd() -> void:
	queue_redraw()
	for b in bands:
		b.queue_redraw()

func start(at: Vector2) -> void:
	pt = at
	r_on = true
	n_on = false
	n_started = false
	r_h = [0.0, 0.0]
	r_hw = [0.0, 0.0]
	n_h = [0.0, 0.0]
	n_hw = [0.0, 0.0]
	r_a = [255.0, 128.0, 0.0, 0.0]
	n_a = [255.0, 128.0, 0.0, 0.0]
	n_scale = 0.5
	shown = true
	_rd()

func stop() -> void:
	shown = false
	r_on = false
	n_on = false
	_rd()

# One Think update with the fade clocks; returns true on the update that resets c1 (the first with c2 >= 0.25).
func update(c1: float, c2: float, dt: float) -> bool:
	var reset := false
	if c2 < 0.25:
		var h := minf(1024.0 * c1, 304.0)
		r_h = [h, h]
		r_hw = [maxf(-32.0 * c1, -32.0), minf(32.0 * c1, 32.0)]
	elif not n_started:
		n_started = true
		n_on = true
		n_hw = [-32.0, 32.0]
		reset = true
	if c2 >= 0.25 and c2 < 0.75:
		for i in 2:
			r_a[i] = maxf(r_a[i] - 512.0 * dt, 0.0)
		var h := minf(512.0 * c1, 304.0)
		n_h = [h, h]
	if c2 >= 0.75:
		n_scale = maxf(n_scale - 2.0 * dt, 0.0)
	_rd()
	return reset

func fade(dt: float) -> void:   # the "masks fade" sub-steps: N colour alphas fall by 512 / s
	for i in 2:
		n_a[i] = maxf(n_a[i] - 512.0 * dt, 0.0)
		r_a[i] = maxf(r_a[i] - 512.0 * dt, 0.0)
	_rd()

func done() -> bool:   # a mask is done when its first colour alpha is 0
	return not shown or ((not n_on or n_a[0] <= 0.0) and r_a[0] <= 0.0)

# One mask quad (0x82276bd8): point -> top inner -> top outer -> bottom outer, y up from the mask point; vertex alpha bytes a[0..3]. Returns {pts, uvs, cols}.
func quad_data(hw: float, h: float, a: Array, sc: float) -> Dictionary:
	var x1 := hw * sc
	var cols := PackedColorArray()
	for i in 4:
		cols.append(Color(1, 1, 1, a[i] / 255.0))
	return {"pts": PackedVector2Array([pt, pt + Vector2(0.0, -h), pt + Vector2(x1, -h), pt + Vector2(x1, 0.0)]),
		"uvs": PackedVector2Array([Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1)]), "cols": cols}

func draw_quad(ci: CanvasItem, hw: float, h: float, a: Array, sc: float, texname: String) -> void:
	var t := tex(texname)
	if t == null or h <= 0.5 or absf(hw) <= 0.5:
		return
	var q := quad_data(hw, h, a, sc)
	ci.draw_set_transform(-position - ((get_parent() as Node2D).position if get_parent() is Node2D else Vector2.ZERO), 0.0, Vector2.ONE)   # the points are stage coordinates; this node is a child of the form (bands: children of this node, position 0)
	ci.draw_polygon(q.pts, q.cols, q.uvs, t)

func _draw() -> void:
	if not shown or not r_on:
		return
	for i in 2:
		draw_quad(self, r_hw[i], r_h[i], r_a, 1.0, "es10_01")
