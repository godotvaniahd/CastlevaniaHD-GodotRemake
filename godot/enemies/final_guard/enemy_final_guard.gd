# Final Guard ("final", sprite set final00) per docs/enemies/final.md (vtable 0x821e3fb0, Think 0x8230ee50). A jnt2 walker (j_final, 51 joints, JntPlayer
# with root motion) driven by a state-function pointer (+0xf448) with an enter flag (+0xf44c): init 0x82310ae0 -> room wait 0x82310bf8 -> entrance
# 0x82310d48 (anim 1) -> wait 0x82310e58 (anim 15, frand(1, 2) s) -> the state the picker 0x823133b0 chose: walk forward 0x823110f0 / back 0x823113e8,
# swings 0x82311708 / 0x82311bc8 / 0x82312348 / 0x82312740, the throw 0x82311e40 (two shots), the guard 0x82312bc8 -> wait again. It never turns: the
# facing comes from the set.dat flag (Load 0x8230e730, jnt +0x28). Death 0x82312e70 (anim 11) -> 0x82312fe8 (26 pieces from table 0x821da518).
# Boxes 0x8230f498: the halberd (joint 36, frame 4) as 3 guard squares (0x40000010: a hit there does no damage, hit 0x8230f268) that hurt during the
# swing (0x40020091, +0xf408), the mace (joint 34, frame 16) as 3 contact squares (0x40020021), and body boxes from 9 joint frames (0x40020009, scaled
# 0.6 x 0.8), even / odd pairs per update.
class_name EnemyFinalGuard extends EnemyBase

const S_INIT := 0        # 0x82310ae0
const S_ROOM := 1        # 0x82310bf8: waits for the player in its room
const S_ENTER := 2       # 0x82310d48: anim 1 once
const S_WAIT := 3        # 0x82310e58
const S_FWD := 4         # 0x823110f0 (picker 1)
const S_BACK := 5        # 0x823113e8 (picker 2)
const S_SWING := 6       # 0x82311708 (picker 3)
const S_SWING2 := 7      # 0x82311bc8 (picker 4)
const S_THROW := 8       # 0x82311e40 (picker 5)
const S_THRUST := 9      # 0x82312348 (picker 6)
const S_THRUST2 := 10    # 0x82312740 (picker 7)
const S_GUARD := 11      # 0x82312bc8 (picker 8)
const S_DEATH := 12      # 0x82312e70
const S_PIECES := 13     # 0x82312fe8
const S_GONE := 14

const A_STAND := 0
const A_ENTER := 1
const A_FWD := 2
const A_BACK := 3
const A_THRUST := 4
const A_THRUST2 := 5
const A_SWING := 6
const A_GUARD_UP := 7
const A_GUARD_DOWN := 8
const A_THROW := 9
const A_SWING2 := 10
const A_DEATH := 11
const A_THROW_HOLD := 12
const A_THROW_END := 13
const A_GUARD := 14
const A_IDLE := 15

const PLACE_RAY := 256.0            # driver placement ray 0x8224ecc8
const FLOOR_DX := [0.0, 16.0, -16.0]    # post-think 0x82310530: the 3 anchor feet
const WALL_PROBES := [Vector2(56, 48), Vector2(56, 0), Vector2(56, -48), Vector2(-16, 48), Vector2(-16, 0), Vector2(-24, -48)]   # relative to the skeleton origin, raw x
const NEAR := 112.0                 # 0x821c01e8: picker near band; also the forward / back probe length (0x821f9320)
const FAR := 208.0                  # 0x821da73c
const LEDGE_RAY := 14               # 0x8224e7c0 mode 0xe at the probe end
const WAIT_MIN := 1.0               # 0x82102fdc
const WAIT_MAX := 2.0               # 0x821d8f38
const THROW_HOLD := 3.0             # 0x821be748 (anim 12 loop)
const GUARD_HOLD := 3.0             # 0x821be748 (anim 14 loop)
const THRUST2_PAUSE := 0.7          # 0x82103bc8
const SHOT_DX := 74.0               # 0x821d670c: shots at the foot point + (+-74, 3)
const SHOT_DY := 3.0                # 0x821be748
const SHOT_MUL := 1.25              # 0x821c866c: shot damage = ATK x 1.25
const DUST_V := 30.0                # 0x821bfa84 / 0x821d49a4: footstep dust 2 puffs at (+-30, 0) px/s
const HALBERD_J := 36               # +0xcc[0x24]
const HALBERD_F := 4
const MACE_F := 16                  # joint 34 frame 16 -> 3 squares
const MACE_OFF := [96.0, 72.0, 40.0]    # 0x821da650
const MACE_HALF := [8.0, 12.0, 16.0]    # 0x821da65c
const HALBERD_HALF := 12.0          # 0x821f8a00
const BODY_PAIRS := [[0, 14], [2, 15], [4, 13], [8, 11], [10, 10], [16, 7], [18, 6], [32, 17], [34, 16]]   # 0x821da4d4 (joint, frame)
# 0x821da518: (joint, frame, delay x 0.2 s) for the 26 death pieces
const PIECES := [[50, 0, 3], [48, 0, 3], [46, 0, 3], [44, 0, 3], [42, 0, 3], [40, 0, 3], [38, 0, 3], [22, 2, 5], [26, 1, 3], [24, 3, 4], [36, 4, 3],
	[6, 9, 8], [8, 11, 9], [10, 10, 10], [12, 8, 10], [4, 13, 1], [14, 5, 8], [16, 7, 9], [18, 6, 10], [20, 12, 10], [2, 15, 6], [0, 14, 7],
	[28, 18, 5], [34, 16, 2], [32, 17, 2], [30, 19, 4]]
