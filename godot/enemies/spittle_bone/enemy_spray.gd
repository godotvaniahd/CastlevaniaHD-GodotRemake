# Spittle Bone spray emitter (class 0x8249a4c8, base shot 0x82481d60) and its particles (0x8249ada0), docs/enemies/boosk.md "Spit attack".
# Emitter: placed at the mouth, dir = skull aim, spread 0, range 48; once launched it spawns one particle every 4 frames
# (frame counter dt*60) and dies after 1.0 s. Particles: speed 86.4..105.6, decel 50 + range*1e-4*rand(-50,50), scale growth 10 + 0.1*rand(-50,50) /s,
# brake x4 after travelling range (48 px). CONFIRMED constants (details at SprayParticle).
# Update 0x8249a9f8 (read 2026-10-31): the 1 s limit +0x1ac applies only when the owner is a player (owner type bit 2); an enemy's
# emitter lives until its owner drops it (or the owner is gone). Kind +0x194 (ctor arg r9): 0 (Spittle Bone, Minotaur, White Dragon,
# 0x8248cd30) plays SE 0x6c SE_EN_ARUTIBA_FIRE_BLAST at the emitter whenever int(frames) % 100 == 0 (first update, then every 100
# frames); 1 (Frozen Shade) calls 0x8249ab60 instead (read 2026-11-09): one p_com00 smoke 0x8222dd18 at the emitter, block {life frand(0.5, 2)
# (0x82103838 / 0x821d8f38), start scale 0.01 (0x821c8af0), end scale frand(0.6, 1) (0x821c5144 / 0x82102fdc), colour 0xffffff80,
# rise frand(16, 24) (0x821bdd38 / 0x821cba90), type 2}, depth 65535, then its velocity is set to dir x 25 (0x821f89c0; the rise is
# overwritten); two more frand calls (0.1..0.4, -10..10) are made and dropped.
# Damage = owner ATK (CONFIRMED, 0x82533878). INFERRED: speed unit px/s.
# Same interface as EnemyBone for player_damage.gd (harmful, dead, atk, flags, hit_rects()).
class_name EnemySpray extends EnemyProjectile
var interval_frames := 4.0      # +0x198 (Spittle Bone sets 4; ctor default 2; Frozen Shade 2)
const LIFETIME := 1.0           # +0x1ac s
var lifetime := LIFETIME        # White Dragon keeps its emitter on until it switches it off (INF)
var range_px := 48.0            # +0x180 (Spittle Bone 48 0x821c0324; Frozen Shade 60)
var spread := 0.0               # +0x17c (Spittle Bone 0; Frozen Shade pi/6)
var kind := 0                   # +0x194 (ctor r9)
const SE_FIRE_BLAST := 0x6c
var dir := Vector2.RIGHT
## Raging Fire supplies fire damage and strong knockback to each flame particle.
var flags: int = 0x40020102
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 4)
var launched := false           # +0x170
var frames := 0.0               # +0x184
var _next := 0.0
var _last_se := -1
# harmful: the emitter itself never hits; particles do
# is_solid: stage point probe, handed to particles (wall contact)
var hit: StageHit = null                    # stage probes for the exe wall push-out (handed to particles; without it: old vanish rule)
var spawn_particle: Callable = Callable()   # host adds the particle to its shot list; default: own child
var particles: Array = []
var rng := RandomNumberGenerator.new()

func _init() -> void:
	harmful = false   # until its own code switches it on

func _ready() -> void:
	rng.randomize()

func launch() -> void:
	launched = true

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead or not launched:
		return
	if int(frames) % 100 == 0 and dt > 0.0 and int(frames) != _last_se:
		_last_se = int(frames)
		if kind == 0:
			SePlayer.enemy_play(self, SE_FIRE_BLAST, global_position)
		elif kind == 1:
			_smoke_puff()
	frames += dt * 60.0
	while frames >= _next and frames / 60.0 < lifetime:
		_emit()
		_next += interval_frames
	if frames / 60.0 >= lifetime:
		dead = true
		queue_free()

