# Sea Demon ("sedm", sprite set sedm00) per docs/enemies/sedm.md. A flying/swimming jnt2 enemy: the exe state is a function pointer at +0xf430 (EFC0 init, F300 idle,
# F460 hidden, F170 aggro wait, F568 emerge, F7C0 hover, FA68 / FD68 / FEA0 / 82350100 dive attack, 823503F0 / 82350688 / 823507E8 / 82350958 / 82350AC0 ice shot,
# 82350C18 death, 82350EC0 end). Movement is a damped spring: Think zeroes an acceleration (+0xf3c4), the state adds to it, Think integrates velocity (+0x80) and caps it to
# +0xf3cc, the base Move integrates the position (+0x58).
# Reference points: object position P (+0x58); body point M = P + (0, -40) (vector constant 0x829210f8, CONFIRMED); the skeleton root is M + (0, bob) (bob = (1 - cos(2 pi r + pi / 6)) * 3,
# r = the wings sprite phase). Boxes are about the root point R. The OPD "wings" sprite (anim 0, 12 frames) is drawn behind the skeleton; "tail" (anim 2) shows in the last state.
class_name EnemySeaDemon extends EnemyBase

const S_INIT := 0         # EFC0
const S_IDLE := 1         # F300
const S_HIDDEN := 2       # F460 (set.dat param != 0: submerged, no boxes, not drawn)
const S_AGGRO := 3        # F170
const S_EMERGE := 4       # F568
const S_HOVER := 5        # F7C0
const S_LUNGE := 6        # FA68 (attack A, over the player)
const S_BRAKE := 7        # FD68
const S_WIND := 8         # FEA0
const S_DASH := 9         # 82350100
const S_AIM := 10         # 823503F0 (attack B)
const S_B1 := 11          # 82350688
const S_B2 := 12          # 823507E8 (creates the fang)
const S_B3 := 13          # 82350958 (releases it)
const S_B4 := 14          # 82350AC0
const S_DEATH := 15       # 82350C18
const S_GONE := 16        # 82350EC0

const A_SWIM := 0
const A_LUNGE := 1
const A_AIM := 2
const A_WIND := 3
const A_DASH := 4
const A_DEATH := 6
const A_B1 := 7
const A_B2 := 8
const A_B3 := 9
const A_B4 := 10

const BODY_DY := -40.0           # 0x829210f8 = (0, -40) (static init 0x827e25c0, CONFIRMED)
const AWARE := 150.0             # 0x82351400: |dx| < 150 and |dy| < 150 (0x821c4468)
const WAIT := 1.0                # F170 wait (0x82102fdc - the net term +0xf3fc, 0 offline)
const FADE_IN := 2.0             # F568 (0x821d8f38)
const MAX_SPEED := 200.0         # 0x821d7aa4 (+0xf3cc)
const ATTACK_AFTER := 3.0        # +0xf3d0 (0x821be748); Hard flag 1.5 (0x821c67c8)
const ATTACK_AFTER_HARD := 1.5
const ATTACK_NEAR := 30.0        # F7C0: goal closer than 30 px (0x821bfa84)
const HOVER_SPRING := Vector2(5.0, 2.0)   # 8234ecb0(a, b): acc += d a - vel b (0x821d8700, 0x821d8f38)
const LUNGE_SPRING := Vector2(3.0, 1.5)   # 0x821be748, 0x821c67c8
const AIM_SPRING := Vector2(6.0, 3.0)     # 0x821bd5bc, 0x821be748
const OFF_X := Vector2(55.0, 85.0)        # 0x821c62b0, 0x821dfa18
const HOVER_DY := Vector2(-85.0, -55.0)   # 0x821dfa04, 0x821be96c
const LUNGE_DY := Vector2(-115.0, -85.0)  # 0x821dffe4, 0x821dfa04
const AIM_DX := Vector2(70.0, 115.0)      # 0x821c4510, 0x821dffec
const AIM_DY := Vector2(-130.0, -70.0)    # 0x821c9040, 0x821f2b90
const LUNGE_DONE := 40.0                  # 0x821d8f34
const AIM_DONE := 15.0                    # 0x821c4528
const HOP_VY := -100.0                    # FA68 entry: +0x84 (0x821d8780)
const BRAKE_K := -3.0                     # FD68 / dash end: acc = vel x -3 (0x821f91d0)
const BRAKE_DONE := 10.0                  # 0x82103b00
const WIND_SPEED := -100.0                # FEA0: vel = normalize(target - M) x -100 (0x828f7004)
const WIND_MAX := 100.0                    # +0xf3cc = DAT_82921104
const WIND_TIME := 1.0
const DASH_SPEED := 600.0                 # 0x821c6d4c
const DASH_ACC := 1000.0                  # 82350100 listing (0x821f8ff0)
const DASH_END := 40.0                    # 0x821d8f34
const SHOT_DECEL := -5.0                  # B1..B4: acc = vel x -5 (0x821f9130)
const B1_TIME := 0.4                      # 0x821c06c4
const B2_TIME := 0.5                      # 0x82103838
const B3_TIME := 0.3                      # 0x821c1240
const B4_TIME := 1.0
const FANG_DX := 4.0                      # start x = M.x + facing x 4 (0x821c070c)
const FANG_RECOIL := -100.0               # vel = (L - S) x -100, capped at +0xf3cc (0x821f8d10)
const FANG_LEVEL := 5
const FLOOR_STEP := 10.0                  # landing point search: 50 steps of 10 px down from the target (0x821f89d0)
const FLOOR_STEPS := 50
const WAVE1_AT := 0.2                     # 82350C18 (0x82103d38)
const WAVE2_AT := 0.5                     # 0x82103838
const DEATH_END := 1.5                    # 0x821c67c8
const GONE_LIFE := 3.0                    # 0x821be748
const BOB := 3.0                          # 0x821be748
const BOB_PHASE := PI / 6.0               # 0x82921108 = 2 pi x 0.0833333
const STROKE_AT := 0.33                   # swim SE once per cycle (0x821d85d4)
const SENSOR := Rect2(-50, -50, 100, 100)  # 0x821f8b40 / 0x821f8b48
const BODY := Rect2(-16, -27, 32, 69)      # x +-16 (0x821f89f0), y -27 (0x821f8e90) .. +42 (0x821f9770)
const SE_STROKE := 0xd0
const SE_EMERGE := 0xd7
const SE_DASH := 0xd1
const SE_DEATH := 0xd6
const SE_WAVE := 0x45

