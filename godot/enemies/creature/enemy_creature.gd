# The Creature ("frank", sprite set frank) per docs/enemies/frank.md. An OPD enemy (canvas-origin frames, a second part for the arm cannon)
# driven by a state-function pointer (+0xf3f8, Think 0x82316600). Once it notices the player (same room, or within 256 px with a clear line,
# or a hit) it decides from the idle (0x82316e80), waits 1 s and acts: walk forward / back (40 px/s steps), turn, an electric bolt that runs
# along the floor, an arm cannon aimed at the player for 2 s that fires a cannonball (with recoil), a grab, or a leap onto the player's floor.
class_name EnemyCreature extends EnemyBase

const S_IDLE := 0        # 0x823178c8 anim 0 loop, decide
const S_NEXT := 1        # 0x823179e8 1 s, then the pick (+0xf404)
const S_FWD := 2         # 0x82317d20
const S_BACK := 3        # 0x82317e70
const S_TURN := 4        # 0x82317fc8
const S_GRAB := 5        # 0x823180e8
const S_HOLD := 6        # 0x82318528
const S_BOLT := 7        # 0x82318be8
const S_BOLT_RUN := 8    # 0x82318d60
const S_BOLT_END := 9    # 0x82318e20
const S_CANNON := 10     # 0x82318ef0
const S_CANNON_UP := 11  # 0x82318fe8
const S_AIM := 12        # driver 0x82315320 (the state run from the driver)
const S_FIRE := 13       # 0x823191b0
const S_RECOIL := 14     # 0x82319390
const S_CANNON_END := 15 # 0x823195f8
const S_JUMP := 16       # 0x823196f8
const S_AIR := 17        # 0x823198e8
const S_LAND := 18       # 0x82319e08
const S_DEATH := 19      # 0x82319f50
const S_FADE := 20       # 0x8231a0f0
const S_CHUNK := 21      # 0x8231a298
const S_SCATTER := 22    # 0x8231a520
const S_GONE := 23

const NOTICE := 256.0               # 0x821d9a34 (with a clear line)
const NEAR := 5.0                   # 0x821d8700
const MID := 60.0                   # 0x821c3000
const FAR := 150.0                  # 0x821c4468
const VERY_FAR := 250.0             # 0x821c4440
const PATH := 64.0                  # 0x821d6c94 (0x8231acd8)
const GRAB_PATH := 50.0             # 0x821c4524 (0x8231ab28)
const RECOIL_PATH := 32.0           # 0x821bf810 (0x8231ae30, behind)
const NEXT_T := 1.0
const WALK_V := 40.0                # 0x821d8f34
const WALK_T := [0.36, 0.61, 0.96, 1.18]   # 0x821da204..0x821da210: moving in [0.36, 0.61) and [0.96, 1.18), then idle
const TURN_T := 0.35                # 0x821d4f7c
const GRAB_T := [0.78, 1.05, 2.1]   # 0x821dd6ac, 0x821dd690, 0x821c0aac
const HOLD_T := [0.1, 0.2, 0.3, 0.8, 1.1]   # driver windows 0x821037d8 .. 0x821c4a90
const HOLD_FX := [Vector2(54, 7), Vector2(54, -17), Vector2(50, -23), Vector2(50, -23), Vector2(50, -23)]   # 0x8231af80: per window, from part 0's point (x by facing)
const BOLT_RAISE := 1.0            # 0x82102fdc
const BOLT_SHOT := 2.48             # 0x821dfb5c
const BOLT_HOLD := 4.5              # 0x821da284
const BOLT_HAND := Vector2(37.0, -34.0)   # 0x82315320: hand x 37 (0x821da28c) by facing, y + -34 (0x821f9870..7c, four equal lanes), from BODY_POINT
# Part 0's point (vt+0x48) = the frame pivot (73, 67) of every body frame (the OPD header pivot), 45 px above the Godot position (canvas
# (73, 112), the feet; Init part offset (0, -45), BT-2f). The hand offsets are from it: the bolt hand (37, -34) lands on the raised hand's ball of frames 24..30 and the grab
# rect on the reaching arm of frames 7..10 (checked against the art 2026-11-09); from the feet they were 44 px too low.
const BODY_POINT := Vector2(0.0, -45.0)
const GRAB_BOX := Vector2(54.0, 45.0)     # 0x823180e8: the 0x40000000 query = box record 0x821e10c0 kind 1 from the body point to + (54 x facing (0x821da240), 45 (0x821f8a80))
const SLAM_HALF := 16.0                   # 0x82316720: +-16 (0x821f89f0) around the body point while the hold timer is in [0.8, 1.1) s
const SLAM_POWER := 1.3                   # 0x821da27c (x ATK)
const SLAM_FLAGS := 0x40020101
const END_T := 0.28                 # 0x821da288
const CANNON_T := 0.48              # 0x821da294
const CANNON_UP_T := 0.18           # 0x821da298
const AIM_T := 2.0                  # 0x821d8f38
const CANNON_PIVOT := Vector2(-8.0, -72.0)   # 0x82903a00 / 0x82903a04 (x by facing)
const MUZZLE := 20.0                # 0x821f8990
const RECOIL_V := 100.0             # 0x821d8780 (-100 x facing)
const RECOIL_DAMP := 5.0            # 0x821f8a10
const AIM_RATE := PI * 0.25         # PS3-frank-3: cannon turn rate toward the target (rad/s)
const UNWIND_START := 1.0
const UNWIND := 2.0 / 3.0           # 0x821db770
const RECOIL_END := 2.5             # 0x821d4ac4
const JUMP_T := 0.4                 # 0x821c06c4
const JUMP_VY := 240.0              # 0x828f6b0c
const JUMP_VX_K := 1.4              # 0x828f6b10
const JUMP_G1 := 480.0              # 0x828f6b08, until 0.5 s
const JUMP_G2 := 240.0              # 0x829208bc (= 480 x 0.5), 0.5 .. 0.9 s
const JUMP_G3 := 3000.0             # 0x821da2d8, from 0.9 s (landing time from 0x821e0124 / 0x821e0128)
const LAND_REACH := 200.0           # 0x821d7aa4 (0x82317540)
const LAND_T := 1.28                # 0x821da2c4
const DEATH_T := 1.85               # 0x821da2e0
const FADE_T := 0.3                 # 0x821df7c8 = 1 / 0.3
const CHUNK_T := 1.0                # 0x8231a298: timer +0xf3e8 >= 1.0 (0x82102fdc) -> scatter 0x8231a520
const SHOT_POWER := 1.25            # 0x821c866c
const CHUNK_FRAME := 95

