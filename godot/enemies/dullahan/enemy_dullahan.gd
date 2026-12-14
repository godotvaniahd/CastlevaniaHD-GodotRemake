# Dullahan ("dula00", sprite set dula00) per docs/enemies/dula00.md. A jnt2 knight (dula.jnt2 through JntPlayer, root motion) that carries its
# head in its left hand (joint 15). Two state machines: the body (+0xf3ac, Think 0x823023f8) and the head (+0xf3b8, 0x82305a40), an OPD part
# (p_dula00 part 0) drawn on its own. Wakes when the player comes within 200 px (or on a hit), throws the head up; from then on the head
# roams around the player while the body keeps about 140 px away (walks) and picks, by weights 40 / 30 / 30 with repeat damping: a lunge
# (two kinds), a jump stab that sticks in the floor and sends a row of ground blades, or a head attack (the head flies in front of the body
# and spits the ghost head = Charlotte's Ghost Chaser object). Death: the head burns out, then the body falls apart in 20 pieces.
class_name EnemyDullahan extends EnemyBase

# body states (+0xf3ac; set by 0x82303040, which also clears the sub-state +0xf3b4 and pokes the head state)
const S_LOAD := 0        # until the skeleton is ready (load 0x823014c0, driver 0x82301838)
const S_IDLE := 1        # 0x82302b70 decide while not awake
const S_THROW := 2       # 0x823030c0 anim 8: throws the head
const S_FWD := 3         # 0x82303360 anim 0 (walk forward, once)
const S_BACK := 4        # 0x82303550 anim 1 (walk back, once)
const S_TURN := 5        # 0x823037a0 anim 11 -> the turn sprite (part 1 anim 24) -> anim 12
const S_LUNGE := 6       # 0x82303ba0 anim 2, dash 150 px/s
const S_LUNGE_UP := 7    # 0x82304028 anim 3, dash 100 px/s (player above)
const S_JUMP := 8        # 0x823044b0 anim 4 jump stab -> anim 5 stuck (3 s) -> anim 6
const S_HEAD_ATK := 10   # 0x82304e80 anims 16 -> 14 (loop) -> 15 while the head attacks
const S_DEATH := 11      # 0x82305060 anim 7, then 20 pieces
const S_WAIT := 12       # 0x82305580 anim 18 loop, 0.5 s, then decide
const S_NEXT := 13       # 0x82305700 1 s (solo; net: the host's pick), then the picked state
const S_GONE := 14

# head states (+0xf3b8)
const H_LOAD := 0
const H_HAND := 1        # in the hand (joint 15)
const H_GRAB := 2        # body entered S_THROW: head anim 1
const H_HOLD := 3
const H_READY := 4       # anim 1 done: the body throws
const H_TOSS := 5        # launch: anim 6, 250 px/s along (dir, -2)
const H_FLY := 6         # gravity 400 until it falls at 80 px/s
const H_PICK := 7        # new roam point near the player
const H_ROAM := 8        # steer to the point (30..150 px/s); 3 s, or 2.5 s in a head attack
const H_TURN := 9        # body turned: anim 6
const H_TURN2 := 10      # half the anim: the head flips
const H_RECALL := 11     # head attack: point in front of the body (32, -64)
const H_OPEN := 12       # anim 4 once
const H_AIM := 13        # 0.5 s
const H_SPIT := 14       # ghost head spat; recoil 200 px/s decaying 400 px/s^2 after 0.2 s
const H_REST := 15       # 1 s, then roam (body anim 15)
const H_DIE := 17        # body died: anim 16
const H_BURN := 18       # anims 16..20, one per 0.5 s, SE 0xab
const H_LAST := 19       # anim 21 once
const H_FADE := 20       # anim 22, alpha 255 -> 0 over 1 s
const H_GONE := 21

# skeleton anims (dula.jnt2)
const A_FWD := 0
const A_BACK := 1
const A_LUNGE := 2
const A_LUNGE_UP := 3
const A_JUMP := 4
const A_STUCK := 5
const A_PULL := 6
const A_DEATH := 7
const A_THROW := 8
const A_LOAD := 9
const A_PRE_TURN_B := 10
const A_PRE_TURN := 11
const A_POST_TURN := 12
const A_HA_IN_B := 13
const A_HA_LOOP := 14
const A_HA_OUT := 15
const A_HA_IN := 16
const A_IDLE := 18
const A_IDLE_B := 19
# OPD part anims (p_dula00)
const P_HAND := 0
const P_GRAB := 1
const P_MOUTH := 4
const P_FLY := 6
const P_BURN0 := 16
const P_BURN_LAST := 21
const P_ASH := 22
const P_TURN := 24       # part 1: the whole-body turn sprite

