# Menace ("last", boss of 00_02; vtable 0x821e2748, factory 0x8229dd60; docs/enemies/last.md). Built from the exe notes: Think 0x8229f598 with 24 states,
# the picker 0x822a67d0, the three weak parts (hit 0x822a98a8), the pts8 boxes (0x822a81b8), death 0x822a6320. Drawn with the JNT2 skeleton (Last.jnt2
# through JntPlayer); the anim ids are the skeleton's anim indices.
# BUILT: states 0..0x16, opening script + picker, three weak parts with their own HP, DEF 0 and the x3 / x2 multipliers once awake,
# forced 1 damage elsewhere, wake by damage, knock-back / down / get-up (hammer hook), death, boxes from the pts8 records.
# LastBomb children (5 created on the first update, launched by the 1 / 1000 roll, freed with Menace) and the draw overlays (weak-point glow parts with palette pulse,
# flinch and burn fade, head frame parts with the tilt) are built 2026-11-12.
# NOT BUILT (roadmap, docs/enemies/last.md): the hammer gimmick that calls
# hammer_hit, the weak region quad sizes (frame size used), debris class (Dust stand-in), the death dissolve, voices.
class_name EnemyMenace extends EnemyBase

const S_READY := 0
const S_JUMP := 10
const S_JUMP2 := 0xb
const S_ASLEEP := 0xc
const S_WAKE := 0xd
const S_SWIPE := 0xe
const S_KICK := 0xf
const S_KICK2 := 0x10
const S_SLAM := 0x11
const S_BACK_HEAD := 0x12
const S_BACK_BODY := 0x13
const S_DOWN := 0x14
const S_GETUP := 0x15
const S_DEATH := 0x16
const DIE_LATER := [S_JUMP, S_BACK_HEAD, S_BACK_BODY, S_GETUP]   # 0x822a2878 / tick 0x8229e898
# states 2..9 = punch combos (2n: anim 1, 2n+1: anim 2, n = 1..4 hits)

# Skeleton anim ids (CONFIRMED from the state functions).
const A_IDLE := 0
const A_COMBO_A := 1
const A_COMBO_B := 2
const A_CROUCH := 3
const A_RISE := 4
const A_FALL := 5
const A_LAND := 6
const A_SLEEP := 7
const A_WAKE1 := 8
const A_WAKE2 := 9
const A_SWIPE := 10
const A_KICK := 0xb
const A_KICK2 := 0xc
const A_COMBO_END_ODD := 0xd
const A_COMBO_END_EVEN := 0xe
const A_BACK_HEAD := 0xf
const A_BACK_HEAD2 := 0x10
const A_BACK_LAND := 0x11
const A_DOWN := 0x12
const A_GETUP := 0x16
const A_BACK_BODY := 0x17
const A_DEATH_R := 0x18      # anchored foot 0x23
const A_DEATH_L := 0x19      # anchored foot 0x1f
const A_SLAM := 0x1d

# Joints (CONFIRMED indices into the skeleton).
const J_FOOT_A := 0x1f
const J_FOOT_B := 0x23
const J_CHEST := 8           # weak part 0
const J_FACE := 22           # weak part 1
const J_KNEE := 15           # weak part 2
const WEAK_JOINT := [J_CHEST, J_FACE, J_KNEE]
const WEAK_MULT := [3.0, 2.0, 2.0]        # DAT_821be748 / 821d8f38 / 821d8f38
const WEAK_MULT_HARD := [2.0, 1.5, 1.5]   # DAT_821d8f38 / 821c67c8 / 821c67c8
const SCALE := 2.0              # DAT_821d8f38: the skeleton is drawn and its attachment boxes built at twice the file size
const WEAK_REACH := [-96.0, -37.0, -247.0]   # DAT_821dc81c / 821dc824 / 821dc82c: the region centre = joint + (sin, cos) x reach, angle = joint angle - BURN_ANGLE
const WEAK_HALF := [30.0, 30.0, 45.0]        # UNK_821f8b50 / 821f8b50 / 821f8a80: half side of the square quad (0x822a81b8)
const SKIP_STANDING := [0, 3, 8]          # pts8 records skipped while he is not standing (0x822a81b8)

# Sound ids (exe, not name-checked).
const SE_SMASH_A := 0x15a
const SE_SMASH_B := 0x15b
const SE_JUMP := 0x15c
const SE_LAND := 0x15e
const SE_SWING := 0x15f
const SE_BOMB := 0x160
const SE_FIRE_OUT := 0xab      # SE_EN_FIRE_OUT: a broken part burns (0x822a1360)
const BURN_START := 255.0      # DAT_821ddf30
const BURN_RATE := 153.0       # DAT_821dfe90 per second
const BURN_ANGLE := [0.48, 0.98, 1.55]   # DAT_821da294 / 821dfcfc / 821dfd00 (chest, face, knee)
const SE_ROAR := 0x213

const G := 1250.0              # DAT_821dc910
const APEX_VY := -55.5555      # DAT_828f626c
const JUMP_CLAMP := 400.0      # DAT_821eb7e0 / 821dc8a8
const JUMP_CLAMP2 := 600.0     # DAT_821c6d4c / 821dc7ec (state 0xb)
const JUMP_VX_K := 0.625       # DAT_821dfbb0
const JUMP_VY := -1000.0       # UNK_821f9900
const JUMP2_VY := -1400.0      # UNK_821f98f0
const JUMP2_SLOW := 0.7        # 0x82103bc8: anim 3 speed until step 2
const LAND_RAY := 70.0         # DAT_821c4510
const BACK_RAY := 120.0        # DAT_821c3110
const BACK_G := 625.0          # DAT_821dfef4
const BACK_HEAD_V := Vector2(-150.0, -500.0)   # DAT_821dc080, UNK_821f9640
const BACK_BODY_V := Vector2(-500.0, 0.0)      # DAT_821dc8c8
const BACK_SLOW_X := 2650.0    # UNK_821dc7d0: past it vx x 0.9
const DOWN_TIME := 20.0        # 0x820f8cdc
const SHAKE_T := 1.02            # camera shake duration (docs/CAMERA.md callers table: all six calls (3, 10) = mainly up and down; N 4..9)
const SHAKE_AMP := Vector2(3, 10)
const Rumble := preload("res://input/rumble.gd")
const DEBRIS_N := 15
const BAND_K := 0.0030303029   # UNK_821dfeec
const FAR_DX := 1875.0         # UNK_821dc7d8
const NEAR_DX := 1170.0        # UNK_821dfef0
const BOMB_ROLL := 1000        # rand(0, 1000) == 0 per update
const BOMB_SLOTS := 5
const WEAK_HP_SHARE := 0.5     # 0x8229e148: each part = max HP x 0.5
const TARGET_X0 := 1050.0      # UNK_821dc928 / 821dc7d0: the clamp of the target x
const TARGET_X1 := 2650.0
# LastBomb launch (0x8229fdb0): kind -> joint record 0xb / 0xf / 0x11 and the (L, A) rows @0x821dc984 / 9a4 / 9c4 (row = rand(0, 4))
const BOMB_JOINTS := [0xb, 0xf, 0x11]
const BOMB_ROWS := [[[38.0, -0.78], [-20.0, 0.53], [23.0, 1.83], [96.0, 1.79]], [[104.0, 1.75], [159.0, 1.78], [140.0, 1.53], [113.0, 1.49]], [[74.0, 0.74], [48.0, 1.25], [73.0, 1.20], [97.0, 1.34]]]
const BOMB_ATK_K := 0.75         # bomb +0xf3f0 = Menace ATK x 0.75 (0x82103380)
# Draw overlays (0x822a1360, docs/enemies/last.md "Draw overlays"): OPD anims of the glow parts (list +0x108 parts 1..3) and the head frame parts (list +0xf8)
const OVERLAY_ANIM := [1, 0, 0xf]
const HEAD_FRAMES := [0, 3, 4, 5]
const HEAD_JOINTS := [24, 21, 21, 21]      # frames 3 / 4 / 5 all sit on joint 21's pivot
const HEAD_HIDE := [24, 21, 25, 27]        # skeleton joints whose sprite the head parts replace while he is alive
const HEAD_DEPTH := [4, 3, 2, 1]           # depth = joint 10's depth + 0.004 .. 0.001 (one z step = 0.001)
const PULSE_RATE := 6.0                    # 0x821bd5bc
const PULSE_MAX := 3.0                     # 0x821be748
const FLINCH_MIN := 0.5
const TILT_OPEN := PI / 8.0
const TILT_OPEN_RATE := PI / 4.0           # pi / 8 x (1/30) x 60 per s
const TILT_CLOSE_RATE := 3.0 * PI / 4.0    # pi / 8 x 0.1 x 60 per s
const TILT_WAIT := 200.0                   # ticks (3.33 s) of a whole face before the head opens

