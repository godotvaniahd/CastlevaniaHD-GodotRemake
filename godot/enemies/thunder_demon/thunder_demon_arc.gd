# Thunder Demon lightning arc (docs/enemies/thdm.md "Effects"): the effect object made by 0x82362b28 (ctor 0x82362e08, 0xb8 bytes, vtable 0x821e52e8,
# base effect 0x822334a8 with skill/ram/p_ram04.opd), CONFIRMED from the decompile of the ctor, the spawner, the update vt+0x0c 0x82363918, the
# rebuild 0x82363098, the node move 0x823637d8, the node angles 0x82363670, the draw vt+0x3c 0x82363a40 and the segment count 0x8235e890 (listing):
# - a polyline from `from` to `to`: n = max(2, int(|to - from| / 20 + 0.5) + 1) segments; the inner points sit on the line at i / n, pushed
#   sideways (perpendicular) by frand(-10, 10) (+0x70); rebuilt every 0.05 s (+0x9c) while alive;
# - every inner point drifts at 500 px/s (+0x74, set by the spawner) in a random direction (angle frand(-6 pi, 6 pi), velocity (sin a, cos a) x 500;
#   end points still) until the next rebuild;
# - each point after the first draws its segment toward the previous point: ram04 frame 14 + (rand % 5) (byte table 0x821d85e0 = 14..18, picked again
#   every update since +0xa4 = 1), rotated toward the previous point, x scale = length / 29 (0x821dfcf0), twice: a blue glow 0x8080ff, y scale
#   2 + 0.5 f, alpha (1 - f) x 153 (0x821dfe90), and the white core, y scale 1 + 0.5 f (+0x78 = 1, +0x7c = 1.5), alpha (1 - f) x 255, 0.001 in front;
# - alive 0.1 s (+0x98, spawner), then (+0x88 = 1) it fades for 0.2 s (+0x8c, spawner): f = t / 0.2, no more rebuilds or drift; then removed.
# Blend: the spawner's sprite +0x8c = 1 (effect +0x5b = 1 copies into it) = sprite blend mode 1 = additive (frame draw 0x823d1938 -> RB_BLENDCONTROL
# 0x82931b60 = 0x00010106, docs/EFFECTS.md "Blend modes"; CONFIRMED 2026-11-08).
class_name ThunderDemonArc extends Node2D

const DIR := "res://assets/fx/skill/ram/ram04"
const FRAMES := [14, 15, 16, 17, 18]   # 0x821d85e0
const SEG := 20.0                      # 0x820f8cdc (spawner -> 0x8235e890)
const JITTER := 10.0                   # +0x70 = 0x82103b00
const DRIFT := 500.0                   # +0x74 = 0x821cbb08 (spawner)
const REBUILD := 0.05                  # +0x9c = 0x821bfa40
const LIFE := 0.1                      # +0x98 = 0x821037d8 (spawner)
const FADE := 0.2                      # +0x8c = 0x82103d38 (spawner)
const SEG_LEN := 29.0                  # 1 / 0x821dfcf0
const GLOW := Color(128.0 / 255.0, 128.0 / 255.0, 1.0)   # 0x8080ffAA
const GLOW_A := 153.0                  # 0x821dfe90

static var _tex: Array = []
static var _offs: Array = []
static var _mat: Material = null

var from := Vector2.ZERO
var to := Vector2.ZERO
var pts: Array[Vector2] = []
var vels: Array[Vector2] = []
var frames: PackedInt32Array = PackedInt32Array()
var state := 0                         # +0xb4: 0 alive, 1 fading
var t := 0.0                           # +0x94
var acc := 0.0                         # +0xa0
var f := 0.0                           # +0x80 fade
var rng := RandomNumberGenerator.new()
# per-spawner parameters (defaults = the Thunder Demon's spawner; Dracula's Thor's Hammer sets its own, DRA3.md RE pass 6: 0x82568a80)
var seg := SEG               # segment step (0x8235e890)
var drift := DRIFT           # +0x74
var rebuild := true          # +0xa5: re-roll the inner points every 0.05 s
var repick := true           # +0xa4: pick the segment frames again every update
var life := LIFE             # +0x98
var fade := FADE             # +0x8c
var y78 := 1.0               # +0x78 / +0x7c (draw 0x82363a40): core y = lerp(y78, y7c, f), glow y = 2 y78 + (y7c - y78) f (defaults 1 / 1.5: 1 + 0.5 f / 2 + 0.5 f)
var y7c := 1.5

