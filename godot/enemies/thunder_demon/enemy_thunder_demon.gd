# Thunder Demon ("thdm", sprite set thdm00) per docs/enemies/thdm.md (vtable 0x821e5238, Think 0x8235f9f0, Aux vt+0x6c 0x8235f470).
# The same class shape as the Fire Demon (frdm.md) with its own values: the body is the jnt2 skeleton j_thdm.jnt2 (jnt object 0x823cecc0 at +0xf3a8,
# JntPlayer) at position + (0, -40) + wing bob, the wings are the OPD body part +0x108 (anim 0 "wings") 5 px above it, the husk is frame 30 (part +0xf8).
# The state is a function pointer (+0xf430) with an enter flag (+0xf434): a transition sets the pointer, the flag and the timer; the entry runs on the
# state's next call (the next Think). Velocity: Think zeroes the acceleration, the state rebuilds it (spring 0x823604a8 or a brake), v += a dt,
# |v| capped at +0xf3cc. No tile collision. Shots: Charlotte's Thunderbolt (ThunderDemonBolt), lightning arcs (ThunderDemonArc, 0x82362b28).
# Stage hooks: spawn_shot(node) for the bolt, room_at for the notice room test, hit for the eye line.
class_name EnemyThunderDemon extends EnemyBase

const S_SETUP := 0      # 0x82360638
const S_IDLE := 1       # 0x823608f0 visible idle
const S_HIDDEN := 2     # 0x82360a50 hidden idle (param != 0)
const S_WAKE := 3       # LAB_823607e8 (listing): 1 s, then appear or hover
const S_APPEAR := 4     # 0x82360b58: fade in 2 s with arcs
const S_HOVER := 5      # 0x82360df8
const S_RISE := 6       # 0x82361098: fly over the player
const S_BRAKE := 7      # 0x823613d8
const S_WINDUP := 8     # 0x82361510: back off 1 s
const S_KICK := 9       # 0x82361770: dive at the stored point
const S_APPROACH := 10  # 0x82361a60: line up beside the player, the bolt is made
const S_AIM := 11       # 0x82361d00
const S_HOLD := 12      # 0x82361e60
const S_SHOOT := 13     # 0x82361fc0: bolt released
const S_RECOVER := 14   # 0x82362148
const S_DEATH := 15     # 0x823622a0
const S_HUSK := 16      # 0x82362420
const S_GONE := 17