var jp: JntPlayer
var sub := 0                   # +0xf3a8
var timer := 0.0
var window := 0                # +0xf78c attack window joint (0, 0xd, 0x1f, 0x23)
var awake := false             # +0xf764
var standing := false          # +0xf75c
var woke := false              # +0xf75b (vt+0x84 message)
var script_done := false       # +0xf760
var script_n := 0              # +0xf770
var hits := 0                  # +0xf768 combo hit counter
var apex_y := 0.0              # +0xf4d4
var vy_gate := 0.0
var last_state := 0            # previous picker result (the exe compares the current state)
var rep_a := 0                 # +0xf77c
var rep_b := 0                 # +0xf778
var weak_hp: Array = [0.0, 0.0, 0.0]    # +0xf4ac, +0xf4b0, +0xf4b4
var weak_max: Array = [0.0, 0.0, 0.0]
var weak_broken: Array = [false, false, false]   # +0xf508 / 9 / a
var burn_t: Array = [BURN_START, BURN_START, BURN_START]   # +0xf530 / 4 / 8
var sparks_n := 0
var dissolve: MenaceDissolve = null
var finish_voice := -1   # tests: the player voice cue played at the death
var hit_part := -1             # HitCheck.mark_part: index into hurt_shapes()
var target_pt := Vector2.ZERO  # +0xf414 / +0xf418
var on_floor_flag := false     # +0xf762
var left_platform := false     # +0xf763
var hammer_area := false       # +0xf75e
# co-op aim (0x822ab0c0 with 2+ players; docs/enemies/last.md "Co-op aim")
var aim_mode := 1              # +0xf76c: 1 players, 2 left platform, 3 / 4 the two ledges under the ceiling
var aim_platform := true       # +0xf75d
var aim_high_n := 0            # +0xf774: jumps at the ledges
var forced_pick := -1          # tests: force the picker's state (-1 = random)
var sounds: Array = []
var debris_n := 0
var bombs: Array = []          # spawned LastBomb requests [{slot, kind, pos}] (hook on_bomb; the class is not built)
var on_shake: Callable = Callable()
var on_bomb: Callable = Callable()
var register_child: Callable = Callable()   # StageObjects hook: the LastBomb objects join the stage's enemy list (hits / contact)
var bomb_slots: Array = [null, null, null, null, null]   # +0xf3d0 + 4 slot: the LastBomb objects (cleared at his death: he forgets them)
var _all_bombs: Array = []     # every bomb created (freed with him)
var _bombs_made := false
var overlay: Array = [null, null, null]    # MenaceOverlay chest / face / knee (list +0x108 parts 1..3)
var overlay_gone: Array = [false, false, false]   # burned out and hidden for good
var flinch: Array = [false, false, false]  # +0xf4f9 + i
var flinch_t: Array = [0.0, 0.0, 0.0]      # +0xf50c + 4i
var pulse: Array = [0.0, 0.0, 0.0]         # +0xf518 + 4i
var pulse_dir: Array = [0.0, 0.0, 0.0]     # +0xf524 + 4i
var head_parts: Array = []                 # list +0xf8: Sprite2D frames 0 / 3 / 4 / 5
var tilt := 0.0                            # +0xf500
var tilt_open := false                     # +0xf4f8 (T)
var tilt_cnt := 0.0                        # +0xf504
var overlays_off := false                  # the corpse dissolve took over (+0x1d2)
var room_at: Callable = Callable()
var _ev := -1                  # step event of this update (-1 none): the step index just entered, 0 -> the step count
var _last_step := 0
var _foot_anchor := 0
var jv := Vector2.ZERO         # +0xf3fc / +0xf400: the jump / knock-back flight velocity (apart from the base +0x80 / +0x84 = vel)
var probes_off := false        # +0xf4fc: the knock-back flight registers no probes
var _post := Vector2.INF       # position at the end of the last Think (the base step's start for the whole-pixel rule)

func _init() -> void:
	boss = true   # +0xec
	exe_terrain = EnemyTerrain.new()   # BT-6m: the exe point is position + anchor_off (exe_pt 0 = the ground contact); Init +0xe8 = 3.0
	exe_terrain.g = 3.0

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.visible = false   # the OPD frames are only the parts of the skeleton
	jp = JntPlayer.new()
	add_child(jp)
	jp.body_scale = SCALE   # Load 0x8229df28: skeleton scale +0x20 / +0x24 = DAT_821d8f38
	jp.pin_x = true   # bits 5 + 6 of 0x60 / 0x62 (0x823d0e48): the anchor joint stands on the ground point +0x18 / +0x1c = this position
	jp.ground_anchor = true   # every Menace anim is played with flags 0x60 / 0x62 (root motion bits)
	jp.load_dir(dir)
	_build_overlays(dir)
	_place_sprite()
	make_bombs()   # online: same list place on every console (see make_bombs)

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir   # +0xf4c4 = -1 at ctor: faces left, the art faces left

func _init_state() -> void:   # 0x8229e148 / 0x8229df28: state 0xc, parts at half the max HP
	burn_t = [BURN_START, BURN_START, BURN_START]
	for i in 3:
		weak_max[i] = max_hp * WEAK_HP_SHARE
		weak_hp[i] = weak_max[i]
		weak_broken[i] = false
	awake = false
	standing = false
	woke = false
	dying = false
	script_done = false
	script_n = 0
	jv = Vector2.ZERO
	probes_off = false
	_post = Vector2.INF
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	_enter(S_ASLEEP)

func _enter(s: int) -> void:
	state = s
	sub = 0
	timer = 0.0
	window = 0

func _to(s: int) -> void:   # 0x8229e548 (offline): never leaves the death state
	if dying and state != S_DEATH:   # +0xf3ac: every request becomes state 0x16
		_die()
		return
	if state == S_DEATH or s < 0 or s >= 0x18 or s == state:
		if s == state and state != S_DEATH:
			sub = 0   # the same state again restarts its sub 0 (picker 0x822a76f0 tail)
		return
	_enter(s)

func _play(anim: int, loop := false, start := 0, speed := 1.0) -> void:
	jp.blend(anim, loop, start)
	jp.speed = speed
	_last_step = jp.step
	_ev = -1

func _fin() -> bool:   # +0x48 bit 1
	return jp.finished

func _sound(id: int, at := Vector2.INF) -> void:
	sounds.append(id)
	SePlayer.play(id, position if at == Vector2.INF else at)