var puffs := 0   # tests
func _smoke_puff() -> void:   # 0x8249ab60
	var p := get_parent()
	if p == null:
		return
	var s := FxSprite.smoke(p, global_position, rng.randf_range(0.5, 2.0), 0.01, rng.randf_range(0.6, 1.0), rng.randf_range(16.0, 24.0), 0x80)
	if s != null:
		s.vel = dir * 25.0
		puffs += 1

func _emit() -> void:
	if kind == 1:   # 0x8249a690: kind 1 makes the Frozen Shade's own particle 0x824dc3f0 (oferia anim 5, ice element), not the flame
		var fp := FrozenBreathParticle.new()
		fp.atk = atk
		fp.global_position = global_position
		fp.dir = dir
		fp.spread = spread
		fp.range_px = range_px
		fp.is_solid = is_solid
		fp.hit = hit
		particles.append(fp)
		if spawn_particle.is_valid():
			spawn_particle.call(fp)
		elif get_parent():
			get_parent().add_child(fp)
		return
	var p := SprayParticle.new()
	NetVisuals.tag_inner(p, EnemySpray)   # co-op: the shot stream names this inner class "enemy_spray.gd#SprayParticle"
	CharlotteBound.tag(p, CharlotteBound.caster_of(self))
	p.atk = atk
	p.flags = flags
	p.global_position = global_position
	var a := dir.angle() + spread * rng.randf_range(-0.5, 0.5)
	p.vdir = Vector2.from_angle(a)
	p.speed = (200.0 + 0.1 * rng.randf_range(-200.0, 200.0)) * range_px * 0.01
	p.decel = 50.0 + range_px * 1e-4 * rng.randf_range(-50.0, 50.0)
	p.grow = 10.0 + 0.1 * rng.randf_range(-50.0, 50.0)
	p.scale_max = rng.randi_range(90, 109) * 0.01
	p.range_px = range_px
	p.is_solid = is_solid
	p.hit = hit
	particles.append(p)
	if spawn_particle.is_valid():
		spawn_particle.call(p)
	elif get_parent():
		get_parent().add_child(p)

func hit_rects() -> Array:
	return []

