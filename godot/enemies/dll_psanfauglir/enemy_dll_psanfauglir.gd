# DLL_PSanfauglir (Extra Stage "Lord of Flies" hound, sprite set `fenrai` / frames INU), docs/enemies/DLL_PSanfauglir.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs):
# base 0x88e00000, factory name "DLL_PSanfauglir", vtable 0x88e01d98, Load 0x88e11650 (vt+0x8), Init 0x88e11728 (vt+0xc), event-4 hit region 0x88e119e0 (vt+0x14), Update 0x88e11790
# (vt+0x1c), states 0x88e11b58 (1 idle) / 0x88e11cb8 (2 chase) / 0x88e12098 (3 attack) / 0x88e122a8 (4 death), face helper 0x88e11890, detect helper 0x88e11920, damaged-alive 0x88e11b38
# (flag +0x44e8), death 0x88e11b48 (flag +0x44e9). Fields: +0x44c0 state, +0x44c4 sub-state, +0x44c8 dir (+-1), +0x44cc clock, +0x44d0 timer, +0x44d4 particle timer, +0x44d8 / +0x44dc
# current / previous walk direction, +0x44e0 / +0x44e4 home point, +0x44ea "spotted" latch, +0x44eb attack lunge flag.
# A walker WITHOUT gravity (the DLL object never raises +0x229: host +0x11d = 0): it stays at the set.dat height and walks along it.
class_name EnemyDllPSanfauglir extends EnemyDllBase
const S_NEW := 0
const S_IDLE := 1
const S_CHASE := 2
const S_ATTACK := 3
const S_DYING := 4
const S_DEAD := 5
const SPEED := 29.97              # 0x88e310a4 (Hard 35.964 = 0x88e310a8)
const SPEED_HARD := 35.964
const HOME_RANGE := 200.0         # 0x88e01d0c: beyond it the walk heads back toward the home x
const SEE_X := 256.0              # 0x88e01cf4 / 0x88e01d24: idle detect box (latching)
const SEE_Y := 80.0
const NEAR_X := 80.0              # 0x88e01d24 / 0x88e01d00: melee box ahead of the walk
const NEAR_Y := 70.0
const FLOOR_AHEAD := 60.0         # floor probe (walk dir x 60, 4), enabled at the first walk pick
const FLOOR_DY := 4.0
const WALK_TIME := 2.0            # + frand(0, 1): idle wait and walk time (callback +0x43f8)
const STOP_WAIT := 0.2            # 0x88e01d18
const WIND := 1.0                 # attack: anim 3 for 1 s, anim 2 for 1 s
const LUNGE_V := 119.88           # 0x88e310ac
const LUNGE_DECEL := 239.76       # 0x88e310b0
const ATTACK_RANGE := 80.0        # attack only when the target is ahead and within 80 px
const DEATH_ANIM_T := 2.5         # 0x88e01d54: death anim 11 starts 2.5 s into the anim
const DEATH_FADE := 1.0
const DEATH_TICK := 0.1           # 0x88e01d40: burst interval
const SE_DEATH := 0x38
const VOICE := "VX_EN_ANFAUGLIR"
const A_WALK := 0
const A_IDLE := 1
const A_WIND2 := 2
const A_WIND1 := 3
const A_BACK := 4
const A_LUNGE := 7
const A_TURN := 9
const A_DEATH := 11
const FLAGS_BODY := 0x40000009
const PIVOT := Vector2(60.0, 128.0)   # every frame: pivot (60, 128) = the exe position; the body box ends at pivot y 0 (feet)

var sub := 0                      # +0x44c4
var timer := 0.0                  # +0x44d0
var burst_timer := 0.0            # +0x44d4
var walk_cur := 0.0               # +0x44d8
var walk_prev := 0.0              # +0x44dc
var home := Vector2.ZERO          # +0x44e0 / +0x44e4
var spotted := false              # +0x44ea
var lunging := false              # +0x44eb
var anim_ended := false           # part record +0x28
var voice_played := false

func _init() -> void:
	part_layer = 3; part_depth = 10000.0; pal_row = 5   # Load 0x88e11650: depth u16 +0x43fe x 0.002 + 10000 (0x88e31428), record +0x5c = 5 (palette shift 5)
	walker = true
	dying_state = S_DYING
	drop_done = true              # event 4 of this class is the hit-region push, not the spawn drop

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	origin_shift = -PIVOT        # canvas-origin OPD: draw and boxes relative to the pivot
	# gravity: the DLL never calls vt+0x28c, so the host default (+0x11d = 1, copied into the DLL by the Init sync-in) stays: gravity ON under the base resolve (CONFIRMED 2026-11-09, DLC_ENEMIES.md "Gravity default and the snap list")
	spr.animation_finished.connect(func() -> void: anim_ended = true)

