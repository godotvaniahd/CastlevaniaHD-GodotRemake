# "GUARD" text of a blocked hit: p_com00 text object 0x8222d7b8 (0x74 B, vtable 0x821e0af0, update 0x8222d910; CONFIRMED values, docs/EFFECTS.md).
# Frame = table {0x213, 0x219, 0x21f, ...}[type] + language offset (DAT_82931b84: 0 -> +0 guard_j, 1 -> +1 gurad_e, ...): type 0 in English = frame 532; type t = 531 + 6 t + 1
# (guard 532, resist 538, poison 544, curse 550, stone 556); the ailment apply spawns type 2 + i (docs/PLAYER_AILMENTS.md section 2). Types 5..9 = STR, INT, CON, MND, LCK of a food (0x82454070).
# Update, t = age: rise r = 16 t (t < 0.2), 3.2 + 8 (t - 0.2) (< 0.4), 4.8 + 2 (t - 0.4) (< 0.5), else 5 + 0.5 (t - 0.5); +0x70 = r x -8 (INFERRED: the
# y offset of the draw); y scale min(1, 5 t); alpha 255 until 0.8 s, then (t - 1) x -5 clamped 0..1; removed at t >= 1. Runs and frees itself.
class_name GuardText extends Sprite2D

const DIR := "res://assets/fx/common/com00"
const FRAME := 532
const FRAMES := [532, 538, 544, 550, 556, 562, 580, 574, 568, 586, 592]   # table of 0x8222d7b8 + 1 (English); 10 = the "300" of a skeleton's death
var t := 0.0
var base := Vector2.ZERO
var frame_no := FRAME
static var _frames: Array = []
static var _mat: ShaderMaterial = null

static func frame_of(type: int) -> int:
	return FRAMES[type]

static func spawn(parent: Node, at: Vector2, type := 0) -> GuardText:
	if parent == null or not FileAccess.file_exists(DIR + "/object.json"):
		return null
	if _frames.is_empty():
		_frames = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")).frames
		_mat = OpdLoader.make_material(DIR)
	var f: Dictionary = _frames[frame_of(type)]
	var g := GuardText.new()
	g.frame_no = frame_of(type)
	g.texture = load(DIR + "/" + f.png)
	g.material = _mat
	g.centered = false
	g.offset = Vector2(f.ox, f.oy)
	g.base = at
	g.position = at
	g.z_index = DrawOrder.EFFECT
	parent.add_child(g)
	g._apply()
	return g

static func rise(age: float) -> float:
	if age < 0.2:
		return age * 16.0
	if age < 0.4:
		return (age - 0.2) * 8.0 + 3.2
	if age < 0.5:
		return (age - 0.4) * 2.0 + 4.8
	return (age - 0.5) * 0.5 + 5.0

func _apply() -> void:
	position = base + Vector2(0, rise(t) * -8.0)
	scale = Vector2(1.0, clampf(t * 5.0, 0.0, 1.0))
	modulate.a = 1.0 if t < 0.8 else clampf((t - 1.0) * -5.0, 0.0, 1.0)

func _physics_process(dt: float) -> void:
	t += dt
	if t >= 1.0:
		queue_free()
		return
	_apply()
