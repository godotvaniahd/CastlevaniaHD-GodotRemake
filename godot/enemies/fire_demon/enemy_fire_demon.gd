# Fire Demon ("frdm", sprite set frdm00) per docs/enemies/frdm.md (vtable 0x821e4188, Think 0x8231cce0, driver vt+0x6c 0x8231c830).
# A flier: the body is the jnt2 skeleton j_frdm.jnt2 (JntPlayer) at position + (0, -40) + wing bob, the wings are the OPD body part
# (anim 0 "wings") 5 px above it. The exe keeps the state as a function pointer (+0xf430) with an enter flag (+0xf434): a transition only
# sets the pointer, the flag and the timer; the new state's entry runs on its next call (the next Think). Each pointer is a constant here.
# Velocity: accel is rebuilt every update by the state (spring steering 0x8231d7e0 or a brake), v += a dt, |v| capped at +0xf3cc.
# No tile collision (base move). Stage hooks: spawn_shot(node) for the fireball, room_at for the notice room test, hit for the eye line.
class_name EnemyFireDemon extends EnemyBase

const S_SETUP := 0      # 0x8231d970
const S_IDLE := 1       # 0x8231dcb8 visible idle
const S_HIDDEN := 2     # 0x8231de18 hidden idle (param != 0)
const S_WAKE := 3       # LAB_8231db20: 1 s, then appear or hover
const S_APPEAR := 4     # 0x8231df20: fade in 2 s
const S_HOVER := 5      # 0x8231e1b8
const S_RISE := 6       # 0x8231e478: fly over the player
const S_BRAKE := 7      # 0x8231e7b8
const S_WINDUP := 8     # 0x8231e8f0: back off 1 s
const S_KICK := 9       # 0x8231eb50: dive kick at the stored point
const S_APPROACH := 10  # 0x8231ee40: line up beside the player
const S_AIM := 11       # 0x8231f0b0
const S_HOLD := 12      # 0x8231f210: fireball made (held)
const S_SHOOT := 13     # 0x8231f380: released, recoil
const S_RECOVER := 14   # 0x8231f508
const S_DEATH := 15     # 0x8231f660
const S_HUSK := 16      # 0x8231f7e0
const S_GONE := 17

const BODY := Vector2(0, -40)        # 0x829209b4: jnt / body point
const WING := Vector2(0, -5)         # 0x829209a4 / 0x829209ac: wing part and husk above the body point
const NOTICE := 150.0                # 0x821c4468: 0x8231fd90 box +-150
const WAKE_T := 1.0                  # 0x82102fdc (minus the net latency +0xf3fc, 0 offline)
const APPEAR_T := 2.0                # 0x821d8f38
const HOVER_WAIT := 3.0              # +0xf3d0 = 0x821be748; Hard 1.5 (0x821c67c8)
const HOVER_NEAR := 30.0             # 0x821bfa84
const RISE_NEAR := 40.0              # 0x821d8f34
const BRAKE_SLOW := 10.0             # 0x82103b00
const KICK_SLOW := 40.0              # 0x821d8f34
const AIM_DY := 15.0                 # 0x821c4528
const VMAX := 200.0                  # 0x821d7aa4
const VMAX_WINDUP := 100.0           # 0x829209c0
const WINDUP_ACC := -100.0           # 0x829209bc = -DAT_828f6b64 (static init 0x827de7e0)
const VMAX_KICK := 600.0             # 0x821c6d4c
const KICK_ACC := 1000.0             # 0x821f8ff0 (listing; the decompile reads 0x821f8fe8)
const BOB := 3.0                     # 0x821be748: y = (1 - sin(phase)) x 3
const BOB_PHASE := TAU / 12.0        # 0x829209c4 (static init)
const FLAP_AT := 0.33                # 0x821d85d4: SE 0xd0 once per wing cycle
const FIRE_AT := 4.0                 # 0x821c070c: fireball at the body point + (dir x 4, 0)
const DEATH_T := 1.5                 # 0x821c67c8
const HUSK_T := 3.0                  # 0x821be748
const HUSK_FLAME_T := 1.0            # 0x82102fdc: flame puffs during the husk's first second
const DETECT := 50.0                 # 0x821f8b40: rect 0x40000000 +-50 around the jnt point
const RECT := Rect2(-16, -28, 32, 64)   # 0x821f89f0 = 16, 0x821f9140 = 28, 0x821f9300 = 36: body rect 0x40000008 (all lanes equal)
const PUFF_DT := 0.02                # 0x821c2cb4: one flame puff per 0.02 s (appear, death, husk)
const PUFF_R := 40.0                 # 0x821d833c / 0x821d8f34: body point + (frand(-40, 40), frand(-40, 40))
const PUFF_ANIM := 0x3b              # p_com00 anim 59 gekka_hire_0
const PUFF_LIFE := 0.62              # 0x821dd6e4, mode 1: alpha 1 -> 0 over the life (0x822338e0)
const PUFF_PAL := 0x73               # effect +0x58 / sprite +0x54: palette shift
static var _puff_mat: ShaderMaterial = null
const SE_WING := 0xd0                # SE_EN_DEMON_WING
const SE_KICK := 0xd1                # SE_EN_DEMON_KICK
const SE_DEATH := 0xd2               # SE_EN_F_DEMON_OUT
const SE_APPEAR := 0xd3              # SE_EN_F_DEMON_TOUJOU