static func _load() -> void:
	if not _tex.is_empty():
		return
	var obj = JsonCache.read(DIR + "/object.json") if FileAccess.file_exists(DIR + "/object.json") else null
	for fr in FRAMES:
		if obj == null or fr >= obj.frames.size() or obj.frames[fr].png == null:
			_tex.append(null)
			_offs.append(Vector2.ZERO)
			continue
		var d: Dictionary = obj.frames[fr]
		_tex.append(OpdLoader.held(DIR + "/" + d.png))
		_offs.append(Vector2(float(d.ox) - float(d.get("px", 0)), float(d.oy) - float(d.get("py", 0))))
	_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)   # sprite +0x8c = 1 (spawner) = additive (0x823d1938, CONFIRMED 2026-11-08)
	if _mat == null:
		_mat = OpdLoader.blend_material(OpdLoader.BLEND_ADD)

static func make(p_from: Vector2, p_to: Vector2, seed_from: RandomNumberGenerator = null) -> ThunderDemonArc:
	_load()
	var a := ThunderDemonArc.new()
	a.from = p_from
	a.to = p_to
	if seed_from != null:
		a.rng.seed = seed_from.randi()
	a.material = _mat
	a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	a._rebuild()   # vt+0x40 0x823638c8: the first build, random frames
	a._angles()
	return a

func segments() -> int:   # 0x8235e890
	return maxi(int((to - from).length() / seg + 0.5) + 1, 2)

func _rebuild() -> void:   # 0x82363098
	var n := segments()
	var d := to - from
	var side := Vector2(d.y, -d.x).normalized() if d != Vector2.ZERO else Vector2.ZERO
	var step := d / float(n)
	pts.clear()
	pts.append(from)
	for i in range(1, n):
		pts.append(from + step * float(i) + side * rng.randf_range(-JITTER, JITTER))
	pts.append(to)
	vels.clear()
	for i in pts.size():
		var a := rng.randf_range(TAU * -3.0, TAU * 3.0)   # 0x821bd5b0 = -3, 0x821be748 = 3
		vels.append(Vector2(sin(a), sin(a + PI / 2.0)) * drift)
	vels[0] = Vector2.ZERO
	vels[vels.size() - 1] = Vector2.ZERO

func _angles() -> void:   # 0x82363670 (the frame part; the angle and length are taken in _draw)
	frames.resize(pts.size())
	for i in pts.size():
		frames[i] = rng.randi() % 5

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:   # vt+0x0c 0x82363918
	if state == 0:
		acc += dt
		while rebuild and acc > REBUILD:
			acc -= REBUILD
			_rebuild()
		for i in pts.size():   # 0x823637d8
			pts[i] += vels[i] * dt
		if repick:
			_angles()
		t += dt
		if t > life:
			t = 0.0
			state = 1
	else:
		t += dt
		if t < fade:
			f = t / fade
		else:
			queue_free()
			return
	queue_redraw()

func _draw() -> void:   # vt+0x3c 0x82363a40
	for i in range(1, pts.size()):
		var fi := frames[i] if i < frames.size() else 0
		var tex: Texture2D = _tex[fi] if fi < _tex.size() else null
		if tex == null:
			continue
		var d := pts[i - 1] - pts[i]
		var sx := d.length() / SEG_LEN
		var ang := atan2(d.y, d.x)
		var o: Vector2 = _offs[fi]
		draw_set_transform(pts[i] - position, ang, Vector2(sx, 2.0 * y78 + (y7c - y78) * f))
		draw_texture(tex, o, Color(GLOW.r, GLOW.g, GLOW.b, float(int((1.0 - f) * GLOW_A)) / 255.0))
		draw_set_transform(pts[i] - position, ang, Vector2(sx, y78 + (y7c - y78) * f))
		draw_texture(tex, o, Color(1, 1, 1, float(int((1.0 - f) * 255.0)) / 255.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
