# Glasya Labolas breath: the emitter 0x824ab048 / bubble 0x824ab5f8 of Charlotte's Acidic Bubbles (docs/enemies/grasha.md "Breath"), owned by the enemy.
# Emitter (not in count mode for an enemy owner, +0x1a8 clear): one bubble per 0.2 s (0x82103d38) while on (+0x17c), spread 0.2, scale 0.1 -> 0.6 (vt+0x90),
# life 1.5 s. Bubbles join stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()); damage = owner ATK (CONFIRMED).
class_name EnemyBubble extends CharlotteAcidBubbles

const INTERVAL := 0.2
var atk := 0.0
var flags := 0x4000404a          # builder (8, 5) | 8 = element 0x40 + poison 0x4000 (grasha.md "Shots", SHOT_FLAGS.md; AIL-4)
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 5)
var cue_n := 0.0                 # emitter +0x188
var on := false                  # emitter +0x17c

# Breakable (CLAUDE.md rule 9): the bubble init 0x824ab7b8 sets +0xb0 |= 8, so its flight hit region (0x824abe58) is also a target
# for the player's attacks, and the first hit pops it (0x824ac178 / 0x824ac1a0). CharacterAttack._apply_boxes walks stage.bones.
func hurt_rect() -> Rect2:
	var r := hit_rects()
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if not emitter:
		_pop()
	return 0.0

static func make_breath(at: Vector2, facing: int, p_atk: float, shot_cb: Callable) -> EnemyBubble:
	var e := EnemyBubble.new()
	e.emitter = true
	e.harmful = false
	e.dir = -1 if facing < 0 else 1
	e.atk = p_atk
	e.position = at
	e.on_shot = shot_cb
	e.spread = 0.2
	return e

func step(dt: float) -> void:
	if not emitter:
		super.step(dt)
		return
	if not on:
		return
	# 0x824ab540: while on, cue 0x16a when int(counter) is a multiple of 80 (counter += 60 dt per update, 0x824ab270; carried over between breaths)
	if dt > 0.0:
		cue_n += dt * 60.0   # UpdateSerial (0x824ab270) runs before UpdateParallel's test: it sees the post-increment value
		if int(cue_n) % 80 == 0:
			SePlayer.enemy_play(self, SE_EMIT, position)
	timer += dt
	if timer >= INTERVAL:
		timer -= INTERVAL
		var b := EnemyBubble.new()
		CharlotteBound.tag(b, CharlotteBound.caster_of(self))
		b.dir = dir
		b.atk = atk
		b.position = position
		b.speed = SPEED + randf_range(-5.0, 5.0)
		b.heading = Vector2(dir, sin(randf_range(-spread, spread)))
		b.sign_w = -1.0 if randi() % 2 == 0 else 1.0
		b.vel = b.heading * b.speed
		b.scale0 = 0.1
		b.scale1 = 0.6
		b.scale_v = 0.1
		b.state = 1
		if on_shot.is_valid():
			on_shot.call(b)
		made += 1

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824ac178): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x82498bc8 -> 0x824ac178): it pops.
func on_player_hit() -> void:
	on_guarded()
