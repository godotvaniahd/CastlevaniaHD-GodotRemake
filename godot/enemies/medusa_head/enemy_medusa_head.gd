# Medusa Head ("medusa") per docs/enemies/medusa.md (vtable 0x821e3288, Load 0x822d8bf8, set.dat/zone param 0x822d8bb8, Init 0x822d8c68, Think 0x822d9000,
# Reset 0x822da368, damaged 0x822da300, OnDeath 0x822da318, boxes 0x822da478). A zone enemy: the zone (medusa_zone.gd, exe class 0x821e2d18) pools the heads, wakes
# them when a player is inside its rect and respawns the dead ones. A head waits its start delay, fades in at a zone edge, flies across the zone on a sine-like
# weave (sideways speed ramps to its own 60..100 px/s, the vertical speed bounces between +-2 px per frame) and fades out past the far edge, then starts again.
# Art faces LEFT (vt+0x70 flip 0 when facing < 0, 2 when facing right); the exe point = the frame pivot (8, 16). The OPD has 4 frames: anim 0 = 0/1, anim 1 = 2/3.
# Param (0xf3fc = param & 0xf): 0 plain, 2 = stone variant (palette 1 + hit flag 0x8000), 1 = stone variant on a 1-in-2 roll per spawn.
class_name EnemyMedusaHead extends EnemyBase

const PIVOT := Vector2(8, 16)
func _init() -> void:
	origin_shift = -PIVOT
	art_dir = -1
func _pivot_x() -> float:
	return 0.0

const S_HIDDEN := 0                    # +0xf3a4: positions the head and rolls its variant / weave
const S_WAIT := 1                      # waits the start delay (+0xf438)
const S_APPEAR := 2                    # one update: face the far side, SE 0x3d, anim 1, alpha 0
const S_FLY := 3
const S_DYING := 4                     # one update (OnDeath sets it): effects, then 5
const S_GONE := 5                      # hidden; the zone resets it

const SPEED_BASE := 80.0               # Load 0x822d8bf8: 80 + rand(-200, 200) x 0.1 (0x821d64d0, 0x821037d8)
const ACCEL_STEP := 0.08               # +0xf410 (0x821c5f20), px per frame^2 (60 Hz)
const VY_LIMIT := 2.0                  # +0xf414 (0x821d8f38), px per frame
const RAMP := 0.7                      # speed ramp: ramp += max x dt x 0.7 (0x82103bc8)
const FRAMES := 60.0                   # 0x821c3000: the vertical terms are per 60 Hz frame
const FADE_IN := 100.0                 # alpha per second (0x821c4464)
const FADE_OUT := 600.0                # alpha per second (0x821c6d4c)
const BOX_ALPHA := 127.5               # vt+0x9c registers the box only from here (0x821ec750)
const SE_APPEAR := 0x3d                # SE_EN_GHOST_SHUTSUGEN
const SE_FLY := 0x9c                   # SE_EN_MED_HEAD_FLY (handle sound, position refreshed once a second)
const SE_DEATH_A := 0x9d               # SE_EN_MED_HEAD_OUT
const SE_DEATH_B := 0x38               # SE_EN_ZAKO_OUT_SMALL
const FLAGS_PLAIN := 0x40000009
const FLAGS_STONE := 0x40008009        # 0x8000 = stone
const BURST_DY := 3.0                  # 0x821f8a40 lane
const BURST_R := 7.0                   # 0x821d87bc
const BURST_DUR := 0.3                 # 0x821c1240
const BURST_SCALE := 6.0               # count = int(+0x88 scale 1.0 x 6) + 1 (0x821bd5bc)
const BLOB_COLOR := Color(1.0, 0.8, 127.0 / 255.0)   # 0xffcc7fcc (blob +0xb8)
const BLOB_ALPHA := 204.0
const SPARK_V := Vector2(0, -5)        # 0x821d8f54
const SPARK_ACC := Vector2(100, 400)   # -frand(100, 400) (0x821c4464 / 0x821eb7e0)
const PALETTE_STONE := 1               # sprite vt+0x6c(1): +0x54 palette shift

var param := 0                         # +0xf3fc via vt+0x4c (zone byte enemyParam & 0xf)
var stone := false                     # +0xf400
var max_speed := 80.0                  # +0xf408
var ramp := 0.0                        # +0xf3ec
var vy := 0.0                          # +0xf3d8 px per frame
var accel := 0.0                       # +0xf3d4
var delay := 0.0                       # +0xf438
var timer := 0.0                       # +0xf3e4
var alpha_v := 0.0                     # +0xf404
var faded_in := false                  # +0xf3f1
var dead_flag := false                 # +0xf40c
var zone := Rect2()                    # +0xf428 x0, +0xf42c x1, +0xf430 y0, +0xf434 y1 (position = x0 / y0, size = extents)
var side_left := false                 # +0xf43c / +0xf43d: spawn side the zone asks for (both false = no wish)
var side_right := false
var se_loop: AudioStreamPlayer2D = null
var se_loop_on := false                # handle +0xf41c != -1
var se_t := 0.0                        # +0xf420
var coop := false                      # F (0x8243f6d0)

