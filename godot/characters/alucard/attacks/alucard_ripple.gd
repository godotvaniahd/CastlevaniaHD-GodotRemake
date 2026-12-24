## The screen-capture ripple `0x82548090(pos, R, colour, reverse, loop, slices, rings)` (AL-R1 / AL-R2, docs/attacks/spell/summon-spirit.md; draw `0x82548a18`
## samples the captured screen "dchd_captured"). Summon Spirit: (30, 0xffffffff, 0, 0, 16, 15), Soul Steal: (96, 0x600000ff, 1, 1, 32, 32). Rings k = 1..rings sit at the
## base radius k x R / rings; a sine table of STEPS entries sin(i pi / STEPS) (reverse: negative); every update the started rings advance one table step and sample at
## base + table x 6 px; one more ring starts every 0.2 / rings s, from the inside out (reverse: outside in); a ring that ran its table stops (loop: restarts); when every
## ring is done the ripple is removed. The ripple is a radial warp: `slices` only tessellates the mesh and is not used. Not seen in play.
class_name AlucardRipple extends Node2D

const WAVE := 0.2            # s: a ring's table = int(0.2 s x frame rate) steps; the start spacing is WAVE / rings
const STEPS := 12            # int(0.2 x 60)
const AMP := 6.0             # 0x821bd5bc
const MAX_RINGS := 40
const SHADER := preload("res://characters/alucard/attacks/alucard_ripple.gdshader")

var radius := 30.0
var tint := Color.WHITE
var reverse := false
var loop := false
var rings := 15
var dead := false
var _t := 0.0                # time since the start (ring starts)
var _steps_done: Array = []  # per ring: table steps advanced, -1 = not started, STEPS = ran out
var _next := 0               # next ring index (in start order) to start
var _start_acc := 0.0
var _mat := ShaderMaterial.new()
var _rect := ColorRect.new()

## `rgba` = the exe colour word, packed RGBA (R bits 24..31, G 16..23, B 8..15, alpha in the low byte; CONFIRMED 2026-11-27, `0x82548a18`).
func setup_ripple(pos: Vector2, r: float, rgba: int, rev: bool, looped: bool, ring_count: int) -> void:
	position = pos
	radius = r
	tint = Color8((rgba >> 24) & 0xff, (rgba >> 16) & 0xff, (rgba >> 8) & 0xff, rgba & 0xff)
	reverse = rev
	loop = looped
	rings = clampi(ring_count, 1, MAX_RINGS)
	_steps_done.resize(rings)
	_steps_done.fill(-1)
	_next = 0
	_start_acc = 0.0
	_start_ring()   # the first ring starts at once

func _ready() -> void:
	z_index = DrawOrder.layer_depth(3, 9868.928)   # layer 3, depth about 9868.9 (CONFIRMED 2026-11-27): behind the enemies and the players
	_mat.shader = SHADER
	_mat.set_shader_parameter("rings", rings)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("tint", tint)
	var hs := radius + AMP + 2.0
	_mat.set_shader_parameter("half_size", hs)
	_rect.material = _mat
	_rect.size = Vector2(hs, hs) * 2.0
	_rect.position = -Vector2(hs, hs)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_apply()

## Ring index of the n-th ring to start (inside out; reverse: outside in).
func _ring_of(n: int) -> int:
	return rings - 1 - n if reverse else n

func _start_ring() -> void:
	if _next < rings:
		_steps_done[_ring_of(_next)] = 0
		_next += 1

## Bump of every ring in px (ring index 0 = base radius R / rings): table[step] x 6, negative when reversed, base + bump floored at 0.
func bumps() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(MAX_RINGS)
	for i in rings:
		var s: int = _steps_done[i]
		var v := 0.0
		if s >= 0 and s < STEPS:
			v = sin(float(s) * PI / float(STEPS)) * AMP * (-1.0 if reverse else 1.0)
		var base := float(i + 1) * radius / float(rings)
		out[i] = maxf(base + v, 0.0) - base
	return out

func step(dt: float) -> void:
	if dead:
		return
	for i in rings:   # started rings advance one table step per update
		var s: int = _steps_done[i]
		if s >= 0 and s < STEPS:
			_steps_done[i] = s + 1
			if s + 1 >= STEPS and loop:
				_steps_done[i] = 0   # restarts
	_start_acc += dt
	var gap := WAVE / float(rings)
	while _start_acc >= gap and _next < rings:
		_start_acc -= gap
		_start_ring()
	if not loop and _next >= rings and _all_done():
		dead = true
		queue_free()
		return
	_apply()

func _all_done() -> bool:
	for s in _steps_done:
		if s < STEPS:
			return false
	return true

func stop() -> void:   # the owner lets go of a looping ripple
	loop = false

func _apply() -> void:
	_mat.set_shader_parameter("bump", bumps())

func _process(_dt: float) -> void:
	StageCapture.request(self)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