const PIECE_DELAY := 0.2            # 0x82103d38
const PIECE_G := 400.0              # 0x821f8ea0
const PIECE_BOUNCE := 0.5           # 0x821f88c0
const PIECE_FRICTION := 0.9         # 0x821f9210
const PIECE_STOP := 20.0            # 0x820f8cdc
const PIECE_FADE := 0.5             # 0x82103838
const AFTER_LIFE := 0.1            # 0x821037d8
const AFTER_SCALE0 := 1.0           # 0x82102fdc
const AFTER_EVERY := 0.02           # 0x821c2cb4
const AFTER_WHITE := 0xffffffff
const AFTER_THROW := 0xffff00ff     # the throw's colour (0x82311e40)
const MACE_J := 34
const SE_STEP := 0xa0
const SE_SWING := 0xa1
const SE_SWISH := 0xa2
const SE_DEATH := 0xa3
const SE_THROW := 0xa4
const SE_STRIKE := 0xa5
const SE_HEAVE := 0xa6
const SE_SCATTER := 0xa7
const SE_THRUST := 0x106

var t := 0.0                        # +0xf3fc
var entering := true                # +0xf44c
var next_state := S_WAIT            # +0xf450
var wait_t := 1.0                   # +0xf454
var room := -1                      # +0xf3f8
var attacking := false              # +0xf408: the halberd hurts
var shot_done := false              # +0xf458
var guarding := false               # +0xf45a / +0x221
var parity := 0                     # +0xf40c
var jp: JntPlayer
var on_se: Callable = Callable()
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var sounds: Array = []
var shots := 0
var dusts := 0
var hit_part := -1                  # HitCheck.mark_part: index into hurt_boxes(); the guard squares come first
var _guard_n := 0
var _hurt: Array = []
var _contact: Array = []
var _prev_step := 0
var _stepped := false
var _wrapped := false
var _paused_t := -1.0
var _anchor_prev := -1
var _pieces: Array = []
var trail: AfterimageTrail = null   # +0xf5a0: the frame afterimage object (class 0x821e1a5c), made by the init state 0x823137c0
var trail_j := -1                   # +0xf5a4: the joint it follows

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-6f: exe_pt 0, the position is the anchor ground contact; the probes are offset from it each Think

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.visible = false   # the OPD frames are joint parts; the skeleton draws the body
	jp = JntPlayer.new()
	add_child(jp)
	jp.ground_anchor = true
	jp.use_pivot = true
	jp.load_dir(dir)
	_place_sprite()
	trail = AfterimageTrail.new()   # 0x823137c0: depth jnt - 0.001 (behind the body), layer 3, normal blend
	trail.z_index = jp.z_index + jp.min_draw_z() - 1   # behind every joint
	add_child(trail)
	move_child(trail, 0)
	if not jp.sprites.is_empty():
		trail.material = jp.sprites[0].material

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir

func _dir() -> float:   # jnt +0x28: 1 = right
	return 1.0 if facing > 0 else -1.0

func _se(id: int, at = null) -> void:
	sounds.append(id)
	var p: Vector2 = position if at == null else at
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

