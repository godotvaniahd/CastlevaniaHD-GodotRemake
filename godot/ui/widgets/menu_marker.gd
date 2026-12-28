# Menu arrow marker (exe 0x823db828 one / 0x823db980 pair, update 0x823db8e0, draw 0x823dbae8; docs/menus/shared-widgets.md section 3, CONFIRMED).
# Art = ui_obj00 anims by byte table 0x821d47b8[kind x 2 + animated]: kind 0 up (anim 13 static / 14 bobbing), 1 down (15 / 16), 2 left (9 / 10), 3 right (11 / 12).
# The bobbing anims move 3 px a step (4 ticks each, 24 ticks a cycle). Pulse (0x823db8e0): while the timer > 0 the palette row = 2 when floor(14 t) is even, else 0,
# then t -= dt; pages set t = 0.5 on a move in that direction. The node's position is the marker's top-left (own size in the 1080-line menu space = x 2/3 here, white, unflipped); hidden when `enabled` is off.
class_name MenuMarker extends Node2D

const DIR := "res://assets/ui/opd_menu/ui_obj00"
const UP := 0
const DOWN := 1
const LEFT := 2
const RIGHT := 3
const ANIMS := [13, 14, 15, 16, 9, 10, 11, 12]   # kind x 2 + animated -> ui_obj00 anim index
const PULSE_TIME := 0.5
static var _frames: SpriteFrames = null
static var _mat: ShaderMaterial = null

var kind := UP
var animated := true
var enabled := true : set = set_enabled
var pulse_t := 0.0
var row := 0                   # current palette row (0 or 2)
var sprite := AnimatedSprite2D.new()

static func available() -> bool:
	return FileAccess.file_exists(DIR + "/object.json")

static func anim_id(p_kind: int, p_animated: bool) -> int:
	return ANIMS[p_kind * 2 + (1 if p_animated else 0)]

static func row_at(t: float) -> int:
	return 2 if t > 0.0 and int(floor(14.0 * t)) % 2 == 0 else 0

static func make(p_kind: int, at: Vector2, parent: Node, p_animated := true) -> MenuMarker:
	var m := MenuMarker.new()
	m.kind = p_kind
	m.animated = p_animated
	m.position = at
	parent.add_child(m)
	return m

# the up + down pair (0x823db980(dst, 1)); `left_right` = the left + right pair (0x823db980(dst, 0))
static func pair(at_first: Vector2, at_second: Vector2, parent: Node, left_right := false, p_animated := true) -> Array:
	var k := LEFT if left_right else UP
	return [make(k, at_first, parent, p_animated), make(k + 1, at_second, parent, p_animated)]

func _ready() -> void:
	if not available():
		return
	if _frames == null:
		_frames = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR)
	sprite.sprite_frames = _frames
	sprite.material = _mat.duplicate()
	sprite.centered = false
	sprite.scale = MenuList.OPD_SCALE
	sprite.frame_changed.connect(_offset)
	add_child(sprite)
	OpdLoader.exact_loop(_frames, "a%03d" % anim_id(kind, animated))
	sprite.play("a%03d" % anim_id(kind, animated))
	sprite.visible = enabled

func set_enabled(v: bool) -> void:
	enabled = v
	if sprite != null:
		sprite.visible = v

func _offset() -> void:
	var offs: Array = _frames.get_meta("offsets")[sprite.animation]
	sprite.offset = offs[mini(sprite.frame, offs.size() - 1)]

func pulse(t := PULSE_TIME) -> void:
	pulse_t = t

# the exe's per-frame update (0x823db8e0)
func step(dt: float) -> void:
	row = row_at(pulse_t)
	if pulse_t > 0.0:
		pulse_t = maxf(pulse_t - dt, 0.0)
	if sprite.material is ShaderMaterial:
		(sprite.material as ShaderMaterial).set_shader_parameter("palette_offset", row)

func _process(dt: float) -> void:
	step(dt)