# Particle 0x8249ada0 (vtable 0x821ea438), traced 2026-10-18:
# - sprite: base shot named "com00" (0x821ea430); vt+0x08 0x8249af70 builds the sprite via 0x824836d0(this, +0x1b0 = 0)
#   -> p_com00 anim 0 "ani_fire00" (a small flame), looped. CONFIRMED call, anim index 0 from the ctor's +0x1b0 = 0.
# - scale +0x194: starts at +0x19c = 0, grows by +0x198 (= 10 + 0.1*rand(-50,50), 5..15 per s; formerly read as "life")
#   each tick (0x8249b528) up to +0x1a0 = rand(90,110)*0.01 (0x8249bd20); applied with sprite vt+0x50. CONFIRMED.
# - motion (listing 0x8249b4c0..0x8249b600, re-read 2026-10-31): age +0x180 += dt; the velocity +0x44 = dir (+0x164) * speed (+0x18c) is
#   written BEFORE the brake, so the move of this frame (pos += +0x44 * dt, px/s) uses the old speed; then speed -= decel (+0x184) * age^2
#   once per update (no dt: a per-frame brake, as at 60 fps); past range (+0x178 = 48, straight distance from the start point +0x16c,
#   0x824f19d0) a further 3x (4x in all, 0x8249b5dc); floor 10 (0x8249b5f8). CONFIRMED.
# - alpha +0x190 = 255, fades 500/s once +0x1b4 is set (0x8249ba1c); the particle ends at alpha 0. +0x1b4 is set every tick
#   while +0x1b6 (= 1 from the ctor) -> fades from spawn (CONFIRMED path, intent INFERRED): ~0.51 s visible.
# - hit box (vt+0x78 0x8249bd68): square of half size 10 * scale around the position, only while alpha >= 127.5. CONFIRMED.
# - map test: project each coordinate independently. A negative probe result opposes motion on that axis
#   through the velocity for this frame. Keep the uncorrected direction for the next update (boosk.md).
class SprayParticle extends Node2D:
	const DIR := "res://assets/fx/common/com00"
	var anim := "a000"              # ani_fire00 (Spittle Bone); RF-A1: Raging Fire sets a007 / a009 (ani_fire07 / ani_fire09)
	const HALF := 10.0              # box half size per unit scale (0x82103b00)
	const FADE := 500.0             # alpha per s (0x821cbb08)
	const MIN_SPEED := 10.0
	static var _sf: SpriteFrames = null
	static var _mat: ShaderMaterial = null
	var vdir := Vector2.RIGHT
	var speed := 0.0
	var decel := 50.0
	var grow := 10.0                # +0x198
	var scale_max := 1.0            # +0x1a0
	var sc := 0.0                   # +0x194
	var alpha := 255.0              # +0x190
	var range_px := 48.0
	var travelled := 0.0
	var age := 0.0
	var atk := 0.0
	var flags := 0x40000002   # no target bit 8 (SHOT_FLAGS.md)
	var harmful := true
	var dead := false
	var spr: AnimatedSprite2D = null
	var is_solid: Callable = Callable()
	var hit: StageHit = null
	var start := Vector2.ZERO       # +0x16c
	var _started := false

	func _ready() -> void:
		z_index = DrawOrder.FRONT   # layer 5 (0x8249aff8)
		if _sf == null and FileAccess.file_exists(DIR + "/object.json"):
			_sf = OpdLoader.load_object(DIR, true)
			_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)   # start 0x8249aff8: every part additive
		if _sf != null:
			spr = StepSprite.new()
			spr.sprite_frames = _sf
			spr.material = _mat
			spr.centered = false
			spr.frame_changed.connect(_place)
			add_child(spr)
			spr.play(anim)
			_place()
		_apply()

	func _place() -> void:
		if spr != null:
			spr.offset = _sf.get_meta("offsets")[spr.animation][spr.frame]

	func _apply() -> void:
		if spr != null:
			spr.scale = Vector2(sc, sc)
			spr.modulate.a = alpha / 255.0

	func _physics_process(dt: float) -> void:
		dt = minf(dt, Player.DT_MAX)
		if dead:
			return
		if not _started:
			_started = true
			start = position
		age += dt
		sc = minf(sc + grow * dt, scale_max)
		alpha -= FADE * dt
		harmful = alpha >= 127.5 and not guarded
		if alpha <= 0.0:
			dead = true
			harmful = false
			queue_free()
			return
		var step := speed * dt   # +0x44 = dir * speed before the brake
		var velocity: Vector2 = vdir * speed
		if hit != null:
			velocity += _wall_correction() * 8.0
		position += velocity * dt
		ShotTileHit.through(self, is_solid, position)
		var d := decel * age * age   # per update (no dt)
		speed -= d * (4.0 if position.distance_to(start) > range_px else 1.0)
		speed = maxf(speed, MIN_SPEED)
		travelled += step
		if hit == null and is_solid.is_valid() and is_solid.call(position + vdir * HALF):
			dead = true
			harmful = false
			queue_free()
			return
		_apply()

	## Each probe keeps the other coordinate at the particle centre. Negative motion reverses
	## the response from the same probe. A clear axis keeps its original velocity.
	func _wall_correction() -> Vector2:
		var ahead: Vector2 = position + vdir * HALF
		var dx: int = clampi(hit.edge_r(int(ahead.x), int(position.y), true), -15, 0)
		var dy: int = clampi(hit.floor_ofs(int(position.x), int(ahead.y), false, true), -15, 0)
		return Vector2(-dx if vdir.x < 0.0 else dx, -dy if vdir.y < 0.0 else dy)

	## SH-G3 0x8249bfb0 -> vt+0x84 0x8249c240 (guard query only; a body contact never passes its filter): state 2, hit byte 0 = no region; the alpha fade runs on.
	func on_guarded() -> void:
		harmful = false
		guarded = true

	var guarded := false   # stays harmless (alpha only falls, but the 127.5 rule recomputes harmful each tick)

	func hit_rects() -> Array:
		if harmful and not dead:
			var h := HALF * sc
			return [Rect2(position - Vector2(h, h), Vector2(2 * h, 2 * h))]
		return []