func _tp() -> Vector2:   # base +0x60: the target player's body middle
	if target == null or not is_instance_valid(target):
		return position
	return target.target_point() if target.has_method("target_point") else target.position

func _room(p: Vector2) -> int:
	return int(room_at.call(p)) if room_at.is_valid() else 1

func _foot() -> Vector2:   # 0x823cf748: the anchor joint x on the floor line (Godot position = the floor line)
	if jp == null or jp.wx.is_empty():
		return position
	var a := int(jp.sk.poses[jp.from_pose].anchor)
	if a < 0:
		return position
	return Vector2(position.x + jp.joint_pos(a).x, position.y)

func _jpt(j: int) -> Vector2:
	return position + jp.position + jp.joint_pos(j)

# Load 0x8230e730: jnt anim 0 (0x62), the set.dat point (no first-frame drop), the facing from the set.dat flag; first state 0x82310ae0.
func _init_state() -> void:
	state = S_INIT
	entering = true
	jp.play(A_STAND, true)
	exe_terrain.clear()
	_place()

# Driver placement 0x8224ecc8: the 256 px ray; hit: the skeleton origin y = surface - joint 18's y, the ground contact = origin - anchor_off. The first
# base resolve then lifts it (pose 1's anchor sits 12 px below the surface). No floor within the ray: unchanged (the base gravity drops it).
func _place() -> void:
	if hit == null or jp.wy.size() <= 18:
		return
	var p := BodyProbe.exe_place(hit, spawn_pos, PLACE_RAY)
	if p == spawn_pos:
		return
	position = Vector2(p.x, p.y - jp.wy[18] - jp.anchor_off.y)

func _go(s: int) -> void:
	state = s
	t = 0.0
	entering = true

func _anim(i: int, loop: bool) -> void:   # jnt +0x6c / +0x74 (0x62 loop, 0x60 once), pause bit cleared
	jp.play(i, loop, 0, false)   # exe requests +0x78 = 0: blend from current pose
	jp.speed = 1.0
	_prev_step = jp.step
	_stepped = false

func began(n: int) -> bool:   # jnt +0x48 bit 3 with +0x58 == n
	return _stepped and jp.step == n

func _watch() -> void:
	_wrapped = jp.loop and jp.step < _prev_step
	_stepped = jp.step != _prev_step
	_prev_step = jp.step

func _on_death() -> void:   # vt+0x58 0x8230f198
	if state >= S_DEATH:
		return
	attacking = false
	guarding = false
	if trail != null:   # the afterimage object is released
		trail.hide_trail()
	_go(S_DEATH)

# 0x823138b0(joint, frame, colour): the object moves to the jnt point + the joint's sprite point, takes its angle, the frame, the colour and the
# sprite's flip byte, and starts its trail with 0x82233d28(life 0.1, scale0 1.0, interval 0.02) (0x821037d8 / 0x82102fdc / 0x821c2cb4; a no-op
# while it is still recording).
func _after_start(j: int, fr: int, colour: int) -> void:
	if trail == null or j >= jp.sprites.size() or fr >= jp.frames.size():
		return
	trail_j = j
	var s: Sprite2D = jp.sprites[j]
	var f: Dictionary = jp.frames[fr]
	var ox := float(f.ox) - float(f.get("px", 0))
	var oy := float(f.oy) - float(f.get("py", 0))
	var tex: Texture2D = f.tex
	var w := float(f.w)
	var h := float(f.h)
	trail.set_frame_source(tex, Vector2(-ox - w if s.flip_h else ox, -oy - h if s.flip_v else oy), s.flip_h, s.flip_v)
	trail.colour = Color8((colour >> 24) & 0xff, (colour >> 16) & 0xff, (colour >> 8) & 0xff, colour & 0xff)
	_after_follow()
	if not trail.shown:
		trail.start(AFTER_LIFE, AFTER_SCALE0, AFTER_EVERY)

# 0x82313a50: the object follows the joint (point and angle). The draw records a sample every frame at the object's last point.
var _after_pt := Vector2.ZERO
var _after_rot := 0.0
func _after_follow() -> void:
	if trail_j < 0:
		return
	var s: Sprite2D = jp.sprites[trail_j]
	_after_pt = s.global_position
	_after_rot = s.rotation

func _after_stop() -> void:   # +0x54 / +0x55 = 0
	if trail != null:
		trail.stop()

