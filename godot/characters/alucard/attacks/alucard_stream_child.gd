## One Laevatain flame (row 0x19: p_com00 anim 0x3b once, scale 0.5, rises 8 px/s, life 0.63 s, box 20 x 20 while life < 0.42 s, SE 0x38) or one Rahab's Frost crystal
## (row 0x20: p_sp06 anim from {2, 4, 6, 8, 10} then anim + 1 looping, scale 0.6, spin rand(-pi/2, pi/2), rises 8 px/s, box 8 x 8 for 0.18 s, then alpha 1 - 3.333 t to
## 0 at 0.3 s, SE 0xbf, knock vector (0, -1)). Not breakable by itself (an attack region of the player, rule 9: it breaks bit-8 shots through the shared walk).
class_name AlucardStreamChild extends AlucardCastObject

const FLAME_LIFE := 0.63
const FLAME_BOX_UNTIL := 0.42
const FLAME_FRAME_ANIM := 0x3b
const CRYSTAL_ANIMS := [2, 4, 6, 8, 10]
const CRYSTAL_HOLD := 0.18
const CRYSTAL_FADE := 0.3
const SP06 := "res://assets/fx/skill/sp/sp06"

var row := 0x19
var anim_id := 0
var spin := 0.0
## Weapon art values (rows 22 / 24): crystal hold time, no rise, own velocity, no per-crystal SE, shrink while hit (docs/attacks/art/weapon-art-alucard.md).
var hold := CRYSTAL_HOLD
var rises := true
var vel := Vector2.ZERO
var brake := 0.0   # weapon art charge children: velocity x max(0, 1 - brake x age) (acceleration = -brake x velocity, stopped at zero)
var se_on := true
var knock_override := Vector2.ZERO   # RF-H1: the crystals knock straight up
var spr: AnimatedSprite2D = null
var _fx: FxSprite = null
var start_rot := 0.0   # +0x178, Godot sense (the flames of the weapon arts)

func setup_child(p_row: int, facing: int, at: Vector2) -> void:
	row = p_row
	dir = -1 if facing < 0 else 1
	position = at
	z_index = DrawOrder.FRONT   # layer 5, depth 25000 (flame 0x8256ca88, crystal 0x82570370)
	if row == 0x20:
		anim_id = CRYSTAL_ANIMS[randi() % 5]
		spin = randf_range(-PI / 2.0, PI / 2.0)
		knock_override = Vector2(0.0, -1.0)
		life = CRYSTAL_HOLD + CRYSTAL_FADE   # hold is applied by setup_art_values
	else:
		life = FLAME_LIFE

## Weapon art values: hold time, own velocity (px/s), no rise, no per-object SE.
func setup_art_values(p_hold: float, p_vel: Vector2) -> void:
	hold = p_hold
	vel = p_vel
	rises = false
	se_on = false
	if row == 0x20:
		life = hold + CRYSTAL_FADE

func _ready() -> void:
	if row == 0x20:
		if se_on:
			Player.attack_se(self, 0xbf, position)
		if FileAccess.file_exists(SP06 + "/object.json"):
			var sf := OpdLoader.load_object(SP06)
			spr = StepSprite.new()
			spr.sprite_frames = sf
			spr.material = OpdLoader.make_material(SP06, OpdLoader.BLEND_ADD)   # 0x8258b8c0 vt+0xb8(1)
			spr.centered = false
			spr.scale = Vector2.ONE * 0.6
			spr.frame_changed.connect(_place)
			add_child(spr)
			_play(anim_id)
	else:
		if se_on:
			Player.attack_se(self, 0x38, position)
		_spawn_fx.call_deferred()

func _play(id: int) -> void:
	var n := "a%03d" % id
	if spr != null and spr.sprite_frames.has_animation(n):
		spr.sprite_frames.set_animation_loop(n, id != anim_id)
		spr.play(n)
		_place()

func _place() -> void:
	spr.offset = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]

var _state := 0

func hit_rects() -> Array:
	if dead:
		return []
	if row == 0x20:
		if _state != 1:
			return []
		return [Rect2(position - Vector2(4, 4), Vector2(8, 8))]
	return [Rect2(position - Vector2(10, 10), Vector2(20, 20))] if age < FLAME_BOX_UNTIL else []

func _update(dt: float) -> void:
	if rises:
		position.y -= 8.0 * dt   # vy -8: it rises
	position += vel * maxf(0.0, 1.0 - brake * age) * dt
	if row == 0x20:
		if spr != null:
			spr.rotation += spin * dt
		if _state == 0:
			_state = 1
			_play(anim_id + 1)   # state 0 -> 1 on the first update: the looping anim
		if _state == 1 and age > hold:
			_state = 2
		if _state == 2 and spr != null:
			spr.modulate.a = clampf(1.0 - 3.333 * (age - hold), 0.0, 1.0)
	elif _fx != null and is_instance_valid(_fx):
		_fx.position = position

func finish() -> void:
	if _fx != null and is_instance_valid(_fx):
		_fx.queue_free()
	super.finish()

func _spawn_fx() -> void:
	if dead or get_parent() == null:
		return
	_fx = AttackFx.fx_sprite(get_parent(), FLAME_FRAME_ANIM, position)   # its own part, layer 5, depth 25000 (0x82585708)
	if _fx != null:
		_fx.z_index = DrawOrder.FRONT
	if _fx != null:
		_fx.scale = Vector2.ONE * 0.5
		_fx.material = FxSprite.spark_material(0x9d)   # additive, vt+0x6c(0x9d) (0x82585708): part row 111 + 157 = row 12, orange fire
		_fx.flip_x = dir < 0
		_fx.rotation = start_rot
