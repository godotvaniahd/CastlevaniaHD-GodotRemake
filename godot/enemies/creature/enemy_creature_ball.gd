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
var flags: int = 0x40020109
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

# 0x824ccf18 + 0x824cd1d0 / 0x824cd398 / 0x824cd538: three burst emitters on the contact (layer 5, each a different p_com00 object):
# a spark (0x8222d5f8, anim 6..8), a smoke (0x8222dd18), a flame (0x82233840 anim 0x73). Values CONFIRMED 2026-11-02.
func _contact_bursts() -> void:
	var p := get_parent()
	if p == null:
		return
	FxBurst.start(p, position, 5.0, 0.3, 3, func(q: Vector2) -> void:
		var s := FxSprite.spawn(p, 6 + randi() % 3, q)   # spark 0x8222d5f8 type 0..2 -> anim 6..8
		if s == null:
			return
		var a := randf_range(0.0, TAU)
		s.vel = Vector2(cos(a), sin(a)) * randf_range(0.0, 80.0)
		s.scale = Vector2.ONE * 2.0
		s.material = FxSprite.spark_material(0)   # +0x5b = 1: additive
		s.rotation = a)
	FxBurst.start(p, position, 5.0, 0.3, 3, func(q: Vector2) -> void:
		var s := FxSprite.spawn(p, 0x21, q, true)   # smoke
		if s == null:
			return
		var a := randf_range(0.0, TAU)
		s.vel = Vector2(cos(a), sin(a)) * randf_range(150.0, 200.0)
		s.scale = Vector2.ONE * 2.0
		s.life = 0.3
		s.fade_out = true)
	FxBurst.start(p, position, 5.0, 0.3, 3, func(q: Vector2) -> void:
		var s := FxSprite.spawn(p, 0x3b, q)   # flame 0x82233840 anim 0x3b (gekka_hire_0, 0x824cd538 +0x66)
		if s == null:
			return
		var a := randf_range(0.0, TAU)
		s.vel = Vector2(cos(a), sin(a)) * randf_range(60.0, 90.0)
		s.material = FxSprite.spark_material(0)   # +0x5b = 1: additive
		s.life = 0.8
		s.fade_out = true)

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