var param := 0                    # set.dat byte: != 0 starts submerged (F460) and emerges (F568); +0xf3a4
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
const FANG_SE := 0x50   # SE_EN_GURA_SMOKE_1SHOT (Ice Fang launch, 0x82250ad8(0x50, start))
var room_at: Callable = Callable()
var jp: JntPlayer
var enter := true                 # +0xf434
var t := 0.0                      # +0xf3bc
var t_death := 0.0                # +0xf460
var wave := 0                     # +0xf464
var acc := Vector2.ZERO           # +0xf3c4
var max_speed := MAX_SPEED        # +0xf3cc
var off := Vector2.ZERO           # hover / lunge / aim offsets from the target (+0xf438.. / +0xf440.. / +0xf450..)
var aim := Vector2.ZERO           # +0xf448
var fang_req := false             # +0xf45c
var fang_rel := false             # +0xf45d
var fang: SeaDemonFang = null     # +0xf458
var sounds: Array = []
var shots := 0
var bob := 0.0                    # +0xf3d8
var stroke_done := false          # +0xf469
var near := false                 # +0xf3e9
var parity := 0                   # +0xf3e4
var pieces: Array = []
var gone_t := 0.0
var staged := false

func _init() -> void:
	art_dir = -1

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	z_index = DrawOrder.FRONT - 1   # 0x8234efc0: joint model +0x38 = 5 and wings vt+0xb0(5) = render layer 5, in front of the players; depth id x 0.001 = behind the rest of that layer
	jp = JntPlayer.new()
	jp.use_pivot = true       # 0x823d01a0 -> 0x823d2648: each joint frame's OPD pivot on its joint point
	add_child(jp)
	jp.load_dir(dir)
	jp.z_index = 1
	spr.z_index = jp.z_index + jp.min_draw_z() - 1   # wings: depth -0.001 behind the skeleton (Init 0x8234d5f0), i.e. behind every joint
	_place_sprite()

func _pivot_x() -> float:
	return 0.0

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir   # EEB8: facing right (target at or right of the demon) mirrors the art, which faces left
	super._place_sprite()
	_apply_root()

func m() -> Vector2:   # body point M = P + (0, -40)
	return position + Vector2(0.0, BODY_DY)

func root() -> Vector2:   # skeleton root point R = M + (0, bob); the boxes and the joints hang off it
	return m() + Vector2(0.0, bob)