const TRAIL := Vector3(0.2, 1.0, 0.04)   # 0x82233d28(life 0x82103d38, scale0 0x82102fdc, interval 0x821d5368)

const SE_GRAB := 0x8a
const SE_BOLT := 0x88
const SE_JUMP := 0x80
const SE_LAND := 0x7e
const SE_FADE := 0x86
const SE_CHUNK := 0x85
const SE_SCATTER := 0x7d
const SE_PIECE := 0x36         # vt+0xa4 0x8231a7a0: a piece hits the terrain (and the head's 2nd contact)
const SE_HEAD_BOUNCE := 0x68   # vt+0xa4: the head piece's first contact

# Death pieces (0x8231a520): table 0x82903a08 filled by the static init 0x827dde28 (degrees x 0x828f6b14): {spin deg/s, angle deg, speed px/s}
# per part of frame 95, 14 parts in OPD order. CONFIRMED 2026-11-09 (listing 0x8231a5f4..0x8231a6d4 + 0x827dde28).
const PIECES := [[-90, 80, 130], [-90, 70, 150], [-90, 20, 100], [0, 90, -10], [0, 90, 10], [90, 175, 40], [-90, 5, 40],
	[90, 160, 100], [-360, 90, 60], [-360, 70, 200], [360, 110, 200], [90, 100, 130], [90, 110, 150], [-600, 90, 200]]
const PIECE_REST := 0.6        # 0x821c5144 (0x82247d00 f2)
const PIECE_G := 250.0         # +0xf354 = 0x821c4440, set at the scatter
const HEAD_PIECE := 13         # the piece whose 2nd terrain contact ends the enemy (+0xf448)

# Death effects (0x8231b5a8 impact burst + 0x8224f498 chunk effect; values CONFIRMED 2026-11-02, built with FxBurst / FxSprite).
const BURST_R := 15.0        # 0x821c4528
const BURST_T := 0.05        # 0x821bfa40
const BURST_N := 6
const SPARK_SPD := [0.0, 80.0]      # 0x8231bae0: 0x821030c4 .. 0x821d64d0
const SMOKE_SPD := [30.0, 90.0]     # 0x8231bc30: 0x821bfa84 .. 0x821dab1c
const BURST_SCALE := 2.0            # 0x821d8f38
const CHUNK_BURST_T := 0.8      # 0x821c497c (0x8224f498 duration)
const CHUNK_N := 30         # 0x1e

var t := 0.0                 # +0xf3e8
var enter := true            # +0xf3fc
var noticed := false         # +0xf3f4
var next_state := S_IDLE     # +0xf404
var last_attack := -1        # +0xf400
var aim := 0.0               # +0xf424 cannon angle (Godot: radians from the facing direction, up negative)
var unwind := 0.0            # +0xf428
var land_at := Vector2.ZERO  # +0xf43c (only its x is used by the leap)
var land_t := 0.0            # +0xf438
var trail: AfterimageTrail = null   # +0xf450
var _se_once := false        # +0xf460
var _grab_done := false
var _hold_fired := 0         # +0xf414 per window: bit n = the burst of hold window n has been made
var _dust_t := 0.0           # +0xf430 recoil dust timer
var grabbed: Node2D = null   # +0xf410
var bolt: EnemyCreatureBolt = null
var ball_shot := false
var fx_n := 0                # tests: burst / smoke / flame effects spawned (free-themselves test)
var sounds: Array = []
var on_se: Callable = Callable()
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var arm: Sprite2D
var chunk: Sprite2D
var _opd: Dictionary = {}
var _arm_anim := -1
var _arm_t := 0.0
var pieces: Array = []       # death pieces [sprite, velocity, spin (Godot sign), part index] (0x82247d00 slots)
var head_hits := 0           # +0xf444
var head_done := false       # +0xf448

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	origin_shift = Vector2(-73, -112)   # Init part offset (0, -45): the body box bottom sits at the Godot position - 1 (BT-2f, frank.md "Leap mover and terrain")
	exe_terrain = EnemyTerrain.new()   # the base terrain step on the exe point = the Godot position; the mover 0x82316cc8 is uncapped (BT-0)
	exe_terrain.uncapped = true
	super.setup(dir, enemy_json, p_target, is_hard)
	_opd = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	arm = Sprite2D.new()
	arm.centered = false
	arm.material = spr.material
	arm.visible = false
	arm.z_index = 1
	add_child(arm)
	chunk = Sprite2D.new()
	chunk.centered = false
	chunk.material = spr.material
	chunk.visible = false
	add_child(chunk)

func _init_state() -> void:   # Init 0x82314f70: frame 0 box 0 -> 0x82243b90 (rect (-12, -88, 12, 0)); the drop is the base first-frame drop (EXE_DROP)
	register_frame_box(0, 1, 1)   # the Godot frame box is canvas + origin_shift (-112); the exe rect is the pivot-relative box - 44 = (-88, 0): +1 on both edges
	_go(S_IDLE)