const BODY := Vector2(0, -40)        # 0x82921310 (static init 0x827e3718: lanes (0x821f8ad0 = 0, 0x821f8e80 = -40), as frdm / sedm)
const WING := Vector2(0, -5)         # 0x82921300 / 0x82921308 (0, -5): wing part and husk above the body point
const NOTICE := 150.0                # 0x821c4468: 0x823629e8 box +-150
const WAKE_T := 1.0                  # 0x82102fdc (minus the net latency +0xf3fc, 0 offline)
const APPEAR_T := 2.0                # 0x821d8f38
const HOVER_WAIT := 3.0              # +0xf3d0 = 0x821be748; Hard 1.5 (0x821c67c8), load 0x8235ed88
const HOVER_NEAR := 30.0             # 0x821bfa84
const RISE_NEAR := 40.0              # 0x821d8f34
const BRAKE_SLOW := 10.0             # 0x82103b00
const KICK_SLOW := 40.0              # 0x821d8f34
const APPROACH_NEAR := 15.0          # 0x821c4528 (length of goal - body)
const VMAX := 300.0                  # 0x821d9470 (hover, rise, approach)
const VMAX_WINDUP := 100.0           # 0x8292131c = 0x828f7194 (static init 0x827e3778)
const WINDUP_ACC := -100.0           # 0x82921318 = -0x828f7194 (static init 0x827e3760)
const VMAX_KICK := 600.0             # 0x821c6d4c
const KICK_ACC := 1000.0             # 0x821f8ff0 (listing 0x823618dc; the decompile reads 0x821f8fe8 = -45, a lost lane)
const HOVER_SPRING := Vector2(6.0, 3.0)      # 0x823604a8(6, 3): 0x821bd5bc, 0x821be748
const RISE_SPRING := Vector2(3.0, 1.5)       # 0x821be748, 0x821c67c8
const APPROACH_SPRING := Vector2(6.0, 3.0)   # 0x821bd5bc, 0x821be748
const BRAKE_K := -5.0                # 0x823613d8: a = v x -5 (0x821f9130)
const KICK_BRAKE := -3.0             # 0x821f91d0
const SHOT_K := -6.0                 # aim / hold / shoot / recover: a = v x -6 (0x821f9360)
const AIM_T := 0.4                   # 0x821c06c4
const HOLD_T := 0.1                  # 0x821037d8 (tested before the timer step)
const SHOOT_T := 0.3                 # 0x821c1240
const RECOVER_T := 1.0               # 0x82102fdc
const BOB := 3.0                     # 0x821be748: y = (1 - sin(phase)) x 3
const BOB_PHASE := TAU / 12.0        # 0x82921320 = 2 pi x 0.0833333 (static init 0x827e3790)
const FLAP_AT := 0.33                # 0x821d85d4: SE 0xd0 once per wing cycle
const FIRE_AT := 4.0                 # 0x821c070c: the bolt at the body point + (dir x 4, 0)
const DEATH_T := 1.5                 # 0x821c67c8
const HUSK_T := 3.0                  # 0x821be748
const HUSK_ARC_T := 1.0              # 0x82102fdc: arcs during the husk's first second
const DETECT := 50.0                 # 0x821f8b40: rect 0x40000000 +-50 around the jnt point
const RECT := Rect2(-16, -26, 32, 65)   # 0x821f89f0 = 16, 0x821f9050 = 26, 0x821f98b0 = 39: body rect 0x40000008
const ARC_DT := 0.04                 # 0x821d5368: one arc per 0.04 s (appear, death, husk)
const ARC_R := 40.0                  # 0x821d833c / 0x821d8f34: each end at the body point + (frand(-40, 40), frand(-40, 40))
const SE_WING := 0xd0                # SE_EN_DEMON_WING
const SE_KICK := 0xd1                # SE_EN_DEMON_KICK
const SE_DEATH := 0xd4
const SE_APPEAR := 0xd5
# The 15 drawn joints of table 0x821d84a0 {0, 1, 2, 4, .., 26} carry the appear alpha (= the whole draw list).

var param := 0
var hidden_start := false            # +0xf3a4 = param low byte != 0 (0x82360488)
var t := 0.0                         # +0xf3bc state timer
var entering := true                 # +0xf434 enter flag
var acc := Vector2.ZERO              # +0xf3c4
var vmax := VMAX                     # +0xf3cc
var appeared := false                # +0xf3e8: written only by the ctor (0) and the net sync; 0 offline
var touched := false                 # +0xf3e9: recomputed every update (0x82360348)
var lock: Node2D = null              # +0xf3e0 target handle: the base target while idle, kept once awake
var off := Vector2.ZERO              # hover / rise / approach offsets (+0xf438.., +0xf440.., +0xf450..)
var kick_at := Vector2.ZERO          # +0xf448
var bob := 0.0                       # +0xf3d8
var wing_t := 0.0                    # +0xf3dc: wing anim time (0 from the ctor: the load makes no random phase, unlike frdm)
var _flapped := false                # +0xf465
var arc_acc := 0.0                   # +0xf460
var bolt_held := false               # +0xf458 handle of the held bolt (+0xf45c made it, +0xf45d releases it)
var parity := 0                      # +0xf3e4: pts8 boxes, even / odd half per update
var _regs: Array = []
var _reg_hurt: Array = []
var _reg_contact: Array = []
var _detect := Rect2()               # +0xf3ec, empty when not registered
var shots := 0
var arcs := 0
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var sounds: Array = []
var jp: JntPlayer
var husk := FireDemonHusk.new()      # +0xf8[0]: OPD frame 30 (0x82242c88(this, 0x1e)); drawn by the shared draw 0x8231d0e8 in husk mode

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	z_index = DrawOrder.FRONT - 1   # 0x82360638: joint model +0x38 = 5 and wings vt+0xb0(5) = render layer 5, in front of the players; depth id x 0.001 = behind the rest of that layer
	jp = JntPlayer.new()
	add_child(jp)
	jp.load_dir(dir)
	jp.use_pivot = true   # 0x823d01a0 -> 0x823d2648: each joint frame's pivot on its joint point (frdm.md "Draw")
	jp.position = BODY
	spr.z_index = jp.z_index + jp.min_draw_z() - 1   # wings: depth jnt - 0.001, behind every joint
	husk.setup(sf.get_meta("frames")[30] if sf.has_meta("frames") else {}, dir, spr.material)
	husk.visible = false
	add_child(husk)