func _shake(amp: Vector2) -> void:   # PlayerCamera.shake = 0x82598c40 (duration, amp, nMin 4, nMax 9)
	Rumble.push(1.0, 1.0, Rumble.LEFT, Rumble.FADE_OUT)   # 0x82444f20 after each of the six camera shakes
	if on_shake.is_valid():
		on_shake.call(SHAKE_T, amp, 4, 9)
		return
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	if c is PlayerCamera:
		c.shake(SHAKE_T, amp, 4, 9)

# The exe object point +0x58 / +0x5c is the skeleton ROOT (+0x3c / +0x40 copied back each Think); this node position is the ground point +0x18 / +0x1c.
func _root() -> Vector2:
	return position + jp.joint_pos(0)

func _jw(j: int) -> Vector2:   # world position of a joint
	return position + jp.joint_pos(j)

func _debris(j: int) -> void:   # 15 x 0x822a7f40 -> 0x822a8068: a p_com00 smoke puff (0x8222dd18) at joint + (rand x, 58): life frand(0.2, 1.2), scale frand(0.1, 1.5) -> frand(2, 4), rise frand(15, 25), colour 0xffffff30..0x80
	var c := _jw(j)
	for i in DEBRIS_N:
		var dx := rng.randi_range(-150, 99) if facing <= 0 else rng.randi_range(-100, 149)
		debris_n += 1
		FxSprite.smoke(get_parent(), c + Vector2(float(dx), 58.0), rng.randf_range(0.2, 1.2), rng.randf_range(0.1, 1.5), rng.randf_range(2.0, 4.0), rng.randf_range(15.0, 25.0), rng.randi_range(0x30, 0x7f))   # colour 0xffffff30..7f = alpha byte

func _ray(p: Vector2, length: float) -> Vector2:   # 0x823c37d0 mode 3: 16 px cell steps, the whole cell counts; INF none (the ground point may be inside the floor)
	if hit == null:
		return Vector2.INF
	return hit.ray_cast(p, p + Vector2(0.0, length), 3, true)

func _anchor_joint() -> int:   # 0x823cf6f8: the anchored foot of the current pose
	return int(jp.sk.poses[jp.from_pose].anchor)

func _think(dt: float) -> void:
	_trunc_base_step()
	timer += dt
	_ev = -1
	if jp.step != _last_step:
		_ev = jp.step if jp.step > 0 else jp.sk.anims[jp.anim].steps.size()
		_last_step = jp.step
	_refresh_target()
	_weak_flags()
	_burn(dt)
	make_bombs()
	_overlays(dt)
	if dying and state != S_DEATH and not (state in DIE_LATER):   # tick 0x8229e898
		_die()
	match state:
		S_READY: _ready_step()
		S_ASLEEP: _sleep_step()
		S_WAKE: _wake_step()
		S_JUMP, S_JUMP2: _jump_step()
		S_SWIPE: _swipe_step()
		S_KICK, S_KICK2: _kick_state()
		S_SLAM: _slam_step()
		S_BACK_HEAD, S_BACK_BODY: _back_step(dt)
		S_DOWN: _down_step(dt)
		S_GETUP: _getup_step()
		S_DEATH: _death_step()
		_:
			if state >= 2 and state <= 9:
				_combo_step()
	_bombs()
	_register_probes()
	_post = position

# 0x822a6688 (Think, before the skeleton tick; Godot's JntPlayer ticks after this node, so jp still holds that pose): while +0xf4fc is 0 and the pose has
# an anchor, 3 feet at the anchor contact (world int) - 1, x 0 / +16 / -16, relative to the position (= the ground contact); no anchor (jump flight,
# knock-back flight anims): the last set stays; +0xf4fc: cleared. No walls, no heads.
func _register_probes() -> void:
	if probes_off:
		exe_terrain.clear()
		return
	if jp.wx.is_empty():
		return
	var a := _anchor_joint()
	if a < 0:
		return
	var anchor_y := float(jp.sk.poses[jp.from_pose].anchorY)
	var ax := float(int(position.x + jp.joint_pos(a).x) - int(position.x))
	var ay := float(int(position.y + jp.joint_pos(a).y + anchor_y * jp.body_scale) - 1 - int(position.y))
	exe_terrain.clear()
	for dx in [0.0, 16.0, -16.0]:
		exe_terrain.add_foot(Vector2(ax + dx, ay))

# 0x823cef60 (first line of Think): while the pose is anchored the ground point takes the whole-pixel part of the base step (mover + base collision since
# the last Think); the origin is rebuilt from it (0x823d0e48). INFERRED placement: the exe truncates at the next Think's first line. Unanchored: float.
func _anchored() -> bool:
	return not jp.wx.is_empty() and _anchor_joint() >= 0

func _trunc_base_step() -> void:
	if _post == Vector2.INF or not _anchored():
		return
	var d := position - _post
	position = _post + Vector2(float(int(d.x)), float(int(d.y)))

# Target (aux 0x8229eba8 -> 0x822ab0c0). Offline (mode F off) 0x822ab0c0 only returns the target player's body middle (0x8224f358), read every update.
# With 2+ players the host aims once, before each attack pick (_coop_aim), and keeps that point; only the clamp still runs.
# +0xf763 = left platform rect on the raw point (aux), then x is clamped to 1050..2650; +0xf762 = arena floor rect on the clamped point (tick 0x8229e898).
# During the opening script the picker writes the aim itself (x 1050, step 4: 1020; y 1360).
func _refresh_target() -> void:
	if target == null:
		return
	if not script_done:
		return
	if not _coop():
		var p: Vector2 = _aim_point(target)
		left_platform = _in_rect(p, 550.0, 1250.0, 900.0, 1800.0)
		target_pt = p
		hammer_area = false
	target_pt.x = clampf(target_pt.x, TARGET_X0, TARGET_X1)
	on_floor_flag = _in_rect(target_pt, 570.0, 1800.0, 2930.0, 2000.0)

func _aim_point(p: Node2D) -> Vector2:   # 0x8224f358: the body middle
	return p.target_point() if p.has_method("target_point") else p.position

func _members() -> Array:
	return touch_players.filter(func(p): return is_instance_valid(p))

func _coop() -> bool:   # 0x8243f6d0: two or more players in the session
	return _members().size() >= 2

func _busy(p: Node2D) -> bool:   # player vt+0x9c dead, vt+0xa8 skeleton, +0x93c possessed
	return bool(p.get("dead")) or SkeletonForm.is_skeleton(p) or p.get("possessed_by") != null

const AIM_PLATFORM := Vector2(1050, 1360)
const AIM_LEDGE_L := Vector2(1540, 415)
const AIM_LEDGE_R := Vector2(2410, 430)

# 0x822ab0c0 with 2+ players (host): the players of his room left of him, else all of his room, else everyone; of several the ones that are not busy, at random.
# While somebody is left of him, a player on the left platform or on one of the two ledges can draw the aim to a fixed point instead.
func _coop_aim() -> void:
	var here := Vector2(int(position.x), int(position.y))
	var room := _room(here)
	var left: Array = []
	var same: Array = []
	var ledge_l := false
	var ledge_r := false
	left_platform = false
	for p: Node2D in _members():
		var q := Vector2(int(p.position.x), int(p.position.y) - 16)   # every test and the room lookup use the point 16 px up
		left_platform = left_platform or _in_rect(q, 550.0, 1250.0, 900.0, 1800.0)
		ledge_l = ledge_l or _in_rect(q, 1460.0, 270.0, 1615.0, 450.0)
		ledge_r = ledge_r or _in_rect(q, 2189.0, 270.0, 2625.0, 450.0)
		if _room(q) == room:
			same.append(p)
			if q.x < here.x:
				left.append(p)
	if not left.is_empty():
		var fixed := _fixed_aim(ledge_l, ledge_r)
		if fixed != Vector2.INF:
			target_pt = fixed
			return
	var from: Array = left if not left.is_empty() else same
	if from.size() == 1:   # the target handle stays as it was
		target_pt = _aim_point(from[0])
		return
	if from.is_empty():
		from = _members()
	else:
		var able := from.filter(func(p): return not _busy(p))
		if not able.is_empty():
			from = able
	target = from[rng.randi_range(0, from.size() - 1)]
	target_pt = _aim_point(target)