func _init_state() -> void:      # Init 0x88e11728: dir / flip from the facing vector, body rect from OPD frame 0 box 0 (+0x298 = 0, +0x2af), home point
	flags = FLAGS_BODY
	_init_common()
	_face(1.0 if facing >= 0 else -1.0)
	_set_anim(A_IDLE, true)
	register_snap_frame(0, PIVOT, dir >= 0.0)   # Init: snap list +0x2af = 1, +0x298 = 0: box 0 of OPD frame 0 about the frame pivot, as is (no +1 / -1), mirrored with the flip 2 (READ 2026-11-09)
	home = position

func _face(v: float) -> void:    # 0x88e11890: the sign of the argument sets dir and the part flip (2 = mirrored when facing right)
	dir = 1.0 if v >= 0.0 else -1.0
	facing = int(dir)
	_place_sprite()

func _set_anim(a: int, loop: bool, t0 := 0.0) -> void:   # vt+0x31c(f1, part 0, anim, loop): time f1, ended 0
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_ended = false
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	var ticks := t0 * OpdLoader.TICK_RATE
	var f := 0
	var cnt := sf.get_frame_count(n)
	while f < cnt - 1 and ticks >= sf.get_frame_duration(n, f):
		ticks -= sf.get_frame_duration(n, f)
		f += 1
	spr.set_frame_and_progress(f, ticks / maxf(sf.get_frame_duration(n, f), 0.0001))
	_place_sprite()

func _anim_id() -> int:          # vt+0x390(0)
	return int(String(spr.animation).substr(1))

func _detect(rx: float, ry: float, f3: float) -> bool:   # 0x88e11920: same room, target set, box test; f3 = 0 latches, else the target must be ahead of f3
	var tp := _tp()
	if target != null and _room(position) == _room(tp):
		var dx := tp.x - position.x
		var dy := tp.y - position.y
		if f3 == 0.0:
			if spotted or (absf(dx) <= rx and absf(dy) <= ry):
				spotted = true
				return true
		elif absf(dx) <= rx and absf(dy) <= ry and dx * f3 >= 0.0:
			return true
	else:
		spotted = false
	return false

func _next(s: int) -> void:
	state = s
	clock = 0.0
	sub = 0

func _think(dt: float) -> void:  # Update 0x88e11790
	_sync_in()
	if done:
		return
	if death_flag:
		death_flag = false
		_next(S_DYING)
	match state:
		S_NEW:
			_next(S_IDLE)
		S_IDLE:
			if hit_flag or _idle(dt):
				_next(S_CHASE)
		S_CHASE:
			if _chase(dt):
				_next(S_ATTACK)
		S_ATTACK:
			if _attack(dt):
				_next(S_IDLE)
		S_DYING:
			if _die(dt):
				_next(S_DEAD)
				done = true
				removed = true   # INFERRED: the DLL never requests removal (vt+0x29c)
	hit_flag = false

func _idle(dt: float) -> bool:   # 0x88e11b58
	if sub == 0:
		vel = Vector2.ZERO
		if _anim_id() != A_IDLE or anim_ended:
			_set_anim(A_IDLE, true)
		timer = rng.randf() + WALK_TIME
		sub = 1
	elif sub == 1:
		clock += dt
		if clock >= timer:
			sub = 0
			clock = 0.0
			if _detect(SEE_X, SEE_Y, 0.0):
				return true
	return false