# 0x82313d20 / 0x82313ec0: from (foot x, floor - 2) along side = +-1 (the facing, negated for back): a wall within 112 px (0x8224eaf8) or no
# floor within 14 px below the point 112 px out (0x8224e7c0, a ledge).
func blocked(side: float) -> bool:
	if not is_solid.is_valid():
		return false
	var p := _foot() + Vector2(0, -2)
	for i in range(1, int(NEAR) + 1):
		if is_solid.call(p + Vector2(side * i, 0)):
			return true
	var e := p + Vector2(side * NEAR, 0)
	for k in range(0, LEDGE_RAY + 1):
		if is_solid.call(e + Vector2(0, k)):
			return false
	return true

# 0x823133b0 (offline): room test, then by side and distance (rand = 0x825c08c8: a + r % (b - a)).
func pick() -> int:
	var p := _tp()
	var d := p - position
	if _room(p + Vector2(0, 0)) != room:
		return S_WAIT
	var front := (d.x > 0.0) if facing > 0 else (d.x <= 0.0)   # 0x82313c60
	if not front:
		if blocked(-_dir()):
			return S_THROW
		return S_BACK if (rng.randi() % 1100) % 11 != 0 else S_THROW
	if blocked(_dir()):
		return S_BACK
	var adx := absf(d.x)
	if adx < NEAR:
		var r := (rng.randi() % 3100) % 31
		if r < 10: return S_SWING
		if r < 20: return S_SWING2
		if r < 25: return S_THROW
		if r < 26: return S_THRUST
		if r < 27: return S_THRUST2
		if r < 29: return S_GUARD
		return S_BACK
	if adx >= FAR:
		return S_THROW if (rng.randi() % 1100) % 11 == 0 else S_FWD
	var q := (rng.randi() % 3000) % 30
	if q == 0: return S_SWING
	if q < 2: return S_SWING2
	if q < 7: return S_THROW
	if q < 17: return S_THRUST
	if q < 27: return S_THRUST2
	if q < 28: return S_GUARD
	return S_FWD

func _repick() -> void:   # 0x823133b0 tail: next state stored, back to the wait state
	next_state = pick()
	_go(S_WAIT)

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	if state == S_PIECES:
		_pieces_think(dt)
		_register_probes()
		return
	_watch()
	var enter := entering
	entering = false
	match state:
		S_INIT:   # room id at the jnt point, afterimage made, -> room wait (run now)
			room = _room(position + Vector2(0, -8))
			_go(S_ROOM)
			_think_state(dt, true)
		_:
			_think_state(dt, enter)
	if state < S_PIECES:
		_root_move()
	if trail != null and trail.shown:
		trail.record_frame(_after_pt, _after_rot)
	_register()
	_register_probes()

