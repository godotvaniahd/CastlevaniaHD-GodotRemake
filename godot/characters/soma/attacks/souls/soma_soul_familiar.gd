# Shared part of Soma's two exe familiars (RB guardian souls), Bat 0x82579600 and Ghost 0x8257adf8: both classes are the same code with other numbers.
# Read 2026-12-25 from pre-update 0x82579a30 / 0x8257b228, update 0x82579c00 / 0x8257b6e0, start 0x82579950 / 0x8257b148 (docs/attacks/soul/bat.md "Exe read, whole class").
#  Every update first takes the owner's centre and his mirror byte (0x82449f80): the anchor is centre + (30, -50), x negated while he looks right (+0x1e0 = 2), so the familiar
#  floats BEHIND him and changes side when he turns; the part is drawn with that flip too (the art looks left).
#  State 0 makes the trail, 1 puts it at centre + (30, -70) (x as above), 2 follows, 3 attacks (`_attack`).
#  Search: a 1-in-100 roll per update, faded in and with the cooldown spent, arms it (+0x1ed). It stays armed: every update the hurt boxes round the familiar are searched until one is
#  found (+0x1ec). The target's aim point is read once, on the next pre-update, and the attack goes to that point. The cooldown (3 s) only runs while following.
#  Alpha is a byte: +400 dt per following update up to 255, and once released -600 dt on top of it (10 down, 6 up: about 1.05 s), only in the states that fade (`_fading`).
class_name SomaSoulFamiliar extends Node2D

const OFFSET_SPAWN := Vector2(30.0, -70.0)
const OFFSET_ANCHOR := Vector2(30.0, -50.0)
const ORBIT := Vector2(20.0, 30.0)
const FADE_IN := 400.0
const FADE_OUT := 600.0
const COOLDOWN := 3.0

var owner_point: Callable = Callable()   # owner centre (0x82448730)
var owner_facing: Callable = Callable()  # -> 1 right / -1 left
var targets: Callable = Callable()       # -> Array of enemies
var stage_hit: StageHit = null
var idx := 1
var n := 1
var power := 0.0
var phase := 0.0                 # +0x1a8
var alpha := 0.0
var faded_in := false            # +0x1e4
var state := 0                   # +0x170: 0 trail, 1 place, 2 follow, 3 attack
var sub := 0                     # +0x174
var speed := 0.0                 # +0x1a0
var cruise := 0.0                # +0x1a4
var heading := PI / 2.0          # +0x1c4, radians (acos of the zero vector at the start)
var att_t := 0.0                 # +0x1ac
var cooldown := 0.0              # +0x1c8
var centre := Vector2.ZERO       # +0x178
var goal := Vector2.ZERO         # +0x180: the anchor, worked out at the end of an update for the next one
var facing := 1                  # +0x1e0: 2 = looks right
var armed := false               # +0x1ed
var found := false               # +0x1ec
var target: Node2D = null        # +0x1f0
var target_pos := Vector2.ZERO   # +0x188, zero = not read yet
var attack_dir := Vector2.ZERO   # +0x190
var rng := RandomNumberGenerator.new()
var leaving := false             # +0x1e5
var dead := false
var vel := Vector2.ZERO
var mirror := false              # part flip bit 1
var spr: AnimatedSprite2D = null
var dtrail: AfterimageTrail = null   # SO-G9c: anim afterimage of part 0 (0.3, 1.0, 0.1), moved every update, restarted when the fade-in reaches 255, stopped at the ending, freed with the familiar

# --- what the two classes differ in ---
func _dir_path() -> String: return ""
func _anim() -> int: return 0
func _range() -> float: return 0.0           # search radius (0x82533fa0)
func _orbit_angle() -> float: return phase
func _speed_step() -> float: return 1.0      # per update toward the cruise speed
func _turn_step() -> float: return 0.0       # rad per update
func _drift() -> float: return 0.0           # added to the follow step
func _fading() -> bool: return state == 2
func _attack(_dt: float, _f: float) -> void: pass
func _attack_from(_step_speed: float) -> void: pass
func _animate() -> void: pass

static func count_for(type: int) -> int:
	return SomaSoulSniper.count_for(type)

func _setup(i: int, count: int, p_facing: int, dmg: float, origin: Vector2) -> void:
	idx = i
	n = count
	facing = -1 if p_facing < 0 else 1
	power = dmg
	centre = origin
	position = origin
	z_index = DrawOrder.FRONT   # layer 5 (0x82579950, 0x8257b148)
	modulate.a = 0.0