func _apply_root() -> void:
	if jp != null:
		jp.position = Vector2(0.0, BODY_DY + bob)
	if spr != null and sf != null and sf.get_meta("offsets").has(spr.animation) and spr.frame < sf.get_meta("offsets")[spr.animation].size():
		# sprite offset = (0, bob) + (0, -5) + (0, -40): wings 0x829210e8, tail 0x829210f0 (both (0, -5), static inits 0x827e2530 / 0x827e2578),
		# body 0x829210f8; the tail's is set once at the end-state entry (0x82350ec0) with the bob of that update (+0xf3d4 = 0 from the ctor)
		spr.position += Vector2(0.0, BODY_DY + bob - 5.0)

func _se(id: int, at = null) -> void:
	sounds.append(id)
	var p: Vector2 = m() if at == null else at
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

# --- target ---------------------------------------------------------------------------------------------------------------------
func _tp() -> Vector2:   # 0x82352158: the tracked player's point
	if target == null or not is_instance_valid(target):
		return Vector2.ZERO
	return target.target_point() if target.has_method("target_point") else target.position

func _delta() -> Vector2:   # 0x82351238: B = target - M
	return _tp() - m()

func _face(b: Vector2) -> void:   # 0x8234ee40 -> 0x8234eeb8: x < 0 faces left, else right (mirror)
	var f := -1 if b.x < 0.0 else 1
	if f != facing:
		facing = f
	_place_sprite()

func _same_room(a: Vector2, b: Vector2) -> bool:
	if room_at.is_valid():
		return room_at.call(a) == room_at.call(b)
	return hit == null or hit.room_px(a) == hit.room_px(b)

# 0x82351400: close (both axes under 150) and either in the same room as the target or with a clear line from M (probe mode 3)
func _aware() -> bool:
	if target == null:
		return false
	var b := _delta()
	if not (absf(b.x) < AWARE and absf(b.y) < AWARE):
		return false
	if _same_room(m(), _tp()):   # 0x82351328: M, not P
		return true
	if hit != null:
		return not hit.ray_hit(m(), _tp(), 3)
	return true

# --- init / start ---------------------------------------------------------------------------------------------------------------
# Load 0x8234d390: the skeleton is placed on the set.dat point, no floor probes are registered (no first-frame drop). Init 0x8234d5f0 takes the facing from the set.dat flag.
func _init_state() -> void:
	state = S_INIT
	enter = true
	t = 0.0
	acc = Vector2.ZERO
	max_speed = MAX_SPEED
	jp.play(A_SWIM, true)
	play(A_SWIM, true)
	_place_sprite()
	jp.visible = param == 0
	spr.visible = param == 0

func _goto(s: int) -> void:   # state pointer write: timer 0 and the entry flag (the state function runs its entry block, then its body, on the next update)
	if s == state and not enter:
		return
	state = s
	t = 0.0
	enter = true

func _anim(i: int, loop: bool, wings := A_SWIM) -> void:   # jnt +0x6c / +0x74 (2 = loop, 0 = once)
	jp.blend(i, loop)
	play(wings, true)

func _frand(r: Vector2) -> float:
	return rng.randf_range(r.x, r.y)

func _steer(goal: Vector2, a: float, b: float) -> void:   # 0x8234ecb0: acc += (goal - M) a; acc -= vel b
	acc += (goal - m()) * a
	acc -= vel * b

# --- Think ----------------------------------------------------------------------------------------------------------------------
func _think(dt: float) -> void:
	if state == S_GONE:
		_gone(dt)
		return
	acc = Vector2.ZERO
	if target == null and state in [S_AGGRO, S_HOVER, S_LUNGE, S_BRAKE, S_WIND, S_DASH, S_AIM, S_B1, S_B2, S_B3, S_B4]:
		acc = Vector2.ZERO
		_goto(S_IDLE)
	_run(dt)
	if fang_req or fang_rel:
		_aux()
	vel += acc * dt
	var l := vel.length()
	if l > max_speed and l > 0.0:
		vel = vel / l * max_speed
	_update_near()
	_update_pieces(dt)