## A single part has ordinal zero. The init and draw passes each add the
## object term. Heads enter the front band in ascending stage allocation
## order, so sibling order preserves the fractional depth within that band.
var part_depth: float = 25000.0
var _loop_wrapped: bool = false

func _on_loop_wrap() -> void:
	_loop_wrapped = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	var object_order: int = get_parent().enemy_count if get_parent() is StageObjects else maxi(0, get_index())
	part_depth = 25000.0 + 0.002 * float(object_order & 0xffff)
	z_index = DrawOrder.layer_depth(5, part_depth)
	spr.animation_looped.connect(_on_loop_wrap)
	max_speed = SPEED_BASE + float(rng.randi_range(-200, 199)) * 0.1

func _exit_tree() -> void:
	_se_stop()

# Init 0x822d8c68: flip from the facing, part 0 hidden until the appear update.
func _init_state() -> void:
	state = S_HIDDEN
	spr.visible = false
	# The native two-step loop wraps at 19 / 59.94 seconds.
	play(0, true, 59.94 / OpdLoader.TICK_RATE)

func _set_alpha(a: float) -> void:
	spr.modulate = Color(1, 1, 1, clampf(a, 0.0, 255.0) / 255.0)

func _tp() -> Vector2:
	return position

# ---- vt+0x70 Think 0x822d9000
func _think(dt: float) -> void:
	match state:
		S_HIDDEN: _hidden()
		S_WAIT: _wait(dt)
		S_APPEAR: _appear()
		S_FLY: _fly(dt)
		S_DYING: _dying()
		S_GONE: _gone()

# State 0: place the head on a zone edge, roll the variant and the weave.
func _hidden() -> void:
	visible = false
	timer = 0.0
	se_t = 0.0
	var left := false
	if not coop and side_left and not side_right:
		left = true
	elif not coop and side_right and not side_left:
		left = false
	else:
		left = rng.randi_range(0, 1) == 0     # rand(0, 2) == 0 -> x0
	var x0 := zone.position.x
	var x1 := zone.end.x
	var x := x0 if left else x1
	# the exe then snaps x to the edge on the side of the zone middle the point is on (identity for an edge)
	x = x1 if x >= (x1 - x0) * 0.5 + x0 else x0
	var y0 := int(zone.position.y)
	var y1 := int(zone.end.y)
	var y := float(rng.randi_range(y0, maxi(y0, y1 - 1)))
	position = Vector2(x, y)
	_roll_variant()
	accel = rng.randf_range(3.0, 70.0) * RAMP
	if rng.randi_range(0, 1) == 0:
		accel = -accel
	state = S_WAIT

func _roll_variant() -> void:
	stone = false
	if param == 2:
		stone = true
	elif param == 1:
		stone = rng.randi_range(0, 1) == 0
	_set_palette(PALETTE_STONE if stone else 0)

func _set_palette(v: int) -> void:
	var m := spr.material
	if m is ShaderMaterial:
		m.set_shader_parameter("palette_offset", v)

# State 1: wait the start delay.
func _wait(dt: float) -> void:
	alpha_v = 0.0
	vel = Vector2.ZERO
	timer += dt
	if timer < delay:
		return
	timer = 0.0
	state = S_APPEAR

# State 2: face the far side, sound, anim 1, alpha 0.
func _appear() -> void:
	visible = true
	spr.visible = true
	var mid := (zone.end.x - zone.position.x) * 0.5 + zone.position.x
	facing = -1 if mid <= position.x else 1
	SePlayer.play(SE_APPEAR, Vector2(int(position.x), int(position.y)))
	_loop_wrapped = false
	play(1, true)
	state = S_FLY
	_set_alpha(0.0)
	faded_in = false
	accel = rng.randf_range(3.0, 70.0) * 0.01
	if rng.randi_range(0, 1) == 0:
		accel = -accel
	ramp = 0.0

# State 3: the flight.
func _fly(dt: float) -> void:
	ramp += max_speed * dt * RAMP
	if ramp >= max_speed:
		ramp = max_speed
	var dir := -1.0 if facing < 0 else 1.0
	vel = Vector2(ramp * dir, 0.0)
	timer += dt
	if not se_loop_on:
		_se_start()
	else:
		se_t += dt
		if se_t >= 1.0:
			se_t -= 1.0
			_se_move()
	if vy >= VY_LIMIT:
		accel = -ACCEL_STEP
	elif vy < -VY_LIMIT:
		accel = ACCEL_STEP
	vy += (ramp / max_speed) * accel * dt * FRAMES
	# Sample the sign only after the previous draw wrapped the two-step loop.
	if _loop_wrapped:
		_loop_wrapped = false
		play(1 if vy < 0.0 else 0, true)
	position.y += vy * dt * FRAMES
	var gone := (vel.x < 0.0 and position.x < zone.position.x) or (vel.x > 0.0 and zone.end.x < position.x)
	if faded_in and gone:
		alpha_v -= dt * FADE_OUT
		if alpha_v <= 0.0:
			_set_alpha(0.0)
			alpha_v = 0.0
			visible = false
			delay = 0.0
			_se_stop()
			state = S_HIDDEN
		else:
			_set_alpha(alpha_v)
		return
	if faded_in:
		return
	alpha_v += dt * FADE_IN
	if alpha_v < 255.0:
		_set_alpha(alpha_v)
		return
	_set_alpha(255.0)
	alpha_v = 255.0
	faded_in = true