func _place_sprite() -> void:
	origin_shift = BODY + WING + Vector2(0, bob)   # wings: OPD frames 15..26 with pivot (0, 0)
	super._place_sprite()
	if jp != null:
		jp.flip = facing > 0   # 0x8234eeb8: dir >= 0 sets the part flip and the jnt flip bit; the art faces left
		jp.position = jnt_point() - position
		husk.flip = facing > 0

func _dir() -> float:
	return 1.0 if facing > 0 else -1.0

func body() -> Vector2:   # position + 0x82921310: the steering, notice, shot and arc point (no bob)
	return position + BODY

func jnt_point() -> Vector2:   # Think: jnt +0x18 = int(body + bob + 0.5) (0x821f88c0 = 0.5); the jnt and its boxes sit there
	var p := body() + Vector2(0, bob)
	return Vector2(int(p.x + 0.5), int(p.y + 0.5))

func _tp() -> Vector2:   # 0x823627f0 -> 0x82448730: the locked player's body centre ((0, 0) without one)
	if lock == null or not is_instance_valid(lock):
		return Vector2.ZERO
	if lock.has_method("target_point"):
		return lock.target_point()
	return lock.position + Vector2(0, -20.5)

func _se(id: int) -> void:
	sounds.append(id)
	SePlayer.play(id, position + BODY + WING + Vector2(0, bob))   # 0x822400e0(this, 0): part 0 = the wing part

func _face() -> void:   # 0x8234ee40: by the sign of the player offset (0 counts as right)
	facing = -1 if _tp().x - body().x < 0.0 else 1

func _init_state() -> void:   # Init 0x8235eff8 + param 0x82360488 + load 0x8235ed88
	hidden_start = (param & 0xff) != 0
	vmax = VMAX
	wing_t = 0.0
	_wings(0, wing_t)
	if hidden_start:
		spr.visible = false
		jp.visible = false
	lock = target
	_place_sprite()
	_go(S_SETUP)

func _go(s: int) -> void:   # pointer + timer + enter flag; the entry runs on the next state call
	state = s
	t = 0.0
	entering = true

# Wing part (body part +0x108[0]): 0x8225cec0(time, part, anim, 1, 0, 1) restarts an anim at a time
func _wings(anim: int, at: float) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, true)
	spr.play(n)
	var ticks := fmod(at * 60.0, _anim_ticks(n))
	for i in sf.get_frame_count(n):
		var d := sf.get_frame_duration(n, i)
		if ticks < d:
			spr.set_frame_and_progress(i, ticks / d)
			break
		ticks -= d
	_place_sprite()

func _anim_ticks(n: String) -> float:
	var total := 0.0
	for i in sf.get_frame_count(n):
		total += sf.get_frame_duration(n, i)
	return maxf(total, 1.0)

func _wing_len() -> float:   # 0x823d3460(anim 0): 12 frames x 5 ticks = 1 s
	return _anim_ticks("a000") / 60.0

func _wing_time() -> float:   # the wing anim's time in seconds (anim +0x68)
	var a := spr.animation
	var n := 0.0
	for i in spr.frame:
		n += sf.get_frame_duration(a, i)
	if spr.frame < sf.get_frame_count(a):
		n += spr.frame_progress * sf.get_frame_duration(a, spr.frame)
	return n / 60.0

func _set_alpha(a: float) -> void:   # 0x82360b58: the 15 drawn joints of 0x821d84a0 and the wing part (vt+0x8c), colour 0xffffffAA
	jp.modulate.a = a
	spr.modulate.a = a

# 0x823604a8(gain, damp, point): a += (point - body) gain, then a -= v damp
func _steer(gain: float, damp: float, point: Vector2) -> void:
	acc += (point - body()) * gain - vel * damp

# 0x823629e8: the player inside +-150 of the body point (exclusive), and the same room (0x82362910: room id at the body = at the player point)
# or a clear line from the eye point +0xf37c (= the body point, Aux 0x8235f470) to the player point (0x823c37d0 mode 3)
func _notices() -> bool:
	if lock == null or not is_instance_valid(lock):
		return false
	var p := _tp()
	var d := p - body()
	if absf(d.x) >= NOTICE or absf(d.y) >= NOTICE:
		return false
	if room_at.is_valid() and room_at.call(body()) == room_at.call(p):
		return true
	if not room_at.is_valid():
		return true
	if hit != null:
		var e := body()
		return hit.ray_cast(Vector2(int(e.x), int(e.y)), Vector2(int(p.x), int(p.y)), 3, true) == Vector2.INF
	return false

