# Frozen Shade breath particle: class 0x824dc3f0 (0x1a8 B, vtable 0x821ec690, sprite set "oferia"), made by the spray emitter 0x8249a4c8 when its
# kind (+0x194) is 1 (emitter update 0x8249a690; kind 0 makes the Spittle Bone flame 0x8249ada0 instead). Read 2026-11-09 (decompile + constants):
# - ctor 0x824dc3f0: dir (+0x164), start = position (+0x16c), spread (+0x174, the emitter's pi/6), range (+0x178, 60); hit flags |= 0x200
#   (element 4 = ice; the base shot ctor 0x82481d60 gives an enemy-owned shot 0x40000002 and power = the owner's ATK) -> 0x40000202, no bit 8:
#   NOT breakable by the player's attacks (rule 9). The emitter's vt+0x90 value (+0x188) is overwritten on the first update.
# - load 0x824dc628: one anim part on the shade's own anim 5 (frames 22..29, the mist puff; loop INFERRED as the death mist).
# - update 0x824dc668 state 0: position = start, age 0, hit on (+0x1a5), scale = +0x190 (0), speed = frand(-10, 10) + 120 (0x821c3110), angle =
#   the dir's angle + frand(-0.5, 0.5) x spread, velocity = (sin, cos)(angle) x speed (= dir turned by the jitter).
#   state 1: scale = 3 age (0x821be748) while below +0x194 (1.0); past the range (straight distance from the start) or after a wall contact the
#   fade += frand(0, 4) + 30 per frame (0x821c070c, 0x821bfa84); alpha = 255 - fade, hidden below 0; the point pos + 10 x unit(velocity)
#   (0x821f89d0) probed with the wall edge 0x823c2720 (x) and the floor probe 0x823c2d80 (y): inside -> wall flag + a push value (clamped
#   to >= -15; the exe's x clamp writes the y push, kept), velocity += push x 8 (0x821c0328) per frame; removed at age > 10 s or alpha <= 0.
# - box 0x824dd2b0: square +-5 (0x821f8a10) while hit is on and alpha >= 127.5; vt+0x84 0x824dd4a0 (after its hit lands): hit off.
class_name FrozenBreathParticle extends Node2D
const DIR := "res://assets/enemies/oferia"
const ANIM := "a005"
const HALF := 5.0
const SPEED := 120.0
const SPEED_JITTER := 10.0
const GROW := 3.0
const SCALE_END := 1.0
const FADE_BASE := 30.0
const FADE_RAND := 4.0
const PROBE := 10.0
const PUSH_K := 8.0
const PUSH_MIN := -15.0
const LIFE := 10.0
static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null

var dir := Vector2.RIGHT          # +0x164
var spread := PI / 6.0            # +0x174
var range_px := 60.0              # +0x178
var vel := Vector2.ZERO           # +0x44
var start := Vector2.ZERO         # +0x16c
var age := 0.0                    # +0x180
var fade := 0.0                   # +0x18c
var alpha := 255.0
var sc := 0.0
var wall := false                 # +0x1a4
var atk := 0.0
var flags := 0x40000202           # 0x40000002 (enemy shot) | 0x200 (ice); no target bit 8
var harmful := true               # +0x1a5
var dead := false
var hit: StageHit = null
var is_solid: Callable = Callable()
var spr: AnimatedSprite2D = null
var rng := RandomNumberGenerator.new()
var _state := 0

func _ready() -> void:
	rng.randomize()
	z_index = 5
	if _sf == null and FileAccess.file_exists(DIR + "/object.json"):
		_sf = OpdLoader.load_object(DIR)
		_mat = OpdLoader.make_material(DIR)
	if _sf != null:
		spr = StepSprite.new()
		spr.sprite_frames = _sf
		spr.material = _mat
		spr.centered = false
		spr.frame_changed.connect(_place)
		add_child(spr)
		_sf.set_animation_loop(ANIM, true)
		spr.play(ANIM)
		_place()
		spr.scale = Vector2.ZERO

func _place() -> void:
	if spr != null:
		spr.offset = _sf.get_meta("offsets")[spr.animation][spr.frame]

func on_player_hit() -> void:   # vt+0x84 0x824dd4a0
	if _state == 1:
		harmful = false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if _state == 0:
		start = position
		age = 0.0
		harmful = true
		var speed := rng.randf_range(-SPEED_JITTER, SPEED_JITTER) + SPEED
		vel = dir.normalized().rotated(rng.randf_range(-0.5, 0.5) * spread) * speed
		_state = 1
		return
	var f := dt * 60.0
	if age * GROW < SCALE_END:
		sc = age * GROW
	if position.distance_to(start) > range_px or wall:
		fade += (rng.randf_range(0.0, FADE_RAND) + FADE_BASE) * f
	alpha = 255.0 - fade
	if spr != null:
		spr.visible = alpha >= 0.0
		spr.modulate.a = clampf(alpha, 0.0, 255.0) / 255.0
		spr.scale = Vector2(sc, sc)
	var u := vel.normalized()
	var push := Vector2.ZERO
	if hit != null:
		var q := position + u * PROBE
		if vel.x >= 0.0 and hit.edge_r(int(q.x), int(position.y), true) <= -1:
			push.x = hit.edge_r(int(q.x), int(position.y), true)
			wall = true
		elif vel.x < 0.0 and hit.edge_l(int(q.x), int(position.y), true) >= 1:
			push.x = hit.edge_l(int(q.x), int(position.y), true)
			wall = true
		if vel.y >= 0.0 and hit.floor_ofs(int(position.x), int(q.y), false, true) < 0:
			push.y = hit.floor_ofs(int(position.x), int(q.y), false, true)
			wall = true
		elif vel.y < 0.0 and hit.ceil_ofs(int(position.x), int(q.y), true) > 0:
			push.y = hit.ceil_ofs(int(position.x), int(q.y), true)
			wall = true
	elif is_solid.is_valid() and is_solid.call(position + u * PROBE):
		wall = true
	if push.y < PUSH_MIN:
		push.y = PUSH_MIN
	if push.x < PUSH_MIN:
		push.y = PUSH_MIN   # the exe's x clamp writes the y push (0x824dcc44..)
	vel += push * PUSH_K
	if age > LIFE or alpha <= 0.0:
		dead = true
		harmful = false
		queue_free()
		return
	age += dt
	position += vel * dt
	ShotTileHit.through(self, is_solid, position)

func hit_rects() -> Array:
	if harmful and not dead and alpha >= 127.5:
		return [Rect2(position - Vector2(HALF, HALF), Vector2(2 * HALF, 2 * HALF))]
	return []

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824dd4a0): the shot touched Alucard's guard region.
## AL-P3-2 (shield.md "Route order"): the velocity the guard route leaves: knock x unit(vel) while knock > 0 and vel != 0, else reversed.
static func guard_velocity(vel: Vector2, knock: float) -> Vector2:
	if knock > 0.0 and vel != Vector2.ZERO:
		return vel.normalized() * knock
	return -vel

func on_guarded(knock := 0.0) -> void:   # vt+0x84 0x824dd4a0: new velocity, hit off
	vel = guard_velocity(vel, knock)
	on_player_hit()

func on_guarded_second() -> void:
	on_guarded(0.0)