const HAND := 15                      # joint holding the head (+0xcc[15])
const HAND_OFF := Vector2(15.0, 14.0) # 0x821c4528 / 0x821f8aa0: head offset from the hand, x by facing, turned by the hand angle
const FOOT := 12                      # +0xcc[12]: the stab probe joint
const FOOT_PROBE := 32.0              # 0x821bf808
const PLACE_RAY := 256.0             # driver placement ray 0x8224ecc8
const FLOOR_DX := [0.0, 16.0, -16.0] # post-think 0x82308640: the 3 anchor feet
const WALL_PROBES := [Vector2(40, 40), Vector2(40, 5), Vector2(40, -30)]   # 0x82243a78 x 3 (relative to the skeleton origin)
const BLADE_OFF := 56.0               # 0x821037c4: the first ground blade sits 56 px ahead of the stick point (driver 0x82301d60)
const NOTICE := 200.0                 # 0x821f8c40: horizontal distance, constrained to spawn room
const BAND := 140.0                   # 0x821d4b54: preferred distance; +- the random band +0xf3d0 = rand(0, 100) for an attack pick
const WEIGHTS := [40.0, 30.0, 30.0]   # 0x821dab48: lunge, jump stab, head attack (pick 0x82307620)
const PATH_LUNGE := 80.0              # 0x821d64d0
const PATH_JUMP := 170.0              # 0x821dab00
const WAIT_T := 0.5                   # 0x82103838 state 12
const NEXT_T := 1.0                   # 0x82102fdc state 13 (solo)
const ABOVE_T := 0.3                  # 0x821c1240: player-above sample period (+0xf3e8)
const LUNGE_V := 150.0                # 0x821f8fd0
const LUNGE_UP_V := 100.0             # 0x821f8f10
const LUNGE_DECEL := 230.0            # 0x821dab10 (state 6)
const LUNGE_UP_DECEL := 120.0         # 0x821c3110 (state 7, the short lunge)
const JUMP_V := Vector2(104.65116, 348.83719)   # 0x821dfb60 / 0x821dfb64 (x forward, y up)
const JUMP_G := 811.2493              # 348.84 / 0.43 (0x821f91a0 / 0x821f9030): the rise lasts 0.43 s
const STUCK_T := 3.0                  # 0x821be748
const TOUCH := 90.0                   # 0x821f9330: broad rect +-90 around (x, y - 16) (0x821f89f0)
const HEAD_TOSS_V := 250.0            # 0x821c4440
const HEAD_TOSS_DIR := Vector2(1.0, -2.0)   # 0x821f8d40 (x by facing), normalised
const HEAD_G := 400.0                 # 0x821eb7e0
const HEAD_FALL := 80.0               # 0x821d64d0
const ROAM_MIN := 30.0                # 0x821bfa84
const ROAM_MAX := 150.0               # 0x821c4468
const ROAM_ACC := 60.0                # 0x821c3000
const ROAM_NEAR := 50.0               # 0x821c4524
const ROAM_T := 3.0                   # 0x821be748
const ROAM_JOINT := 1                 # +0xcc[1]: the roam point is relative to this joint of the body (listing 0x82308ab8), not to the player
const ROAM_X := Vector2(30.0, 50.0)   # 0x821f8b50 / 0x821f8b40: x offset, subtracted when facing right (skeleton +0x28 != 0), added facing left
const ROAM_Y := Vector2(-50.0, -30.0) # 0x821f8bd0 / 0x821f8c30
const STEER_KEEP := 0.3               # 0x821f8a30, current heading (0x82308d20)
const STEER_TURN := 0.7               # 0x821f8be0, desired heading
const STEER_RATE := 2.0               # 0x821d8f38, signed angle * dt * 2
const RECALL_OFF := Vector2(32.0, -64.0)   # 0x821f8ec0 / 0x821f8ed0, x by facing
const GHOST_OFF := 10.0                # 0x82103b00: the ghost head spawns 10 px in front of the head (driver 0x82301d60)
const RECALL_T := 2.5                 # 0x821d4ac4
const AIM_T := 0.5
const RECOIL_DELAY := 0.2             # 0x82103d38
const RECOIL_V := 200.0               # 0x821d7aa4
const RECOIL_DECEL := 400.0           # 0x821eb7e0
const REST_T := 1.0
const SPIN := 2.0                     # turns per second (0x829206f4 = 2 pi, x 2.0 0x821d8f38)
const BURN_STEP := 0.5                # 0x82103838
const FIRE_SE_T := 0.1                # 0x821037d8: SE 0xab period while burning (head INFERRED the same)
const FADE_T := 1.0
const PIECE_T := 0.2                  # 0x82103d38: piece delay unit
const PIECE_G := 400.0                # 0x82305060: piece acceleration (0, 400) (splat 0x821f8ea0), velocity 0 at the start
const PIECE_FADE := 0.5               # 0x82103838
const PIECE_BOUNCE := Vector2(0.9, -0.5)   # 0x821f9210, 0x821f88c0
const PIECE_STOP := 20.0              # 0x820f8cdc
# 0x821dab9c: [joint, OPD frame, delay x 0.2 s] for the 20 pieces
const PIECES := [[0, 6, 6], [1, 7, 4], [2, 2, 5], [3, 0, 4], [4, 1, 3], [5, 4, 7], [6, 9, 7], [7, 11, 7], [8, 12, 7], [9, 10, 8],
	[10, 8, 9], [11, 5, 8], [12, 3, 9], [13, 19, 5], [14, 16, 4], [15, 49, 3], [16, 14, 2], [17, 44, 1], [18, 46, 7], [19, 47, 7]]
const SWORD_QUADS := [[0, 1, 2, 3]]   # 0x823085bc..0x823085c8 adds four, repeats only while <4; flags 0x40020081

const SE_STEP := 0xa0        # SE_EN_FINALGUARD_FOOTSTEP
const SE_THROW := 0xa1       # SE_EN_FINALGUARD_FURIAGE
const SE_JUMP := 0xa2        # SE_EN_FINALGUARD_FURIOROSHI
const SE_STAB := 0xa4        # SE_EN_FINALGUARD_JIMENTSUKI
const SE_THRUST := 0xa6      # SE_EN_FINALGUARD_TSUKI
const SE_BREAK := 0xa7       # SE_EN_YOROI_LARGE_OUT
const SE_FIRE := 0xab        # SE_EN_FIRE_OUT

# effects (checklist 7)
const NECK_R := 2.0          # 0x821d8f38: neck flame burst radius
const NECK_T := 3.5          # 0x821ca2ac: neck flame burst duration
const NECK_N := 60           # 0x3c: neck flame objects
const NECK_SCALE := 0.6      # 0x821c5144
const NECK_V := Vector2(0.0, -100.0)   # 0x821d8780
const RING_R := 3.0          # 0x821be748
const RING_T := 0.6          # 0x821c5144
const RING_N := 6            # head ring objects per emitter
const RING_SCALE := 0.5      # 0x82103838
const RING_V := Vector2(0.0, -80.0)    # 0x821c3004
const RING_TICK := 0.5       # 0x82103838: ring period in the burn states
const RING_SEGS := 5         # 0x82309540 loop: 5 emitters at i x 72 deg
const FLAME_JIT := 10.0      # 0x821dfcf8 / 0x821dfcf4: +-10 deg angle jitter (flame start, and each ring emitter at its creation)
const FLAME_ANIM := 0x3b     # flame start 0x823097f0: fx +0x66 = anim 0x3b gekka_hire_0 (frames 438..450, 3 ticks each)
const FLAME_SHIFT := 0x97    # fx +0x58 / sprite +0x54 = palette row 0x97
const RING_TURN := PI        # 0x82103530: ring emitter angle offset +0x64 += pi x dt each head update
const SMOKE_LIFE := 2.5      # 0x821d4ac4: piece smoke life
const SMOKE_S0 := 1.0        # 0x82102fdc
const SMOKE_S1 := 1.5        # 0x821c67c8
const SMOKE_RISE := 20.0     # 0x820f8cdc
const SMOKE_ALPHA := 0x80    # 0xffffff80