func _go(s: int) -> void:   # +0xf3f8 = fn, timer 0, enter flag (only on a change)
	if state == s and not enter:
		return
	if state == S_HOLD and s != S_HOLD:
		_end_hold()
	state = s
	t = 0.0
	enter = true

func _se(id: int, at = null) -> void:
	sounds.append(id)
	var p: Vector2 = position if at == null else at
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

func _fsign() -> float:
	return float(facing)

# ---- arm cannon (part 1, P_FRANK anims 16..18) ---------------------------------------------------------------------------------------
func _arm_play(a: int) -> void:
	_arm_anim = a
	_arm_t = 0.0
	arm.visible = true

func _arm_tick(dt: float) -> void:
	if not arm.visible or _arm_anim < 0:
		return
	_arm_t += dt * 60.0
	var steps: Array = _opd.anims[_arm_anim].steps
	var tot := 0.0
	for st in steps:
		tot += float(st.dur)
	var tt := fmod(_arm_t, tot)
	var acc := 0.0
	var fr := int(steps[-1].frame)
	for st in steps:
		acc += float(st.dur)
		if tt < acc:
			fr = int(st.frame)
			break
	var f = _opd.frames[fr]
	arm.texture = load(asset_dir + "/" + f.png)
	var right := facing > 0
	arm.flip_h = right
	arm.offset = Vector2(-f.ox - f.w if right else f.ox, f.oy)
	arm.position = Vector2(CANNON_PIVOT.x * _fsign(), CANNON_PIVOT.y)
	arm.rotation = aim * _fsign()   # the barrel (art: pointing forward) turned up / down by the aim

func _pivot() -> Vector2:
	return position + Vector2(CANNON_PIVOT.x * _fsign(), CANNON_PIVOT.y)

func _aim_at_target(dt: float) -> void:   # PS3-frank-3: toward the target angle at AIM_RATE, only while he is in front
	if target == null:
		return
	var to := target.position + Vector2(0, -24) - _pivot()
	if to.x * _fsign() > 0.0:
		var a := atan2(to.y, to.x * _fsign())
		aim = move_toward(aim, clampf(a, -PI * 0.5, PI * 0.5), AIM_RATE * dt)

func _aim_dir() -> Vector2:
	return Vector2(_fsign(), 0.0).rotated(aim * _fsign())

# ---- Think ------------------------------------------------------------------------------------------------------------------------
func _think(dt: float) -> void:
	if state == S_GONE:
		return
	t += dt
	_arm_tick(dt)
	if bolt != null and not is_instance_valid(bolt):
		bolt = null
	var first := enter
	enter = false
	match state:
		S_IDLE:
			if first:
				play(0, true)
				vel = Vector2.ZERO
				arm.visible = false
				_release_grab()
			_decide()
		S_NEXT:
			if first:
				play(0, true)
				vel.x = 0.0
			if t > NEXT_T:
				_go(next_state)
		S_FWD, S_BACK:
			if first:
				play(0, true)
				vel.x = 0.0
			var mv := (t >= WALK_T[0] and t < WALK_T[1]) or (t >= WALK_T[2] and t < WALK_T[3])
			vel.x = _fsign() * WALK_V * (1.0 if state == S_FWD else -1.0) if mv else 0.0
			if t >= WALK_T[3]:
				vel.x = 0.0
				_go(S_IDLE)
		S_TURN:
			if first:
				play(12, false)
				vel.x = 0.0
			if t >= TURN_T:
				facing = -facing   # 0x82316d90(-facing)
				play(0, true)
				_go(S_IDLE)
		S_GRAB: _grab(first)
		S_HOLD: _hold(first)
		S_BOLT:
			if first:
				play(0, true)
				vel.x = 0.0
				_se_once = false
				_make_bolt()   # +0xf416 -> driver: the bolt is made at the hand, held
			if t >= BOLT_RAISE:
				play(7, false)
				if t >= BOLT_SHOT:
					_go(S_BOLT_RUN)
				elif not _se_once:
					_se(SE_BOLT)
					_se_once = true
		S_BOLT_RUN:
			if first:
				play(8, true)
				if bolt != null:
					bolt.launch()   # +0xf420
			if t > BOLT_HOLD:
				_go(S_BOLT_END)
		S_BOLT_END:
			if first:
				play(9, false)
			if t > END_T:
				_go(S_IDLE)
		S_CANNON:
			if first:
				play(14, false)
				vel.x = 0.0
				ball_shot = false
			if t >= CANNON_T:
				_go(S_CANNON_UP)
		S_CANNON_UP:
			if first:
				play(23, false)
				aim = 0.0
				_arm_play(17)
			if t >= CANNON_UP_T:
				_go(S_AIM)
		S_AIM:   # driver 0x82315320: anim 23, the cannon turns toward the player at PI/4 rad/s for 2 s, only while he is in front (PS3-frank-3)
			_aim_at_target(dt)
			if t >= AIM_T:
				_go(S_FIRE)
		S_FIRE:
			if first:
				_arm_play(18)
				_fire()
				vel.x = -_fsign() * RECOIL_V
			_recoil(dt)
			if t >= CANNON_UP_T:
				_go(S_RECOIL)
		S_RECOIL:
			if first:
				_arm_play(16)
				unwind = absf(aim) * UNWIND
			_recoil(dt)
			if t >= UNWIND_START:
				if t >= RECOIL_END:
					vel.x = 0.0
					_go(S_CANNON_END)
				else:
					aim = move_toward(aim, 0.0, unwind * dt)
		S_CANNON_END:
			if first:
				play(15, false)
				arm.visible = false
			if t >= END_T:
				_go(S_IDLE)
		S_JUMP:
			if first:
				play(3, false)
				SePlayer.play_cue("VX_FRANKEN_ATK", position)   # PS3-frank-2: by name (0x825993b0), not in the SE id table
				vel.x = 0.0   # 0x823196f8: vx = 0, vy untouched
			if t >= JUMP_T:
				vel = Vector2((land_at.x - position.x) * JUMP_VX_K, -JUMP_VY)
				exe_terrain.gravity_on = false   # +0x11d = 0 from the take-off to the timed landing
				_se(SE_JUMP)
				_go(S_AIR)
		S_AIR: _air(dt, first)
		S_LAND:
			if first:
				play(4, false)
				_se(SE_LAND)
				vel.x = 0.0   # 0x82319e08: vx = 0, vy left to the base collision
				_end_trail()
			if t >= LAND_T:
				_go(S_IDLE)
		S_DEATH:
			if first:
				play(10, false)
				SePlayer.play_cue("VX_FRANKEN_OUT", position)   # 0x82319f50: by name (0x821e4098)
				vel = Vector2.ZERO
				exe_terrain.gravity_on = true   # 0x82319ff4
				_end_trail()
				arm.visible = false
				_release_grab()
				if bolt != null:
					bolt.finish()
			if t >= DEATH_T:
				_se(SE_FADE)
				_go(S_FADE)
		S_FADE:   # 0x8231a0f0: the frame part (frame 95, the fallen body) shows, the body part fades out over 0.3 s
			if first:
				exe_terrain.gravity_on = true   # 0x8231a140
				_end_trail()
				_show_chunk()
			spr.modulate.a = clampf(1.0 - t / FADE_T, 0.0, 1.0)
			if t >= FADE_T:
				spr.visible = false
				_go(S_CHUNK)
		S_CHUNK:
			if first:
				_se(SE_CHUNK)
				_chunk_flames()   # 0x8224f498: the chunk effect at the fallen body
			if t >= CHUNK_T:
				_go(S_SCATTER)
		S_SCATTER:   # 0x8231a520: frame 95's 14 parts flung by the table, the impact burst at the head piece, SE 0x7d; removed once +0xf448 is set
			if first:
				chunk.visible = false
				spr.modulate.a = 1.0
				_spawn_pieces()
				_se(SE_SCATTER)
			_move_pieces(dt)   # the base part integrator 0x82247fd0 (runs every update)
			if head_done:   # +0xf448: +0x15 = 0, vt+0x44(0)
				_clear_pieces()
				_end_trail()
				state = S_GONE
				visible = false
				removed = true