func _run(dt: float) -> void:
	match state:
		S_INIT:
			if param == 0:
				_goto(S_IDLE)
			else:
				_goto(S_HIDDEN)
			_run(dt)
		S_IDLE: _idle(dt)
		S_HIDDEN: _hidden(dt)
		S_AGGRO: _aggro(dt)
		S_EMERGE: _emerge(dt)
		S_HOVER: _hover(dt)
		S_LUNGE: _lunge(dt)
		S_BRAKE: _brake(dt)
		S_WIND: _wind(dt)
		S_DASH: _dash(dt)
		S_AIM: _aim(dt)
		S_B1, S_B2, S_B3, S_B4: _shot(dt)
		S_DEATH: _dying(dt)

func _idle(dt: float) -> void:   # F300
	if enter:
		_anim(A_SWIM, true)
		jp.visible = true
		spr.visible = true
		enter = false
	if _aware():
		_goto(S_AGGRO)
	_tail()

func _hidden(_dt: float) -> void:   # F460: no anim, nothing drawn, no boxes
	enter = false
	if _aware():
		_goto(S_AGGRO)

func _aggro(dt: float) -> void:   # F170: wait 1 s, then emerge (param) or hover
	enter = false
	if t < WAIT:
		t += dt
		if param == 0:
			_tail()
		return
	_goto(S_EMERGE if param != 0 else S_HOVER)
	if param == 0:
		_tail()

func _emerge(dt: float) -> void:   # F568: SE 0xd7, fade in over 2 s with boxes that do not hurt
	if enter:
		_anim(A_SWIM, true)
		_se(SE_EMERGE, position)
		jp.visible = true
		spr.visible = true
		enter = false
		t_death = 0.0
	if t >= FADE_IN:
		_set_alpha(255.0)
		_goto(S_HOVER)
	else:
		t += dt
		_set_alpha(t * 0.5 * 255.0)
	_tail()

func _set_alpha(a: float) -> void:   # the 15 drawn joints' colour word 0xffffff00 | a (+0x1c)
	jp.modulate.a = clampf(a, 0.0, 255.0) / 255.0
	spr.modulate.a = jp.modulate.a

func _hover(dt: float) -> void:   # F7C0
	if enter:
		_anim(A_SWIM, true)
		max_speed = MAX_SPEED
		var b := _delta()
		_face(b)
		off = Vector2(-float(facing) * _frand(OFF_X), _frand(HOVER_DY))
		enter = false
	t += dt
	var tp := _tp()
	_face(_delta())
	var goal := tp + off
	_steer(goal, HOVER_SPRING.x, HOVER_SPRING.y)
	if t > (ATTACK_AFTER_HARD if hard else ATTACK_AFTER) and (goal - m()).length() < ATTACK_NEAR:
		_pick_attack()
	_tail()

func _pick_attack() -> void:   # 0x82351028: rand % 5 < 2 -> lunge (FA68), else ice shot (823503F0)
	_goto(S_LUNGE if rng.randi_range(0, 4) < 2 else S_AIM)

func _lunge(dt: float) -> void:   # FA68: half the time a feint that only brakes; else hop and cross over the player
	if enter:
		if (rng.randi() & 8) == 0:
			_goto(S_BRAKE)
			return
		_anim(A_LUNGE, true)
		max_speed = MAX_SPEED
		vel.y = HOP_VY
		off = Vector2(float(facing) * _frand(OFF_X), _frand(LUNGE_DY))
		enter = false
	t += dt
	_face(_delta())
	var goal := _tp() + off
	_steer(goal, LUNGE_SPRING.x, LUNGE_SPRING.y)
	if (goal - m()).length() < LUNGE_DONE and state != S_BRAKE:
		_goto(S_BRAKE)
	_tail()

func _brake(_dt: float) -> void:   # FD68: acc = vel x -3 until slower than 10 px/s
	enter = false
	acc = vel * BRAKE_K
	if vel.length() < BRAKE_DONE:
		_goto(S_WIND)
	_tail()

func _wind(dt: float) -> void:   # FEA0: anim 3 once, recoil away from the target, decelerate for 1 s
	if enter:
		_anim(A_WIND, false)
		max_speed = WIND_MAX
		var b := _delta()
		aim = _tp()
		vel = b.normalized() * WIND_SPEED if b != Vector2.ZERO else Vector2.ZERO
		enter = false
	t += dt
	if vel != Vector2.ZERO:
		acc = vel.normalized() * -100.0
	if t >= WIND_TIME:
		_goto(S_DASH)
	_tail()

