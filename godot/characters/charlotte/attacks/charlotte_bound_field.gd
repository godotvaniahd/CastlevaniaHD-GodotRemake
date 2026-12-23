## Bound Spells field look (host object vtable 0x821e94c8, update 0x82466ae8, draw 0x82466e68; bound-spells.md "Exe read 2026-11-19", CONFIRMED): p_tpfb frames 0..3
## (four 24 x 56 oval rings) stacked, additive, at the host point + posture offset. Phase 1 grow 0.15 s, 2 hold, 3 fade 0.15 s after the state ends (then freed).
## A = sin(pi/2 grow / fs) x (1 - cos(pi/2 (1 - fade / fs))); S = (1 + 0.35 (1 - cos(pi/2 pulse / 0.3))) x (1 + 0.5 sin(pi/2 fade / fs)); three expanding rings
## (scale 0.5 -> 1.3, alpha 255 sin(pi t / 0.3) x A) and the steady oval (scale S, alpha 255 A). An absorb sets the pulse timer to 0.3 s.
## Also the absorb letters (effect 0x824671b8): 6 p_tpfb letters (frames 4..19) burst into a ring and are pulled into the oval (inner class Letter).
class_name CharlotteBoundField extends Node2D

const DIR := "res://assets/players/tpfb"
const FS := 0.15
const CYCLE := 0.3
const LETTER_COUNT := 6
const LETTER_GAP := 0.02
static var _frames: Array = []
static var _tex: Dictionary = {}
static var _mat: ShaderMaterial = null

const NET_SKIP := ["skill"]   # online replica (NetVisuals): not read by _draw
var skill: CharlotteBound
var player: Player
var phase := 1
var grow := 0.0
var fade := 0.0
var cycle := 0.0
var pulse := 0.0
var dir := 1.0

static func _load() -> void:
	if not _frames.is_empty() or not FileAccess.file_exists(DIR + "/object.json"):
		return
	_frames = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")).frames
	_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)

static func tex(i: int) -> Texture2D:
	_load()
	if not _tex.has(i):
		_tex[i] = load(DIR + "/" + _frames[i].png) if i < _frames.size() and _frames[i].png != null else null
	return _tex[i]

## Spawns the field for a Bound Spells start; the skill stays the owner (it reads phase / absorbs).
static func spawn(sk: CharlotteBound, p: Player) -> CharlotteBoundField:
	_load()
	if p.get_parent() == null or _frames.is_empty():
		return null
	var f := CharlotteBoundField.new()
	f.skill = sk
	f.player = p
	f.material = _mat
	f.z_index = p.z_index + 1
	p.get_parent().add_child(f)
	f._follow()
	return f

func centre() -> Vector2:   # P: host point + posture offset (no 8 px: that is the box only)
	return skill.oval_centre()

func _follow() -> void:
	dir = -1.0 if player.facing < 0 else 1.0
	position = centre()

func absorb_pulse() -> void:   # +0x30 > 0 -> pulse timer 0.3
	pulse = 0.3

func amount() -> float:   # A
	return sin(PI * 0.5 * clampf(grow / FS, 0.0, 1.0)) * (1.0 - cos(PI * 0.5 * (1.0 - clampf(fade / FS, 0.0, 1.0))))

func size_scale() -> float:   # S
	return (1.0 + 0.35 * (1.0 - cos(PI * 0.5 * clampf(pulse / CYCLE, 0.0, 1.0)))) * (1.0 + 0.5 * sin(PI * 0.5 * clampf(fade / FS, 0.0, 1.0)))

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if not is_instance_valid(player) or not is_instance_valid(skill) or not player.is_inside_tree():
		queue_free()
		return
	if phase != 3 and not skill.active:
		phase = 3
	match phase:
		1:
			grow += dt
			if grow >= FS:
				phase = 2
		3:
			fade += dt
			if fade >= FS:
				queue_free()
				return
	cycle += dt
	if cycle > CYCLE:
		cycle = 0.0
	pulse = maxf(pulse - dt, 0.0)
	_follow()
	queue_redraw()

func ring_scale(k: int) -> float:
	var t := 0.1 * k + cycle
	if t > CYCLE:
		t -= CYCLE
	return (0.8 * sin(PI * 0.5 * t / CYCLE) + 0.5) * size_scale()

func ring_alpha(k: int) -> float:
	var t := 0.1 * k + cycle
	if t > CYCLE:
		t -= CYCLE
	return sin(PI * t / CYCLE) * amount()

func _layer(scale_f: float, alpha: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(dir * scale_f, scale_f))
	for i in 4:
		var t := tex(i)
		if t == null:
			continue
		draw_texture_rect(t, Rect2(float(_frames[i].ox), float(_frames[i].oy), t.get_width(), t.get_height()), false, Color(1, 1, 1, clampf(alpha, 0.0, 1.0)))

func _draw() -> void:
	for k in 3:
		_layer(ring_scale(k), ring_alpha(k))
	_layer(size_scale(), amount())
	draw_set_transform(Vector2.ZERO)

## Absorb letters (effect 0x824671b8): a burst emitter, 6 objects, the first at once, then one per 0.02 s, all at the contact point.
static func spawn_letters(p: Player, sk: CharlotteBound, at: Vector2) -> Array:
	_load()
	var out: Array = []
	if p.get_parent() == null or _frames.is_empty():
		return out
	for k in LETTER_COUNT:
		var l := Letter.new()
		l.player = p
		l.skill = sk
		l.origin = at
		l.side = -1.0 if p.facing < 0 else 1.0
		l.delay = LETTER_GAP * k
		l.frame = 4 + randi() % 16
		l.angle = randf_range(0.0, TAU)
		l.material = _mat
		l.z_index = p.z_index + 1
		l.visible = false
		p.get_parent().add_child(l)
		out.append(l)
	return out

class Letter extends Node2D:
	const LIFE_0 := 0.1
	const RING := 50.0
	const PULL := 300.0
	var player: Player
	const NET_SKIP := ["skill"]
	var skill: CharlotteBound
	var origin := Vector2.ZERO
	var side := 1.0
	var delay := 0.0
	var frame := 4
	var angle := 0.0
	var age := 0.0
	var vel := Vector2.ZERO
	var arrived := false

	func _physics_process(dt: float) -> void:
		dt = minf(dt, Player.DT_MAX)
		if not is_instance_valid(player) or not is_instance_valid(skill) or not player.is_inside_tree():
			queue_free()
			return
		if delay > 0.0:
			delay -= dt
			position = origin
			return
		visible = true
		age += dt
		if age <= LIFE_0:
			var k := sin(age / LIFE_0)   # radians, as compiled (0.84 at the end)
			position = origin + Vector2(cos(angle) * RING * k + RING * side * k, sin(angle) * RING * k)
		else:
			var d := skill.oval_centre() - position
			if d.length() < 1.0 or vel.dot(d) < 0.0:
				arrived = true
				queue_free()
				return
			vel = d.normalized() * PULL * age
			position += vel * dt
		queue_redraw()

	func _draw() -> void:
		var t := CharlotteBoundField.tex(frame)
		if t != null:
			var f: Dictionary = CharlotteBoundField._frames[frame]
			draw_texture_rect(t, Rect2(float(f.ox), float(f.oy), t.get_width(), t.get_height()), false, Color(1, 1, 1, 128.0 / 255.0))