var sub := 0                 # +0xf3b4
var t := 0.0                 # +0xf4c4 / +0xf3c0 / +0xf3bc
var awake := false           # +0xf3a8
var dying := false           # +0xf3c4
var next_state := 0          # +0xf4dc
var atk_set := false         # +0xf3d4
var last_pick := 0           # +0xf3d8
var repeats := 0             # +0xf3dc
var band := 0.0              # +0xf3d0
var native_seed := 0         # per-object RNG state (0x826064a0): the stream keyed by object id +4 (map [0x8291da08])
var _random_seeded := false  # seed_stream() ran (StageObjects at spawn); a stand-alone Dullahan seeds itself on the first roll
var above := false           # +0xf3e8
var _above_t := 0.0          # +0xf3bc
var _prev_ty := 0.0          # +0xf3f0
var dash := 0.0              # +0xf3e0
var jump_v := Vector2.ZERO   # +0xf3e0 / +0xf3e4
var stab := false            # +0xf3fc
var sword := false           # +0xf3fd: sword boxes on
var _body_region_phase := 0   # body regions registered this frame; queries must not advance the phase
var _next_body_region_phase := 0   # +0xf40c, toggled by registration 0x82307780
var stuck_at := Vector2.ZERO # +0xf3f4
var from_throw := false      # +0xf4be
var snap := true             # +0xf430: the anchor feet are registered again each Think (post-think 0x82308640)
var touched := false         # +0xf410
var _se_a := false           # +0xf41c
var _se_b := false           # +0xf41d
var jp: JntPlayer
var motion := DullahanMotion.new(self)
var sounds: Array = []
var on_se: Callable = Callable()
var spawn_shot: Callable = Callable()
var players_fn: Callable = Callable()
var room_at: Callable = Callable()
var _prev_step := 0
var _stepped := false
var _cycle := false
# head (+0xf45c pos, +0xf464 angle, +0xf454 dir, +0xf450 speed, +0xf440 goal, +0xf478 timer)
var hstate := H_LOAD
var head_pos := Vector2.ZERO
var head_angle := 0.0        # +0xf464, native sprite angle (negated at the Godot drawing boundary)
var head_relative_angle := 0.0   # +0xf468, head angle relative to the held hand sprite
var head_flip := false
var hdir := Vector2.ZERO
var hspeed := 0.0
var hgoal := Vector2.ZERO
var head_start := Vector2.ZERO       # +0xf438, retained native recall setup
var head_control := Vector2.ZERO     # +0xf448
var head_random_period := 3.0        # +0xf470; authored RNG draw even though case 8 uses dt for bobbing
var ht := 0.0
var wobble := false          # +0xf474
var spinning := false        # +0xf46c
var _spin_n := 0             # +0xf46d
var recoil := 0.0            # +0xf480
var head_alpha := 255.0      # +0xf48c
var head_done := true        # +0xf484
var _burn_anim := P_BURN0    # +0xf488
var _fire_t := 0.0           # +0xf47c / body sub 2
var ghosts := 0              # tests
var blades := 0
var fx_n := 0                # tests: flame / smoke effects spawned
var _opd_anims: Array = []
var head: Dictionary = {}
var turn_spr: Dictionary = {}
var _pieces: Array = []
var _ring_n := 0             # 0x82309540: ring index (n x 20 deg)
var _ring_base := 0.0        # the ring's random base rotation
var _ring_t := 0.0           # 0.5 s ring period
var _neck_fx: FxBurst = null # neck flame emitter (+0xf530 handle), follows pts4 record 8 and turns with joint 1 (0x82309b20)
var _ring_fx: Array = []     # ring emitters (+0xf534.., 20 slots), follow the head and turn by RING_TURN (0x82309b20)
static var _flame_mat: ShaderMaterial = null

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-6d: exe_pt 0, skeleton origin and planted-contact probes remain separate

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if not puppet: _register_body_phase()

func _terrain_frame(dt: float) -> void:
	super._terrain_frame(dt)
	# Native parts keep world positions independently of the actor point.
	# A terrain correction must not translate them again through Godot parenting.
	motion._show_origin()
	_draw_parts()

func _register_body_phase() -> void:
	# 0x82307780: i = +0xf40c; i < pts8_count; i += 2, then +0xf40c ^= 1.
	# The turn sprite and pre-touch bounds do not enter that registration branch.
	if removed or jp == null or jp.wx.is_empty() or not touched or state == S_GONE or (state == S_DEATH and sub >= 3):
		return
	if state == S_TURN and turn_spr.spr.visible:
		return
	_body_region_phase = _next_body_region_phase
	_next_body_region_phase ^= 1

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.visible = false   # OPD frames are joint parts; the skeleton draws the body, the head and turn parts are drawn below
	jp = JntPlayer.new()
	add_child(jp)
	jp.ground_anchor = true
	jp.load_dir(dir)
	_opd_anims = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json")).anims
	head = _make_part(10)
	turn_spr = _make_part(0)
	turn_spr.spr.visible = false
	_place_sprite()

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir   # jnt +0x28 = facing right (the art faces left)

func _right() -> bool:
	return facing > 0

# ---- OPD parts (part 0 = head, part 1 = turn sprite) ----------------------------------------------------------------------------------
func _make_part(z: int) -> Dictionary:
	var s := Sprite2D.new()
	s.centered = false
	s.material = jp.sprites[0].material
	s.z_index = 1   # native part depth is just ahead of the skeleton, inside layer 3
	add_child(s)
	return {"spr": s, "anim": -1, "t": 0.0, "loop": true, "done": false, "cur": -1, "mode": 1, "just_ended": false}

func _pplay(p: Dictionary, anim: int, loop: bool, mode := 1) -> void:   # 0x8225cec0
	p.anim = anim
	p.loop = loop
	p.t = 0.0
	p.done = false
	p.mode = mode   # native +4c: 0 hold, 1 forward, 2 reverse; independent of +48 looping
	p.just_ended = false
	if mode == 2: p.t = _ptotal(p)
	p.cur = -1
	_pshow(p)