func _fixed_aim(ledge_l: bool, ledge_r: bool) -> Vector2:
	match aim_mode:
		1:
			if left_platform and rng.randi_range(0, 9999) % 100 > rep_b * 20 + 50:
				aim_mode = 2
				aim_platform = true
				aim_high_n = maxi(aim_high_n - 30, 0)
				return AIM_PLATFORM
			if ledge_l and rng.randi_range(0, 9999) % 100 > aim_high_n * 70 + 30:
				aim_mode = 3
				hammer_area = true
				return AIM_LEDGE_L
			if ledge_r and rng.randi_range(0, 9999) % 100 > aim_high_n * 70 + 30:
				aim_mode = 4
				hammer_area = true
				return AIM_LEDGE_R
			aim_high_n = maxi(aim_high_n - 30, 0)
		2:
			if not aim_platform:
				aim_mode = 1
			if left_platform:
				return AIM_PLATFORM
			aim_platform = false
		3:
			if not hammer_area:
				aim_mode = 1
			if ledge_l:
				return AIM_LEDGE_L
			hammer_area = false
		4:   # asks +0xf75f, which nothing in the exe sets: one more aim at the ledge at most
			aim_mode = 1
			if ledge_r:
				return AIM_LEDGE_R
	return Vector2.INF

func _room(p: Vector2) -> int:
	return room_at.call(p) if room_at.is_valid() else 0

func _in_rect(p: Vector2, x0: float, y0: float, x1: float, y1: float) -> bool:   # 0x822abc00 (inclusive)
	return p.x >= x0 and p.x <= x1 and p.y >= y0 and p.y <= y1

func _weak_flags() -> void:   # 0x8229e898: a part at 0 HP is broken
	for i in 3:
		if weak_hp[i] <= 0.0:
			weak_broken[i] = true

func _burn(dt: float) -> void:   # 0x822a1360: a broken part burns while its timer (255, 153 / s) runs down: a spark at joint + 96 px along its angle, SE 0xab on every 4th step
	for i in 3:
		if not weak_broken[i] or burn_t[i] <= 0.0 or state == S_DEATH:
			continue
		burn_t[i] = maxf(burn_t[i] - BURN_RATE * dt, 0.0)
		var j: int = WEAK_JOINT[i]
		var a: float = (-float(jp.wa[j]) if jp.flip else float(jp.wa[j])) * TAU / 65536.0 - float(BURN_ANGLE[i])
		var p := _jw(j) + Vector2(sin(a), cos(a)) * float(WEAK_REACH[i])
		sparks_n += 1
		_spark_burst(p)
		if int(burn_t[i]) % 4 == 0:
			_sound(SE_FIRE_OUT, _jw(j))

# Burn spark (0x822a7848 -> 0x822a78b8): a burst emitter (radius 50, frand(0.1, 0.3) s, 2 objects) with one angle a = frand(-pi, pi) per emitter; each object (0x822a79f0 / init 0x822a7af0) =
# p_com00 anim 0x3b, scale frand(0.4, 0.8), rotation a + frand(-10, 10) deg, velocity (0, -80) turned by that rotation, acceleration (0, -100), flip byte 2 (mirrored in x) on rand(0,100) < 50, additive blend; ends with its anim.
func _spark_burst(p: Vector2) -> void:
	var par := get_parent()
	var a := rng.randf_range(-PI, PI)
	var r := rng
	FxBurst.start(par, p, 50.0, rng.randf_range(0.1, 0.3), 2, func(at: Vector2) -> void:
		var f := FxSprite.spawn(par, 0x3b, at)   # emitter 0x822a78b8: layer 3, depth 10000 = just behind his own parts
		if f == null:
			return
		f.z_index = z_index + jp.z_index + jp.min_draw_z() - 1
		var rot := a + r.randf_range(-0.1745329, 0.1745329)
		f.scale = Vector2.ONE * r.randf_range(0.4, 0.8)
		f.rotation = rot
		f.flip_x = r.randi_range(0, 99) < 50   # +0x5a = 2: mirrored in x (PS3-last-1)
		f.material = FxSprite.spark_material(0)   # +0x5b = 1 / sprite +0x8c = 1: additive
		f.vel = Vector2(0.0, -80.0).rotated(rot)
		f.accel = Vector2(0.0, -100.0))

# ---- states ----

func _sleep_step() -> void:   # 0x822a29f0
	match sub:
		0:
			_play(A_SLEEP, true)
			sub = 1
		1:
			sub = 2
		_:
			if hp < max_hp or woke:
				_to(S_WAKE)

func _wake_step() -> void:   # 0x822a2ab0
	match sub:
		0:
			_play(A_WAKE1)
			boss_fight_started.emit()   # sub 0: 0x82599f08(0) = boss music (AUDIO.md "Boss BGM switch")
			sub = 1
		1:
			if _ev == 5:
				standing = true
				_sound(SE_LAND)
				_shake(SHAKE_AMP)
			if _fin():
				awake = true
				_play(A_WAKE2)
				sub = 2
		_:
			if _ev == 1:
				_sound(SE_ROAR, position)
			if _fin():
				awake = true
				_to(S_READY)

signal boss_fight_started
signal boss_music_stop   # death sub 0: sound manager +0x24 = 1 (BgmPlayer.stop_music)
signal player_voice(cue)   # death sub 0: the local player (+0xf788) says FINISH1 / 2 (0x82453960 with cue 0x10 | rand bit)

func _ready_step() -> void:   # state 0
	if sub == 0:
		_play(A_IDLE, true)
		sub = 1
	elif _ev == jp.sk.anims[A_IDLE].steps.size():   # the loop wrapped (bit 2)
		_pick()

func _combo_step() -> void:   # 0x822a2f00 (anim 1) / 0x822a32c0 (anim 2)
	var n := state >> 1
	var a_variant := (state & 1) == 0
	if sub == 0:
		hits = 0
		_play(A_COMBO_A if a_variant else A_COMBO_B, true)
		sub = 1
		return
	if sub >= 2:
		if _fin():
			_pick()
		return
	if _ev == 2:
		_debris(J_FOOT_A)
		_sound(SE_SMASH_B, _jw(J_FOOT_A if a_variant else J_FOOT_B))
	elif _ev == 6:
		_debris(J_FOOT_B)
		_sound(SE_SMASH_B, _jw(J_FOOT_B if a_variant else J_FOOT_A))
	if _ev == 4 or _ev == 8:
		hits += 1
	if hits >= n:
		sub = 2
		_play(A_COMBO_END_EVEN if hits % 2 == 0 else A_COMBO_END_ODD)

