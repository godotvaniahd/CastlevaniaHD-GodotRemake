## Charlotte's Fireball (learningset local 8, global 1869): the exe's category-8 object for entry 8 is the Bone Pillar's fireball class "honeb"
## (ctor 0x8248d238 -> base 0x82481d60 with the sprite name "honeb", vtable 0x821ec4e0, setup 0x824da258, update 0x824da3b0), CHARLOTTE.md 3a. CONFIRMED from the decompile:
## - spawn = cast point + (25 x dir, 0) (0x821bd494 = 25), sprite set `honeb` anim 5 (frames 17..20, the fireball), sound SE_EN_HONEBASHIRA_KAENDAN at the first update;
## - state 0 sets the velocity (300 x dir, 0) (0x821d9470); state 1 adds a fire trail every 0.1 s (0x821037d8) 20 px behind the shot (0x824d9eb0: 2 flame blobs, FxBlob.fire_trail) and lasts 10 s (0x82103b00);
##   state 2 narrows it (x scale +0x17c, vt+0x54) to nothing at 8 / s (0x821c0328), state 3 removes it;
## - damage category 8 id 8 (`0x82533878`, the learning formula), re-hit `0x82533c60(8, 8)` = o28 = 1 frame;
## - the attacker callbacks vt+0x7c (guard box) and vt+0x80 / +0x84 (victim hurt box) and the tile contact vt+0x6c are all `0x824da878`: **stops (velocity 0), hit off, state 2
##   (fade)** - so unlike the soul shots of chapter 1 the fireball does NOT pass through an enemy: the first hit ends it. (The enemy-side EnemyFireball uses the same class; it
##   should vanish on the player the same way - roadmap note.)
## INFERRED: the tile probe point (the leading edge of the box), the box (frames 17..20, as EnemyFireball).
class_name CharlotteFireball extends Node2D

const DIR := "res://assets/enemies/honeb"
const ANIM := "a005"
const OFFSET_X := 25.0            # 0x821bd494
const SPEED := 300.0              # 0x821d9470
const LIFETIME := 10.0            # 0x82103b00
const TRAIL_EVERY := 0.1          # 0x821037d8
const TRAIL_BEHIND := 20.0
const FADE := 8.0                 # 0x821c0328
const BOX := Rect2(-6, -5, 34, 10)   # frames 17..20 (facing right), as EnemyFireball
const CUE := "SE_EN_HONEBASHIRA_KAENDAN"
static var _sf: SpriteFrames = null
static var _mat: Material = null

var dir := 1
var power := 0.0
var dead := false
var harmful := true
var age := 0.0
var trail_t := 0.0
var fade := 1.0                   # +0x17c
var state := 1                    # 1 flying, 2 fading
var is_solid := Callable()        # tile test (StageHit.point), set by CharacterSpells._add_shot
var spr: AnimatedSprite2D = null
var _cued := false

func setup_spell(facing: int, dmg: float, cast_point: Vector2) -> void:
	dir = -1 if facing < 0 else 1
	power = dmg
	position = cast_point + Vector2(OFFSET_X * dir, 0.0)

func _ready() -> void:
	if _sf == null and FileAccess.file_exists(DIR + "/object.json"):
		_sf = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR)
	if _sf != null and _sf.has_animation(ANIM):
		# the class's draws (EnemyFireball.build_draws): anim 5 twice (the second 0.8 as wide), the optcam glow 0x821eb500, depth 10065.536 =
		# DrawOrder.ENEMY_FIRE (behind the players, Charlotte included: the draw 0x824da8e8 does not look at the owner; was WEAPON)
		var d := EnemyFireball.build_draws(self, _sf, _mat, dir)
		spr = d[0]
		spr2 = d[1]
		glow = d[2]
		glow_mat = d[3]

var spr2: AnimatedSprite2D = null
var glow: AnimatedSprite2D = null
var glow_mat: ShaderMaterial = null
func _process(_dt: float) -> void:
	Optcam.update_quad(glow, glow_mat)

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	return [Rect2(position + Vector2(SpriteFlip.mirror_x(BOX.position.x, BOX.size.x, dir < 0), BOX.position.y), BOX.size)]

## CharacterSpells calls this after the shot damaged an enemy: the attacker callback 0x824da878.
func on_hit(_e: Node2D) -> void:
	_hit_slot()

func _hit_slot() -> void:   # 0x824da878: state 2 + fire trail + one layer-5 flame (EnemyFireball.break_effects), only from state 1
	if state == 1:
		EnemyFireball.break_effects(get_parent(), position)
	_stop()

func _stop() -> void:
	if state == 1:
		state = 2
		harmful = false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if not _cued:
		_cued = true
		Player.attack_cue(self, CUE, position)
	if state == 1:
		age += dt
		position.x += SPEED * dt * dir
		if ShotTileHit.touch(is_solid, position) != 0:   # FI-T1: the tile at the object point
			ShotTileHit.once(self, position)
			_hit_slot()   # tile contact 0x824da878
		trail_t += dt
		if trail_t > TRAIL_EVERY and get_parent() != null:
			trail_t = 0.0
			AttackFx.fire_trail(get_parent(), position - Vector2(TRAIL_BEHIND * dir, 0.0))   # 0x824d9eb0: 2 flame blobs (combat/fx_blob.gd)
		if age >= LIFETIME:
			_stop()
	else:
		fade -= FADE * dt
		EnemyFireball.squeeze(spr, spr2, maxf(fade, 0.0))
		if fade <= 0.0:
			dead = true
			queue_free()