func _think_state(dt: float, enter: bool) -> void:
	entering = false
	match state:
		S_ROOM:
			if enter:
				_anim(A_STAND, true)
				vel = Vector2.ZERO
			if _room(_tp()) == room:
				_go(S_ENTER)
		S_ENTER:
			if enter:
				_anim(A_ENTER, false)
				vel = Vector2.ZERO
			t += dt
			if jp.finished:
				_go(S_WAIT)
		S_WAIT:
			if enter:
				vel = Vector2.ZERO
				wait_t = rng.randf_range(WAIT_MIN, WAIT_MAX)
				next_state = pick()
			if jp.anim != A_IDLE and (jp.finished or _wrapped):
				_anim(A_IDLE, true)
			t += dt
			if room == 0:   # room id 0: the exe clamps the timer and never leaves
				t = minf(t, wait_t)
				return
			if t > wait_t:
				_go(next_state)
		S_FWD:
			if enter:
				if blocked(_dir()):
					_anim(A_IDLE, true)
					vel = Vector2.ZERO
					_repick()
					return
				_anim(A_FWD, true)
				vel = Vector2(_dir(), 0.0)
			t += dt
			if _wrapped:
				jp.speed = 0.0   # +0x48 |= 1, then the re-pick
				_repick()
				return
			if began(2) or began(9):
				_step_dust()
		S_BACK:
			if enter:
				if blocked(-_dir()):
					_anim(A_IDLE, true)
					vel = Vector2.ZERO
					_repick()
					return
				_anim(A_BACK, false)
				vel = Vector2(-_dir(), 0.0)
			t += dt
			if jp.finished:
				_anim(A_IDLE, true)
				_repick()
				return
			if began(3) or began(10):
				_step_dust()
		S_SWING:
			if enter:
				_anim(A_SWING, false)
				vel = Vector2.ZERO
				_se(SE_SWING)
			t += dt
			if began(3) or began(9):
				_smoke(_jpt(10) + Vector2(0, 10))
				_se(SE_STEP)
			if began(7):
				_se(SE_SWISH)
				_after_start(MACE_J, MACE_F, AFTER_WHITE)
			if jp.step > 6 and jp.step < 11:
				_after_follow()
			if began(11):
				_se(SE_DEATH)
				_se(SE_STEP)
				_after_stop()
			if began(14):
				_se(SE_STEP)
			if jp.finished:
				_go(S_WAIT)
		S_SWING2:
			if enter:
				_anim(A_SWING2, false)
				vel = Vector2.ZERO
			t += dt
			if began(2) or began(12):
				_se(SE_STEP)
			if began(6):
				_se(SE_HEAVE)
			if jp.finished:
				_go(S_WAIT)
		S_THROW:
			if enter:
				_anim(A_THROW, false)
				shot_done = false
				_after_start(MACE_J, MACE_F, AFTER_THROW)
				_se(SE_SWING)
			t += dt
			match jp.anim:
				A_THROW:
					if not shot_done and jp.step > 7:
						shot_done = true
						_shots()
					if began(8):
						_smoke(_jpt(10) + Vector2(0, 10))
					if began(2):
						_se(SE_STEP)
					elif began(6):
						_se(SE_HEAVE)
					elif began(8):
						_se(SE_THROW)
					_after_follow()
					if jp.finished:
						_after_stop()
						_anim(A_THROW_HOLD, true)
						t = 0.0
				A_THROW_HOLD:
					if t > THROW_HOLD:
						_anim(A_THROW_END, false)
						t = 0.0
				A_THROW_END:
					if began(7):
						_se(SE_STEP)
					if jp.finished:
						_go(S_WAIT)
		S_THRUST, S_THRUST2:
			if enter:
				_anim(A_THRUST if state == S_THRUST else A_THRUST2, false)
				vel = Vector2.ZERO
				_paused_t = -1.0
			if state == S_THRUST:
				t += dt
			if began(6):   # 0x82312348 / 0x82312740: afterimage on the halberd from step 6, followed to step 8, off at step 9
				_after_start(HALBERD_J, HALBERD_F, AFTER_WHITE)
			elif jp.step >= 6 and jp.step <= 8:
				_after_follow()
			elif began(9):
				_after_stop()
			if began(3) or began(15):
				_se(SE_STEP)
			elif began(7):
				attacking = true
				_se(SE_THRUST)
				_se(SE_HEAVE)
			elif began(9):
				_se(SE_STRIKE)
				attacking = false
			if state == S_THRUST2:   # 0x82312740: the anim pauses at step 6 for 0.7 s
				if _paused_t < 0.0:
					if began(6):
						jp.speed = 0.0
						_paused_t = 0.0
						t = 0.0
				elif jp.speed == 0.0:
					if t < THRUST2_PAUSE:
						t += dt
					else:
						jp.speed = 1.0
			if jp.finished:
				attacking = false
				_go(S_WAIT)
		S_GUARD:
			if enter:
				_anim(A_GUARD_UP, false)
			t += dt
			match jp.anim:
				A_GUARD_UP:
					if began(2):
						_se(SE_STRIKE)
					if jp.finished:
						_anim(A_GUARD, true)
						guarding = true
						t = 0.0
				A_GUARD:
					if t > GUARD_HOLD:
						_anim(A_GUARD_DOWN, false)
						guarding = false
						t = 0.0
				A_GUARD_DOWN:
					if began(2):
						_se(SE_STEP)
					if jp.finished:
						_go(S_WAIT)
		S_DEATH:
			if enter:
				_anim(A_DEATH, false)
				vel = Vector2.ZERO
			if began(2):
				_se(SE_DEATH)
			t += dt
			if jp.finished:
				jp.speed = 0.0
				_go(S_PIECES)
				_start_pieces()

# 0x82314140: footstep dust at the anchor foot = two p_com00 smokes (0x8222dd18 {start scale 0.8, end 0.5, life 1.0, colour 0xffffff80, rise 0})
# sliding (+30, 0) and (-30, 0) px/s, plus SE 0xa0.
func _step_dust() -> void:
	_se(SE_STEP)
	dusts += 1
	if get_parent() == null:
		return
	for vx in [DUST_V, -DUST_V]:
		var s := FxSprite.smoke(get_parent(), _foot(), 1.0, 0.8, 0.5, 0.0)
		if s != null:
			s.vel = Vector2(vx, 0.0)

