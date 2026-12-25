# DLL_PSgaibon (Extra Stage "Lord of Flies" winged demon, sprite set `gyaibo`), docs/enemies/DLL_PSgaibon.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs):
# PE base 0x88d80000 (code from 0x88d90000), factory name "DLL_PSgaibon", vtable 0x88d81db8, preload spec 0x88d91638 (vt+0x4), Load 0x88d916f8 (vt+0x8), Init 0x88d91830 (vt+0xc,
# face by the set.dat facing), Update 0x88d91850 (vt+0x1c), states 0x88d91b28 (1 idle) / 0x88d91bf8 (2 approach) / 0x88d91f78 (3 shoot) / 0x88d922c8 (4 enrage) / 0x88d923b8 (5 death),
# face helper 0x88d91a08, detect helper 0x88d91a80, damaged-alive 0x88d91a60 (flag +0x44f8), death 0x88d91a70 (flag +0x44f9).
# Fields: +0x44c0 state, +0x44c4 sub, +0x44c8 locked target handle, +0x44cc shots fired, +0x44d0 dir, +0x44d4 clock, +0x44d8 idle wait (1.0 / Hard 0.5), +0x44dc speed,
# +0x44e0 speed cap (77.922 / Hard 89.91), +0x44e4 heading angle, +0x44e8 side offset (+-50), +0x44ec face timer, +0x44f0 shot timer, +0x44f4 burst timer, +0x44fa ENRAGED, +0x44fb "seen".
# A flier without gravity or terrain probes: it flies toward a point 50 px beside / above the player on a heading that turns 0.05 rad per update, brakes, fires a burst of shots
# (type 0xb id 3), and at HP < 50 % (on a hit) turns red (palette ramp) and fires faster.
class_name EnemyDllPSgaibon extends EnemyDllBase
const S_NEW := 0
const S_IDLE := 1
const S_APPROACH := 2
const S_SHOOT := 3
const S_ENRAGE := 4
const S_DYING := 5
const S_DEAD := 6
const SEE_X := 100.0              # detect 0x88d91a80 (0x88d81cf0 / 0x88d81cf4), same room only
const SEE_Y := 200.0
const SPEED_MAX := 77.922         # 0x88db11bc, Hard 89.91 (0x88db11c0)
const SPEED_MAX_HARD := 89.91
const WAIT := 1.0                 # idle wait, Hard 0.5 (0x88d81cec)
const WAIT_HARD := 0.5
const SIDE := 50.0                # aim point = target + (-+50, -50)
const ARRIVE := 20.0              # approach ends the steering within 20 px of the aim point
const ACCEL := 59.94              # 0x88db11c4
const BRAKE := 179.82             # 0x88db11c8
const TURN := 0.05                # rad per update (0x88d81d04)
const FACE_TIME := 0.3            # facing refresh from vx
const APPROACH_MAX := 3.0
const SHOOT_RANGE := 200.0        # state 3 starts only within 200 px of the target
const SHOOT_END := 2.5
const RECOIL := 29.97             # recoil drift (dir x -29.97, -29.97), decays to 0 once the burst is done
const ENRAGE_TIME := 1.0          # variant = int(t x 6), 6 at the end
const DEATH_TIME := 3.0
const DEATH_TICK := 0.1
const FLAGS_BODY := 0x40000009
const SE_ENRAGE := 0x218
const SE_DEATH := 0x217
const SE_PUFF := 0x38
# shot table 0x88db1204, stride 0x18 (normal / enraged): count, spec flags, power factor, interval, start offset
const SHOT_N := [5, 10]
const SHOT_FLAGS := [0x4000010a, 0x40000102]
const SHOT_POWER := [1.2, 1.5]
const SHOT_GAP := [0.3, 0.08]
const SHOT_OFS := [Vector2(20.0, 10.0), Vector2(10.0, 0.0)]

var sub := 0
var lock := -1                    # +0x44c8
var shots_fired := 0              # +0x44cc
var timer_face := 0.0             # +0x44ec
var shot_t := 0.0                 # +0x44f0
var burst_t := 0.0                # +0x44f4
var speed := 0.0                  # +0x44dc
var speed_max := SPEED_MAX
var ang := 0.0                    # +0x44e4
var side := 0.0                   # +0x44e8
var wait := WAIT
var enraged := false              # +0x44fa
var seen := false                 # +0x44fb
var variant := 0                  # part record +0x5c
var shots_requested := 0          # shot records the DLL pushed (type 0xb, id 3 = DllShotPsGaibon)
var shots: Array = []             # spawned DllShotPsGaibon nodes (tests)
var spawn_shot: Callable = Callable()   # stage_objects: adds the shot to the stage and the damage list
var shot_log: Array = []          # each pushed record {pos, enraged, flags, power, face_left}