# PS3-frank-3 (AddMissileFootSmoke 0x8231b730): while |vx| > 5 and the dust timer > 0.1 s, two p_com00 smokes (one set of rolls: scale frand(0.2, 0.8) -> frand(0.1, 0.4),
# life frand(0.6, 1.0), rise frand(16, 24), colour 0xffffff80) at (x + F x 20, y) and (x - F x 10, y); the timer restarts.
func _recoil_dust(dt: float) -> void:
	_dust_t += dt
	if absf(vel.x) <= NEAR or _dust_t <= 0.1:
		return
	_dust_t = 0.0
	var s0 := rng.randf_range(0.2, 0.8)
	var s1 := rng.randf_range(0.1, 0.4)
	var life := rng.randf_range(0.6, 1.0)
	var rise := rng.randf_range(16.0, 24.0)
	var p := _fx_parent()
	for dx in [20.0, -10.0]:
		if FxSprite.smoke(p, position + Vector2(_fsign() * dx, 0.0), life, s0, s1, rise, 128) != null:
			fx_n += 1

func _recoil(dt: float) -> void:   # 0x823191b0 / 0x82319390: v -= v x 5 dt; no floor (or a slope) 32 px behind stops it (0x8231ae30)
	_recoil_dust(dt)
	vel.x -= vel.x * RECOIL_DAMP * dt
	var behind := position + Vector2(-_fsign() * RECOIL_PATH, 0.0)
	if is_solid.is_valid() and not _solid(behind + Vector2(0, 1)):
		vel.x = 0.0

func _fire() -> void:   # driver +0xf434: the held ball leaves the muzzle along the aim
	ball_shot = true
	var d := _aim_dir()
	var b := EnemyCreatureBall.launch(_pivot() + d * MUZZLE, d, atk * SHOT_POWER)
	b.is_solid = is_solid
	_add_shot(b)

func _make_bolt() -> void:
	bolt = EnemyCreatureBolt.make(position + BODY_POINT + Vector2(BOLT_HAND.x * _fsign(), BOLT_HAND.y), facing, atk * SHOT_POWER)
	bolt.is_solid = is_solid
	bolt.hit = hit
	_add_shot(bolt)