# 0x82314060: one p_com00 smoke {1.0, 1.5, 2.5, 0xffffff80, rise 20, type 2} (the Dullahan's piece smoke block: life 2.5, scale 1.0 -> 1.5).
func _smoke(at: Vector2) -> void:
	dusts += 1
	if get_parent() != null:
		FxSprite.smoke(get_parent(), at, 2.5, 1.0, 1.5, 20.0)

# Aux 0x8230ea20 (+0xf459): two flame pillars 0x824c99b0 at the foot point + (+-74 by the facing, 3): type 0 (runs left) and type 2 (runs right),
# damage = ATK x 1.25 (FinalGuardShot).
func _shots() -> void:
	var at := _foot() + Vector2(_dir() * SHOT_DX, SHOT_DY)
	for k in [0, 2]:
		var s := FinalGuardShot.make(at, k, atk * SHOT_MUL)
		s.is_solid = is_solid
		s.spawn_shot = spawn_shot
		s.on_se = on_se
		shots += 1
		if spawn_shot.is_valid():
			spawn_shot.call(s)
		elif get_parent() != null:
			get_parent().add_child(s)

# Root motion (0x823d0e48) taken into the object unless the anchor joint changed (Think 0x8230ee50, +0xf404).
func _root_move() -> void:
	var rm := jp.take_root_dx()
	var a := int(jp.sk.poses[jp.from_pose].anchor)
	var same := _anchor_prev == -1 or a == _anchor_prev
	_anchor_prev = a
	if rm == 0.0 or not same:
		return
	position.x += rm

# Post-think 0x82310530 (end of every Think): clear, 3 feet at the anchor joint x (int) + {0, 16, -16}, one px above the anchor contact (relative to the
# position = the contact), then 6 walls while moving (raw x; the base step mirrors them (x + 1) * s). The base step answers: landing, push-out, gravity.
func _register_probes() -> void:
	if jp.wx.is_empty():
		return
	var pose: Dictionary = jp.sk.poses[jp.from_pose]
	var a := int(pose.anchor)
	if a < 0:
		return
	exe_terrain.clear()
	var jpos := jp.joint_pos(a)
	var ax := float(int(position.x + jpos.x) - int(position.x))
	var ay := float(int(position.y + jpos.y + float(pose.anchorY) * jp.body_scale) - 1 - int(position.y))
	for dx in FLOOR_DX:
		exe_terrain.add_foot(Vector2(ax + dx, ay))
	if absf(vel.x) > 1e-5:
		for w in WALL_PROBES:
			exe_terrain.add_wall(Vector2(w.x, w.y + jp.anchor_off.y))

# ---- boxes (0x8230f498) ---------------------------------------------------------------------------------------------------------------------------
func _frame_of(j: int) -> int:   # the frame the joint shows now (0x8225b9f0): the from-pose override, else the joint frame
	var fr := int(jp.sk.poses[jp.from_pose].joints[j].frame)
	return fr if fr >= 0 else int(jp.sk.joints[j].frame)

func _box(fr: int) -> Rect2:   # 0x823d34e0: the frame's box relative to its pivot
	var f: Dictionary = jp.frames[fr]
	var b: Array = f.get("boxes", [])
	if b.is_empty():
		return Rect2()
	return Rect2(float(b[0].x) - float(f.get("px", 0)), float(b[0].y) - float(f.get("py", 0)), float(b[0].w), float(b[0].h))

