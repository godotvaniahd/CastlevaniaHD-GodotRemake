## Cast object of weapon row 0x4c (Nunchakus): a short-lived sprite (0.65 s) that follows the owner and hits with the boxes of its animation.
## Facts and addresses: ATTACK_AND_CANDLES.md 3b and "Code notes: WeaponNunchaku".
class_name WeaponNunchaku extends Node2D
const SPR_DIR := "res://assets/fx/weapon/wp/wp73"
const LIFE := 0.65
const OFFSET := Vector2(-4.0, 16.0)
const OFFSET_CROUCH := Vector2(-4.0, 24.0)
const SE_ID := 0x1d

var dir := 1
var age := 0.0
var tick := 0.0
var state := 0               # +0x180: 0 alive, 1 over (removed next frame)
var dead := false
var done: Dictionary = {}
var owner_node: Node2D = null
var frames: Array = []
var steps: Array = []
var spr: Sprite2D = null

static func follow_pos(centre: Vector2, p_dir: int, crouch: bool) -> Vector2:
	var o := OFFSET_CROUCH if crouch else OFFSET
	return centre + Vector2(o.x * float(p_dir), o.y)

func setup(p_dir: int, owner_n: Node2D) -> void:
	dir = -1 if p_dir < 0 else 1
	owner_node = owner_n
	_load()
	_follow()

func _load() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	frames = data.frames
	steps = data.anims[0].steps

func _follow() -> void:
	if owner_node == null:
		return
	var c: Vector2 = owner_node.target_point() if owner_node.has_method("target_point") else owner_node.position
	position = follow_pos(c, dir, "crouching" in owner_node and owner_node.crouching)

func _ready() -> void:
	spr = Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR_DIR)
	spr.centered = false
	add_child(spr)
	z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	SePlayer.play(SE_ID, global_position)
	_show()

func frame_index() -> int:
	var t := 0.0
	for s in steps:
		t += float(s.dur)
		if tick < t:
			return int(s.frame)
	return int(steps[steps.size() - 1].frame)

func _show() -> void:
	if spr == null:
		return
	var fr = frames[frame_index()]
	spr.texture = load(SPR_DIR + "/" + fr.png)
	spr.flip_h = dir < 0
	spr.position = Vector2(SpriteFlip.mirror_x(float(fr.ox), float(fr.w), dir < 0), float(fr.oy))

func step(dt: float) -> void:
	if dead:
		return
	if state == 1:
		dead = true
		queue_free()
		return
	_follow()
	tick += dt * OpdLoader.TICK_RATE
	age += dt
	if age >= LIFE:
		state = 1
	_show()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

# Every box of the current frame, mirrored by dir.
func hit_rects() -> Array:
	if dead:
		return []
	var out: Array = []
	for b in frames[frame_index()].boxes:
		out.append(SpriteFlip.box(b, position, dir < 0))
	return out