func _ptotal(p: Dictionary) -> float:
	var n := 0.0
	for st in _opd_anims[p.anim].steps:
		n += float(st.dur)
	return maxf(n - 1.0, 0.0)   # 0x823d3460: authored total minus one native tick

func _ptick(p: Dictionary, dt: float, publish := true) -> void:
	if p.anim < 0:
		return
	p.just_ended = false
	if int(p.get("mode", 1)) == 0: return
	if p.done:
		p.just_ended = true
		return
	p.t += dt * OpdLoader.TICK_RATE * (-1.0 if int(p.get("mode", 1)) == 2 else 1.0)
	var tot := _ptotal(p)
	var ended: bool = p.t <= 0.0 if int(p.get("mode", 1)) == 2 else p.t >= tot
	if ended:
		p.just_ended = true
		if p.loop:
			p.t = (p.t + tot if int(p.get("mode", 1)) == 2 else maxf(p.t - tot, 0.0)) if tot > 0.0 else 0.0
		else:
			p.t = 0.0 if int(p.get("mode", 1)) == 2 else tot
			p.done = true
	if publish: _pshow(p)

func _pshow(p: Dictionary) -> void:
	if p.anim < 0:
		return
	var acc := 0.0
	var steps: Array = _opd_anims[p.anim].steps
	var fr := int(steps[-1].frame)
	for st in steps:
		acc += float(st.dur)
		if p.t < acc:
			fr = int(st.frame)
			break
	p.cur = fr

func _pdraw(p: Dictionary, at: Vector2, rot: float, flip: bool, alpha: float) -> void:
	var s: Sprite2D = p.spr
	if p.cur < 0 or p.cur >= jp.frames.size() or jp.frames[p.cur].tex == null:
		s.texture = null
		return
	var f = jp.frames[p.cur]
	s.texture = f.tex
	s.flip_h = flip
	s.offset = Vector2(-f.ox - f.w if flip else f.ox, f.oy)
	s.position = at
	s.rotation = -rot   # native sprite +0x38 uses the opposite angle sign to Godot (0x823d01a0)
	s.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)

# ---- states -----------------------------------------------------------------------------------------------------------------------
func _init_state() -> void:
	motion.initialize()
	snap = true
	exe_terrain.gravity_on = true
	exe_terrain.clear()
	state = S_LOAD
	hstate = H_LOAD

func _go(s: int) -> void:   # 0x82303040: previous kept at +0xf3b0, sub 0; pokes the head (if alive)
	state = s
	sub = 0
	if hstate > 0x10:
		return
	if s == S_THROW:
		hstate = H_GRAB
	elif s == S_TURN:
		hstate = H_TURN
	elif s == S_HEAD_ATK:
		hstate = H_RECALL

func _play(a: int, loop: bool) -> void:
	# Body-state requests set JNT +0x78 to 0: blend from the current pose
	# (0x82303360, 0x823037a0, 0x82303ba0, 0x823044b0, etc.).
	# Initial load keeps its separate snap request in _init_state (0x823014c0).
	motion.request(a, loop)
	_prev_step = 0
	_stepped = false
	_cycle = false

func _se(id: int, at = null) -> void:
	sounds.append(id)
	var p: Vector2 = position if at == null else at
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

func _watch_anim() -> void:
	_cycle = jp.step < _prev_step
	_stepped = jp.step != _prev_step
	_prev_step = jp.step

func _at_step(n: int) -> bool:   # jnt +0x48 bit 3 (a new step began) and step == n
	return _stepped and jp.step == n

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	# OPD frame selection reads the clock advanced by the previous draw.
	# State logic consumes the previous draw's completion result (+49/+4a).
	_pshow(head)
	_pshow(turn_spr)
	motion.align()   # 0x823023f8: body displacement -> skeleton before state logic
	_watch_anim()
	_touch_test()
	if target != null:   # every 0.3 s: the player above the Dullahan now and at the last sample -> +0xf3e8 (picks the short lunge)
		_above_t += dt
		if _above_t >= ABOVE_T:
			above = position.y > _tp().y and position.y > _prev_ty
			_prev_ty = _tp().y
			_above_t = 0.0
	match state:
		S_LOAD:
			if hstate == H_LOAD:   # driver 0x82301838: the head is placed in the hand, part anim 0
				hstate = H_HAND
				_pplay(head, P_HAND, true)
				head_pos = _hand_point()
				_play(A_LOAD, true)
			_go(S_IDLE)
		S_IDLE:
			if sub == 0:
				_play(A_LOAD, true)
				sub = 1
			else:
				_decide()
		S_THROW: _throw()
		S_FWD, S_BACK: _walk()
		S_TURN: _turn(dt)
		S_LUNGE, S_LUNGE_UP: _lunge(dt)
		S_JUMP: _jump(dt)
		S_HEAD_ATK: _head_attack()
		S_DEATH: _death(dt)
		S_WAIT: _wait(dt)
		S_NEXT: _next(dt)
	if state != S_GONE:
		_head(dt)
	_flame_follow(dt)
	motion.advance(dt)   # original clock runs here, before terrain probe registration
	_register_probes()
	_draw_parts()
	# 0x823028f8 -> part vt+c -> 0x823d31c8 draws first, then ticks.
	if hstate != H_GONE: _ptick(head, dt, false)
	if turn_spr.spr.visible: _ptick(turn_spr, dt, false)

func jnt_point() -> Vector2:
	return motion.origin if motion.initialized else position

func _skeleton_translate(delta: Vector2) -> void:
	if motion.initialized:
		motion.translate(delta)
		motion._show_origin()
	else:
		position += delta

func _skeleton_place(point: Vector2) -> void:
	if motion.initialized:
		motion.place(point)
	else:
		position = point

func anchor_point() -> Vector2:
	return motion.anchor_point() if motion.initialized else Vector2.INF

# Post-think 0x82308640 (end of Think): while +0xf430 and the pose has an anchor the counts are cleared and 3 feet registered at the anchor foot x
# (int joint x) + {0, 16, -16}, one px above the anchor contact (relative to the position = the contact); else the last feet stay. Then 3 walls
# while moving and not turning (raw x; the base step mirrors them (x + 1) * s). The base step answers: landing, slope, push-out, gravity.
func _register_probes() -> void:
	if state == S_LOAD or state == S_GONE:   # gate +0xf3a9
		return
	if snap:
		_register_feet()
	if state != S_TURN and absf(vel.x) > 1e-5:
		for p in WALL_PROBES:
			exe_terrain.add_wall(p)