var param := 0
var hidden_start := false            # +0xf3a4 = param low byte != 0 (0x82360488)
var t := 0.0                         # +0xf3bc state timer
var entering := true                 # +0xf434 enter flag
var acc := Vector2.ZERO              # +0xf3c4
var vmax := VMAX                     # +0xf3cc
var appeared := false                # +0xf3e8: hover entered once
var touched := false                 # +0xf3e9: recomputed every update (0x82360348)
var players: Array = []              # stage hook (stage_objects.gd): every player; the touch query (0x823c4e00) sees all of them
var lock: Node2D = null             # +0xf3e0 target handle: the base target while idle, kept once awake
var off := Vector2.ZERO              # hover / rise / approach offsets (+0xf438.., +0xf440.., +0xf450..)
var kick_at := Vector2.ZERO          # +0xf448
var shot_at := Vector2.ZERO          # spawn point of the held fireball (+0xf45c)
var bob := 0.0                       # +0xf3d8
var wing_t := 0.0                    # +0xf3dc: wing anim time (Init: frand(0, length); kept by 0x8231fa70, hover restarts anim 0 there)
var _flapped := false                # +0xf465
var puff_acc := 0.0                  # +0xf460
var parity := 0                      # +0xf3e4: pts8 boxes, even / odd half per update
var _regs: Array = []                # boxes registered this update (+0xf3ac list for the pts8 half), see _register()
var _reg_hurt: Array = []
var _reg_contact: Array = []
var _detect := Rect2()               # +0xf3ec, empty when not registered
var shots := 0
var puffs := 0
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var sounds: Array = []
var jp: JntPlayer
var husk := FireDemonHusk.new()      # +0xf8[0]: OPD frame 30 (0x82242c88(this, 0x1e))

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	jp = JntPlayer.new()
	add_child(jp)
	jp.load_dir(dir)
	jp.use_pivot = true   # 0x823d01a0 -> 0x823d2648: each joint frame's pivot on its joint point (V 2026-10-30 saw the parts apart without it)
	jp.position = BODY
	spr.z_index = jp.z_index + jp.min_draw_z() - 1   # wings: depth jnt - 0.001, behind every joint
	husk.setup(sf.get_meta("frames")[30] if sf.has_meta("frames") else {}, dir, spr.material)
	husk.visible = false
	add_child(husk)

func _place_sprite() -> void:
	origin_shift = BODY + WING + Vector2(0, bob)   # wings: OPD frames 15..27 with pivot (0, 0)
	super._place_sprite()
	if jp != null:
		jp.flip = facing > 0   # 0x8234eeb8: dir >= 0 sets the part flip and the jnt flip bit; the art faces left
		jp.position = jnt_point() - position
		husk.flip = facing > 0

func _dir() -> float:
	return 1.0 if facing > 0 else -1.0

func body() -> Vector2:   # position + 0x829209b4: the steering, notice, shot and puff point (no bob)
	return position + BODY

func jnt_point() -> Vector2:   # Think: jnt +0x18 = int(body + bob + 0.5) (0x821f88c0 = 0.5); the jnt and its boxes sit there
	var p := body() + Vector2(0, bob)
	return Vector2(int(p.x + 0.5), int(p.y + 0.5))

func _tp() -> Vector2:   # 0x8231fbb0 -> 0x82448730: the locked player's body centre ((0, 0) without one)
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

func _init_state() -> void:   # Init 0x8231c3d0 + param 0x82360488 + load 0x8231c1e8
	hidden_start = (param & 0xff) != 0
	vmax = VMAX
	wing_t = rng.randf_range(0.0, _wing_len())   # load: +0xf3dc = frand(0, anim 0 length); Init plays the wings from there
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

