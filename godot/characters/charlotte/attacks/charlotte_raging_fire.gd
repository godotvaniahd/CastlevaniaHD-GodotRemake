## Charlotte's Raging Fire (learningset local 4, global 1865): the exe's category-8 entry 4 (ctor 0x8248cd30) builds the same spray emitter class as the Spittle Bone's spit
## (`0x8249a4c8`, vtable 0x821ea3a0, particles 0x8249ada0; see EnemySpray / docs/enemies/boosk.md) with Charlotte's arguments, CHARLOTTE.md 3a. CONFIRMED from the decompile:
## - spread 30 deg (0x821d7a9c = 0.5236 rad), range 80 (0x821d64d0; the Spittle Bone: 0 and 48), direction (+-1, 0), interval 2 frames (ctor default), launched at once (+0x170 = 1),
##   level byte +0x9e (the spell type);
## - the emitter belongs to a player (owner flag bit 1): vt+0x14 `0x8249a690` re-places it every update at the caster's body centre + (+0x168, +0x16c);
## - a particle every 2 frames; each particle (EnemySpray.SprayParticle: p_com00 anim 7 or 9 (RF-A1), scale 0.5 -> 1.2 x 0.9..1.1, alpha 255 fading 500 / s, box half 10 x scale while alpha >= 127.5,
##   speed (200 +- 20) x range x 0.01 = 160 px/s braking, stops at a wall) takes its damage from `0x82533878(8, 4)` (the learning formula) and re-hit `0x82533c60(8, 4)` = o28 = 22 frames;
##   the particles pass through enemies (no attacker callback), so one cast burns every enemy it reaches;
## - sound 0x6c once at the first update (`0x8249a9f8`, repeats every 100 frames).
## INFERRED: the spawn offset (30 x dir, 0) (the wrapper's vector is garbled in the decompile; the Fireball wrapper's is (25 x dir, 0)); **the lifetime**: the emitter ends when `+0x1ac`
## < its age and the owner is a player, and the Charlotte wrapper leaves `+0x1ac` at 0 (the Spittle Bone sets 1.0): read literally the emitter would end on its second update and
## spray nothing, which contradicts the guide ("a burst of flames, short range"), so the Spittle Bone's 1.0 s is used (roadmap M2/08, Questions for V).
class_name CharlotteRagingFire extends Node2D

const SPREAD := 0.5235988            # 0x821d7a9c
const RANGE := 80.0                  # 0x821d64d0
const INTERVAL_FRAMES := 2.0         # +0x198
const LIFETIME := 0.5                # RF-L1: init slot 24 writes +0x1ac = 0.5 (0x82103838)
const OFFSET := Vector2(30.0, -5.0)  # RF-L1: wrapper 0x8248cd30 ctor argument (30 d, -5)
const SOUND := 0x6c
const SCALE_START := 0.5             # RF-A1 (0x8249ad88)
const SCALE_CAP := 1.2

var dir := 1
var power := 0.0
var dead := false
var age := 0.0
var frames := 0.0                    # +0x188 since the last particle
var emitting := true
var particles: Array = []
var follow := Callable()             # -> the caster's body centre (0x82448730)
var is_solid := Callable()           # tile test (StageHit.point), set by CharacterSpells._add_shot
var hit: StageHit = null            # stage probes for the particle wall push-out 0x8249b160, set by CharacterSpells._add_shot
var rng := RandomNumberGenerator.new()
var _sound := false

func setup_spell(facing: int, dmg: float, cast_point: Vector2) -> void:
	dir = -1 if facing < 0 else 1
	power = dmg
	position = cast_point + Vector2(OFFSET.x * dir, OFFSET.y)
	z_index = DrawOrder.WEAPON
	rng.randomize()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if emitting:
		if follow.is_valid():
			position = Vector2(follow.call()) + Vector2(OFFSET.x * dir, OFFSET.y)   # 0x8249a690
		if int(frames) >= INTERVAL_FRAMES:   # pre-step before the counters advance
			frames = 0.0
			_emit()
		if not _sound:
			_sound = true
			Player.attack_se(self, SOUND, position)
		age += dt
		frames += dt * 60.0
		if age > LIFETIME:
			emitting = false
	particles = particles.filter(func(p): return is_instance_valid(p) and not p.dead)
	if not emitting and particles.is_empty():
		dead = true
		queue_free()

func _emit() -> void:
	var p := EnemySpray.SprayParticle.new()
	p.atk = power
	p.flags = int(get_meta("hit_flags", 0x80021102))
	p.position = position
	var a := Vector2(dir, 0).angle() + SPREAD * rng.randf_range(-0.5, 0.5)
	p.vdir = Vector2.from_angle(a)
	p.speed = (200.0 + 0.1 * rng.randf_range(-200.0, 200.0)) * RANGE * 0.01
	p.decel = 50.0 + RANGE * 1e-4 * rng.randf_range(-50.0, 50.0)
	p.grow = 10.0 + 0.1 * rng.randf_range(-50.0, 50.0)
	p.anim = "a007" if rng.randi() % 2 == 0 else "a009"   # RF-A1: ani_fire07 / ani_fire09 (vt+0x90 = rand(0, 2) x 2 + 7), p_com00
	p.sc = SCALE_START                                       # RF-A1: slot 0x94 start 0.5, cap 1.2 x randint(90, 110) x 0.01
	p.scale_max = SCALE_CAP * rng.randi_range(90, 110) * 0.01
	p.range_px = RANGE
	p.is_solid = is_solid
	p.hit = hit
	particles.append(p)
	if get_parent() != null:
		get_parent().add_child(p)

## The particles are the damage sources; the emitter reports their boxes (all share the spell's re-hit key, as the shared +0x9f byte).
func hit_rects() -> Array:
	var out := []
	for p in particles:
		if is_instance_valid(p):
			out.append_array(p.hit_rects())
	return out