func _register_feet() -> void:
	if jp.wx.is_empty():
		return
	var pose: Dictionary = jp.sk.poses[jp.from_pose]
	var a := int(pose.anchor)
	if a < 0:
		return
	exe_terrain.clear()
	var contact := motion.anchor_point()
	var ax := contact.x - float(int(position.x))
	var ay := contact.y - 1.0 - float(int(position.y))
	for dx in FLOOR_DX:
		exe_terrain.add_foot(Vector2(ax + dx, ay))

# ---- decide 0x82302b70 -------------------------------------------------------------------------------------------------------------
func _notice() -> bool:   # 0x823087d8
	if target == null:
		return false
	var d := _tp() - position
	if absf(d.x) > NOTICE:
		return false
	if room_at.is_valid():
		return room_at.call(spawn_pos) == room_at.call(_tp())
	if hit != null:
		return hit.room_px(spawn_pos) == hit.room_px(_tp())
	return true

var _bd := DullahanBody.new(self)   # M10 P4: dullahan_body.gd
func _decide() -> void:
	_bd._decide()

## Base enemy ctor 0x8223fbb0 (listing 0x8223feac..0x8223fec4): make the stream (0x825c0558, seed 0) and set it (0x825c07c8) to
## G + id + 1, G = the world seed [0x8291d9f0]+0x84 (shared by every console online), id = the object's handle (dula00.md "Random stream").
func seed_stream(world_seed: int, object_id: int) -> void:
	native_seed = (world_seed + object_id + 1) & 0xffffffff
	_random_seeded = true

func _random_word() -> int:
	if not _random_seeded:   # no StageObjects (tests, renders): G = the ms tick (0x82479998 offline), id 0
		seed_stream(Time.get_ticks_msec(), 0)
	native_seed = (native_seed * 0x6c078965 + 1) & 0xffffffff
	return native_seed

func _random_range(low: float, high: float) -> float:   # 0x825c0858 / 0x825c0958
	var word := _random_word() >> 7
	while word > 0x1000000: word = _random_word() >> 7
	var value := float(word) / 16777216.0
	return minf(PackedFloat32Array([value * PackedFloat32Array([high - low])[0] + low])[0], high)
func _jump(dt: float) -> void:
	_bd._jump(dt)
func _lunge(dt: float) -> void:
	_bd._lunge(dt)
func _next(dt: float) -> void:
	_bd._next(dt)
func _pick() -> int:
	return _bd._pick()
func _throw() -> void:
	_bd._throw()
func _turn(dt: float) -> void:
	_bd._turn(dt)
func _wait(dt: float) -> void:
	_bd._wait(dt)
func _walk() -> void:
	_bd._walk()
func path_ok(d: float, dist: float) -> bool:
	return _bd.path_ok(d, dist)


func foot_tip() -> Vector2:   # +0xcc[12] point + (0, 32)
	return jnt_point() + jp.joint_pos(FOOT) + Vector2(0.0, FOOT_PROBE)

func _make_blade(at: Vector2) -> void:   # driver 0x82301d60 on +0xf4bc (point lanes lost: the stab point, INFERRED)
	blades += 1
	var b := EnemyGroundBlade.make(at, facing, atk)
	b.hit = hit
	b.is_solid = is_solid
	b.spawn_shot = spawn_shot
	if spawn_shot.is_valid():
		spawn_shot.call(b)
	elif get_parent() != null:
		get_parent().add_child(b)

func _head_attack() -> void:   # 0x82304e80
	match sub:
		0:
			_play(A_HA_IN_B if motion.anchor_index() == 10 else A_HA_IN, false)
			vel = Vector2.ZERO
			sub = 1
		1:
			if jp.finished:
				_play(A_HA_LOOP, true)
				sub = 3
		3:
			if dying or head_done:
				_play(A_HA_OUT, false)
				sub = 4
		4:
			if jp.finished:
				sub = 5
		_:
			_go(S_WAIT)

var _hd := DullahanHead.new(self)   # M10 P4: dullahan_head.gd
func _draw_parts() -> void:
	_hd._draw_parts()
func _flame(at: Vector2, scale: float, v: Vector2, base_angle := 0.0) -> void:
	_hd._flame(at, scale, v, base_angle)
func _flame_follow(dt: float) -> void:
	_hd._flame_follow(dt)
func _fx_parent() -> Node:
	return _hd._fx_parent()
func _hand_point() -> Vector2:
	return _hd._hand_point()
func _head(dt: float) -> void:
	_hd._head(dt)
func _neck_flame() -> void:
	_hd._neck_flame()
func _spin(dt: float) -> void:
	_hd._spin(dt)
func _spit() -> void:
	_hd._spit()
func _steer(goal: Vector2, dt := 1.0 / 60.0) -> void:
	_hd._steer(goal, dt)


# ---- death -------------------------------------------------------------------------------------------------------------------------
func _on_hit_alive() -> void:   # vt+0x84 0x823085d8: a hit wakes it
	awake = true

# V 2026-11-06 (play): only the head takes damage; the armour (the body boxes) is immortal and a hit on it deals 0 damage. The hit
# is reflected without the alive-hit hook. hit_part = index into hurt_boxes() set by the attacker (HitCheck.mark_part): body rects first, then the head box.
# Not read from the exe (which hit box slot takes the damage is the base hit 0x82246df0 with the head's slot +0x1c4): see dula00.md.

#82302190/823028a0: armor and head are independent receiver queries.
var armor_hit_target := RefCounted.new()
func weapon_query_parts(attacks: Array, attack_room := 0, overlaps := Callable()) -> Dictionary:
	var was_touched: bool = touched
	var body := _body_rects()
	var heads := _head_rect()
	var armor := body if was_touched else [_bounds()]
	var armor_index := -1
	for i in armor.size():
		if _weapon_query_sees(armor[i], attack_room) and (overlaps.call(armor[i]) if overlaps.is_valid() else HitCheck.any(attacks, armor[i])):
			armor_index = i if was_touched else body.size() + heads.size()
			break
	var head_index := -1
	for i in heads.size():
		if _weapon_query_sees(heads[i], attack_room) and (overlaps.call(heads[i]) if overlaps.is_valid() else HitCheck.any(attacks, heads[i])):
			head_index = body.size() + i
			break
	return {"armor": armor_index, "head": head_index}