func _add_shot(s: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# ---- death effects (0x8231b5a8 impact burst, 0x8224f498 chunk effect) -----------------------------------------------------
func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

# 0x8231b5a8 + 0x8231bae0 / 0x8231bc30: two burst emitters radius 15, 0.05 s, 6 objects each; the sparks (p_com00 0x8222d5f8, anim
# 6..9 by type) and the smoke (p_com00 0x8222dd18), layer 5, random angle, speed rand(0, 80) / rand(30, 90), scale 2.
func _impact_burst(at: Vector2) -> void:
	var p := _fx_parent()
	FxBurst.start(p, at, BURST_R, BURST_T, BURST_N, func(q: Vector2) -> void:
		var s := FxSprite.spawn(p, 7, q)   # 0x8231bae0 spark (type 1 -> anim 7)
		if s == null:
			return
		var a := rng.randf_range(0.0, TAU)
		s.vel = Vector2(cos(a), sin(a)) * rng.randf_range(SPARK_SPD[0], SPARK_SPD[1])
		s.scale = Vector2.ONE * BURST_SCALE
		s.material = FxSprite.spark_material(0)   # +0x5b = 1: additive
		s.rotation = a
		fx_n += 1)
	FxBurst.start(p, at, BURST_R, BURST_T, BURST_N, func(q: Vector2) -> void:
		var s := FxSprite.spawn(p, 0x21, q, true)   # 0x8231bc30 smoke (ani_smoke02)
		if s == null:
			return
		var a := rng.randf_range(0.0, TAU)
		s.vel = Vector2(cos(a), sin(a)) * rng.randf_range(SMOKE_SPD[0], SMOKE_SPD[1])
		s.scale = Vector2.ONE * BURST_SCALE
		s.life = 0.2   # 0x82103d38
		s.fade_out = true
		fx_n += 1)

# 0x8224f498 (rect burst 0x8222b9b8, 0.8 s, 30 objects; factory 0x8231b9c8): P_FRANK anim 0xb (FRANK0B) body pieces, layer 5, that fade
# over 0.05 s, at the fallen body (frame 95). Position = the chunk sprite centre (the frame-part offsets INFERRED).
func _chunk_flames() -> void:
	var p := _fx_parent()
	var at := _chunk_center()
	FxBurst.start_rect(p, at, 30.0, 0.0, CHUNK_BURST_T, CHUNK_N, func(q: Vector2) -> void:
		if CreatureChunk.spawn(p, q) != null:
			fx_n += 1)

func _chunk_center() -> Vector2:
	var f = _opd.frames[CHUNK_FRAME]
	var c := Vector2(f.ox + f.w * 0.5, f.oy + f.h * 0.5) + origin_shift
	if facing != art_dir:
		c.x = -c.x   # mirrored about the pivot like _show_chunk (was -f.ox - f.w + origin_shift.x: 134 px off when facing right)
	return position + c

# ---- death pieces (0x8231a520 + 0x82247d00 slots + integrator 0x82247fd0 + event hook vt+0xa4 0x8231a7a0) ---------------------------
# Each part i of frame 95 (14 parts, OPD order) is registered with spin = table[i].spin x facing, restitution 0.6, velocity
# (cos a x speed x facing, -sin a x speed) (sin = 0x822d2870, a + pi/2 for the x lane), start = part position + the part's centre
# offset from the frame pivot (0x8225c4c0 -> 0x823d5918: x mirrored on flip 2, int-truncated), angle 0. Exe angles turn counter-clockwise
# on screen, so the Godot rotation is the negative.
func _spawn_pieces() -> void:
	_clear_pieces()
	head_hits = 0
	head_done = false
	var f = _opd.frames[CHUNK_FRAME]
	var parts: Array = f.get("parts", [])
	var right := facing != art_dir
	var fs := _fsign()
	var head_at := Vector2.ZERO
	var head_ofs := Vector2.ZERO
	for i in mini(parts.size(), PIECES.size()):
		var p: Array = parts[i]
		var s := Sprite2D.new()
		s.texture = load("%s/frames/%03d_p%d.png" % [asset_dir, CHUNK_FRAME, i]) as Texture2D
		s.material = spr.material
		s.centered = true
		s.flip_h = right
		s.top_level = true
		s.z_index = z_index
		var c := Vector2(f.ox + p[0] + p[2] * 0.5, f.oy + p[1] + p[3] * 0.5)   # the part centre on the canvas
		var l := c + origin_shift
		var ofs := Vector2(int(c.x - f.px), int(c.y - f.py))   # 0x823d5918: (part x + w/2 - pivot x) x (-1 on flip 2), part y + h/2 - pivot y
		if right:
			l.x = -l.x
			ofs.x = -ofs.x
		add_child(s)
		s.global_position = position + l
		var row: Array = PIECES[i]
		var a := deg_to_rad(float(row[1]))
		var v := Vector2(cos(a) * float(row[2]) * fs, -sin(a) * float(row[2]))
		pieces.append([s, v, -deg_to_rad(float(row[0])) * fs, i])
		if i == HEAD_PIECE:
			head_at = s.global_position
			head_ofs = ofs
	# 0x8231a520: the impact burst at slot 13's position (+0x584) + slot 13's centre offset (+0x594), i.e. the head piece's offset counted twice
	_impact_burst(head_at + head_ofs)

# 0x82247fd0 per piece: pos += v dt; a point in the floor is pushed out along one axis (StageHit probes, the shorter push as for the Spittle
# Bone: INFERRED pick), that component reflected, then v x 0.6 and spin x 0.6 (v = 0, spin = 0 when 0.6 |v| < 1) and the event hook runs;
# otherwise v.y += 250 dt and angle += spin dt.
func _move_pieces(dt: float) -> void:
	for pc in pieces.duplicate():
		var s: Sprite2D = pc[0]
		var v: Vector2 = pc[1]
		var q := s.global_position + v * dt
		var contact := false
		if hit != null:
			if hit.floor_ofs(int(q.x), int(q.y), false, true) != 0:
				contact = true
				var px := hit.edge_r(int(q.x), int(q.y), true) if v.x > 0.0 else hit.edge_l(int(q.x), int(q.y), true)
				var py := hit.floor_ofs(int(q.x), int(q.y), false, true) if v.y > 0.0 else hit.ceil_ofs(int(q.x), int(q.y), true)
				if py != 0 and (px == 0 or absi(py) <= absi(px)):
					q.y += py
					v.y = -v.y
				else:
					q.x += px
					v.x = -v.x
		elif is_solid.is_valid() and is_solid.call(q):   # tests without a StageHit: stay at the last free point
			contact = true
			q = s.global_position
			if absf(v.y) >= absf(v.x):
				v.y = -v.y
			else:
				v.x = -v.x
		if contact:
			if PIECE_REST * v.length() < 1.0:
				v = Vector2.ZERO
				pc[2] = 0.0
			else:
				v *= PIECE_REST
				pc[2] *= PIECE_REST
		else:
			v.y += PIECE_G * dt
			s.rotation = wrapf(s.rotation + float(pc[2]) * dt, -PI, PI)
		pc[1] = v
		s.global_position = q
		if contact:
			_piece_event(pc)

# vt+0xa4 0x8231a7a0 (terrain contact of a piece): piece 13 (the head) counts its contacts (+0xf444): the 1st plays SE 0x68, the 2nd makes
# the impact burst at it, SE 0x36, ends the piece and sets +0xf448 (the enemy is removed next update); any other piece makes the impact
# burst at its position, SE 0x36, and ends.
func _piece_event(pc: Array) -> void:
	var s: Sprite2D = pc[0]
	if int(pc[3]) == HEAD_PIECE:
		head_hits += 1
		if head_hits != 2:
			_se(SE_HEAD_BOUNCE)
			return
		head_done = true
	_impact_burst(s.global_position)
	_se(SE_PIECE)
	pieces.erase(pc)
	s.queue_free()

func _clear_pieces() -> void:
	for pc in pieces:
		if is_instance_valid(pc[0]):
			(pc[0] as Node).queue_free()
	pieces.clear()

func _show_chunk() -> void:
	var f = _opd.frames[CHUNK_FRAME]
	chunk.texture = load(asset_dir + "/" + f.png)
	var right := facing != art_dir
	chunk.flip_h = right
	var o := Vector2(f.ox, f.oy) + origin_shift
	chunk.offset = Vector2(-o.x - f.w if right else o.x, o.y)
	chunk.visible = true

# ---- leap 0x823198e8: the state only writes vel (the uncapped mover 0x82316cc8 moves, the base collision handles the contacts) -----------
# up 240 px/s, +480/s^2 for 0.5 s, +240/s^2 to 0.9 s, then +3000/s^2; the clock ends it at 0.9 s + the time to fall the probed distance.
func _air(dt: float, first: bool) -> void:
	if first:
		land_t = 0.0   # +0xf438
		_make_trail()
	if t < 0.5:
		vel.y += JUMP_G1 * dt
	elif t < 0.9:
		vel.y += JUMP_G2 * dt
		vel.x -= vel.x * RECOIL_DAMP * dt
	else:
		if land_t == 0.0:   # exe test `== 0`: recomputed while it is 0
			var d := _floor_dist()
			land_t = (sqrt(vel.y * vel.y + 2.0 * JUMP_G3 * d) - vel.y) / JUMP_G3
		vel.y += JUMP_G3 * dt
		vel.x -= vel.x * RECOIL_DAMP * dt
	_trail_follow()
	if t >= land_t + 0.9:
		exe_terrain.gravity_on = true   # +0x11d = 1
		_land_dust()
		_go(S_LAND)

# PS3-frank-2 (AddJumpLandEffect 0x8231b218): two p_com00 smokes 0x8222dd18 {scale 0.6 -> 1.0, life 1.3, colour 0xffffffff, rise 0}: A at (x + F x 20, y)
# moving (F x 40, 0), turned -F pi/2; B at (x - F x 10, y) moving (-F x 40, 0), turned +F pi/2 (the exe angle is the negative of the Godot rotation).
func _land_dust() -> void:
	var f := _fsign()
	var p := _fx_parent()
	for k in 2:
		var side := 1.0 if k == 0 else -1.0
		var s := FxSprite.smoke(p, position + Vector2(f * (20.0 if k == 0 else -10.0), 0.0), 1.3, 0.6, 1.0, 0.0, 255)
		if s == null:
			continue
		s.vel = Vector2(side * f * 40.0, 0.0)
		s.rotation = side * f * PI * 0.5
		fx_n += 1

# 0x8224e890(point, (0, 1)): distance from the float point to the hit point of the axis line probe 0x823c37d0 mode 3, 4096 px down (0 when nothing is hit;
# the walk samples every 16 px, so the hit lies 0..15 px inside the floor cell).
func _floor_dist() -> float:
	if hit == null:
		return 0.0
	var a := Vector2(int(position.x), int(position.y))
	var h := hit.ray_cast(a, a + Vector2(0.0, 4096.0), 3, true)
	return 0.0 if h == Vector2.INF else h.distance_to(position)

# 0x82250a78 + 0x82233d28(0.2, 1.0, 0.04) on part 0, colour 0xff808080 (RGBA), just behind the body.
func _make_trail() -> void:
	_end_trail()
	trail = AfterimageTrail.new()
	trail.setup(sf, 3, spr.material)
	trail.colour = Color8(0xff, 0x80, 0x80, 0x80)
	trail.z_index = -1
	add_child(trail)
	trail.start(TRAIL.x, TRAIL.y, TRAIL.z)

func _trail_follow() -> void:   # vt+0x18 = part 0's point every update
	if trail != null:
		trail.record(global_position + origin_shift, facing != art_dir, _pivot_x() - origin_shift.x)

func _end_trail() -> void:   # stopped and deleted (0x822329c8)
	if trail != null:
		trail.queue_free()
		trail = null

# 0x82317540: the player's floor within 200 px (same room): first non-slope solid cell below the player, 20 x 8 px.
func landing_spot() -> bool:
	if target == null or absf(target.position.x - position.x) > LAND_REACH:
		return false
	if room_at.is_valid() and room_at.call(position + Vector2(0, -40)) != room_at.call(target.position):
		return false
	if not is_solid.is_valid():
		land_at = target.position
		return true
	for i in 20:
		var p := target.position + Vector2(0, i * 8 - 8)
		if _solid(p):
			land_at = Vector2(target.position.x, BodyProbe.drop_to_floor(is_solid, p - Vector2(0, 8), 16))
			return true
	return false

# ---- decide 0x82316e80 ------------------------------------------------------------------------------------------------------------
func _notice() -> bool:
	if noticed:
		return true
	if target == null:
		return false
	if room_at.is_valid() and room_at.call(position + Vector2(0, -40)) == room_at.call(target.position):
		noticed = true
	elif _sees_target():
		noticed = true
	return noticed

# 0x82316e80 + 0x8231a8d8 (PS3-frank-1): across rooms, the body part within 256 px of the target point +0x60 and a clear mode-3 line probe
# 0x823c37d0 from the own aim point +0xf37c to that point.
func _sees_target() -> bool:
	var tp := _tp()
	if (position + BODY_POINT).distance_to(tp) >= NOTICE:
		return false
	return hit == null or not hit.ray_hit(aim_point(), tp, 3)

# 0x8231acd8 (the Gurkha Master's 0x82366fa8): point = position + (64 by side x facing, -10); its tile must not be type 3, the tile 12 px lower must be
# type 3. One-way and slope cells are neither.
func path_ok(side: float) -> bool:
	var p := position + Vector2(side * _fsign() * PATH, -10.0)
	if hit != null:
		return (hit.tile_px(int(p.x), int(p.y)) & 0xff) != 3 and (hit.tile_px(int(p.x), int(p.y) + 12) & 0xff) == 3
	if not is_solid.is_valid():
		return true
	return not _solid(p) and _solid(p + Vector2(0, 12))

# 0x8231ab28: nine tiles at the body point + (50 by facing, -23), cells {-8, 0, 8} x {-24, 0, 24}; any floor or wall bit (type & 3) = no room for the grab.
# No floor is asked for there.
func grab_ok() -> bool:
	var c := position + BODY_POINT + Vector2(_fsign() * GRAB_PATH, -23.0)   # 0x821c4524, 0x821f8c20
	for dy in [-24, 0, 24]:
		for dx in [-8, 0, 8]:
			if hit != null:
				if (hit.tile_px(int(c.x) + dx, int(c.y) + dy) & 3) != 0:
					return false
			elif is_solid.is_valid() and _solid(c + Vector2(dx, dy)):
				return false
	return true

func _pick_alt(a: int, b: int) -> int:   # "not the same attack twice": a unless the last one was a
	return b if last_attack == a else a

func _decide() -> void:
	if not _notice():
		return
	var dx := target.position.x - position.x
	var ad := absf(dx)
	var pick := S_IDLE
	if not ((dx > 0.0 and facing > 0) or (dx < 0.0 and facing < 0)):   # 0x8231aa70
		pick = S_TURN
	elif ad < NEAR:
		pick = S_BACK if path_ok(-1.0) else S_CANNON
	elif ad >= MID:
		var r := (rng.randi() >> 2) % 55
		if ad >= FAR and ad >= VERY_FAR:
			pick = S_FWD if path_ok(1.0) else S_BACK
		elif ad >= FAR:
			if r <= 9:
				pick = S_FWD if path_ok(1.0) else S_BACK
			elif r < 30:
				pick = _pick_alt(S_BOLT, S_CANNON)
			elif r < 50:
				pick = _pick_alt(S_CANNON, S_BOLT)
			else:
				pick = S_JUMP if landing_spot() else S_CANNON
		else:
			if r < 5:
				pick = S_FWD if path_ok(1.0) else S_BACK
			elif r <= 9:
				pick = S_BACK if path_ok(-1.0) else S_FWD
			elif r <= 29:
				pick = _pick_alt(S_BOLT, S_CANNON)
			elif r < 50:
				pick = _pick_alt(S_CANNON, S_BOLT)
			else:
				pick = S_JUMP if last_attack != S_JUMP and landing_spot() else S_CANNON
	else:
		var r := (rng.randi() >> 2) % 65
		if r < 10:
			pick = S_BACK if path_ok(-1.0) else S_CANNON
		elif r < 50:
			pick = S_GRAB if last_attack != S_GRAB and grab_ok() else S_BOLT
		elif r < 60:
			pick = _pick_alt(S_CANNON, S_BOLT)
		else:
			pick = S_JUMP if last_attack != S_JUMP and landing_spot() else S_CANNON
	if pick in [S_BOLT, S_CANNON, S_GRAB, S_JUMP]:
		last_attack = pick   # +0xf400
	next_state = pick
	_go(S_NEXT)

# ---- grab 0x823180e8 / hold 0x82318528 --------------------------------------------------------------------------------------------
func _grab(first: bool) -> void:
	if first:
		play(1, false)
		vel.x = 0.0
		_se_once = false
		_grab_done = false
	if t >= GRAB_T[2]:
		_go(S_IDLE)
	elif t >= GRAB_T[1]:
		if not _grab_done:
			play(1, false)
			_grab_done = true
	elif t >= GRAB_T[0]:
		if not _se_once:
			_se(SE_GRAB)
			_se_once = true
		var r := grab_rect()
		if target != null and target.has_method("body_rect") and HitCheck.overlap(r, target.body_rect()):
			var guarding: bool = target.has_method("block_threshold") and target.block_threshold() > 0
			var sk: Object = target.get("skill")
			var taken: bool = target.get("held_by") != null or target.get("dead") == true or (sk != null and sk.has_method("blocks_grab") and sk.blocks_grab())
			if not guarding and not taken:
				grabbed = target
				_go(S_HOLD)

# FRANK-HOLD (0x82318528, M4/03): the player is held (state 0x20) with the body centre pinned to the window's point, no damage, until 0.8 s (0x824493f0); then the
# slam square on the last pin point is the one attack. He draws in front of the players until 1.1 s (part depth 25000) and rests on frame 64 of anim 2 from 0.3 s.
func _hold(first: bool) -> void:
	if first:
		play(2, false)   # PS3-frank-1: FUN_8225cec0(.., 2, 0, 0, 1) = loop 0
		_hold_fired = 0
		z_index = DrawOrder.layer_depth(3, 25000.0)
		if grabbed != null and "held_by" in grabbed:
			grabbed.held_by = self
	_hold_fx()
	if grabbed != null:
		if not is_instance_valid(grabbed) or grabbed.get("dead") == true or t >= HOLD_T[3]:
			_release_grab()
		else:
			_pin_grabbed()
	if t >= HOLD_T[4]:
		_go(S_IDLE)
	elif t >= HOLD_T[2] and spr.is_playing():
		spr.pause()   # part +0x4c = 0
		spr.frame = HOLD_STEP

const HOLD_STEP := 2   # anim 2 = frames 62..65: frame 64

## The pin packet (0x82461f50 kind 0 -> 0x824626f0): the held player's standing body centre goes to body point + the window's offset. Only its own console places a player.
func _pin_grabbed() -> void:
	if not grabbed is Player or not (grabbed as Player)._is_local():
		return
	var p := grabbed as Player
	var w := 0
	while t >= HOLD_T[w]:
		w += 1
	var at := position + BODY_POINT + Vector2(HOLD_FX[w].x * _fsign(), HOLD_FX[w].y) - p.stand_box().get_center()
	p.fx = at.x
	p.fy = at.y
	p.position = at
	p.on_ground = false

## Every way out of the hold: idle, death, stone, reset, the session member leaving.
func _end_hold() -> void:
	_release_grab()
	z_index = DrawOrder.ENEMY

func let_go(p: Node) -> void:
	if grabbed == p:
		_release_grab()

func _physics_process(dt: float) -> void:
	if petrified and not puppet and state == S_HOLD:
		_go(S_IDLE)
	super(dt)

func _exit_tree() -> void:
	_release_grab()

# PS3-frank-1 (AddCatchShock / AddCatchExplosion, 0x8231af80 / 0x8231b070): one effect per window of the hold timer, each fired once (toggle +0xf414): a circle
# burst (radius 15, 4 FRANK0B chunk objects, duration d) at part 0's point + (F x x, y), and in the last window (0.8..1.1 s) the impact burst + SE 0x7d.
func _hold_fx() -> void:
	var w := 0
	while w < 5 and t >= HOLD_T[w]:
		w += 1
	if w >= 5 or _hold_fired & (1 << w):
		return
	_hold_fired |= 1 << w
	var o: Vector2 = HOLD_FX[w]
	var at := position + BODY_POINT + Vector2(o.x * _fsign(), o.y)
	if w < 4:
		var p := _fx_parent()
		FxBurst.start(p, at, BURST_R, HOLD_T[w], 4, func(q: Vector2) -> void:
			if CreatureChunk.spawn(p, q) != null:
				fx_n += 1)
	else:
		_impact_burst(at)
		_se(SE_SCATTER, position + BODY_POINT)

func _release_grab() -> void:   # 0x824493f0
	if grabbed != null and is_instance_valid(grabbed) and grabbed.get("held_by") == self:
		grabbed.held_by = null
		if grabbed is Player and not grabbed.on_ground and not grabbed.dead:
			grabbed._air(Player.Air.FALL)
	grabbed = null

# 0x823180e8 (0.78..1.05 s): the 0x40000000 query rect from the body point (part 0 vt+0x48) to + (54 x facing, 45); corners normalised.
func grab_rect() -> Rect2:
	var p := position + BODY_POINT
	return Rect2(p, Vector2(GRAB_BOX.x * _fsign(), GRAB_BOX.y)).abs()

# 0x82316720: while the state is the hold and its timer is in [0.8, 1.1) s, a square +-16 around the last pin point (part 0 + (50 F, -23)), flags 0x40020101,
# power ATK x 1.3 (+0xf40c is only the region's own handle).
func slam_rect() -> Rect2:
	if state != S_HOLD or t < HOLD_T[3] or t >= HOLD_T[4]:
		return Rect2()
	var p := position + BODY_POINT + Vector2(HOLD_FX[3].x * _fsign(), HOLD_FX[3].y)
	return Rect2(p - Vector2(SLAM_HALF, SLAM_HALF), Vector2(SLAM_HALF * 2.0, SLAM_HALF * 2.0))

const BODY_FLAGS := 0x40020009   # frame box 0 (0x82316720)
var _contact_flags := BODY_FLAGS

func contact_flags() -> int:   # the region that answered the last contact query
	return _contact_flags

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags := 0x40000009) -> float:
	_contact_flags = BODY_FLAGS
	var d := super(player_rect, player_def, player_mnd, player_max_hp, p_resist, flags)
	if d > 0.0:
		return d
	var s := slam_rect()
	if s.size != Vector2.ZERO and HitCheck.overlap(s, player_rect) and not removed and hp > 0.0:
		_contact_flags = SLAM_FLAGS
		return CvDamage.enemy_hits_player(atk * SLAM_POWER, SLAM_FLAGS, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

# ---- hooks ------------------------------------------------------------------------------------------------------------------------
func _on_hit_alive() -> void:   # vt+0x84 0x82316670
	noticed = true

func _on_death() -> void:   # vt+0x58 0x82316688: unless already in the death states
	if state >= S_DEATH:
		return
	_go(S_DEATH)

func hurt_boxes() -> Array:
	if state >= S_CHUNK:
		return []
	return boxes().slice(0, 1)

func contact_boxes() -> Array:
	if state >= S_CHUNK:
		return []
	return boxes().slice(0, 1)   # the exe registers frame box 0 only as one 0x40020009 rect (hurt + contact); no box-1 contact split

func _reset() -> void:
	noticed = false
	last_attack = -1
	_end_hold()
	bolt = null
	arm.visible = false
	chunk.visible = false
	_clear_pieces()
	head_hits = 0
	head_done = false
	fx_n = 0
	spr.visible = true
	spr.modulate.a = 1.0
	sounds.clear()
	_end_trail()
	exe_terrain.gravity_on = true
	position = spawn_pos
	_init_state()

# EnemyAimPoint (AIM-2, vt+0x6c 0x82315320, vector 0x829208dc): feet + (0, -48).
func aim_point() -> Vector2:
	return position + Vector2(0.0, -48.0)
