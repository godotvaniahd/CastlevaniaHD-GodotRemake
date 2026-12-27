# The Creature's cannonball (vtable 0x821ebe58, 0x180 B, base 0x82481d60; docs/enemies/frank.md "Cannonball"): P_FRANK anim 22 (frames 79 / 80).
# Made held on +0xf421 (state 0x824ccc70), launched by the driver along the cannon aim (state 0x824ccce8: SE 0x84, speed from 0 up by
# 300 px/s^2, sprite turned to the heading); a tile or a hit ends it in an explosion (0x824cce18: SE 0x7d, three particle bursts, a box growing
# from 5 to 35 px over 0.3 s, then removed). Power = owner ATK x 1.25 (0x821c866c).
class_name EnemyCreatureBall extends CharlotteSpellObj

const SPR := "res://assets/enemies/frank"
const ACC := 300.0          # 0x821d9470
const BLAST_T := 0.3        # 0x821c1240
const R0 := 5.0             # 0x821d8700
const PROBE := 10.0         # tile probe +0x34 = heading x 10 (0x824cc794)
const R1 := 35.0            # 0x821d8ecc
const MAX_RANGE := 8000.0   # leak guard only (PS3-frank-4: the exe flight has no life timer, it ends on a contact; Godot has no shared off-screen cull)
const SE_FIRE := 0x84
const SE_BLAST := 0x7d

var atk := 0.0
## Flight and blast share fire, strong knockback and the breakable target bit.
var flags: int = 0x4002010a
var heading := Vector2.RIGHT
var speed := 0.0
var blasting := false
var origin := Vector2.ZERO
var t := 0.0
var is_solid := Callable()
var part: Dictionary = {}

static func launch(at: Vector2, aim: Vector2, p_atk: float) -> EnemyCreatureBall:
	var b := EnemyCreatureBall.new()
	b.position = at
	b.heading = aim.normalized() if aim.length() > 0.001 else Vector2.RIGHT
	b.dir = 1 if b.heading.x >= 0.0 else -1
	b.atk = p_atk
	b.power = p_atk
	b.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x824cc688): in front of the players
	return b

func _ready() -> void:
	origin = position
	part = make_part(SPR, 22)
	part.spr.rotation = heading.angle() + PI   # the art points left
	SePlayer.play(SE_FIRE, position)

func step(dt: float) -> void:
	t += dt
	tick_part(part, dt)
	if blasting:
		if t > BLAST_T:
			dead = true
		return
	speed += ACC * dt
	position += heading * speed * dt
	var tip := position + heading * PROBE
	if ShotTileHit.touch(is_solid, tip) != 0:
		ShotTileHit.once(self, tip)
		blast()
	elif position.distance_to(origin) > MAX_RANGE:
		dead = true

func blast() -> void:   # 0x824cce18
	if blasting:
		return
	blasting = true
	t = 0.0
	part.spr.visible = false
	SePlayer.enemy_play(self, SE_BLAST, position)
	_contact_bursts()   # 0x824ccf18: three particle bursts (sparks, smoke, flame)

# 0x824ccf18: three burst emitters on the contact (radius 1, 0.3 s, 5 objects, layer 5), read whole 2026-12-25: sparks 0x824cd1d0 (0x8222d5f8 type 0..2 = anim
# 6..8, palette row 0xab, additive, up to 160 px/s, scale 1.8..2.2), smoke 0x824cd398 (0x8222dd18: 0.3 s, scale s = 1.6..2 -> 1.2 s, grey 0x999999, 100..200 px/s),
# flames 0x824cd538 (anim 0x3b, palette row 0x73, additive, 70..170 px/s, scale 0.4..0.7, fading over the anim). Direction (sin a, -cos a), sprite angle a.
func _contact_bursts() -> void:
	var p := get_parent()
	if p == null:
		return
	FxBurst.start(p, position, 1.0, 0.3, 5, func(q: Vector2) -> void:
		var s := FxSprite.front(FxSprite.spawn(p, 6 + randi() % 3, q))   # the three emitters of 0x824ccf18: layer 5
		if s != null:
			s.scale = Vector2.ONE * randf_range(1.8, 2.2)
			s.material = FxSprite.spark_material(0xab)
			_fly(s, 0.0, 160.0))
	FxBurst.start(p, position, 1.0, 0.3, 5, func(q: Vector2) -> void:
		var k := randf_range(1.6, 2.0)
		var s := FxSprite.smoke(p, q, 0.3, k, k * 1.2, 0.0, 0xff, Color8(0x99, 0x99, 0x99))
		if s != null:
			s.z_index = DrawOrder.FRONT
			_fly(s, 100.0, 200.0))
	FxBurst.start(p, position, 1.0, 0.3, 5, func(q: Vector2) -> void:
		var s := FxSprite.front(FxSprite.spawn(p, 0x3b, q))
		if s != null:
			s.scale = Vector2.ONE * randf_range(0.4, 0.7)
			s.material = FxSprite.spark_material(0x73)
			s.fade_out = true
			for i in s.sprite_frames.get_frame_count(s.animation):   # the fade takes the anim's length (0x822338e0 with time 0)
				s.life += s.sprite_frames.get_frame_duration(s.animation, i) / maxf(s.sprite_frames.get_animation_speed(s.animation), 0.001)
			_fly(s, 70.0, 170.0))

static func _fly(s: FxSprite, lo: float, hi: float) -> void:
	var a := randf_range(-TAU, 0.0)
	s.vel = Vector2(sin(a), -cos(a)) * randf_range(lo, hi)
	s.rotation = -a

func on_hit(_e: Node2D) -> void:
	blast()

func hit_rects() -> Array:   # 0x824cc810: flying box half 5 (INFERRED), blast box 5 -> 35 over 0.3 s
	if dead or not harmful:
		return []
	var r := R0
	if blasting:
		var k := clampf(t * (1.0 / BLAST_T), 0.0, 1.0)
		r = (1.0 - k) * R0 + k * R1
	return [Rect2(position - Vector2(r, r), Vector2(r, r) * 2.0)]

# Breakable (rule 9, SHOT_FLAGS.md): the ctor ORs 0x20108 into +0xb0 (bit 8 = can be hit); the after-hit slots vt+0x7c / 0x80 / 0x88 (0x824ccc58 / 0x824ccc48 /
# 0x824cc7c8) switch a flying ball (state 0x824ccce8) to the explosion state 0x824cce18, so a player's attack detonates it (nothing while it already explodes).
func hurt_rect() -> Rect2:
	var r := hit_rects()
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	blast()
	return 0.0

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED vt+0x7c 0x824ccc58): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x824cc7c8): it explodes.
func on_player_hit() -> void:
	on_guarded()