func _jump_step() -> void:   # 0x822a3680 / 0x822a4070
	var slow := state == S_JUMP2
	var clampv := JUMP_CLAMP2 if slow else JUMP_CLAMP
	var jvy := JUMP2_VY if slow else JUMP_VY
	var dt := 1.0 / 60.0
	match sub:
		0:
			_play(A_CROUCH, false, 0, JUMP2_SLOW if slow else 1.0)
			vel.x = 0.0   # +0x80
			jv = Vector2.ZERO
			exe_terrain.gravity_on = false   # +0x11d
			apex_y = 0.0
			sub = 1
		1:
			if slow and _ev == 2:
				jp.speed = 1.0   # 0x822a4070: the crouch runs at 0.7 until step 2
			if _fin():
				jp.speed = 1.0
				_sound(SE_JUMP, _jw(J_FOOT_A))
				var dx := clampf(_root().x - target_pt.x, -clampv, clampv)
				jv = Vector2(dx * JUMP_VX_K * float(facing), jvy)
				_play(A_RISE)
				apex_y = 0.0
				sub = 2
		2:
			var gf := 1.0
			if jv.y > APEX_VY and apex_y <= 0.0:
				gf = 0.5
				apex_y = position.y
			jv.y += gf * dt * G
			position += jv * dt
			if jv.y > 0.0:
				_play(A_FALL)
				sub = 3
		3:
			var gf := 0.5 if apex_y >= position.y else 1.0
			jv.y += gf * dt * G
			position += jv * dt
			var h := _ray(_jw(35), LAND_RAY)
			if h != Vector2.INF and jv.y >= 0.0:
				_land(h)
		_:
			exe_terrain.gravity_on = true
			if _fin():
				_pick()

func _land(h: Vector2) -> void:
	position = Vector2(int(h.x), int(h.y))   # +0x18 / +0x1c = the ray hit under joint 35: up to 15 px inside the floor cell, the base collision lifts it
	vel = Vector2.ZERO
	jv = Vector2.ZERO
	exe_terrain.air_t = 0.0   # +0x120
	_play(A_LAND)
	sub = 4
	_debris(J_FOOT_A)
	_debris(J_FOOT_B)
	_sound(SE_LAND, _jw(J_FOOT_A))
	_shake(SHAKE_AMP)

func _swipe_step() -> void:   # 0x822a4ac0
	if sub == 0:
		_play(A_SWIPE, false, 1 if _anchor_joint() == J_FOOT_A else 0)
		window = 0
		sub = 2
		return
	if _ev == 4:
		_sound(SE_SWING, _jw(0xd))
		window = 0xd
	elif _ev == 5:
		window = 0
	if _fin():
		window = 0
		_pick()

func _kick_state() -> void:
	if state == S_KICK:
		_kick_step(A_KICK, 3, 4, SE_SWING, J_FOOT_B)
	else:
		_kick_step(A_KICK2, 4, 5, SE_SMASH_A, J_FOOT_B)

func _kick_step(anim: int, on: int, off: int, se: int, joint: int) -> void:   # 0x822a4cd8 / 0x822a4f48
	if sub == 0:
		_play(anim, false, 1 if _anchor_joint() == J_FOOT_A else 0)   # the other entry (anim 0x1c, then step 2 / 3) needs +0xf4f7, which only the ctor writes (0)
		window = 0
		sub = 2
		return
	if _ev == on:
		_sound(se, _jw(joint))
		window = joint
	elif _ev == off:
		window = 0
	if _fin():
		window = 0
		_pick()

func _slam_step() -> void:   # 0x822a51b8
	if sub == 0:
		_play(A_SLAM)
		window = 0
		sub = 1
		return
	if _ev == 3:
		_sound(SE_SMASH_B, _jw(J_FOOT_A))
		_debris(J_FOOT_A)
		window = 0
	elif _ev == 2:
		window = J_FOOT_A
	if _fin():
		window = 0
		_pick()

# Hammer (gimmick `hammer`, 0x822aa278): head box -> state 0x12, body -> 0x13; damage = part max x (0.5 face / knee, 1.0 chest) + 1.
func hammer_hit(head: bool, part := 1) -> float:
	if removed or hp <= 0.0 or not awake or state == S_BACK_HEAD or state == S_BACK_BODY:
		return 0.0
	var d: float = float(weak_max[part]) * (1.0 if part == 0 else 0.5) + 1.0
	if not weak_broken[part]:
		weak_hp[part] -= d
		flinch[part] = true   # 0x822aa278 sets them the same way
		flinch_t[part] = 0.0
		hp -= d
	if hp <= 0.0:
		kill()
	else:
		_to(S_BACK_HEAD if head else S_BACK_BODY)
	return d

func _back_step(dt: float) -> void:   # 0x822a53d8 / 0x822a5af8
	var head := state == S_BACK_HEAD
	match sub:
		0:
			_play(A_BACK_HEAD if head else A_BACK_BODY)
			var bv := BACK_HEAD_V if head else BACK_BODY_V
			jv = Vector2(float(facing) * bv.x, bv.y)   # +0xf4c4 x the constant
			probes_off = true   # +0xf4fc
			exe_terrain.gravity_on = false   # +0x11d
			sub = 1
		1:
			jv.y += dt * BACK_G
			position += jv * dt
			if head and jv.y > 0.0 and jp.anim == A_BACK_HEAD:
				_play(A_BACK_HEAD2)
			if _root().x > BACK_SLOW_X:
				jv.x *= 0.9
			var h := _ray(_jw(0), BACK_RAY)   # 0x822a53d8: ray from joint 0 down 120 (DAT_821c3110), no velocity test
			if h != Vector2.INF:
				position = Vector2(int(h.x), int(h.y))   # no snap: the base collision lifts the landing (sub 2: feet back, gravity still off)
				_play(A_BACK_LAND)
				_sound(SE_LAND, _jw(J_FOOT_A))
				_shake(SHAKE_AMP)
				_debris(J_FOOT_A)
				sub = 2
		_:
			probes_off = false
			jv.x *= 0.985
			jv.y = 0.0
			position.x += float(int(jv.x * dt)) if _anchored() else jv.x * dt   # 0x823cef60: whole pixels while anchored
			if _fin():
				vel = Vector2.ZERO
				jv = Vector2.ZERO
				exe_terrain.air_t = 0.0
				exe_terrain.gravity_on = true
				_to(S_DOWN)

func _down_step(dt: float) -> void:   # 0x822a6188
	if sub == 0:
		_play(A_DOWN, true)
		timer = 0.0
		sub = 1
	elif timer > DOWN_TIME:
		_to(S_GETUP)

func _getup_step() -> void:   # 0x822a6258
	if sub == 0:
		_play(A_GETUP)
		sub = 1
	elif _fin():
		_to(S_READY)

func _on_hit_alive() -> void:   # vt+0x84 0x822aa640
	woke = true

var dying := false   # +0xf3ac: dead, but the jump / knock-back / get-up he is in ends first

func _on_death() -> void:   # vt+0x88 0x822a2878 -> state 0x16, except in the states 10 / 0x12 / 0x13 / 0x15
	_bombs_die()
	dying = true
	if not (state in DIE_LATER):
		_die()

func _die() -> void:
	window = 0
	vel = Vector2.ZERO
	jv = Vector2.ZERO
	_enter(S_DEATH)

func _death_step() -> void:   # 0x822a6320
	exe_terrain.gravity_on = false   # +0x11d: entry and every update
	match sub:
		0:
			_foot_anchor = _anchor_joint()
			_play(A_DEATH_R if _foot_anchor == J_FOOT_B else A_DEATH_L)
			_sound(SE_ROAR)
			boss_music_stop.emit()
			var cue := 0x10 | (rng.randi() & 1)
			finish_voice = cue
			if target != null:
				SePlayer.voice(cue, target.position, target)
			player_voice.emit(cue)
			sub = 1
		_:
			if _ev == 3:
				_sound(SE_LAND, _jw(J_FOOT_A))
				_shake(SHAKE_AMP)
			if _fin():
				_overlays_release()   # +0x1d2: the overlay block stops, the dissolve draws the pieces
				removed = true   # +0x1d3: the boss chest appears; +0xf4fe: the corpse dissolves piece by piece (MenaceDissolve) and stays drawn meanwhile
				dissolve = MenaceDissolve.new()
				add_child(dissolve)
				dissolve.start(jp)