func _init() -> void:
	part_layer = 3; part_depth = 25000.0   # Load: depth u16 +0x43fe x 0.002 + 25000 (0x88db1594), layer default 3
	dying_state = S_DYING
	drop_done = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	sf = OpdLoader.load_object(dir_path, true)   # per-frame pivot (59, 74): the pivot is the exe position
	spr.sprite_frames = sf
	set_gravity(false)

func _init_state() -> void:      # Load 0x88d916f8 + Init 0x88d91830
	flags = FLAGS_BODY
	_init_common()
	speed_max = SPEED_MAX_HARD if hard else SPEED_MAX
	wait = WAIT_HARD if hard else WAIT
	_face(float(facing) if facing != 0 else 1.0)

func _face(v: float) -> void:    # 0x88d91a08: sign of f1 -> dir and the part flip (< 0: left, flip 0; else right, flip 2 = mirrored)
	dir = -1.0 if v < 0.0 else 1.0
	facing = int(dir)
	_place_sprite()

func _set_anim(a: int, loop: bool) -> void:   # vt+0x31c(0, part 0, anim, loop)
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_ended = false
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

var anim_ended := false

func _anim_id() -> int:
	return int(String(spr.animation).substr(1))

func _set_variant(v: int) -> void:   # part record +0x5c -> part vt+0x6c = sprite +0x54 palette shift (EnemyDllBase.set_palette_row, 2026-11-08)
	variant = v
	set_palette_row(v)

func _detect() -> bool:          # 0x88d91a80
	var tid := _target_id()
	if tid == -1:
		lock = -1
		return false
	if lock != -1:
		if lock != tid:
			lock = -1
			return false
		return true
	var tp := _tp()
	if seen or (target != null and _room(position) == _room(tp) and absf(tp.x - position.x) <= SEE_X and absf(tp.y - position.y) <= SEE_Y):
		lock = tid
		return true
	return false

func _next(s: int) -> void:
	state = s
	clock = 0.0
	sub = 0

func _think(dt: float) -> void:  # Update 0x88d91850
	if done:
		return
	if not death_flag:
		if hit_flag and not enraged and hp < max_hp * 0.5:
			enraged = true
			_next(S_ENRAGE)
	else:
		death_flag = false
		_next(S_DYING)
	match state:
		S_NEW:
			_next(S_IDLE)
		S_IDLE:
			if hit_flag or _idle(dt):
				_next(S_APPROACH)
				lock = _target_id()
		S_APPROACH:
			if _approach(dt):
				_next(S_SHOOT)
		S_SHOOT:
			if _shoot(dt):
				_next(S_IDLE)
		S_ENRAGE:
			if _enrage(dt):
				_next(S_IDLE)
		S_DYING:
			if _die(dt):
				state = S_DEAD
				clock = 0.0
				sub = 0
		S_DEAD:
			vel = Vector2.ZERO
			done = true
			removed = true   # INFERRED: the DLL never requests removal (vt+0x29c)
	if state > S_IDLE:
		seen = true
	hit_flag = false

func _idle(dt: float) -> bool:   # 0x88d91b28
	if sub == 0:
		vel = Vector2.ZERO
		if _anim_id() != 0 or not spr.is_playing():
			_set_anim(0, true)
		sub = 1
	elif sub == 1:
		clock += dt
		if clock >= wait and _detect():
			return true
	return false

func _approach(dt: float) -> bool:   # 0x88d91bf8
	var tp := _tp()
	if sub == 0:
		side = -SIDE if tp.x - position.x > 0.0 else SIDE
		ang = PI if (side + tp.x) - position.x <= 0.0 else 0.0
		speed = 0.0
		vel = Vector2.ZERO
		_face((side + tp.x) - position.x)
		timer_face = 0.0
		sub = 1
	elif sub == 1:
		var aim := Vector2(side + tp.x, tp.y - SIDE)
		var d := aim - position
		if _detect() and d.length() > ARRIVE:
			speed = minf(speed + ACCEL * dt, speed_max)
			if d.x * d.x + d.y * d.y >= 0.00001:
				var a := atan2(d.y, d.x)
				var diff := a - ang
				if diff > PI or diff < -PI:
					if TAU - absf(diff) < TURN:
						ang = a
					elif diff <= 0.0:
						ang += TURN
					else:
						ang -= TURN
				elif absf(diff) < TURN:
					ang = a
				elif diff <= 0.0:
					ang -= TURN
				else:
					ang += TURN
				if ang > PI:
					ang -= TAU
				elif ang < -PI:
					ang += TAU
				vel = Vector2(cos(ang), sin(ang)) * speed
				timer_face += dt
				if timer_face > FACE_TIME:
					timer_face = 0.0
					_face(vel.x)
			clock += dt
			if clock > APPROACH_MAX:
				sub = 2
		else:
			sub = 2
	else:
		speed -= BRAKE * dt
		if speed > 0.0:
			vel = Vector2(cos(ang), sin(ang)) * speed
			_face(vel.x)
			return false
		speed = 0.0
		vel = Vector2.ZERO
		return true
	return false