func _weapon_query_sees(shape: Rect2, attack_room: int) -> bool:
	if hit == null or hit.hit2.is_empty(): return true
	# Query room is the region's registration room, not the attack's room.
	# Bounds use skeleton point minus16; body/head use their shape centre.
	var c := shape.get_center()
	var room := hit.room_px(Vector2(int(c.x), int(c.y)))
	if not bool(touched) and shape == _bounds():
		var origin: Vector2 = position
		room = hit.room_px(Vector2(int(origin.x), int(origin.y - 16.0)))
		if room == 0:
			room = hit.room_px(Vector2(int(c.x), int(c.y)))
	return hit.hit_rooms(room).has(attack_room)

func armor_weapon_feedback(attacks: Array, index: int, _flags: int) -> void:
	var shapes := hurt_boxes()
	if index < 0 or index >= shapes.size(): return
	var attack = HitCheck.first(attacks, shapes[index])
	if attack == null: return
	_armor_feedback(HitCheck.contact_point(attack, shapes[index]))

func _armor_feedback(at: Vector2) -> void:
	# 82246df0 reflection branch ->82228d38 mode2: text0, spark5, cue31.
	GuardText.spawn(get_parent(), at)
	FxSprite.spawn(get_parent(), 0x3e, at)
	SePlayer.play(0x31, at)

var hit_part := -1

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var part := hit_part
	hit_part = -1
	var body_count := _body_rects().size()
	var broad_part := body_count + _head_rect().size()
	if not removed and hp > 0.0 and part >= 0 and (part < body_count or part == broad_part):
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

func _on_death() -> void:   # vt+0x58 0x823085f8: the head starts burning; the body dies at its next decision point
	if state == S_DEATH or dying:
		return
	dying = true
	hstate = H_DIE
	sword = false

var _dth := DullahanDeath.new(self)   # M10 P4: dullahan_death.gd
func _death(dt: float) -> void:
	_dth._death(dt)
func _pieces_think(dt: float) -> bool:
	return _dth._pieces_think(dt)


# ---- boxes 0x82307780 --------------------------------------------------------------------------------------------------------------
# A broad rect +-90 around (x, y - 16) (0x40000000) latches +0xf410.
# Bounds40000018 are registered every frame at82307c20, BEFORE the touched
# check82307c40. Touch enables the alternating pts8 contact regions; in the turn
# an asymmetric 52 x 128 turn rect (0x40020019). The head part's frame box: hurt + contact (0x40000009).
# While +0xf3fd: one pts4 quad on joint 17 (0x40020081).
func _touch_test() -> void:
	if touched or target == null:
		return
	#82307780: independent sensor bounds; (x,y-16) is its ROOM point.
	var broad := Rect2(position + Vector2(-90, -60), Vector2(180, 150))
	var player_box: Rect2 = target.body_rect() if target.has_method("body_rect") else Rect2(_tp(), Vector2.ONE)
	if broad.intersects(player_box, true):
		touched = true

func _body_rects() -> Array:
	if jp == null or jp.wx.is_empty() or state == S_GONE or (state == S_DEATH and sub >= 3):
		return []
	if not touched:
		return [] # 82307c40 gates specific body/turn regions, not the bounds.
	if state == S_TURN and turn_spr.spr.visible:
		return [_turn_rect()]
	var out: Array = []
	for i in range(_body_region_phase, jp.sk.points8.size(), 2):
		out.append(_pts_box(jp.sk.points8[i]))
	return out

func _bounds() -> Rect2:   # 0x82307a50..7bf4: joint 16 top, planted-contact bottom
	var contact := anchor_point()
	if contact == Vector2.INF: return Rect2()
	var top := position.y + jp.joint_pos(16).y - 12.0
	var left := position.x - (12.0 if _right() else 24.0)
	return Rect2(left, top, 36.0, contact.y - top)

func _turn_rect() -> Rect2:
	# Filled from the native turn-region constants, independently of sprite extents.
	var floor_point := anchor_point()
	if floor_point == Vector2.INF: floor_point = position
	return Rect2(position.x - (16.0 if _right() else 36.0), floor_point.y - 128.0, 52.0, 128.0)

func _head_rect() -> Array:
	if hstate == H_LOAD or hstate == H_GONE or head.cur < 0:
		return []
	var f = jp.frames[head.cur]
	if f.boxes.is_empty():
		return []
	var b = f.boxes[0]
	var x0 := -float(b.x) - float(b.w) if head_flip else float(b.x)
	return [Rect2(head_pos + Vector2(x0, float(b.y)), Vector2(float(b.w), float(b.h)))]

func sword_rects() -> Array:
	return sword_shapes().map(func(q: HitQuad) -> Rect2: return q.bounds())   # debug/legacy bounds only

func sword_shapes() -> Array:
	if not sword or jp == null:
		return []
	var out: Array = []
	for q in SWORD_QUADS:
		var points := PackedVector2Array()
		for k in q.size():
			points.append(_pts4_point(jp.sk.points4[q[k]]))
		out.append(HitQuad.new(points))
	return out

func boxes() -> Array:
	return hurt_boxes() + sword_rects()

func hurt_boxes() -> Array:
	# Keep the broad guard region after the specific head/body regions in the
	# remake query interface. Exact native overlapping-pair priority is separate.
	return _body_rects() + _head_rect() + [_bounds()]

func contact_boxes() -> Array:   # EnemyBase.contact_damage ignores a dead enemy (hp 0) while the boxes stay up through the death anim
	var out: Array = []
	if touched:
		out = _body_rects()
	return out + _head_rect() + sword_rects()

func contact_shapes() -> Array:
	return (_body_rects() if touched else []) + _head_rect() + sword_shapes()

var _contact_flags := 0x40000009
var _contact_shape: Variant = null
func contact_flags() -> int:
	return _contact_flags

func contact_feedback_shape(_rect: Rect2) -> Variant:
	return _contact_shape