# ---- LastBomb children (docs/enemies/LastBomb.md "Menace's side") ----
# 0x8229ddb0 (his set.dat-param call, first update): 5 LastBomb objects at (-100, -100), max HP 1 (Hard 20), idle in state 1.
# Online (M5/34): setup() makes them at stage build on every console (StageObjects sets him up right after adding him), so the five are in the same place of the
# enemy list everywhere (the snapshot indices must match); the copy's bombs are puppets (the session marks every listed enemy) and the host's AI launches them.
func make_bombs() -> void:
	if _bombs_made or get_parent() == null:
		return
	_bombs_made = true
	var json = JsonCache.read(asset_dir + "/enemy.json")
	if json == null:
		return
	for i in BOMB_SLOTS:
		var b := EnemyLastBomb.new()
		b.position = EnemyLastBomb.HOME_POINT
		get_parent().add_child(b)
		# no stat floats: LastBomb has no EnemyParam record, so 0x82240538 returns early (HARD_MODE.md RE 7)
		b.setup(asset_dir, json, target, hard)
		b.slot = i
		bomb_slots[i] = b
		_all_bombs.append(b)
		if register_child.is_valid():
			register_child.call(b)

func _exit_tree() -> void:   # the bombs live and die with him (stage unload)
	for b in _all_bombs:
		if is_instance_valid(b):
			b.queue_free()
	_all_bombs.clear()

# His death (0x822a2878): every launched, live bomb gets the fade flag (+0xf3fc); the slot handles are cleared (he forgets them).
func _bombs_die() -> void:
	for i in BOMB_SLOTS:
		var b = bomb_slots[i]
		if b != null and is_instance_valid(b) and b.visible and not b.gone:
			b.death_flag = true
		bomb_slots[i] = null

# 0x8229eba8 roll: 1 / 1000 per update outside states 0xc / 0xd / 0x16: kind = rand(0, 3), slot = rand(0, 5), then 0x8229fdb0.
func _bombs() -> void:
	if state == S_ASLEEP or state == S_WAKE or state == S_DEATH or not awake:
		return
	if rng.randi_range(0, BOMB_ROLL - 1) != 0:   # rand(0, 1000) is 0..999 (b exclusive, ENEMY_AI.md)
		return
	var kind := rng.randi_range(0, 2)   # rand(0, 3), exclusive: kinds 0..2 (0x8229eba8)
	var slot := rng.randi_range(0, BOMB_SLOTS - 1)   # rand(0, +0xf4ec = 5): slots 0..4
	launch_bomb(slot, kind, rng.randi_range(0, 3))

# 0x8229fdb0(menace, slot, kind) with the row roll rand(0, 4) passed in: point = his point + the joint record (x, y) + L (cos(theta + A), sin(theta + A)),
# theta = the joint angle (as weak_boxes reads it). SE 0x160 at the joint and the launch only when the slot holds a bomb; the three field writes always.
func launch_bomb(slot: int, kind: int, row: int) -> Vector2:
	var j: int = BOMB_JOINTS[kind]
	var la: Array = BOMB_ROWS[kind][row]
	var th: float = (-float(jp.wa[j]) if jp.flip else float(jp.wa[j])) * TAU / 65536.0 + float(la[1])
	var rec := Vector2(-jp.wx[j] if jp.flip else jp.wx[j], jp.wy[j])   # the joint record (+4, +8), before the ground-pin offset
	var pt := _root() + rec + Vector2(cos(th), sin(th)) * float(la[0])
	var req := {"slot": slot, "kind": kind, "row": row, "pos": pt}
	bombs.append(req)
	if on_bomb.is_valid():
		on_bomb.call(req)
	var b = bomb_slots[slot]
	if b == null or not is_instance_valid(b):
		return pt
	_sound(SE_BOMB, _jw(j))
	b.launch(pt, target)   # does nothing unless the bomb is in state 1
	b.power = int(atk * BOMB_ATK_K)   # +0xf3f0
	b.rehit = 1.0                     # +0xf3f4 = +0x208
	b.slot = slot
	return pt

# ---- draw overlays (0x822a1360; docs/enemies/last.md "Draw overlays") ----
func _build_overlays(dir: String) -> void:
	var obj = JsonCache.read(dir + "/object.json")
	var mat := OpdLoader.make_material(dir)
	var zs := [jp.sprites[J_CHEST].z_index, jp.sprites[J_FACE].z_index, jp.sprites[J_KNEE].z_index + 1]   # chest / face: the joint's own depth, knee: + 0.001
	for i in 3:
		var ov := MenaceOverlay.new()
		ov.setup_anim(obj.anims[OVERLAY_ANIM[i]].steps, mat)
		ov.visible = false
		ov.z_index = zs[i]
		jp.add_child(ov)
		overlay[i] = ov
	var z10: int = jp.sprites[10].z_index
	for k in 4:
		var s := Sprite2D.new()
		s.centered = false
		s.material = mat
		s.visible = false
		s.z_index = z10 + HEAD_DEPTH[k]
		jp.add_child(s)
		head_parts.append(s)

func _pulse_row(i: int) -> int:   # 0x822a1360: chest int(v), face 0 / int(v + 13), knee 0 / int(v + 14)
	var iv := int(pulse[i])
	if i == 0:
		return iv
	return 0 if iv == 0 else int(pulse[i] + (13 if i == 1 else 14))

func _overlays(dt: float) -> void:
	if overlays_off or jp == null or jp.wx.is_empty():
		return
	for i in 3:
		if overlay_gone[i]:
			continue
		var ov: MenaceOverlay = overlay[i]
		var j: int = WEAK_JOINT[i]
		if weak_broken[i]:
			if burn_t[i] <= 0.0:   # burned out: hidden for good, the skeleton's own frame shows again at joints 8 / 22
				overlay_gone[i] = true
				ov.visible = false
				if i != 2:
					jp.set_hidden(j, false)
				if i == 1:
					tilt_open = false   # the face burn end clears T
				continue
			ov.modulate = Color(1.0, 1.0, 1.0, float(int(burn_t[i])) / 255.0)   # colour (255, 255, 255, int(burn timer))
		ov.tick(dt)
		if pulse[i] <= 0.0:
			pulse_dir[i] = 1.0
		elif pulse[i] >= PULSE_MAX:
			pulse_dir[i] = -1.0
		pulse[i] += pulse_dir[i] * dt * PULSE_RATE
		ov.set_row(_pulse_row(i))
		if not weak_broken[i]:
			if flinch[i]:
				if flinch_t[i] <= 0.0:
					ov.speed = 1.0
				flinch_t[i] += dt
				if not ov.adv and flinch_t[i] > FLINCH_MIN:
					ov.speed = 0.0
					flinch_t[i] = 0.0
					flinch[i] = false
			else:
				ov.speed = 0.0
		jp.place_overlay(ov, j, ov.frame())
		ov.visible = true
		if i != 2:
			jp.set_hidden(j, true)
	_tilt_step(dt)
	for k in 4:   # frame 0: rotation -angle - tilt, frames 3..5: tilt - angle (the exe's part rotation is the negative of Godot's)
		jp.place_overlay(head_parts[k], HEAD_JOINTS[k], HEAD_FRAMES[k], tilt if k == 0 else -tilt)
		head_parts[k].visible = true
	for j in HEAD_HIDE:
		jp.set_hidden(j, true)

