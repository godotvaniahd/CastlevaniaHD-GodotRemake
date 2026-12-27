# Skeleton Gunman shot (docs/enemies/fu_sg.md "Shots"): the flash object 0x824ef958 (vtable 0x821ece00; fu_sg anim 5 = frames 27..29, 1 tick each, made at
# part 0 = the exe position; its launch slot vt+0x60 0x824efa88 makes the bullet and plays SE 0x6d at the flash) makes the bullet 0x824efb68 (vtable
# 0x821ece98) at the flash position - (0, 10) (0x821f89d0): no sprite (no load slot), vx = +-500 (0x821cbb08) along the sprite facing, vy 0, box
# x +-2, y +-1 (0x824efcb0, 0x821f8940 / 0x821f8ab0) swept by 0x823c4c40; shot base life: removed after 20 s (vt+0x14 0x8250e7e0, 0x820f8cdc).
# Removed by a hit on the player (vt+0x30 0x8249c280: +0x17 = 1) and by a tile contact: the ctor sets +0x15e = 1 (0x824efca4), so the generic check
# 0x82482ac0 counts a tile contact only when its forward trace along the velocity (ShotTilePrecheck: another room than the launch room +0x15f, or an
# overlay byte, before an empty cell; AL-I-15) passes, and the bullet's slot vt+0x6c 0x824ef830 then removes it unless the tile byte has bit 0x20 or 0x10 (one-way ledges 0x21 / 0x31, the 0xa1 / 0xd1 .. slope cells): it flies
# through those and ends on solid tiles, plain slope cells and water. Rule 9: NOT breakable: no bit 8 in +0xb0 (0x40020081; SHOT_FLAGS.md). Power = owner ATK (0x82533878).
# Owned by the enemy: hurts players through stage.bones (harmful, dead, atk, flags, hit_rects()). Godot draws the flash (anim 5) at the exe position.
class_name EnemyGunmanBullet extends EnemyProjectile

const SPEED := 500.0
const BOX := Rect2(-2, -1, 4, 2)
const LIFE := 20.0                  # 0x820f8cdc
const UP := 10.0                    # 0x821f89d0
const PIVOT := Vector2(102, 24)     # fu_sg frame pivot (the flash frames use it too)
const DIR := "res://assets/enemies/fu_sg"

## The rifle flash passes its piercing and strong knockback flags to the bullet.
var flags: int = 0x40020082
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 1)
var t := 0.0
var hit: StageHit = null           # tile bytes (0x823c2230)
var room_at: Callable = Callable()   # room id at a point (0x823c3150)
var room0 := -999                    # +0x15f
var _flash_at := Vector2.ZERO

# `at` = the exe position of the gunman (part 0, the frame pivot); d = the sprite facing (+1 mirrored = right).
static func make(at: Vector2, d: int, p_atk: float) -> EnemyGunmanBullet:
	var b := EnemyGunmanBullet.new()
	b._flash_at = at
	b.position = at + Vector2(0.0, -UP)
	b.vel = Vector2(SPEED * (1.0 if d > 0 else -1.0), 0.0)
	b.atk = p_atk
	b.z_index = DrawOrder.SHOT   # base ctor 0x82481d60: layer 3, depth 24934 (in front of the players)
	return b

func _ready() -> void:
	SePlayer.play(0x6d, _flash_at)   # SE_EN_S_GUNMAN_RIFLE at the flash position
	var f := get_parent()
	if f == null:
		return
	var sf := OpdLoader.load_object(DIR)
	if sf == null or not sf.has_animation("a005"):
		return
	var fl := StepSprite.new()
	fl.sprite_frames = sf
	fl.material = OpdLoader.make_material(DIR)
	sf.set_animation_loop("a005", false)
	fl.centered = false
	fl.position = _flash_at
	fl.z_index = z_index
	var mirror := vel.x > 0.0   # art faces left; the flash is mirrored about its pivot when the shot goes right
	var place := func() -> void:
		var o: Vector2 = sf.get_meta("offsets")["a005"][fl.frame] - PIVOT
		var tex := sf.get_frame_texture("a005", fl.frame)
		fl.flip_h = mirror
		fl.offset = Vector2(SpriteFlip.mirror_x(o.x, tex.get_width() if tex else 0, mirror), o.y)
	f.add_child.call_deferred(fl)
	fl.frame_changed.connect(place)
	fl.animation_finished.connect(fl.queue_free)
	fl.play("a005")
	place.call()

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func on_player_hit() -> void:   # vt+0x30 0x8249c280: removed
	dead = true
	queue_free()

func _contact_ends() -> bool:   # 0x82482ac0 + vt+0x6c 0x824ef830
	if hit != null:
		var tb := hit.shot_type(int(floor(position.x)), int(floor(position.y)))
		return tb != 0 and ShotTilePrecheck.passes(hit, position, vel, room0) and (tb & 0x30) == 0
	return is_solid.is_valid() and is_solid.call(position)   # no tile map (tests): the old point test

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if room0 == -999 and hit != null:
		room0 = hit.room_px(position)   # +0x15f: the spawn point's room
	var steps := int(ceil(absf(vel.x) * dt / 4.0))   # swept like 0x823c4c40: no tunnelling through 16 px tiles
	for i in steps:
		position += vel * dt / float(steps)
		if _contact_ends():
			ShotTileHit.once(self, position)
			dead = true
			break
	t += dt
	if t > LIFE:
		dead = true
	if dead:
		queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x8249c280): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