func _set_alpha(a: float) -> void:   # 0x8231df20: the 15 drawn joints of 0x821d9fb4 and the wing part (vt+0x8c), colour 0xffffffAA
	jp.modulate.a = a
	spr.modulate.a = a

# 0x8231d7e0(gain, damp, point): a += (point - body) gain - v damp
func _steer(gain: float, damp: float, point: Vector2) -> void:
	acc += (point - body()) * gain - vel * damp

# 0x8231fd90: the player inside +-150 of the body point (exclusive), and the same room (0x8231fcd0) or a clear line from the eye point
# +0xf37c (= the body point, driver 0x8231c830) to the player point (0x823c37d0 mode 3)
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
		return hit.ray_cast(Vector2(int(e.x), int(e.y)), Vector2(int(p.x), int(p.y)), 3) == Vector2.INF
	return false

# 0x8231fa70 (most states): wing bob from the wing anim time and the flap sound once per cycle when the time passes 0.33 s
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
	# lost target (0x8245cd58(+0xf3e0) == 0) outside setup / idle / appear and not dying -> visible idle, v 0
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
		S_SETUP:   # 0x8231d970: room id stored; idle or hidden idle, run at once
			state = S_HIDDEN if hidden_start else S_IDLE
			t = 0.0
			entering = true
			_state(dt)
		S_IDLE:
			if enter:
				jp.play(0, true)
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
		S_WAKE:   # LAB_8231db20 (listing): the test comes before the timer step
			if t >= WAKE_T:
				_go(S_APPEAR if not appeared and hidden_start else S_HOVER)
			else:
				t += dt
			if appeared or not hidden_start:
				_flap()
		S_APPEAR:
			if enter:
				jp.play(0, true)
				_se(SE_APPEAR)
				jp.visible = true
				spr.visible = true
				puff_acc = 0.0
			_puffs(dt)
			if t >= APPEAR_T:
				_set_alpha(1.0)
				_go(S_HOVER)
			else:
				t += dt
				_set_alpha(float(int(t * 0.5 * 255.0)) / 255.0)   # 0x82103838 = 0.5, 0x821ddf30 = 255
			_flap()
		S_HOVER:
			if enter:
				jp.play(0, true)
				_wings(0, wing_t)
				vmax = VMAX
				appeared = true
				_face()
				var ox := rng.randf_range(55.0, 85.0)    # 0x821c62b0, 0x821dfa18
				off = Vector2(-_dir() * ox, rng.randf_range(-85.0, -55.0))   # 0x821dfa04, 0x821be96c: own side, above
			t += dt
			_face()
			var p := _tp() + off
			_steer(5.0, 2.0, p)   # 0x821d8700, 0x821d8f38
			if t > (1.5 if hard else HOVER_WAIT) and (p - body()).length() < HOVER_NEAR:
				_pick()
			_flap()
		S_RISE:
			if enter:
				if (rng.randi() & 8) == 0:   # 0x825c09a8 (per-object RNG) vt+0x10 bit 3 clear: no rise, straight to the brake
					_go(S_BRAKE)
					return
				jp.play(1, true)
				vmax = VMAX
				vel.y = -100.0   # 0x821d8780
				var ox := rng.randf_range(55.0, 85.0)
				off = Vector2(_dir() * ox, rng.randf_range(-115.0, -85.0))   # 0x821dffe4, 0x821dfa04: beyond the player, higher
			t += dt
			_face()
			var p := _tp() + off
			_steer(3.0, 1.5, p)   # 0x821be748, 0x821c67c8
			if (p - body()).length() < RISE_NEAR:
				_go(S_BRAKE)
			_flap()
		S_BRAKE:
			acc = vel * -3.0   # 0x821f91d0
			if vel.length() < BRAKE_SLOW:
				_go(S_WINDUP)
			_flap()
		S_WINDUP:
			if enter:
				jp.play(3, false)
				vmax = VMAX_WINDUP
				kick_at = _tp()
				vel = (_tp() - body()).normalized() * -VMAX_WINDUP   # backs off (-DAT_828f6b64 = -100)
			t += dt
			acc = vel.normalized() * WINDUP_ACC   # a = normalize(v) x -100 (0x829209bc): the back-off slows to a stop
			if t >= 1.0:
				_go(S_KICK)
			_flap()
		S_KICK:   # no wing bob, no timer
			if enter:
				jp.play(4, false)
				_wings(1, 0.0)
				_se(SE_KICK)
				vmax = VMAX_KICK
			var rel := kick_at - body()
			if rel.x * _dir() <= 0.0:
				acc = vel * -3.0
				if vel.length() < KICK_SLOW:
					_go(S_HOVER)
			else:
				acc = rel.normalized() * KICK_ACC
		S_APPROACH:
			if enter:
				jp.play(2, true)
				vmax = VMAX
				var ox := rng.randf_range(30.0, 75.0)   # 0x821bfa84, 0x821c083c
				off = Vector2(ox, rng.randf_range(-10.0, 10.0))   # 0x821c123c, 0x82103b00
			t += dt
			_face()
			var p := _tp() + Vector2(-_dir() * off.x, off.y)
			_steer(6.0, 3.0, p)   # 0x821bd5bc, 0x821be748
			if absf((p - body()).y) < AIM_DY:
				_go(S_AIM)
			_flap()
		S_AIM:
			if enter:
				jp.play(7, false)
			t += dt
			acc = vel * -5.0   # 0x821f9130
			if t > 0.4:   # 0x821c06c4
				_go(S_HOLD)
			_flap()
		S_HOLD:
			if enter:
				jp.play(8, true)
				shot_at = body() + Vector2(_dir() * FIRE_AT, 0)   # driver +0xf45c: the held fireball (y offset 0, listing)
			acc = vel * -5.0
			if t >= 0.5:   # 0x82103838, tested before the timer step
				_go(S_SHOOT)
			else:
				t += dt
			_flap()
		S_SHOOT:
			if enter:
				jp.play(9, false)
				_release()
				vel.x = _dir() * -100.0   # 0x821d8780: recoil
			t += dt
			acc = vel * -5.0
			if t > 0.3:   # 0x821c1240
				_go(S_RECOVER)
			_flap()
		S_RECOVER:
			if enter:
				jp.play(10, false)
			t += dt
			acc = vel * -5.0
			if t > 1.0:
				_go(S_HOVER)
			_flap()
		S_DEATH:   # 0x8231f660: no wing bob
			if enter:
				jp.play(6, true)
				_wings(1, 0.0)
				_se(SE_DEATH)
				vel = Vector2.ZERO
				puff_acc = 0.0
			_puffs(dt)
			t += dt
			if t > DEATH_T:
				_go(S_HUSK)
		S_HUSK:   # 0x8231f7e0
			if enter:
				jp.play(6, true)
				spr.visible = false
				jp.visible = false   # husk mode +0xf464: the draw 0x8231d0e8 draws only the husk
				husk.visible = true
				husk.position = BODY + WING + Vector2(0, bob)
				vel = Vector2.ZERO
			if t < HUSK_FLAME_T:
				_puffs(dt)
			t += dt
			husk.set_time(t)
			if t > HUSK_T:
				state = S_GONE
				visible = false
				removed = true