func _tilt_step(dt: float) -> void:   # +0xf500 / +0xf4f8 / +0xf504, frozen asleep / waking
	if state == S_ASLEEP or state == S_WAKE:
		return
	if tilt_open:
		if tilt < TILT_OPEN:
			tilt += TILT_OPEN_RATE * dt   # one update may overshoot
		else:
			tilt = TILT_OPEN              # normal block 0x822a22b4..0x822a2344: capped at pi / 8 (RE 2026-11-13, M7)
	elif tilt > 0.0:
		tilt = maxf(tilt - TILT_CLOSE_RATE * dt, 0.0)
	if weak_broken[1] and burn_t[1] > 0.0:   # face-burn block 0x822a212c..0x822a2158: the same raise, capped at pi / 8
		if tilt < TILT_OPEN:
			tilt += TILT_OPEN_RATE * dt
		elif tilt > TILT_OPEN:
			tilt = TILT_OPEN
	if not weak_broken[1]:
		if not tilt_open:
			tilt_cnt += 60.0 * dt
			if tilt_cnt > TILT_WAIT:
				tilt_open = true
		else:
			tilt_cnt = 0.0

func _overlays_release() -> void:   # +0x1d2 set: nothing of the overlay block runs any more; the skeleton's sprites are given back to the dissolve
	overlays_off = true
	for ov in overlay:
		ov.visible = false
	for s in head_parts:
		s.visible = false
	jp.skel_hidden.clear()

# ---- picker 0x822a67d0 (offline) ----
func _pick() -> void:
	var dx := absf(target_pt.x - _root().x) if target != null else 0.0
	var band := clampi(int(dx * BAND_K), 1, 4)
	var s := 0
	if forced_pick >= 0:
		s = forced_pick
	elif not script_done:
		target_pt = Vector2(1020.0 if script_n == 4 else TARGET_X0, 1360.0)   # 0x822a6998..0x822a6aa8: the aim of each scripted pick (UNK_821f9600 / 9610, y 821f9620)
		match script_n:
			0:
				if rng.randi_range(0, 1) != 0:
					s = S_JUMP
					script_n = 3
				else:
					s = 2
					script_n = 1
			1:
				s = S_JUMP
				script_n = 2
			2:
				s = band * 2
				script_n = 4
			3:
				s = band * 2
				script_n = 4
			4:
				s = S_JUMP
				script_n = 5
			_:
				s = 3
				script_done = true
				aim_platform = false
	else:
		if _coop():
			_coop_aim()
			target_pt.x = clampf(target_pt.x, TARGET_X0, TARGET_X1)
			on_floor_flag = _in_rect(target_pt, 570.0, 1800.0, 2930.0, 2000.0)
			band = clampi(int(absf(target_pt.x - _root().x) * BAND_K), 1, 4)
		s = _pick_normal(dx, band)
	last_state = s
	if s == state:
		sub = 0
	_to(s)

func _pick_normal(dx: float, band: int) -> int:   # 0x822a6b24..0x822a76f0, every branch compared with the listing 2026-12-25
	# zone (+0xf4e8) from two body points (0x8229f598: A = object + joint 5 + facing x 150, B = object + joint 0 + facing x -50; the listing 0x822a6b24 compares A.x with the low limits and B.x with the high ones)
	var ax := position.x + jp.joint_pos(5).x + float(facing) * 150.0
	var bx := position.x + jp.joint_pos(0).x + float(facing) * -50.0
	var zone := 0
	if ax < 700.0 or bx > 3000.0:
		zone = 2
	elif ax < 1050.0 or bx > 2650.0:
		zone = 1
	elif ax < 1400.0 or bx > 2350.0:
		zone = 3
	if hammer_area and _rect(-550.0, -1250.0, 350.0, -900.0) and state != S_JUMP2:   # zone 4: the rect 0x8224eeb8 + the +0xf75e / f flag
		hammer_area = false
		aim_high_n += 1
		return S_JUMP2
	var px := _root().x
	var tx := target_pt.x
	var toward_centre := (tx >= px and px < FAR_DX) or (tx <= px and px > FAR_DX)   # the target is on the 1875 side of him
	match zone:
		2:   # 0x822a6ca8: Menace x against 1875
			return band * 2 if px > FAR_DX else band * 2 + 1
		1:   # 0x822a6d00
			if toward_centre:
				return band * 2 + 1 if tx >= px else band * 2
			var r1 := rng.randi_range(0, 9999) % 100
			if px > FAR_DX:
				return S_JUMP if r1 > 50 else S_READY
			if px > NEAR_DX:
				return S_JUMP
			return _pick_near()
		3:   # 0x822a715c
			if not toward_centre:
				return S_JUMP
			if tx >= px:
				return band * 2 + 3 if tx < 2350.0 and rng.randi_range(0, 1) == 0 else band * 2 + 1
			return (band + 1) * 2 if tx > 1400.0 and rng.randi_range(0, 1) == 0 else band * 2
	# zone 0 = 0x822a737c: near rects first, else by the target's side of him against 1875
	if _rect(-300.0, -300.0, 50.0, 0.0) or _rect(-400.0, 100.0, 300.0, 400.0) or _rect(-500.0, 0.0, 0.0, 400.0):
		if rng.randi_range(0, 99) <= 30:
			return band * 2 + 1 if tx >= px else band * 2
		if _rect(-300.0, -300.0, 50.0, 0.0) and px > 700.0:   # 0x822a7638: kick when rand(0,100) > 20 x the swipe counter
			if rng.randi_range(0, 99) > rep_a * 20:
				rep_a += 1
				return S_KICK
			rep_a = maxi(rep_a - 1, 0)
			return S_SWIPE
		rep_a = 0
		return S_SLAM if _rect(-500.0, 0.0, 0.0, 400.0) and state != S_SLAM else S_KICK2
	if tx >= px:
		return band * 2 + 3 if tx < FAR_DX and rng.randi_range(0, 1) == 0 else band * 2 + 1
	return (band + 1) * 2 if tx > FAR_DX and rng.randi_range(0, 1) == 0 else band * 2

func _rect(x0: float, y0: float, x1: float, y1: float) -> bool:   # 0x8224eeb8: the target point in a box relative to him (no mirroring read)
	var o := _root()
	return target_pt.x >= o.x + x0 and target_pt.x <= o.x + x1 and target_pt.y >= o.y + y0 and target_pt.y <= o.y + y1

func _pick_near() -> int:   # 0x822a6f40..0x822a7158 (CONFIRMED listing): the near block
	aim_platform = false
	if rng.randi_range(0, 1) == 0 and on_floor_flag and not weak_broken[2]:   # rand(0,2) == 0, +0xf762, knee intact
		rep_a = 0
		return 5 if rng.randi_range(0, 1) == 0 else 7
	if weak_broken[2] and rng.randi_range(0, 4) == 0:
		rep_a = 0
		return 5 if rng.randi_range(0, 1) != 0 else 3
	if left_platform and _rect(-300.0, -300.0, 50.0, 0.0) and _root().x > 700.0:
		rep_b += 1   # +0xf778
		if rng.randi_range(0, 99) > 50 and state != S_KICK:
			rep_a += 1   # +0xf77c
			return S_KICK
		if state == S_SWIPE:
			return S_KICK
		rep_a = maxi(rep_a, 0)
		return S_SWIPE
	rep_a = 0
	if _rect(-500.0, 0.0, 0.0, 400.0) and state != S_SLAM:
		return S_SLAM
	return 3

# ---- hits ----
func _mult(part: int) -> float:
	return (WEAK_MULT_HARD if hard else WEAK_MULT)[part]