func _chase(dt: float) -> bool:  # 0x88e11cb8 (state 2): nothing happens while airborne except a reset to sub 0
	if airborne:
		sub = 0
		vel = Vector2.ZERO
		return false
	var tp := _tp()
	match sub:
		0:
			vel = Vector2.ZERO
			if (tp.x - position.x) * dir >= 0.0:
				sub = 2
			else:
				_set_anim(A_TURN, false)
				sub = 1
		1:
			if anim_ended:
				_face(-dir)
				_set_anim(A_IDLE, true)
				sub = 2
		2:
			var spd := SPEED_HARD if hard else SPEED
			var m := 1.0
			if absf(position.x - home.x) <= HOME_RANGE:
				if walk_cur == 0.0 or walk_cur != walk_prev:
					if rng.randi_range(0, 999) < 500:   # callback +0x43f0 (int) mod 1000 < 500
						m = -1.0
				else:
					m = -walk_cur
				walk_prev = walk_cur
				walk_cur = m
			elif home.x < position.x:
				m = -1.0
			var vx := m * spd
			_face(tp.x - position.x)
			if _detect(NEAR_X, NEAR_Y, vx):
				vel = Vector2.ZERO
				return true
			var a := A_WALK
			if dir * m < 0.0:
				a = A_BACK
				vx *= 0.5
			_set_anim(a, true)
			vel = Vector2(vx, 0.0)
			p_floor = true
			p_floor_ofs = Vector2(m * FLOOR_AHEAD, FLOOR_DY)
			timer = rng.randf() + WALK_TIME
			sub = 3
		3:
			clock += dt
			if clock >= timer or _detect(NEAR_X, NEAR_Y, vel.x) or r_floor == 0:
				vel = Vector2.ZERO
				if hard:
					return true
				_set_anim(A_IDLE, true)
				clock = 0.0
				timer = STOP_WAIT
				sub = 4
		4:
			clock += dt
			if clock >= timer:
				return true
	return false

func _attack(dt: float) -> bool: # 0x88e12098
	var tp := _tp()
	if sub == 0:
		lunging = false
		vel = Vector2.ZERO
		if dir * (tp.x - position.x) < 0.0:
			return true
		if absf(tp.x - position.x) >= ATTACK_RANGE:
			return true
		_set_anim(A_WIND1, true)
		sub = 1
	elif sub == 1:
		clock += dt
		var a := _anim_id()
		if a == A_WIND2:
			if clock < WIND:
				return false
			clock = 0.0
			_set_anim(A_LUNGE, false)
		elif a == A_WIND1:
			if clock < WIND:
				return false
			clock = 0.0
			_set_anim(A_WIND2, true)
		elif a == A_LUNGE:
			if not anim_ended or vel.x != 0.0:
				if not lunging:   # the compare with DAT 0x88e31454 (= 0) is always passed
					vel.y = 0.0
					lunging = true
					vel.x = dir * LUNGE_V
				elif vel.x != 0.0:
					vel.x += dir * -LUNGE_DECEL * dt
					if vel.x * dir <= 0.0:
						vel.x = 0.0
				return false
			return true
		else:
			return true
	return false

func _die(dt: float) -> bool:    # 0x88e122a8
	if sub == 0:
		if _anim_id() == A_TURN:
			_face(-dir)
		vel = Vector2.ZERO
		_set_anim(A_DEATH, false, DEATH_ANIM_T)
		burst_timer = 0.0
		sub = 1
		if not voice_played:
			voice_played = true
			SePlayer.play_cue(VOICE, position)   # sound record {"VX_EN_ANFAUGLIR", x, y}; cue from the DLC bank VX_ENEMY_ANFAUGLIR (se.json)
	elif sub == 1:
		var c := int((DEATH_FADE - clock) * 255.0) & 0xff
		var v := float(c) / 255.0
		spr.modulate = Color(v, v, v, v)   # vt+0x2f4(part 0, colour 0xAAAAAAAA)
		var t := clock + dt
		clock = t
		if t >= DEATH_FADE:
			spr.visible = false
			return true
		if burst_timer < DEATH_TICK:
			burst_timer += dt
		else:
			_burst()
			burst_timer = 0.0
	return false

func _burst() -> void:           # 3 effect records {type 0, kind 4, blend 1} (default 0x88e1.. initialiser: p_com00 anim 4, additive) at x + frand(-40, 40), y + frand(-60, 0), SE 0x38 at the object
	var par := get_parent()
	if par == null:
		return
	for i in 3:
		var px := rng.randf_range(-40.0, 40.0) + position.x
		var py := rng.randf_range(-60.0, 0.0) + position.y
		DllPuff.record(par, 0, 4, Vector2(px, py), 0, z_index)
	SePlayer.play(SE_DEATH, position)

func boxes() -> Array:
	if state >= S_DYING:
		return []
	return super.boxes()

func hurt_boxes() -> Array:
	if state >= S_DYING:
		return []
	return super.hurt_boxes()

func _reset() -> void:
	super._reset()
	sub = 0
	walk_cur = 0.0
	walk_prev = 0.0
	spotted = false
	lunging = false
	voice_played = false
	spr.modulate = Color(1, 1, 1, 1)