# 0x8231f9a0: per-object RNG r (0x825c09a8 vt+0x10): (r >> 3) % 5 < 2 -> rise (dive kick), else approach (fireball)
func _pick() -> void:
	_go(S_RISE if ((rng.randi() >> 3) % 5) < 2 else S_APPROACH)

# +0xf460 += dt; while > 0.02: -= 0.02, one puff (0x8231fec8)
func _puffs(dt: float) -> void:
	puff_acc += dt
	while puff_acc > PUFF_DT:
		puff_acc -= PUFF_DT
		_puff()

# 0x8231fec8 (listing, 2026-11-01): a p_com00 effect object (0x82233840, class 0x821e08c8) at the body point + (frand(-40, 40),
# frand(-40, 40)), depth jnt + 0.005 (in front of the demon), anim 0x3b, scale frand(0.4, 1), angle a = frand(-pi/4, pi/4),
# speed r = frand(20, 40), velocity (r sin a, -r cos a) (up, fanned), sprite roll a (vt+0x24 -> sprite +0x38; the D3D world is y-up
# (0x823d69e0) and 0x8228e158 is DirectXMath RollPitchYaw: a turns it counter-clockwise on screen = Godot -a), life 0.62 s fading out.
func _puff() -> void:
	puffs += 1
	if get_parent() == null:
		return
	var at := body() + Vector2(rng.randf_range(-PUFF_R, PUFF_R), rng.randf_range(-PUFF_R, PUFF_R))
	var a := rng.randf_range(-PI / 4.0, PI / 4.0)   # 0x828f6b34 x -0.5 / 0.5
	var r := rng.randf_range(20.0, 40.0)            # 0x820f8cdc, 0x821d8f34
	var s := rng.randf_range(0.4, 1.0)              # 0x821df9ec, 0x82102fdc
	var f := FxSprite.spawn(get_parent(), PUFF_ANIM, at, true)
	if f == null:
		return
	if _puff_mat == null:   # +0x58 = 0x73 -> sprite +0x54: palette shift 0x73 on every pixel (maze.md, shift_all)
		_puff_mat = OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)   # effect +0x5b = 1 -> sprite +0x8c = 1 = additive (0x823d1938)
		if _puff_mat != null:
			_puff_mat.set_shader_parameter("palette_offset", PUFF_PAL)
			_puff_mat.set_shader_parameter("shift_all", true)
	if _puff_mat != null:
		f.material = _puff_mat
	f.vel = Vector2(r * sin(a), -r * cos(a))
	f.rotation = -a
	f.scale = Vector2.ONE * s
	f.life = PUFF_LIFE
	f.fade_out = true
	f.z_index = z_index + 16   # in front of the 15 jnt sprites