# vt+0x30 0x822a98a8: a hit on a live weak part reduces the part HP and the boss HP (DEF 0 once awake, x3 / x2 / x2); everything else deals 1.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if removed or hp <= 0.0:
		return 0.0
	mark_hit()
	var part := hit_part
	hit_part = -1
	if state == S_ASLEEP:
		part = -1
	var d := 1.0
	var weak: bool = part >= 0 and part < 3 and not weak_broken[part]
	if weak:
		d = CvDamage.player_hits_enemy(power, flags, 0.0 if awake else def, max_hp, resist, dragon_helm, berserker, petrified)
		if awake:
			d *= _mult(part)
		d = maxf(d, 0.0)
		weak_hp[part] -= d
		flinch[part] = true   # 0x822aa030: the flinch flag, timer 0
		flinch_t[part] = 0.0
	var hb := hurt_boxes()
	hp = clampf(hp - d, 0.0, max_hp)
	if int(d) > 0:
		var at := position + Vector2(0, -80)
		if part >= 0 and part < hb.size():
			at = hb[part].get_center()
		DamageNumber.spawn_hit(get_parent(), at, int(d))
		SaveData.record_damage(int(d))
		var look := CvDamage.hit_look(flags, resist, int(param_record().get("o4a", -1)))
		SePlayer.enemy_play_cue(self, SePlayer.hit_cue(look), at)
		if BloodEffect.spawn(get_parent(), at, hit_direction(hb), look, int(param_record().get("o4a", -1))) == null:
			HitSpark.spawn_hit(get_parent(), at, look)
	if weak:
		_weak_flags()
	if hp > 0.0:
		_apply_ailments(flags)
	if hp <= 0.0:
		kill()
	else:
		_on_hit_alive()
	return d

# ---- boxes (0x822a81b8) ----
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, position)

func boxes() -> Array:   # body + contact boxes (all 16 records have flags 3)
	if state == S_DEATH or jp == null or jp.wx.is_empty():
		return []
	if state == S_ASLEEP:   # 0x822a8238..0x822a84bc: two fixed 0x40020009 boxes about the root, (x - 230 .. x + 70, y - 60 .. y + 140) and (x - 290 .. x - 210, y + 30 .. y + 100)
		var r := _root()
		return [Rect2(r.x - 230.0, r.y - 60.0, 300.0, 200.0), Rect2(r.x - 290.0, r.y + 30.0, 80.0, 70.0)]
	var out: Array = []
	var pts: Array = jp.sk.points8
	for i in pts.size():
		if not _registers_record(i):
			continue
		out.append(_pts_box(pts[i]))
	return out

func weak_boxes() -> Array:   # the three 0x40020008 regions on joints 8 / 22 / 15, none for a broken part, none while asleep
	var out: Array = []
	if jp == null or jp.wx.is_empty() or state == S_ASLEEP or state == S_DEATH:
		return out
	for i in 3:
		if weak_broken[i]:
			out.append(Rect2(-1.0e6, -1.0e6, 0.0, 0.0))
		else:
			var j: int = WEAK_JOINT[i]
			var a: float = (-float(jp.wa[j]) if jp.flip else float(jp.wa[j])) * TAU / 65536.0 - float(BURN_ANGLE[i])
			var c := _jw(j) + Vector2(sin(a), cos(a)) * float(WEAK_REACH[i])
			var h: float = WEAK_HALF[i]
			out.append(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0))
	return out

func hurt_boxes() -> Array:   # weak regions first (indices 0..2 = hit_part), then the body boxes
	if state == S_DEATH or hp <= 0.0:
		return []
	var w := weak_boxes()
	return (w if not w.is_empty() else []) + boxes()

func contact_boxes() -> Array:
	return boxes()

## Keep original record indices when the crouched pose omits three body boxes.
func _registers_record(index: int) -> bool:
	return standing or index not in SKIP_STANDING

## Only the records attached to the active strike get the multiplier.
func _contact_power(index: int) -> int:
	var base: int = int(atk)
	var boosted: bool = (window == 0xd and index == 2
			or window == J_FOOT_A and index in [13, 11]
			or window == J_FOOT_B and index in [14, 10])
	return int(base * 1.5) if boosted else base

## Resolve the first overlapping record in registration order. Sleep uses two fixed regions.
func contact_flags() -> int:   # every contact box is 0x40020009: strong hit (0x20000) knocks the player back (PS3-last-3, 0x8244c6f8)
	return 0x40020009

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags: int = 0x40020009) -> float:
	if removed or not visible or hp <= 0.0 or state == S_DEATH or jp == null or jp.wx.is_empty():
		return 0.0
	if state == S_ASLEEP:
		if HitCheck.any(boxes(), player_rect):
			return CvDamage.enemy_hits_player(int(atk), flags, player_def, player_mnd, player_max_hp, p_resist)
		return 0.0
	var pts: Array = jp.sk.points8
	for i: int in pts.size():
		if _registers_record(i) and HitCheck.overlap(_pts_box(pts[i]), player_rect):
			return CvDamage.enemy_hits_player(_contact_power(i), flags, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

func _reset() -> void:
	sounds.clear()
	bombs.clear()
	vel = Vector2.ZERO
	jv = Vector2.ZERO
	_init_state()

# Boss Target label (aux 0x8229f598, listing 0x8229f8b0..0x8229f900): while the skeleton is loaded and the corpse is not dissolving,
# TargetUIOffset +0x8c = joint 24's record (x, y) - (0, 100) (0x821c4464); the point = the exe object P (the root, _root()) + that offset.
func target_ui_point() -> Vector2:
	if jp == null or jp.wx.size() <= 24:
		return position + target_ui_offset
	target_ui_offset = Vector2(-jp.wx[24] if jp.flip else jp.wx[24], jp.wy[24] - 100.0)
	return _root() + target_ui_offset

# EnemyAimPoint (AIM-2, aux 0x8229eba8): the first intact weak part, knee -> face -> chest: P + joint record (x, y) + L (cos(theta + A), sin(theta + A)), theta = the
# joint angle (as launch_bomb); all three broken -> P; kept while the skeleton is absent.
const AIM_PARTS := [[2, 15, 1.5707963, 260.0], [1, 22, 2.2689, 40.0], [0, 8, 2.618, 100.0]]   # [weak index, joint, A, L]
var _aim_keep := Vector2.ZERO
func aim_point() -> Vector2:
	if jp == null or jp.wx.is_empty():
		return _aim_keep if _aim_keep != Vector2.ZERO else position
	_aim_keep = position
	for r in AIM_PARTS:
		if weak_broken[r[0]]:
			continue
		var j: int = r[1]
		var th: float = (-float(jp.wa[j]) if jp.flip else float(jp.wa[j])) * TAU / 65536.0 + float(r[2])
		var rec := Vector2(-jp.wx[j] if jp.flip else jp.wx[j], jp.wy[j])
		_aim_keep = _root() + rec + Vector2(cos(th), sin(th)) * float(r[3])
		break
	return _aim_keep

## Skeleton playback alone does not identify the enabled contact records,
## boosted joints or broken weak points. Keep the three weak indices stable.
func net_extra() -> Array:
	return [standing, window, weak_broken.duplicate(), burn_t.duplicate(), tilt, overlays_off]

func net_apply_extra(a: Array) -> void:
	standing = bool(a[0])
	window = int(a[1])
	weak_broken = a[2]
	burn_t = a[3]
	tilt = float(a[4])
	if bool(a[5]) and not overlays_off:
		_overlays_release()

func _puppet_step(_dt: float) -> void:
	_overlays(0.0)