func _dash(dt: float) -> void:   # 82350100: SE 0xd1, accelerate 1000 px/s^2 toward the stored aim point (cap 600) until it is passed, then brake
	if enter:
		_anim(A_DASH, false, 1)
		_se(SE_DASH)
		max_speed = DASH_SPEED
		enter = false
	var d := aim - m()
	if d.x * float(facing) <= 0.0:
		acc = vel * BRAKE_K
		if vel.length() < DASH_END:
			_goto(S_HOVER)
	else:
		acc = d.normalized() * DASH_ACC
	_tail()

func _aim(dt: float) -> void:   # 823503F0
	if enter:
		_anim(A_AIM, true)
		max_speed = MAX_SPEED
		off = Vector2(_frand(AIM_DX), _frand(AIM_DY))
		enter = false
	t += dt
	_face(_delta())
	var goal := _tp() + Vector2(-float(facing) * off.x, off.y)
	_steer(goal, AIM_SPRING.x, AIM_SPRING.y)
	if (goal - m()).length() < AIM_DONE and state != S_B1:
		_goto(S_B1)
	_tail()

func _shot(dt: float) -> void:   # 82350688 -> 823507E8 -> 82350958 -> 82350AC0, each braking with acc = vel x -5
	if enter:
		match state:
			S_B1: _anim(A_B1, false)
			S_B2:
				_anim(A_B2, true)
				fang_req = true
			S_B3:
				_anim(A_B3, false)
				fang_rel = true
			S_B4: _anim(A_B4, false)
		enter = false
	acc = vel * SHOT_DECEL
	match state:
		S_B1:
			t += dt
			if t > B1_TIME:
				_goto(S_B2)
		S_B2:
			if t >= B2_TIME:
				_goto(S_B3)
			else:
				t += dt
		S_B3:
			t += dt
			if t > B3_TIME:
				_goto(S_B4)
		S_B4:
			t += dt
			if t > B4_TIME:
				_goto(S_HOVER)
	_tail()

# Aux update 0x8234d9f0: +0xf45c creates the fang at M + (4 facing, 0); +0xf45d aims it at the floor under the target (50 steps of 10 px down) and recoils the demon.
func _aux() -> void:
	if fang_req:
		fang_req = false
		_drop_fang()
		var s := m() + Vector2(float(facing) * FANG_DX, 0.0)
		fang = SeaDemonFang.launch(s, s + Vector2(float(facing), 1.0), atk)
		CharlotteBound.tag(fang, self)   # BS-C2: Ice Fang 1873
		fang.harmful = false   # created, not yet released (+0x13e4 = 0)
		fang.visible = false
		if is_solid.is_valid():
			fang.is_solid = is_solid
		if spawn_shot.is_valid():
			spawn_shot.call(fang)
		elif get_parent() != null:
			get_parent().add_child(fang)
		shots += 1
	if fang_rel:
		fang_rel = false
		if fang != null and is_instance_valid(fang) and not fang.dead:
			var s := m() + Vector2(float(facing) * FANG_DX, 0.0)
			var l := _landing(_tp())
			fang.position = s
			fang.heading = (l - s).normalized() if l != s else Vector2(float(facing), 1.0).normalized()
			fang.harmful = true
			fang.visible = true
			_se(FANG_SE, s)   # fang state 1 0x82503bf8: SE 0x50 at its start point, v = normalize(L - start) x 200 (0x821f8c40)
			vel = (l - s) * FANG_RECOIL
		fang = null

func _drop_fang() -> void:
	if fang != null and is_instance_valid(fang):
		fang.dead = true
		fang.queue_free()
	fang = null

func _landing(from: Vector2) -> Vector2:   # steps of 10 px down from the target until floor_ofs < 0, then up out of the tile
	var p := from
	if hit == null:
		return from + Vector2(0.0, 100.0)
	for i in FLOOR_STEPS:
		var o := hit.floor_ofs(int(p.x), int(p.y), false, true)
		if o < 0:
			return Vector2(p.x, p.y + float(o))
		p.y += FLOOR_STEP
	return p

# 0x823510f8: the wings phase drives the bob and one swim stroke sound per cycle
func _tail() -> void:
	var total := OpdLoader.clock_end_ticks(sf, spr.animation)   # the cycle the wings really take, so the bob closes without a jump
	var ph := 0.0
	var secs := float(_tick()) / 60.0
	if total > 0.0:
		ph = float(_tick()) / total
	bob = (1.0 - cos(ph * TAU + BOB_PHASE)) * BOB
	_place_sprite()
	if secs >= STROKE_AT:
		if not stroke_done:
			_se(SE_STROKE)
			stroke_done = true
	else:
		stroke_done = false