func _shoot(dt: float) -> bool:  # 0x88d91f78
	if sub == 0:
		vel = Vector2.ZERO
		if _detect():
			var tp := _tp()
			if (tp - position).length() <= SHOOT_RANGE:
				_set_anim(1, true)
				_face(tp.x - position.x)
				shot_t = 0.0
				shots_fired = 0
				sub = 1
				vel = Vector2(dir * -RECOIL, -RECOIL)
				return false
		return true
	var i := 1 if enraged else 0
	if shot_t >= SHOT_GAP[i] and shots_fired < SHOT_N[i]:
		shot_t = 0.0
		shots_fired += 1
		_push_shot(i)
	shot_t += dt
	if shots_fired >= SHOT_N[i]:   # the recoil drift decays to 0
		if vel.x != 0.0:
			var nx := vel.x + dir * RECOIL * dt
			vel.x = 0.0 if (vel.x * nx < 0.0 or absf(nx) <= 0.00001) else nx
		if vel.y != 0.0:
			var ny := vel.y + RECOIL * dt
			vel.y = 0.0 if (vel.y * ny < 0.0 or absf(ny) <= 0.00001) else ny
	clock += dt
	if clock >= SHOOT_END:
		_set_anim(0, true)
		vel = Vector2.ZERO
		return true
	return false

func _push_shot(i: int) -> void:
	# spec {type 0xb, id 3, pos (x + ofs.x x dir, y + ofs.y), word 8 = enraged, flags, power = vt+0x260 x factor, life 5} -> DllShotPsGaibon (dllshotPSgaibonshot)
	shots_requested += 1
	var at := position + Vector2(SHOT_OFS[i].x * dir, SHOT_OFS[i].y)
	shot_log.append({"own": position, "pos": at, "enraged": enraged, "flags": SHOT_FLAGS[i], "power": SHOT_POWER[i], "face_left": dir < 0.0})
	var shot := DllShotPsGaibon.make(at, dir < 0.0, enraged, atk * SHOT_POWER[i], rng, SHOT_FLAGS[i])
	shot.is_solid = is_solid
	shots.append(shot)
	if spawn_shot.is_valid():
		spawn_shot.call(shot)
	elif get_parent() != null:
		get_parent().add_child(shot)

func _enrage(dt: float) -> bool: # 0x88d922c8
	if sub == 0:
		_set_anim(7, true)
		vel = Vector2.ZERO
		SePlayer.play(SE_ENRAGE, position)
		sub = 1
	else:
		var c := clock + dt
		clock = c
		if c >= ENRAGE_TIME:
			_set_variant(6)
			return true
		_set_variant(int(c * 6.0))
	return false

func _die(dt: float) -> bool:    # 0x88d923b8
	if sub == 0:
		vel = Vector2.ZERO
		_set_anim(3, false)
		burst_t = 0.0
		SePlayer.play(SE_DEATH, position)
		sub = 1
	else:
		vel.y += ACCEL * dt   # falls: v.y += 59.94 dt
		var v := float(int((DEATH_TIME - clock) / DEATH_TIME * 255.0) & 0xff) / 255.0
		spr.modulate = Color(v, v, v, v)   # colour int = (a, a, a, a)
		clock += dt
		if clock >= DEATH_TIME:
			spr.visible = false
			return true
		if burst_t < DEATH_TICK:
			burst_t += dt
		else:
			_burst()
			burst_t = 0.0
	return false

const PUFF_ANIM := 5   # record type 0, kind 5: fixed anim (ctor table 0x8222d4d0 {0,1,2,3,4,5,10,11}, death puffs 0x88d923b8)

func _burst() -> void:           # 3 p_com00 fire puffs (record type 0, kind 5 = anim 5) at x + frand(-28, 28), y + frand(-28, 28), SE 0x38
	var par := get_parent()
	if par == null:
		return
	for i in 3:
		var px := rng.randf_range(-28.0, 28.0) + position.x
		var py := rng.randf_range(-28.0, 28.0) + position.y
		FxSprite.spawn(par, PUFF_ANIM, Vector2(px, py))
	SePlayer.play(SE_PUFF, position)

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
	lock = -1
	enraged = false
	seen = false
	speed = 0.0
	spr.modulate = Color(1, 1, 1, 1)
	_set_variant(0)