# 0x823626b0 (most states): wing bob from the wing anim time and the flap sound once per cycle when the time passes 0.33 s
func _flap() -> void:
	wing_t = _wing_time()
	bob = (1.0 - sin(wing_t / _wing_len() * TAU + BOB_PHASE + PI / 2.0)) * BOB
	if wing_t >= FLAP_AT:
		if not _flapped:
			_se(SE_WING)
			_flapped = true
	else:
		_flapped = false

func _alive(n) -> bool:   # untyped: a freed node must not fail the argument check
	return is_instance_valid(n)

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	acc = Vector2.ZERO
	# lost target (0x8245cd58(+0xf3e0) == 0) outside setup / idle / hidden / appear and not dying -> visible idle, v 0
	if state != S_SETUP and state != S_IDLE and state != S_HIDDEN and state != S_APPEAR and state < S_DEATH and not _alive(lock):
		state = S_IDLE
		entering = true
		t = 0.0
		vel = Vector2.ZERO
	_place_sprite()   # the jnt and the wing part at the body point + the last bob
	_touch_test()
	_state(dt)
	# Think tail: v += a dt, |v| <= +0xf3cc
	vel += acc * dt
	if vel.length() > vmax:
		vel = vel.normalized() * vmax
	_register()

func _state(dt: float) -> void:
	var enter := entering
	entering = false
	match state:
		S_SETUP:   # 0x82360638: jnt / wings layer 5, room id stored; idle or hidden idle, run at once
			state = S_HIDDEN if hidden_start else S_IDLE
			t = 0.0
			entering = true
			_state(dt)
		S_IDLE:
			if enter:
				jp.blend(0, true)
				jp.visible = true
				spr.visible = true
			lock = target   # +0xf3e0 = +0x2c
			if _notices():
				_go(S_WAKE)
			_flap()
		S_HIDDEN:
			lock = target
			if _notices():
				_go(S_WAKE)
		S_WAKE:   # LAB_823607e8 (listing): the test comes before the timer step; appear only when hidden and +0xf3e8 clear
			if t >= WAKE_T:
				_go(S_APPEAR if not appeared and hidden_start else S_HOVER)
			else:
				t += dt
			if appeared or not hidden_start:
				_flap()
		S_APPEAR:
			if enter:
				jp.blend(0, true)
				_se(SE_APPEAR)
				jp.visible = true
				spr.visible = true
				arc_acc = 0.0
			_arcs(dt)
			if t >= APPEAR_T:
				_set_alpha(1.0)
				_go(S_HOVER)
			else:
				t += dt
				_set_alpha(float(int(t * 0.5 * 255.0)) / 255.0)   # 0x82103838 = 0.5, 0x821ddf30 = 255
			_flap()
		S_HOVER:
			if enter:
				jp.blend(0, true)
				_wings(0, wing_t)
				vmax = VMAX
				_face()
				var ox := rng.randf_range(55.0, 85.0)    # 0x821c62b0, 0x821dfa18
				off = Vector2(-_dir() * ox, rng.randf_range(-85.0, -55.0))   # 0x821dfa04, 0x821be96c: own side, above
			t += dt
			_face()
			var p := _tp() + off
			_steer(HOVER_SPRING.x, HOVER_SPRING.y, p)
			if t > (1.5 if hard else HOVER_WAIT) and (p - body()).length() < HOVER_NEAR:
				_pick()
			_flap()
		S_RISE:
			if enter:
				if (rng.randi() & 8) == 0:   # 0x825c09a8 (per-object RNG) vt+0x10 bit 3 clear: no rise, straight to the brake
					_go(S_BRAKE)
					return
				jp.blend(1, true)
				vmax = VMAX
				vel.y = -100.0   # 0x821d8780
				var ox := rng.randf_range(55.0, 85.0)
				off = Vector2(_dir() * ox, rng.randf_range(-115.0, -85.0))   # 0x821dffe4, 0x821dfa04: beyond the player, higher
			t += dt
			_face()
			var p := _tp() + off
			_steer(RISE_SPRING.x, RISE_SPRING.y, p)
			if (p - body()).length() < RISE_NEAR:
				_go(S_BRAKE)
			_flap()
		S_BRAKE:
			acc = vel * BRAKE_K
			if vel.length() < BRAKE_SLOW:
				_go(S_WINDUP)
			_flap()
		S_WINDUP:
			if enter:
				jp.blend(3, false)
				vmax = VMAX_WINDUP
				kick_at = _tp()
				vel = (_tp() - body()).normalized() * -VMAX_WINDUP   # backs off (-0x828f7194 = -100)
			t += dt
			acc = vel.normalized() * WINDUP_ACC   # a = normalize(v) x -100: the back-off slows to a stop
			if t >= 1.0:
				_go(S_KICK)
			_flap()
		S_KICK:   # no wing bob, no timer
			if enter:
				jp.blend(4, false)
				_wings(1, 0.0)
				_se(SE_KICK)
				vmax = VMAX_KICK
			var rel := kick_at - body()
			if rel.x * _dir() <= 0.0:
				acc = vel * KICK_BRAKE
				if vel.length() < KICK_SLOW:
					_go(S_HOVER)
			else:
				acc = rel.normalized() * KICK_ACC
		S_APPROACH:
			if enter:
				jp.blend(2, true)
				vmax = VMAX
				var ox := rng.randf_range(40.0, 65.0)   # 0x821d8f34, 0x821c650c
				off = Vector2(ox, rng.randf_range(-10.0, 10.0))   # 0x821c123c, 0x82103b00
				bolt_held = true   # +0xf45c: the Aux makes the bolt now (held, hidden, no box)
			t += dt
			_face()
			var p := _tp() + Vector2(-_dir() * off.x, off.y)
			_steer(APPROACH_SPRING.x, APPROACH_SPRING.y, p)
			if (p - body()).length() < APPROACH_NEAR:
				_go(S_AIM)
			_flap()
		S_AIM:
			if enter:
				jp.blend(7, false)
			t += dt
			acc = vel * SHOT_K
			if t > AIM_T:
				_go(S_HOLD)
			_flap()
		S_HOLD:
			if enter:
				jp.blend(8, true)
			acc = vel * SHOT_K
			if t >= HOLD_T:
				_go(S_SHOOT)
			else:
				t += dt
			_flap()
		S_SHOOT:
			if enter:
				jp.blend(9, false)
				_release()
				vel.x = _dir() * -0.0   # 0x821c06a4 = -0.0: x velocity stopped (no recoil, unlike frdm)
			t += dt
			acc = vel * SHOT_K
			if t > SHOOT_T:
				_go(S_RECOVER)
			_flap()
		S_RECOVER:
			if enter:
				jp.blend(10, false)
			t += dt
			acc = vel * SHOT_K
			if t > RECOVER_T:
				_go(S_HOVER)
			_flap()
		S_DEATH:   # 0x823622a0: no wing bob
			if enter:
				jp.blend(6, true)
				_wings(1, 0.0)
				_se(SE_DEATH)
				vel = Vector2.ZERO
				arc_acc = 0.0
			_arcs(dt)
			t += dt
			if t > DEATH_T:
				_go(S_HUSK)
		S_HUSK:   # 0x82362420
			if enter:
				jp.blend(6, true)
				spr.visible = false
				jp.visible = false   # husk mode +0xf464: the shared draw 0x8231d0e8 draws only the husk
				husk.visible = true
				husk.position = BODY + WING + Vector2(0, bob)
				vel = Vector2.ZERO
			if t < HUSK_ARC_T:
				_arcs(dt)
			t += dt
			husk.set_time(t)
			if t > HUSK_T:
				state = S_GONE
				visible = false
				removed = true