#82307780 appends body/head in their centre rooms and sword in room0.
#823c5098 traverses query room, authored neighbors, then global room0.
func native_contact_region(rect: Rect2, query_origin: Vector2, stage_hit: StageHit, query_from_center := false) -> Dictionary:
	if removed or not visible or hp <= 0.0:
		return {}
	var rooms: Array = []
	if stage_hit != null and not stage_hit.hit2.is_empty():
		# 8244ac10..54: floor player x/y before room lookup. Room0 causes
		# 823c5098 to derive the query room from the body shape centre.
		# Shield8244b558 explicitly registers room0, unlike the body region.
		var room := 0 if query_from_center else stage_hit.room_px(query_origin.floor())
		if room == 0:
			var c := rect.get_center()
			room = stage_hit.room_px(Vector2(int(c.x), int(c.y)))
		rooms = stage_hit.hit_rooms(room)
	var candidates: Array = []
	for shape in (_body_rects() if touched else []):
		candidates.append({"shape": shape, "flags": 0x40020019, "global": false})
	for shape in _head_rect():
		candidates.append({"shape": shape, "flags": 0x40000009, "global": false})
	for shape in sword_shapes():
		candidates.append({"shape": shape, "flags": 0x40020081, "global": true})
	var chosen := {}
	var best := 1000000
	for candidate in candidates:
		if not HitCheck.overlap(candidate.shape, rect):
			continue
		var rank := 0
		if not rooms.is_empty():
			var c: Vector2 = candidate.shape.get_center()
			var room := 0 if candidate.global else stage_hit.room_px(Vector2(int(c.x), int(c.y)))
			rank = rooms.find(room)
			if rank < 0: continue
		if rank < best: # Equal ranks retain registration order, not last match.
			chosen = candidate
			best = rank
	if not chosen.is_empty():
		chosen["rank"] = best
		_contact_flags = int(chosen.flags)
		_contact_shape = chosen.shape
	return chosen

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], _flags := 0x40000009) -> float:
	# Legacy callers without an owner query point retain registration order.
	# The actual PlayerDamage body query supplies feet position and stage data.
	var region := native_contact_region(player_rect, Vector2.ZERO, null)
	if region.is_empty():
		return 0.0
	return CvDamage.enemy_hits_player(float(region.get("power", atk)), _contact_flags, player_def, player_mnd, player_max_hp, p_resist)

# pts8 record as Gergoth's / the Gurkha Master's (docs/JNT2.md)

# pts8 record as Gergoth's / the Gurkha Master's (docs/JNT2.md)
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, jnt_point())

# pts4 record (0x823cf310): u16 angle, distance, joint (INFERRED layout, as pts8 without the size bytes)
func _pts4_point(r: Array) -> Vector2:
	# Attached pts4 decoder 0x823cf310 shares the pts8 centre calculation.
	return jp.attachment_box([r[0], r[1], r[2], 0, 0, r[3], 0, 0], jnt_point()).get_center()

func _reset() -> void:
	for p in _pieces:
		p.n.queue_free()
	_pieces.clear()
	jp.detached.clear()
	jp.visible = true
	jp.ground_anchor = true
	awake = false
	dying = false
	touched = false
	sword = false
	_body_region_phase = 0
	_next_body_region_phase = 0
	snap = true
	atk_set = false
	repeats = 0
	head_alpha = 255.0
	head_done = true
	head_angle = 0.0
	head_relative_angle = 0.0
	head.spr.z_index = 1
	turn_spr.spr.visible = false
	spinning = false
	sounds.clear()
	fx_n = 0
	_ring_n = 0
	_ring_base = 0.0
	_ring_t = 0.0
	position = spawn_pos
	_init_state()

# EnemyAimPoint (AIM-2, aux 0x82301d60): the head point (+0xf45c / +0xf460) while the skeleton exists; before it is loaded the position.
func aim_point() -> Vector2:
	return head_pos if state != S_LOAD or head_pos != Vector2.ZERO else position

# The remake transports host state rather than the original Xbox packets.
# Include the blended pose: an animation id alone cannot reconstruct a transition. Bandwidth (M5/34): the joint arrays (80 B each) are sent only
# when the puppet cannot rebuild them exactly from the skeleton file. [9] previous pose: 0 = from_pose's table values, else [angles, lengths] (a
# retained pose, the first step after a request). [10] current pose: NET_CUR_PREV = the previous pose, NET_CUR_BLEND = the blend at the timer sent
# in [3], else [angles, lengths].
const NET_CUR_PREV := 0
const NET_CUR_BLEND := 1
func net_skeleton() -> Array:
	var prev: Variant = [jp.prev_a, jp.prev_l]
	var cur: Variant = [jp.cur_a, jp.cur_l]
	if prev == jp.pose_values(jp.from_pose): prev = 0
	if jp.cur_a == jp.prev_a and jp.cur_l == jp.prev_l: cur = NET_CUR_PREV
	elif jp.anim >= 0 and cur == jp.blended(): cur = NET_CUR_BLEND
	return jp.net_state() + [prev, cur, jp.from_pose, jp.to_pose]

## Packet guard for the four fields above: pose numbers inside the table, joint arrays of this skeleton's size.
func _pose_ok(v: Variant) -> bool:
	if not (v is Array and v.size() == 2): return false
	for part: Variant in v:
		if not ((part is Array or part is PackedInt32Array) and part.size() == jp.cur_a.size()): return false
	return true

func _net_apply_skeleton(a: Array) -> void:
	if a.size() < 13 or not NetSession.packet_ok(a, 13, [3, 11, 12]): return
	var from := int(a[11]); var to := int(a[12])
	if from < 0 or from >= jp.sk.poses.size() or to < 0 or to >= jp.sk.poses.size(): return
	if not (_pose_ok(a[9]) or NetSession.packet_ok(a, 10, [9])) or not (_pose_ok(a[10]) or NetSession.packet_ok(a, 11, [10])): return
	jp.net_apply(a)
	if jp.anim < 0: return
	jp.from_pose = from; jp.to_pose = to
	jp.timer = float(a[3])
	var prev: Array = a[9] if a[9] is Array else jp.pose_values(from)
	jp.prev_a = PackedInt32Array(prev[0]); jp.prev_l = PackedInt32Array(prev[1])
	var cur: Array
	if a[10] is Array: cur = a[10]
	elif int(a[10]) == NET_CUR_BLEND: cur = jp.blended()
	else: cur = [jp.prev_a, jp.prev_l]
	jp.cur_a = PackedInt32Array(cur[0]); jp.cur_l = PackedInt32Array(cur[1])
	jp._solve()
	motion._show_origin()
	_draw_parts()