func _se_start() -> void:
	se_t = 0.0
	se_loop_on = true
	var cue := SePlayer.cue(SE_FLY)
	SePlayer.played.append(cue)
	if SePlayer.played.size() > 64:
		SePlayer.played.pop_front()
	if not SePlayer.enabled or cue == "":
		return
	var s := SePlayer.stream(cue)
	var host := get_parent()
	if s == null or host == null:
		return
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = false   # RQ-medusa-1: one 2.2 s sound per appearance; the handle stays taken (se_loop_on) until the fade-out or death, so it does not start again
	se_loop = AudioStreamPlayer2D.new()
	se_loop.stream = s
	se_loop.max_distance = SePlayer.DIST_MAX
	se_loop.attenuation = 0.0   # the level carries the exe distance curves (SePlayer.level_db, AUDIO.md "Distance curves")
	se_loop.volume_db = SePlayer.level_db(cue, global_position)
	se_loop.position = Vector2(int(position.x), int(position.y))
	se_loop.autoplay = true   # plays when it enters the tree (the host may still be being added in the first frame)
	host.add_child(se_loop)

func _se_move() -> void:
	if se_loop != null and is_instance_valid(se_loop):
		se_loop.position = Vector2(int(position.x), int(position.y))
		se_loop.volume_db = SePlayer.level_db(SePlayer.cue(SE_FLY), se_loop.global_position)   # 0x82591d70: the distance level too

func _se_stop() -> void:
	se_loop_on = false
	if se_loop != null and is_instance_valid(se_loop):
		se_loop.stop()
		se_loop.queue_free()
	se_loop = null

# ---- vt+0x84 0x822da300 (a flag nothing reads) / vt+0x88 0x822da318: base OnDeath, then state 4
func _on_death() -> void:
	dead_flag = true
	state = S_DYING

# State 4 0x822d9000: SE 0x9d + 0x38, the p_com00 spark, the flame-blob burst; HP <= 0 only.
func _dying() -> void:
	vel = Vector2.ZERO
	if hp <= 0.0:
		var at := Vector2(int(position.x), int(position.y))
		SePlayer.play(SE_DEATH_A, at)
		SePlayer.play(SE_DEATH_B, at)
		var par := get_parent()
		var s := FxSprite.spark(par, 0, position, 5)   # vt+0x38(5) = render layer 5 (PS3-medusa-1)
		if s != null:
			s.vel = SPARK_V
			s.accel = Vector2(0, -rng.randf_range(SPARK_ACC.x, SPARK_ACC.y))
		FxBurst.start(par, position + Vector2(0, BURST_DY), BURST_R, BURST_DUR, int(BURST_SCALE) + 1, _blob.bind(par))
	hp = 0.0
	state = S_GONE

func _blob(at: Vector2, par: Node) -> void:   # factory 0x822da218: a flame blob, drift (frand(-1, 1), -frand(3, 4)), colour 0xffcc7fcc
	FxBlob.spawn(par, at, Vector2(rng.randf_range(-1.0, 1.0), -rng.randf_range(3.0, 4.0)), Vector2.ONE, BLOB_COLOR, 0.0, BLOB_ALPHA)

# State 5: hidden; the removed flag (+0x1d2, set by the exe Kill at once) is raised here, two updates after the kill.
func _gone() -> void:
	_se_stop()
	visible = false
	delay = 0.0
	vel = Vector2.ZERO
	removed = true

# Reset 0x822da368 (called by the zone): only from the gone state of a dead head.
func _reset() -> void:
	if state == S_GONE and dead_flag:
		state = S_WAIT
		visible = true
		spr.visible = true
		dead_flag = false
		timer = 0.0
		faded_in = false
		play(1, true)
		_set_alpha(0.0)
		alpha_v = 0.0
		vy = 0.0
		removed = false

# vt+0x9c 0x822da478: one box of the OPD frame (1 box = body and contact), only from alpha 127.5, flags 0x40000009 (stone variant 0x40008009).
func boxes() -> Array:
	if state >= S_DYING or removed or alpha_v < BOX_ALPHA or not visible:
		return []
	return super.boxes()

func contact_flags() -> int:
	return FLAGS_STONE if stone else FLAGS_PLAIN

## The body box opens halfway through the fade. A reused slot may also
## change between a plain and a petrifying head without changing its frame.
func net_extra() -> Array:
	return [alpha_v, stone]

func net_apply_extra(a: Array) -> void:
	alpha_v = float(a[0])
	stone = bool(a[1])
	_set_alpha(alpha_v)
	_set_palette(PALETTE_STONE if stone else 0)