func _ready() -> void:
	if not FileAccess.file_exists(_dir_path() + "/object.json"):
		return
	spr = StepSprite.new()
	spr.sprite_frames = OpdLoader.load_object(_dir_path(), true)   # object position = canvas pivot (SPRITES.md "Frame pivot")
	spr.material = OpdLoader.make_material(_dir_path())
	spr.centered = false
	spr.play("a%03d" % _anim())
	spr.frame_changed.connect(_place_spr)
	_place_spr()
	add_child(spr)
	dtrail = AfterimageTrail.new()
	dtrail.setup(spr.sprite_frames, _anim(), spr.material)
	dtrail.z_index = -1
	dtrail.free_when_done = true
	dtrail.set_process(false)
	add_child(dtrail)
	dtrail.start(0.3, 1.0, 0.1)

func release() -> void:
	leaving = true

func _behind(v: Vector2) -> Vector2:
	return Vector2(-v.x if facing > 0 else v.x, v.y)

func _place_spr() -> void:
	if spr != null and spr.sprite_frames != null:
		var offs: Dictionary = spr.sprite_frames.get_meta("offsets")
		SpriteFlip.place(spr, offs[spr.animation][spr.frame], mirror)

func _look(right: bool) -> void:
	if mirror != right:
		mirror = right
		_place_spr()

func _frame_rects() -> Array:
	var out := []
	if spr != null and spr.sprite_frames != null:
		for b in HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame):
			out.append(SpriteFlip.box(b, position, mirror))
	return out

func search_roll() -> bool:   # SO-G3: vt+0x4cc(0, 100) = 0..99, fires when r == 0 (1 in 100 per update)
	return rng.randi() % 100 == 0

func _alive(e: Variant) -> bool:
	return is_instance_valid(e) and not e.removed and e.visible and e.hp > 0.0

## The search 0x82533fa0 + filter 0x8257b3f8: the first hurt box the growing circles meet; it must be in the owner's room.
func pick_target() -> Node2D:
	if not targets.is_valid():
		return null
	var regions: Array = []
	for e in targets.call():
		if _alive(e):
			for hb: Rect2 in e.hurt_boxes():
				regions.append([hb, e])
	var room := stage_hit.room_px(Vector2i(centre)) if stage_hit != null else -1
	var c := RingSearch.pick(position, regions, stage_hit, room, _range())
	return null if c.is_empty() else c[1]

func _turn(to: Vector2, f: float) -> void:   # 0x8224ee38: at most one step toward the angle, wrapped at +-pi
	var d := wrapf((to.angle() if to != Vector2.ZERO else PI / 2.0) - heading, -PI, PI)
	var m := _turn_step() * f
	heading = wrapf(heading + clampf(d, -m, m), -PI, PI)

func _pre_update() -> void:
	if owner_point.is_valid():
		centre = owner_point.call()
	if owner_facing.is_valid():
		facing = -1 if int(owner_facing.call()) < 0 else 1
	if found:
		if _alive(target):
			target_pos = EnemyAimPoint.of(target)
		else:
			found = false

func step(dt: float) -> void:
	if dead:
		return
	_pre_update()
	var f := dt * 60.0
	match state:
		0:
			state = 1
		1:
			_look(facing > 0)
			position = centre + _behind(OFFSET_SPAWN)
			goal = position
			state = 2
			return
		2:
			_follow(dt, f)
		3:
			_attack(dt, f)
	if leaving and _fading() and _fade_out(dt):
		return
	if state > 1:
		var a := _orbit_angle()
		goal = centre + _behind(OFFSET_ANCHOR) + Vector2(cos(a), sin(a)) * ORBIT
		phase += dt
	position += vel * dt
	modulate.a = alpha / 255.0
	if is_instance_valid(dtrail):
		dtrail.record(global_position, mirror, 0.0)
		dtrail._process(dt)

func _follow(dt: float, f: float) -> void:
	if armed:
		target_pos = Vector2.ZERO
		target = pick_target()
		if target != null:
			found = true
			armed = false
	_animate()
	speed = move_toward(speed, cruise, _speed_step() * f)
	alpha = minf(floorf(alpha + FADE_IN * dt + 1e-4), 255.0)
	if alpha >= 255.0 and not faded_in:
		faded_in = true
		if is_instance_valid(dtrail) and not leaving:
			dtrail.start(-1.0, -1.0, -1.0)   # 0x82233d28(-1, -1, -1): clears the samples, recording on
	_look(facing > 0)
	var to := goal - position
	var v := minf(speed, to.length()) + _drift()
	_turn(to, f)
	vel = Vector2.from_angle(heading) * v
	cooldown -= dt
	if search_roll() and faded_in and cooldown <= 0.0:
		armed = true
	if found and target_pos != Vector2.ZERO:
		_attack_from(v)
		cooldown = COOLDOWN
		state = 3
		sub = 0

## True when the familiar is gone.
func _fade_out(dt: float) -> bool:
	if is_instance_valid(dtrail) and dtrail.shown:
		dtrail.stop()
	alpha = floorf(alpha - FADE_OUT * dt + 1e-4)
	if alpha > 0.0:
		return false
	alpha = 0.0
	modulate.a = 0.0
	dead = true
	queue_free()
	return true