# 0x8231c830 +0xf45d: the held fireball (made at S_HOLD) starts flying
func _release() -> void:
	shots += 1
	var f := EnemyFlameShot.launch(shot_at, int(_dir()), atk)
	CharlotteBound.tag(f, self)   # BS-C2: Flame Shot 1872
	f.is_solid = is_solid
	if spawn_shot.is_valid():
		spawn_shot.call(f)
	elif get_parent() != null:
		get_parent().add_child(f)

# ---- boxes (0x8231d330, every update after Think): nothing in hidden idle or while dying; else the detect rect (0x40000000, +-50 around
# the jnt point); then while +0xf3e9 is clear the body rect (0x40000008, hurt only, power 1), else half of the 7 pts8 records of j_frdm.jnt2
# (0x823cf090, index = +0xf3e4 parity, step 2, parity toggled: even boxes one update, odd the next), flags 0x40000009 (hurt + contact;
# 0x40000008 while appearing), power ATK (+0x208).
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

# 0x82360348 (Think, before the state; skipped while dying): when +0xf3e9 is set and a registered pts8 box touches a player body (mask 1),
# it stays set; otherwise +0xf3e9 = the detect rect touches a player region (0x823c4e00(+0xf3ec, 0x40000003)). A proximity switch
# recomputed every update (ent.md), not a latch.
func _touch_test() -> void:
	if state >= S_DEATH:
		return
	if target == null or not is_instance_valid(target):
		return
	var bodies := _player_bodies()
	if touched:
		for pb in bodies:
			if HitCheck.any(_regs, pb):
				return
	if _detect.has_area():
		touched = false
		for pb in bodies:
			if _detect.intersects(pb):
				touched = true
				break

# 0x823c4e00 is a global grid query (mask 0x40000003 = body category only): every player's body region counts, attack regions do not.
# Co-op: the stage's player list; single player / no list: the locked target.
func _player_bodies() -> Array:
	var out: Array = []
	var src: Array = players if not players.is_empty() else [target]
	for p in src:
		if p == null or not is_instance_valid(p):
			continue
		out.append(p.body_rect() if p.has_method("body_rect") else Rect2(p.position - Vector2(6, 40), Vector2(12, 40)))
	return out

func boxes() -> Array:
	return _reg_hurt

func hurt_boxes() -> Array:
	return _reg_hurt

func contact_boxes() -> Array:
	return _reg_contact

# Same record layout as the Treant / Gergoth (docs/JNT2.md pts8), relative to the jnt object.
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, jnt_point())

# Hit handler 0x8231c6f8 (after the base 0x82246df0): a player attack (box flag bit 8) in idle (visible or hidden) takes that player as the
# target (+0xf3e0) and wakes it (pointer only, no enter flag). `hit_attacker` (HitCheck.mark_attack) is that player; the base target when unknown (remote hit).
func _on_hit_alive() -> void:
	if state == S_IDLE or state == S_HIDDEN:
		lock = hit_attacker if hit_attacker != null and is_instance_valid(hit_attacker) else target
		state = S_WAKE
		t = 0.0

# OnDeath 0x8235fdf8: rewards, then vt+0x58 0x8231d2d0: unless already dying, state 0x8231f660, timer 0, enter flag (Think also calls
# vt+0x58 every update once +0x1d2 is set).
func _on_death() -> void:
	if state == S_DEATH or state >= S_HUSK:
		return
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
	position = spawn_pos
	_init_state()

# EnemyAimPoint (AIM-2, driver 0x8231c830, 0x829209b4): the body point P + (0, -40), without the wing bob.
func aim_point() -> Vector2:
	return position + BODY