# Halberd (listing 0x8230f540..0x8230fadc): the frame-4 box (0x823d34e0: pivot subtracted, the sprite's flip applied) as ints x0 / x1, y0 + 3 / y1 - 3
# (0x821be748). A = (x0, y0 + 3) turned by the sprite angle (sin 0x822d2870), B_y = the y of (x1, y1 - 3) turned; dy = (B_y - A_y) / 3 x 0.5
# (0x828f6a94, 0x82103838), dx = -dy / cos x sin (the step runs along the joint's own y axis). Square k (t = 2k + 1, 0x821d8f38 / 0x82102fdc):
# corner x = A_x + (+2 facing right, else -2; 0x821d8f38 / 0x821c7a88) + t dx, centre y = A_y + t dy; region x [corner, corner + 2 x 12] (0x821f8a00
# added, taken off, added again), y [centre - dy, centre + dy]; plus the jnt point and the sprite point.
func _halberd(j: int) -> Array:
	var b := _box(HALBERD_F)
	var out: Array = []
	if b.size == Vector2.ZERO:
		return out
	var s: Sprite2D = jp.sprites[j]
	var x0 := b.position.x
	var x1 := b.end.x
	var y0 := b.position.y
	var y1 := b.end.y
	if s.flip_h:
		x0 = -b.end.x
		x1 = -b.position.x
	if s.flip_v:
		y0 = -b.end.y
		y1 = -b.position.y
	y0 = float(int(y0 + 3.0))
	y1 = float(int(y1 - 3.0))
	var sn := sin(s.rotation)
	var cs := cos(s.rotation)
	if absf(cs) < 0.000001:   # the exe divides by cos (an endless step); no region a test could meet
		return out
	var ax := x0 * cs - y0 * sn
	var ay := x0 * sn + y0 * cs
	var by := x1 * sn + y1 * cs
	var dy := (by - ay) / 3.0 * 0.5
	var dx := -(dy / cs) * sn
	var shift := 2.0 if _dir() > 0.0 else -2.0
	var o := position + jp.position + s.position
	for k in 3:
		var t := 2.0 * k + 1.0
		var cx := ax + shift + t * dx
		var cy := ay + t * dy
		out.append(Rect2(o + Vector2(cx, cy - dy), Vector2(HALBERD_HALF * 2.0, 2.0 * dy)).abs())
	return out

# Mace (listing 0x8230fdb4..0x8230ffb4): frame 16: centre = the object point + the sprite point + off x (sin, -cos) of the sprite angle, off 96 / 72
# / 40, half 8 / 12 / 16 (symmetric about the centre).
func _mace(j: int) -> Array:
	var out: Array = []
	var s: Sprite2D = jp.sprites[j]
	var p := position + jp.position + s.position
	var dirv := Vector2(sin(s.rotation), -cos(s.rotation))
	for k in 3:
		var c: Vector2 = p + dirv * float(MACE_OFF[k])
		var h: float = MACE_HALF[k]
		out.append(Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0))
	return out

func _body(j: int, fr: int) -> Rect2:   # the frame box scaled x 0.6 / y 0.8 (0x821c5144 / 0x821c497c) about the joint point, mirrored with the joint
	var b := _box(fr)
	var x0 := b.position.x * 0.6
	var x1 := b.end.x * 0.6
	if jp.sprites[j].flip_h:
		var tmp := x0
		x0 = -x1
		x1 = -tmp
	var p := _jpt(j)
	return Rect2(p.x + x0, p.y + b.position.y * 0.8, x1 - x0, (b.end.y - b.position.y) * 0.8)

func _register() -> void:
	_hurt = []
	_contact = []
	_guard_n = 0
	if state >= S_DEATH or jp == null or jp.wx.is_empty():
		return
	var guard: Array = _halberd(HALBERD_J)
	var i := parity
	var bodies: Array = []
	while i < BODY_PAIRS.size():
		var j: int = BODY_PAIRS[i][0]
		var fr: int = BODY_PAIRS[i][1]
		if _frame_of(j) == fr:
			if fr == HALBERD_F:
				guard.append_array(_halberd(j))
			elif fr == MACE_F:
				_contact.append_array(_mace(j))
			else:
				bodies.append(_body(j, fr))
		i += 2
	parity ^= 1
	if attacking:   # 0x40020091: the swing hurts, still a guard region
		_contact.append_array(guard)
	_guard_n = guard.size()
	_hurt.append_array(guard)
	_hurt.append_array(bodies)
	_contact.append_array(bodies)

func hurt_boxes() -> Array:
	return _hurt

func contact_boxes() -> Array:
	return _contact

func guard_boxes() -> Array:
	return _hurt.slice(0, _guard_n)

# Hit 0x8230f268: a hit on a guard region (flag 0x10: the halberd squares) never reaches the base hit (no damage); the 7-slot attacker list only marks
# the attacker's hit as blocked. Else the base hit.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var part := hit_part
	hit_part = -1
	if part >= 0 and part < _guard_n:
		return 0.0
	if guarding and not removed and hp > 0.0:   # the guard pose: +0x221 (0x82312bc8), the whole body refuses
		_armor_feedback(_refused_hit_point())
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