# 0x823625e0: per-object RNG r (0x825c09a8 vt+0x10): (r >> 3) % 5 < 2 -> rise (dive), else approach (thunderbolt)
func _pick() -> void:
	_go(S_RISE if ((rng.randi() >> 3) % 5) < 2 else S_APPROACH)

# +0xf460 += dt; while > 0.04: -= 0.04, one arc (0x82362b28)
func _arcs(dt: float) -> void:
	arc_acc += dt
	while arc_acc > ARC_DT:
		arc_acc -= ARC_DT
		_arc()

# 0x82362b28: a lightning arc effect (ThunderDemonArc) between two points, each the body point + (frand(-40, 40), frand(-40, 40)), depth jnt + 10.001
# (in front), layer 5; the spawner sets the life 0.1 s, the fade 0.2 s, the segment count from length / 20 and the drift 500.
func _arc() -> void:
	arcs += 1
	if get_parent() == null:
		return
	var b := body()
	var a := b + Vector2(rng.randf_range(-ARC_R, ARC_R), rng.randf_range(-ARC_R, ARC_R))
	var c := b + Vector2(rng.randf_range(-ARC_R, ARC_R), rng.randf_range(-ARC_R, ARC_R))
	var e := ThunderDemonArc.make(a, c, rng)
	e.z_index = z_index + 1   # layer 5, just in front of the joint model
	get_parent().add_child(e)