# --- hit / death ----------------------------------------------------------------------------------------------------------------
func _on_hit_alive() -> void:   # 0x8234d8b8: a hit wakes an idle / hidden demon (state F170)
	if state == S_IDLE or state == S_HIDDEN:
		_goto(S_AGGRO)

func _on_death() -> void:   # OnDeath 0x8235fdf8 -> death request 0x8234e7a0 -> 82350c18
	if state == S_DEATH or state == S_GONE:
		return
	_drop_fang()
	_goto(S_DEATH)
	t_death = 0.0
	wave = 0

func _dying(dt: float) -> void:   # 82350C18
	if enter:
		_anim(A_DEATH, true, 1)
		_se(SE_DEATH, position)
		vel = Vector2.ZERO
		acc = Vector2.ZERO
		t_death = 0.0
		enter = false
	t_death += dt
	if t_death > WAVE1_AT and wave == 0:
		wave = 1
		for i in 3:
			_debris(float(i) * TAU * (1.0 / 3.0) + PI * 0.5, 1.3)
		_se(SE_WAVE)
	elif t_death > WAVE2_AT and wave == 1:
		wave = 2
		for i in 3:
			_debris((float(i) * (1.0 / 3.0) + 1.0 / 6.0) * TAU + PI * 0.5, 1.0)
		_se(SE_WAVE)
	t += dt
	if t > DEATH_END:
		_goto(S_GONE)
		_end_state()

func _end_state() -> void:   # 82350EC0: skeleton and wings hidden, the OPD "tail" sprite shows for 3 s, then removed
	jp.visible = false
	spr.visible = true
	spr.modulate.a = 1.0
	play(2, true)
	_place_sprite()
	gone_t = 0.0
	vel = Vector2.ZERO

func _gone(dt: float) -> void:
	gone_t += dt
	_update_pieces(dt)
	if gone_t > GONE_LIFE:
		removed = true
		visible = false

# Debris waves: 0x82351540(angle, a) makes one 0x8c effect (SeaDemonDebris: p_ram03 frame 3) at M, rotated by the wave angle; it runs and frees
# itself on the effect heap (it may outlive the demon). `pieces` keeps the handles (tests, reset).
func _debris(angle: float, a_arg: float) -> void:
	var d := SeaDemonDebris.make(m(), angle, a_arg)
	d.is_solid = is_solid
	var par := get_parent()
	if par != null:
		par.add_child(d)
	else:
		add_child(d)
	pieces.append(d)

func _update_pieces(_dt: float) -> void:
	pieces = pieces.filter(func(d): return is_instance_valid(d))

# 0x82360348 (shared with the Fire / Thunder Demon, call 0x8234e420): +0xf3e9, recomputed every update (EnemyBase.touch_switch).
func _update_near() -> void:
	near = state != S_HIDDEN and state < S_DEATH and touch_switch(near, Rect2(root() + SENSOR.position, SENSOR.size))

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	parity ^= 1

func _pts_half() -> Array:
	var out: Array = []
	if jp == null or jp.wx.is_empty():
		return out
	var i := parity
	while i < jp.sk.points8.size():
		out.append(_pts_box(jp.sk.points8[i]))
		i += 2
	return out

func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, position + jp.position)

func boxes() -> Array:
	if state == S_HIDDEN or state >= S_DEATH or state == S_INIT or jp == null or jp.wx.is_empty():
		return []
	if near:
		return _pts_half()
	return [Rect2(root() + BODY.position, BODY.size)]

func hurt_boxes() -> Array:
	return boxes()

func contact_boxes() -> Array:   # F568 registers the pts8 boxes as 0x40000008: they can be hit but do not hurt
	if state == S_EMERGE:
		return []
	return boxes() if near else []

func _reset() -> void:
	for d in pieces:
		if is_instance_valid(d):
			d.queue_free()
	pieces.clear()
	_drop_fang()
	jp.visible = true
	spr.visible = true
	_set_alpha(255.0)
	near = false
	sounds.clear()
	position = spawn_pos
	vel = Vector2.ZERO
	wave = 0
	t_death = 0.0
	_init_state()

# EnemyAimPoint (AIM-2, 0x8234d9f0, 0x829210f8): M = P + (0, -40), without the bob.
func aim_point() -> Vector2:
	return m()