# vt+0x84 0x8230f358 (PS3 Final::ShanoaTalk): once, at <= 50 % HP, when the attacker is Shanoa (character id 6) and (rand >> 3) % 16 == 0:
# Player::PlayVoice(0x46) on her (cue VX_SHA_ETC1).
var _shanoa_talked := false

func _on_hit_alive() -> void:
	if _shanoa_talked or hp > max_hp * 0.5:
		return
	var who := hit_attacker
	if who == null or not is_instance_valid(who) or not "def" in who or SePlayer._key(who.def) != "Shanoa":
		return
	if (randi() >> 3) % 16 != 0:
		return
	_shanoa_talked = true
	SePlayer.voice(0x46, who.position, who)

# ---- death pieces (0x82312fe8 / 0x823142c8 / 0x823145d0) ------------------------------------------------------------------------------------------
# Piece spin sign (0x823142c8): table 0x821df6e8 = (1, -1) indexed by (sprite angle +0x38 < 0); the piece then adds spin x dt to +0x38. The exe angle
# is -(Godot rotation) (jnt draw 0x823d01a0 stores -0x822aa6e0(u16), FACTS "Sprite angle handedness") and lies in (-pi, pi]; Godot's rotation is not
# wrapped. So in Godot: wrap to (-pi, pi], then rotation grows by +|spin| when it is > 0 and by -|spin| when it is <= 0.
static func spin_sign(rot: float) -> float:
	var r := PI - fposmod(PI - rot, TAU)   # (-pi, pi]
	return 1.0 if r > 0.0 else -1.0


func _start_pieces() -> void:
	vel = Vector2.ZERO
	_se(SE_SCATTER)
	for e in PIECES:
		var j: int = e[0]
		if j >= jp.sprites.size():
			continue
		var s: Sprite2D = jp.sprites[j]
		jp.detached[j] = true
		var b := _box(int(e[1]))
		var spin := rng.randf_range(PI / 6.0 - PI / 12.0, PI / 6.0 + PI / 12.0) * spin_sign(s.rotation)
		var bottom := 0.0   # +0x24: the lowest rotated corner of the piece's frame box
		for c in [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]:
			bottom = maxf(bottom, c.rotated(s.rotation).y)
		_pieces.append({"s": s, "v": Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(-30.0, -10.0)), "spin": spin,
			"delay": float(e[2]) * PIECE_DELAY, "t": 0.0, "go": false, "landed": false, "lt": 0.0, "done": false, "bottom": bottom})
	for j in jp.sprites.size():
		jp.detached[j] = true

func _pieces_think(dt: float) -> void:
	var alive := false
	for p in _pieces:
		if p.done:
			continue
		alive = true
		var s: Sprite2D = p.s
		p.t += dt
		if not p.go:
			if p.t <= p.delay:
				continue
			p.go = true
			p.t = 0.0
		if not p.get("stopped", false):   # stopped: velocity, acceleration and spin zeroed
			p.v += Vector2(0.0, PIECE_G) * dt
			s.position += p.v * dt
			s.rotation += p.spin * dt
		if not p.get("stopped", false) and is_solid.is_valid() and is_solid.call(position + jp.position + s.position + Vector2(0, p.bottom)):
			if not p.landed:
				_smoke(position + jp.position + s.position)
				p.landed = true
				p.lt = 0.0
			p.v = Vector2(p.v.x * PIECE_FRICTION, -p.v.y * PIECE_BOUNCE)
			if absf(p.v.y) < PIECE_STOP:
				p.v = Vector2.ZERO
				p.spin = 0.0
				p["stopped"] = true
		if p.landed:
			p.lt += dt
			if p.lt >= PIECE_FADE:
				p.done = true
				s.visible = false
			else:
				s.modulate.a = clampf(1.0 - p.lt * 2.0, 0.0, 1.0)
	if not alive:
		_pieces.clear()
		state = S_GONE
		removed = true
		visible = false

func _reset() -> void:
	_pieces.clear()
	jp.detached.clear()
	for s in jp.sprites:
		s.modulate.a = 1.0
	position = spawn_pos
	visible = true
	attacking = false
	guarding = false
	_anchor_prev = -1
	_first = true
	_init_state()

# EnemyAimPoint (AIM-4): the exe position P = the skeleton origin (position + anchor_off; the Godot position is the ground contact).
func aim_point() -> Vector2:
	return position + (jp.anchor_off if jp != null else Vector2.ZERO)