const NET_PART := 10
const NET_PIECE := 9

## _draw_parts derives head visibility and turn placement. The turn is always
## P_TURN, forward, non-looping at its setup layer. Omit it while hidden.
## [0] sub gates death contact, hstate gates head drawing/contact, phase picks
## body regions, flip mirrors the head, touched and sword enable hit regions,
## turn selects the turn box and overlay. Head mode, loop and end flags and
## motion pin flags let _puppet_step advance between packets.
## [1] detached head world position, rotation, opacity, skeleton world origin,
## published head frame and layer, head animation and clock, then visible
## turn frame and clock. Frames can lag clocks by one tick. [2..3] planted reference for the
## motion pose. [4] only during breakup, each fragment's frame, local x/y,
## rotation, opacity, visibility, horizontal/vertical flips and draw layer.
func net_extra() -> Array:
	var bits: int = sub | hstate << 8 | _body_region_phase << 16 | int(head_flip) << 17
	bits |= int(touched) << 18 | int(sword) << 19 | int(turn_spr.spr.visible) << 20 | int(head.mode) << 21
	bits |= int(head.loop) << 23 | int(head.done) << 24 | motion.flags << 26
	var pose := PackedFloat32Array([head_pos.x, head_pos.y, head_angle, head_alpha,
		motion.origin.x, motion.origin.y, head.cur, head.spr.z_index, head.anim, head.t])
	if turn_spr.spr.visible:
		bits |= int(turn_spr.done) << 25
		pose.append(turn_spr.cur)
		pose.append(turn_spr.t)
	var extra: Array = [bits, pose, motion.reference.x, motion.reference.y]
	if _pieces.is_empty():
		return extra
	var pieces := PackedFloat32Array()
	for p: Dictionary in _pieces:
		var s: Sprite2D = p.n
		pieces.append_array(PackedFloat32Array([p.frame, s.position.x, s.position.y, s.rotation,
			s.modulate.a, int(s.visible), int(s.flip_h), int(s.flip_v), s.z_index]))
	extra.append(pieces)
	return extra

static func _numbers(v: Variant) -> bool:
	if v is PackedFloat32Array: return true
	return v is Array and NetSession.packet_ok(v, v.size(), range(v.size()))

## Validate binary and JSON snapshots before changing the puppet.
func _extra_ok(a: Array) -> bool:
	if a.size() > 5 or not NetSession.packet_ok(a, 4, [0, 2, 3]):
		return false
	var turning := (int(a[0]) & (1 << 20)) != 0
	if not _numbers(a[1]) or a[1].size() != NET_PART + (2 if turning else 0):
		return false
	if int(a[1][8]) < -1 or int(a[1][8]) >= _opd_anims.size():
		return false
	for i: int in ([6, 10] if turning else [6]):
		if int(a[1][i]) < -1 or int(a[1][i]) >= jp.frames.size():
			return false
	if a.size() == 4:
		return true
	if not _numbers(a[4]) or a[4].size() % NET_PIECE != 0:
		return false
	for i: int in range(0, a[4].size(), NET_PIECE):
		if int(a[4][i]) < 0 or int(a[4][i]) >= jp.frames.size():
			return false
	return true

func net_apply_extra(a: Array) -> void:
	_ensure_init()
	if not _extra_ok(a): return
	var bits := int(a[0])
	sub = bits & 0xff; hstate = bits >> 8 & 0xff
	_body_region_phase = bits >> 16 & 1
	head_flip = (bits & (1 << 17)) != 0
	touched = (bits & (1 << 18)) != 0
	sword = (bits & (1 << 19)) != 0
	turn_spr.spr.visible = (bits & (1 << 20)) != 0
	head.mode = bits >> 21 & 3
	var f := PackedFloat32Array(a[1])
	head_pos = Vector2(f[0], f[1]); head_angle = f[2]; head_alpha = f[3]
	motion.origin = Vector2(f[4], f[5]); motion.reference = Vector2i(int(a[2]), int(a[3]))
	head.cur = int(f[6]); head.spr.z_index = int(f[7])
	head.anim = int(f[8]); head.t = f[9]; head.just_ended = false
	head.loop = (bits & (1 << 23)) != 0
	head.done = (bits & (1 << 24)) != 0
	motion.flags = bits >> 26 & 0xff
	if turn_spr.spr.visible:
		turn_spr.anim = P_TURN; turn_spr.mode = 1; turn_spr.loop = false
		turn_spr.done = (bits & (1 << 25)) != 0
		turn_spr.cur = int(f[10]); turn_spr.t = f[11]; turn_spr.just_ended = false
	var incoming := PackedFloat32Array(a[4]) if a.size() == 5 else PackedFloat32Array()
	var count := incoming.size() / NET_PIECE
	while _pieces.size() > count:
		_pieces.pop_back().n.queue_free()
	while _pieces.size() < count:
		var s := Sprite2D.new()
		s.centered = false; s.material = jp.sprites[0].material
		add_child(s)
		_pieces.append({"n": s, "frame": 0})
	for i in count:
		var data := incoming.slice(i * NET_PIECE, (i + 1) * NET_PIECE)
		var s: Sprite2D = _pieces[i].n
		_pieces[i].frame = int(data[0])
		var frame = jp.frames[int(data[0])]
		s.texture = frame.tex; s.flip_h = data[6] != 0.0; s.flip_v = data[7] != 0.0; s.z_index = int(data[8])
		s.offset = Vector2(-frame.ox - frame.w if s.flip_h else frame.ox, -frame.oy - frame.h if s.flip_v else frame.oy)
		s.position = Vector2(data[1], data[2]); s.rotation = data[3]; s.modulate.a = data[4]; s.visible = data[5] != 0.0
	if count > 0:
		for i in jp.sprites.size(): jp.detached[i] = true; jp.sprites[i].visible = false
	motion._show_origin()
	_draw_parts()

func apply_snapshot(s: Array) -> void:
	_ensure_init()
	super.apply_snapshot(s)
	_draw_parts()

func _puppet_step(dt: float) -> void:
	if jp == null or head.is_empty() or _first: return
	_pshow(head)
	_pshow(turn_spr)
	if _pieces.is_empty(): motion.tick(dt)
	_draw_parts()
	_ptick(head, dt, false)
	if turn_spr.spr.visible: _ptick(turn_spr, dt, false)