# Aux 0x8235f470 +0xf45d: the held bolt (made at S_APPROACH) is moved to the body point + (dir x 4, 0) and starts (Charlotte's state 1)
func _release() -> void:
	if not bolt_held:
		return
	bolt_held = false
	shots += 1
	var f := ThunderDemonBolt.launch(body() + Vector2(_dir() * FIRE_AT, 0), int(_dir()), atk)
	CharlotteBound.tag(f, self)   # BS-C2: Thunderbolt 1874
	if spawn_shot.is_valid():
		spawn_shot.call(f)
	elif get_parent() != null:
		get_parent().add_child(f)

# ---- boxes (0x8235fe98, every update after Think, jnt ready): nothing in hidden idle or while dying; else the detect rect (0x40000000, +-50
# around the jnt point); then while +0xf3e9 is clear the body rect (0x40000008, hurt only), else half of the 7 pts8 records of j_thdm.jnt2
# (0x823cf090, index = +0xf3e4 parity, step 2, parity toggled), flags 0x40000009 (hurt + contact; 0x40000008 while appearing), power ATK (+0xa8).
func _register() -> void:
	_regs = []
	_reg_hurt = []
	_reg_contact = []
	_detect = Rect2()
	if state == S_HIDDEN or state == S_SETUP or state >= S_DEATH or jp == null or jp.wx.is_empty():
		return
	var j := jnt_point()
	_detect = Rect2(j - Vector2(DETECT, DETECT), Vector2(DETECT, DETECT) * 2.0)
	if not touched:
		_reg_hurt.append(Rect2(j + RECT.position, RECT.size))
		return
	var pts: Array = jp.sk.points8
	var i := parity
	while i < pts.size():
		var r := _pts_box(pts[i])
		_regs.append(r)
		_reg_hurt.append(r)
		if state != S_APPEAR:
			_reg_contact.append(r)
		i += 2
	parity ^= 1

# 0x82360348 (Think, before the state; skipped while dying): +0xf3e9, a proximity switch recomputed every update (EnemyBase.touch_switch).
func _touch_test() -> void:
	if state < S_DEATH:
		touched = touch_switch(touched, _detect) if _detect.has_area() else touched

func boxes() -> Array:
	return _reg_hurt

func hurt_boxes() -> Array:
	return _reg_hurt

func contact_boxes() -> Array:
	return _reg_contact

# Same record layout as the Treant / Gergoth (docs/JNT2.md pts8), relative to the jnt object.
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, jnt_point())

# Hit handler 0x8235f2d8 (after the base 0x82246df0): a player attack (box flag bit 8) in idle (visible or hidden) takes that player as the
# target (+0xf3e0) and wakes it (pointer, timer 0 and the enter flag). Godot's receive_hit has no attacker: the base target stands in.
func _on_hit_alive() -> void:
	if state == S_IDLE or state == S_HIDDEN:
		lock = target
		_go(S_WAKE)

# OnDeath 0x8235fdf8: rewards, then vt+0x58 0x8235fe38: unless already dying, state 0x823622a0, timer 0, enter flag (Think also calls vt+0x58
# every update once +0x1d2 is set). The destructor 0x8235ec28 removes a still held bolt (+0xf458).
func _on_death() -> void:
	if state == S_DEATH or state >= S_HUSK:
		return
	bolt_held = false
	_go(S_DEATH)
	_regs = []
	_reg_hurt = []
	_reg_contact = []

func _reset() -> void:
	husk.visible = false
	husk.set_time(0.0)
	_set_alpha(1.0)
	spr.visible = true
	jp.visible = true
	touched = false
	appeared = false
	bolt_held = false
	position = spawn_pos
	_init_state()

# EnemyAimPoint (AIM-2, 0x8235f470, 0x82921310): the body point P + (0, -40), without the bob.
func aim_point() -> Vector2:
	return position + BODY
