# DLL_Ryukotsu (Extra Stage "The Legend of Fuma", 3-form skeleton: small skeleton -> spear skeleton -> the big dragon-bone "Ryukotsuki"), docs/enemies/DLL_Ryukotsu.md.
# Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs): base 0x8bf00000, factory name "DLL_Ryukotsu" (object 0x4568), vtable 0x8bf01ed0, Load 0x8bf11b38 (vt+0x8),
# Init 0x8bf11e20 (vt+0xc), event-4 pre-update 0x8bf11ed0 (vt+0x14: hit regions + HP clamp), pre-think 0x8bf11fa0 (vt+0x18), Update 0x8bf11ff8 (vt+0x1c), damaged-alive 0x8bf12fe0 (vt+0x7c),
# state change 0x8bf12360, flip 0x8bf12550, hit regions 0x8bf12610, burst init 0x8bf12938 / step 0x8bf129e8, aim point 0x8bf12ea8, states: 0 0x8bf13060, 2 0x8bf13138, 3 0x8bf137d0,
# 4 0x8bf13938, 6 0x8bf13a38, 7 0x8bf13ef0, 8 0x8bf14030, 10 0x8bf14140 (sub 2 0x8bf14858, sub 3 0x8bf14d08 + aim 0x8bf14ae8, sub 4 0x8bf15210 + 0x8bf15138), 11 0x8bf14700, step 0x8bf14800.
# Fields: +0x44c0 state, +0x44c4 sub, +0x44c8 last pick, +0x44d0 repeat, +0x44e0 pick byte, +0x44e1..e3 aim bytes, +0x44e4 previous pick byte, +0x44e8 dir, +0x44ec / +0x44f0 timers,
# +0x44f4.. speed table (0x8bf31188, Hard +0x1c), +0x4518 / +0x451c = 0.8 / 0.6 x max HP, +0x4522 started, +0x4524 blink, +0x4525 / +0x4526 latches, +0x4528 / +0x452c home point.
# HP phases: HP is clamped at 0.8 x max while state < 4 and 0.6 x max while state <= 7 (the host's death is undone every frame); reaching them starts the transform states 3 / 7.
class_name EnemyDllRyukotsu extends EnemyDllBase
const S_NEW := 0
const S_F1 := 2
const S_T1 := 3          # form 1 -> 2: burst, then the spear skeleton appears
const S_F2_INTRO := 4
const S_F2 := 6
const S_T2 := 7          # form 2 -> 3: burst, then the dragon bone appears
const S_F3_INTRO := 8
const S_F3 := 10
const S_DEATH := 11
const S_GONE := 12
const FUMA_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const BURST_ANIM := "a005"           # fumacom anim 5 "boss bakuhatsu"
const PHASE1 := 0.8                  # 0x8bf01cd4
const PHASE2 := 0.6                  # 0x8bf01cd8
const F3_LOW := 0.4                  # 0x8bf01cdc: Hard form 3 pick 3 when hp < 0.4 max
const POWER_K := 1.2                 # 0x8bf01cf4
# speed table 0x8bf31188 (normal) / 0x8bf311a4 (Hard): hold, form 1 walk, form 1 jump vy, form 2 walk, (0), form 3 step, (0)
const T_HOLD := [0.4, 0.3]
const T_WALK1 := [59.94, 89.91]
const T_JUMP := [-299.7, -329.67]
const T_WALK2 := [29.97, 29.97]
const T_STEP := 16.0
const STEP_MIN := 3880.0             # 0x8bf01ce4 / ce8: the form 3 steps bounce at these x
const STEP_MAX := 4170.0
const CENTER_X := 4055.0             # 0x8bf01ce0
const VANISH_X0 := 3724.0            # 0x8bf01cec: form 1 pick 3 reappears at 3724 + k x 62.28571 (k = rand & 7)
const VANISH_DX := 62.28571
const SHOT_X_MIN := 3710.0           # 0x8bf01d0c / d10: the falling shots stay inside the arena
const SHOT_X_MAX := 4180.0
const PROBE_L := Vector2(-16.0, -16.0)
const PROBE_R := Vector2(16.0, -16.0)
const FLAGS_BODY := 0x40000009
const BURST_TAB := [[0.0, -16.0], [-8.0, -16.0], [8.0, -40.0], [0.0, -50.0], [0.0, -80.0], [-20.0, -110.0], [-40.0, -140.0]]   # 0x8bf01e44 (x, y) pairs
const PICK_W := [[1, 100], [2, 400], [3, 250], [4, 250]]   # 0x8bf01e8c: (pick, weight) over rand % 1000
const SHOT_IDS := [0x56, 0x58, 0x59]    # 0x8bf01eac
const SHOT_FLAGS := [0x1000, 0x80, 0x1000]   # 0x8bf01d14 (| 0x4000000a)
const SE_BURST := 0x35
const SE_APPEAR := 0x28
const SE_SLAM := 0x12d

var sub := 0
var last_pick := 0              # +0x44c8
var repeat := 0                 # +0x44d0
var pick_byte := 0              # +0x44e0
var prev_byte := 0              # +0x44e4
var aim_bytes := [0, 0, 0]      # +0x44e1..e3 (half-degree units)
var timer_a := 0.0              # +0x44ec
var timer_b := 0.0              # +0x44f0
var latch_a := false            # +0x4525
var latch_b := false            # +0x4526
var started := false            # +0x4522 (room reached once)
var blink := false              # +0x4524
var blink_n := 0                # +0x44d4
var home := Vector2.ZERO        # +0x4528 / +0x452c
var thr1 := 0.0
var thr2 := 0.0
var box_on := true              # +0x1e4 (vt+0x9c)
var mirrored := false           # part 0 flip != 0
var burst_n := 0                # +0x44d8
var burst_base := 0             # +0x44dc
var burst_clock := 0.0          # +0x44f8
var burst_emit := 0.0           # +0x44fc
var anim_ended := false         # part 0 record +0x28
var flag_3e := false            # +0x3e (set once started; host boss flag, FcDraPet doc)
var flag_3f := false            # +0x3f (death sequence started)
var flag_41 := false            # +0x41 (death sequence finished: the wrapper reads it as host +0x1d3 = finished, the boss chest wakes; INFERRED the removal request)
var finished := false           # host +0x1d3 (read by StageObjects._stage_boss_done)
var shots_requested := 0
var shot_log: Array = []        # {type, id, pos, vel, mode, flags, power, life, face_left}
var spawn_shot: Callable = Callable()   # stage: adds a shot node to the stage and the damage list (StageObjects wires it)
var shots: Array = []            # shot nodes spawned (id 0x59 = DllShotFumaSoul)
var regions: Array = []         # hit regions pushed by the last pre-update: {rect, flags}
var parts: Array = []           # parts 1..4: fumacom anim 5 explosion sprites
var part_ended := [false, false, false, false]
var sounds: Array = []          # SE ids pushed (test hook)
var burst_effects := 0          # effect records pushed (test hook)

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Load: depth u16 +0x43fe x 0.002 + 10000 (0x8bf31508)
	walker = true
	boss = true   # ctor 0x8bf113f0: DLL +0x3d = 1 -> host +0xec: the stage boss of 00_11 (first boss-flagged spawn), boss statScale row, boss cue on +0x3e / stop on +0x3f
	dying_state = S_DEATH
	drop_done = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	spr.animation_finished.connect(func() -> void: anim_ended = true)
	spr.animation_looped.connect(func() -> void: anim_ended = true)
	_make_parts()
	_load_state()

func _make_parts() -> void:   # Load: parts 1..4 = vt+0x388(5, 0, 1): fumacom anim 5 once, flag +0x2a, hidden
	var fsf := OpdLoader.load_object(FUMA_DIR)
	for i in 4:
		var s := StepSprite.new()
		s.sprite_frames = fsf
		s.material = OpdLoader.make_material(FUMA_DIR)
		s.centered = false
		s.z_index = 1
		s.visible = false
		fsf.set_animation_loop(BURST_ANIM, false)
		add_child(s)
		var k := i
		s.animation_finished.connect(func() -> void: part_ended[k] = true)
		s.frame_changed.connect(_place_parts)
		parts.append(s)

var part_off := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]

func _place_parts() -> void:   # part records 1..4: draw offset +0x40 / +0x44, flip 0
	for i in 4:
		var s: AnimatedSprite2D = parts[i]
		if s == null or s.sprite_frames == null or not s.sprite_frames.get_meta("offsets").has(BURST_ANIM):
			continue
		var o: Vector2 = s.sprite_frames.get_meta("offsets")[BURST_ANIM][s.frame]
		SpriteFlip.place(s, o + part_off[i], false, 0.0)

func _load_state() -> void:   # Load 0x8bf11b38
	thr1 = max_hp * PHASE1
	thr2 = max_hp * PHASE2
	started = false
	blink = false
	# gravity: no write here. The host default (+0x11d = 1, handed to the DLL by the Init sync-in) stays on until the first transform (state 3 lowers it): CONFIRMED 2026-11-09
	_state(S_NEW)

func _init_state() -> void:   # Init 0x8bf11e20: flip from the set.dat facing, snap list flag, home point
	flags = FLAGS_BODY
	_anim(14, 1.0)
	_set_dir(1.0 if facing >= 0 else -1.0)
	register_snap_frame(1, Vector2.ZERO, mirrored)   # Init: snap list +0x2af / +0x298 = 1 -> box 0 of frame 1 (-7, -32, 14, 32), registered as is (EnemyDllBase.register_snap_frame)
	home = position
	_preload()

func _preload() -> void:   # vt+0x4 0x8bf115b8: four preload records {type 0xb, id 5?, flags 0x40000042} (the shot DLL warm-up); the host shot object is unread
	pass

func _t(tab: Array) -> float:
	return tab[1] if hard else tab[0]

func _anim_id() -> int:
	return int(String(spr.animation).substr(1))

func _restart(a: int, loop: bool) -> void:   # vt+0x31c(0.0, 0, anim, loop): restart part 0
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_ended = false
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _set_dir(v: float) -> void:   # 0x8bf12550: dir = +-1; part flip 2 (mirrored) when v >= 0, forced 0 while the current anim is 4..10
	dir = 1.0 if v >= 0.0 else -1.0
	var a := _anim_id()
	mirrored = dir > 0.0 and not (a > 3 and a <= 10)
	facing = 1 if mirrored else -1
	_place_sprite()

func _show(v: bool) -> void:   # vt+0x2ec(0, v)
	spr.visible = v

func _sound(id: int) -> void:   # Function_8BF17378: sound record {id, x, y}
	sounds.append(id)
	SePlayer.play(id, position)

func _frand(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func _rr() -> int:   # the host rand callback (+0x43f4) value >> 3 where the DLL shifts it
	return rng.randi() & 0x1fffffff

# ---- 0x8bf12360: state change (offline: the requested state is taken at once)
func _state(s: int) -> void:
	if s == 3 or s == 7 or (s > 10 and s < 13):
		last_pick = 0
		repeat = 0
		prev_byte = 0
	state = s
	sub = 0
	pick_byte = 0
	timer_a = 0.0
	timer_b = 0.0
	latch_a = false
	latch_b = false
	blink = false
	_show(true)
	for p in parts:
		p.visible = false
	for i in 4:
		part_ended[i] = false
	if s == S_GONE:
		box_on = false
		_show(false)
	else:
		box_on = true

# ---- vt+0x14 (event 4 pre-update every frame): hit regions 0x8bf12610 + the HP clamp
func _pre_update() -> void:
	regions.clear()
	_update_flag_42()
	if spr.visible and hp > 0.0:
		_push_regions()
	_clamp_hp()

func _clamp_hp() -> void:   # 0x8bf11ed0 / 0x8bf12fe0: hp never goes below 0.8 max (state < 4) / 0.6 max (state <= 7)
	var thr := 0.0
	if state < 4:
		thr = thr1
	elif state <= 7:
		thr = thr2
	else:
		return
	if hp < thr:
		hp = thr

func _region(ax: float, ay: float, bx: float, by: float, fl: int) -> void:
	var x0 := minf(ax, bx)
	var y0 := minf(ay, by)
	regions.append({"rect": Rect2(x0, y0, absf(bx - ax), absf(by - ay)), "flags": fl})

func _push_regions() -> void:
	var a := _anim_id()
	var x := position.x
	var y := position.y
	if a == 3 or a == 12:
		_region(x + dir * 10.0, y - 30.0, x + dir * 30.0, y - 5.0, 0x40000018)
	elif a == 13:
		_region(x + dir * 10.0, y - 50.0, x + dir * 30.0, y - 25.0, 0x40000018)
	elif a >= 4 and a <= 10:
		_region(x - 30.0, y - 110.0, x + 30.0, y, 0x40020011)
		_region(x - 40.0, y - 150.0, x + 10.0, y - 110.0, 0x40020011)
		_region(x - 70.0, y - 150.0, x - 40.0, y - 110.0, 0x40020001)

func _think(dt: float) -> void:   # Update 0x8bf11ff8
	_sync_in()
	if done:
		return
	_pre_update()
	var dead := hp <= 0.0
	if not dead or state > 10:
		if hp > thr2 or state > 6:
			if not (hp > thr1 or state > 2):
				_state(S_T1)
		else:
			_state(S_T2)
	else:
		_state(S_DEATH)
	var fin := false
	match state:
		S_NEW:
			fin = _s_new(dt)
			if fin:
				_state(S_F1)
		S_F1:
			if _s_f1(dt):
				_state(S_F1)
		S_T1:
			if _s_t1(dt):
				_state(S_F2_INTRO)
		S_F2_INTRO:
			if _s_intro(dt, 3):
				_state(S_F2)
		S_F2:
			if _s_f2(dt):
				_state(S_F2)
		S_T2:
			if _s_t2(dt):
				_state(S_F3_INTRO)
		S_F3_INTRO:
			if _s_f3_intro(dt):
				_state(S_F3)
		S_F3:
			if _s_f3(dt):
				_state(S_F3)
		S_DEATH:
			if _s_death(dt):
				_state(S_GONE)
	hit_flag = false
	if blink:
		_show((blink_n & 3) < 2)
		blink_n += 1

# ---- state 0 (0x8bf13060): wait for the player's room, 1.0 s
func _s_new(dt: float) -> bool:
	if sub == 0:
		sub = 1
		vel = Vector2.ZERO
		return false
	if sub == 1:
		if _room(position) == _room(_tp()) and not started:
			sub = 2
			started = true
			flag_3e = true
		return false
	timer_a += dt
	return timer_a >= 1.0

func _wall_turn() -> void:   # the walk / jump wall test: vx against a wall -> vx = -vx, dir = -dir (0x8bf12550(-dir))
	if (vel.x < 0.0 and r_wall_l != 0) or (vel.x > 0.0 and r_wall_r != 0):
		vel.x = -vel.x
		_set_dir(-dir)

func _probes_on() -> void:
	p_wall_l = true
	p_wall_r = true
	p_wall_l_ofs = PROBE_L
	p_wall_r_ofs = PROBE_R

func _shot(type: int, id: int, pos: Vector2, v: Vector2, mode: int, fl: int, life := 5.0) -> void:   # Function_8BF17128: a 0x3c-byte shot record (host shot object unread)
	shots_requested += 1
	var rec := {"type": type, "id": id, "pos": pos, "vel": v, "mode": mode, "flags": fl, "power": float(atk) * POWER_K, "life": life, "face_left": dir < 0.0}
	shot_log.append(rec)
	if type == 0 and id == 0x59:   # dllshotSoulFumaRyukibi, mode 0 = the head
		shots.append(DllShotFumaSoul.emit(self, rec))
	elif type == 0 and id == 0x56:   # dllshotSoulFumaDokugan, mode 0 = the head
		shots.append(DllShotFumaDokugan.emit(self, rec))
	elif type == 0 and id == 0x58:   # dllshotSoulFumaKyokotsu, mode 2 = the ceiling rain drop (not breakable; the dragon's slam / falling row)
		shots.append(DllShotFumaKatana.emit(self, rec))
	elif type == 0xb and id == 4:   # dllshotFumaRyukotsushot (forms by the mode word byte 0)
		shots.append(DllShotFumaRyukotsu.emit(self, rec))

# ---- state 2 (0x8bf13138): form 1 AI
func _s_f1(dt: float) -> bool:
	if sub == 0:
		var d := 1.0 if _tp().x - position.x > 0.0 else -1.0
		_set_dir(d)
		var pick := 0
		if last_pick == 2 and repeat < 2:
			pick = 2
		else:
			var r := _rr() & 3
			if r == last_pick - 1:
				r = (r + 1) & 3
			pick = r + 1
		sub = pick
		if pick == 3:
			pick_byte = _rr() & 7
		_probes_on()
		last_pick = pick
		if pick == 2:
			repeat += 1
		else:
			repeat = 0
		match pick:
			1:
				_restart(0, true)
				vel = Vector2(_t(T_WALK1) * dir, 0.0)
			2:
				_restart(0, true)
				vel = Vector2(_t(T_WALK1) * dir * 3.0, _t(T_JUMP))
			3:
				_restart(0, true)
				vel = Vector2.ZERO
				box_on = false
				blink = true
			4:
				_restart(1, true)
				vel = Vector2.ZERO
		return false
	if sub == 1:   # walk
		_wall_turn()
		timer_b += dt
		if timer_b < 1.0:
			return false
		sub = 5
		return false
	if sub == 2:   # jump
		if airborne or vel.y < 0.0:
			_wall_turn()
			return false
		vel = Vector2.ZERO
		position.y = home.y
		_restart(0, true)
		sub = 5
		return false
	if sub == 3:   # vanish and reappear
		timer_b += dt
		if not latch_a and timer_b >= 0.75:
			latch_a = true
			position.x = float(pick_byte) * VANISH_DX + VANISH_X0
		if timer_b < 1.5:
			return false
		box_on = true
		blink = false
		_show(true)
		sub = 5
		return false
	if sub == 4:   # attack: one shot at 0.5 s
		timer_b += dt
		if not latch_a and timer_b >= 0.5:
			latch_a = true
			_shot(0xb, 4, Vector2(position.x + dir * 8.0, position.y - 16.0), Vector2.ZERO, 0x1000000, 0x4000010a)
		if timer_b < 1.0:
			return false
		_restart(0, true)
		sub = 5
		return false
	if sub != 5:
		return false
	timer_a += dt
	vel = Vector2.ZERO
	return timer_a >= _t(T_HOLD)

# ---- the burst (0x8bf12938 init, 0x8bf129e8 step)
func _burst_init(n: int) -> void:
	burst_base = 0 if n == 1 else (1 if n == 2 else 3)
	burst_n = n
	latch_b = false
	burst_clock = 0.0
	burst_emit = 0.1
	if n != 4:
		_show(false)
	box_on = false

func _burst_step(dt: float) -> bool:   # true = still running
	var sgn := -1.0 if mirrored else 1.0
	burst_clock += dt
	if not parts[0].visible:
		burst_emit += dt
		var limit := 1.5 if burst_n < 4 else 3.0
		if burst_clock < limit:
			if burst_emit < 0.1:
				return true
			burst_emit = 0.0
			var k := (_rr() % burst_n) + burst_base
			var at := Vector2(BURST_TAB[k][0] * sgn + position.x + _frand(-16.0, 16.0), BURST_TAB[k][1] + position.y + _frand(-16.0, 16.0))
			spawn_effect(FUMA_DIR, BURST_ANIM, at)
			burst_effects += 1
		else:
			for i in burst_n:
				var e: Array = BURST_TAB[burst_base + i]
				var p: AnimatedSprite2D = parts[i]
				p.visible = true
				part_ended[i] = false
				part_off[i] = Vector2(e[0] * sgn, e[1])
				p.speed_scale = 0.5
				p.play(BURST_ANIM)
				p.set_frame_and_progress(0, 0.0)
			_place_parts()
			burst_clock = 0.0
			_show(false)
		_sound(SE_BURST)
		return true
	if not latch_b and burst_clock >= 0.6:
		latch_b = true
		_sound(SE_BURST)
	if part_ended[0]:
		_show(state != S_DEATH)
		for p in parts:
			p.visible = false
		return false
	return true

# ---- state 3 (0x8bf137d0): form 1 -> 2
func _s_t1(dt: float) -> bool:
	if sub == 0:
		vel = Vector2.ZERO
		set_gravity(false)
		_burst_init(1)
		sub = 1
	elif sub == 1:
		if not _burst_step(dt):
			position.y = home.y
			set_gravity(true)
			_restart(2, true)
			_sound(SE_APPEAR)
			sub = 2
	elif sub < 3:
		timer_a += dt
		if timer_a >= 1.5:
			_restart(3, true)
			box_on = true
			return true
	return false

# ---- states 4 / 8 (0x8bf13938 / 0x8bf14030): intro holds, 1.0 s
func _s_intro(dt: float, a: int) -> bool:
	if sub == 0:
		_restart(a, true)
		vel = Vector2.ZERO
		sub = 1
	elif sub == 1:
		sub = 2
	elif sub < 3:
		timer_a += dt
		return timer_a >= 1.0
	return false

func _s_f3_intro(dt: float) -> bool:
	if sub == 0:
		_restart(5, true)
		vel = Vector2.ZERO
		_set_dir(-1.0)
		sub = 1
	elif sub == 1:
		sub = 2
	elif sub < 3:
		timer_a += dt
		return timer_a >= 1.0
	return false

# ---- state 6 (0x8bf13a38): form 2 AI
func _s_f2(dt: float) -> bool:
	if sub == 0:
		var d := 1.0 if _tp().x - position.x > 0.0 else -1.0
		_set_dir(d)
		var pick := 0
		if last_pick == 2:
			pick = 3 - (2 if repeat > 1 else 0)
		elif last_pick == 3:
			pick = 2 - (1 if repeat > 1 else 0)
		else:
			var r := (_rr() % 3)
			if r == last_pick - 1:
				r = (r + 1) % 3
			pick = r + 1
		sub = pick
		_probes_on()
		last_pick = pick
		if pick == 2 or pick == 3:
			repeat += 1
		else:
			repeat = 0
		if pick == 1:
			_restart(3, true)
			vel.x = T_WALK2[0] * dir
		else:
			_restart(12 if pick == 2 else 13, false)
			vel.x = 0.0
		vel.y = 0.0
		return false
	if sub == 1:
		_wall_turn()
		timer_b += dt
		if timer_b < 1.0:
			return false
		sub = 4
		return false
	if sub > 3:
		if sub != 4:
			return false
		timer_a += dt
		vel = Vector2.ZERO
		return timer_a >= _t(T_HOLD)
	timer_b += dt
	if not latch_a and timer_b >= 0.5 - 0.01668335 * 15.0:
		latch_a = true
		var oy := 34.0 if sub == 2 else 17.0
		_shot(0xb, 4, Vector2(position.x + dir * 16.0, position.y - oy), Vector2.ZERO, 0x1000002, 0x400040aa)
	if timer_b < 1.0:
		return false
	_restart(3, true)
	sub = 4
	return false

# ---- state 7 (0x8bf13ef0): form 2 -> 3
func _s_t2(dt: float) -> bool:
	if sub == 0:
		vel = Vector2.ZERO
		_burst_init(2)
		sub = 1
	elif sub == 1:
		if not _burst_step(dt):
			position = home
			_restart(4, true)
			_set_dir(-1.0)
			_sound(SE_APPEAR)
			sub = 2
	elif sub < 3:
		timer_a += dt
		if timer_a >= 1.5:
			_restart(5, true)
			box_on = true
			return true
	return false

func _step16() -> void:   # 0x8bf14800: a 16 px step along dir inside [3880, 4170] (the DLL moves +0xa4 directly), bounce at the bounds
	var d := T_STEP * dir
	var nx := position.x + d
	if nx < STEP_MIN or nx > STEP_MAX:
		dir = -dir
		d = -d
	position.x += d

func _weighted() -> int:   # 0x8bf14580: rand % 1000 against the (pick, weight) table
	var r := _rr() % 1000
	for e in PICK_W:
		if r < e[1]:
			return e[0]
		r -= e[1]
	return 1

# ---- state 10 (0x8bf14140): form 3 AI
func _s_f3(dt: float) -> bool:
	if sub == 0:
		_f3_pick()
		return false
	if sub == 1:   # walk step
		timer_b += dt
		if not latch_a and timer_b >= 0.4:
			_step16()
			latch_a = true
		if not anim_ended:
			return false
		_step16()
		_restart(5, true)
		sub = 5
		return false
	if sub == 2:
		if _f3_melee(dt):
			sub = 5
		return false
	if sub == 3:
		if _f3_fire(dt):
			sub = 5
		return false
	if sub == 4:
		if _f3_aimed(dt):
			sub = 5
		return false
	if sub != 5:
		return false
	timer_a += dt
	vel = Vector2.ZERO
	return timer_a >= _t(T_HOLD)

func _f3_pick() -> void:
	var pick := 0
	var d := 1.0
	if position.x < _tp().x:
		pick = 3
		dir = 1.0
		d = 1.0
	else:
		_rr()
		d = 1.0
		if position.x < CENTER_X:
			d = -1.0
		dir = d
		var last := last_pick
		if last == 2:
			if position.x >= CENTER_X:
				pick = 4 - (1 if (_rr() % 1000) < 500 else 0)
			else:
				pick = 1
			if repeat == 0:
				if (_rr() % 1000) < (300 if hard else 800):
					pick = 2
			elif repeat == 1 and not hard:
				if (_rr() % 1000) < 100:
					pick = 2
		elif last == 3:
			pick = 1
			if hard and hp < max_hp * F3_LOW and repeat == 0:
				pick = 3
		elif last != 4:
			pick = _weighted()
		else:
			pick = 3 if prev_byte == 1 else 2
	_set_dir(dir)
	var before := last_pick
	repeat = repeat + 1 if pick == before else 0
	vel = Vector2.ZERO
	sub = pick
	match pick:
		1:
			_restart(6, true)
		2:
			_restart(9 if before == 2 else 7, false)
		3:
			_aim_setup(0 if before == 4 else 1)
		4:
			pick_byte = _rr() % 3
			_restart(4, true)
	last_pick = pick
	prev_byte = pick_byte

func _aim_setup(param: int) -> void:   # 0x8bf14ae8
	var fan := hard and (_rr() % 1000) < 300
	if fan:
		pick_byte = 1
	else:
		pick_byte = 0
		var tp := _tp()
		var base := atan2(tp.y - (position.y - 130.0), tp.x - (position.x - 50.0))
		for k in 3:
			var deg := float((_rr() % 30) + 35 * k - 50)
			var a := base + deg * 0.01745329
			if a < 0.0:
				a += TAU
			var b := int(a / TAU * 360.0)
			b = mini(b, 360)
			aim_bytes[k] = b >> 1
	if param == 0:
		_restart(4, true)
	else:
		_restart(7, false)

func _f3_melee(dt: float) -> bool:   # 0x8bf14858: the slam
	timer_b += dt
	var a := _anim_id()
	if a == 7:
		if not latch_a and timer_b >= 0.4:
			_step16()
			latch_a = true
	elif a == 9 and not latch_b and timer_b >= 0.9:
		latch_b = true
		_sound(SE_SLAM)
	if anim_ended:
		if a == 7:
			_step16()
			_restart(9, false)
			timer_b = 0.0
			if hard:
				_shot(0, 0x58, Vector2(_tp().x, position.y - 160.0), Vector2.ZERO, 2, 0x4000008a)
		elif a != 9:
			_restart(5, true)
			return true
		else:
			_restart(10, false)
	return false

func _f3_fire(dt: float) -> bool:   # 0x8bf14d08: the fire breath
	timer_b += dt
	var a := _anim_id()
	if a == 4:
		if timer_b >= 0.5:
			_restart(8, false)
			var m := 3 if hard else 2
			var o := Vector2(position.x - 50.0, position.y - 130.0)
			if pick_byte == 0:
				for k in 3:
					var idv := 4 if (hard or k == 0) else 3
					var mode := ((((1 if k == 0 else 0) << 8) + m) << 8 | int(aim_bytes[k])) << 8 | idv
					_shot(0xb, 4, o, Vector2.ZERO, mode, 0x4000900a if idv == 4 else 0x4000100a)
			else:
				for k in 10:
					var ab := (int(floor(k * 120.0 / 9.0)) + 0xd2) >> 1 & 0xff
					var mode := ((((1 if k == 0 else 0) << 8) + m) << 8 | ab) << 8 | 5
					_shot(0xb, 4, o, Vector2.ZERO, mode, 0x4000100a)
	elif a == 7:
		if not latch_a and timer_b >= 0.4:
			_step16()
			latch_a = true
		if anim_ended:
			timer_b = 0.0
			_step16()
			_restart(4, true)
	elif anim_ended:
		_restart(5, true)
		return true
	return false

func _f3_aimed(dt: float) -> bool:   # 0x8bf15210: one aimed / falling / diagonal shot by the pick byte
	timer_b += dt
	if _anim_id() == 4:
		if timer_b >= 1.0:
			_restart(8, false)
			var id: int = SHOT_IDS[pick_byte]
			var fl: int = SHOT_FLAGS[pick_byte] | 0x4000000a
			var o := Vector2(position.x - 100.0, position.y - 130.0)
			if id == 0x56:
				_shot(0, id, o, _tp() - o, 0, fl)
			elif id == 0x58:
				var y := position.y - 160.0
				var tx := _tp().x
				if tx >= SHOT_X_MIN and tx <= SHOT_X_MAX:
					_shot(0, id, Vector2(tx, y), Vector2.ZERO, 2, fl)
				for i in range(1, 5):
					var dx := 60.0 * i
					if tx + dx >= SHOT_X_MIN and tx + dx <= SHOT_X_MAX:
						_shot(0, id, Vector2(tx + dx, y), Vector2.ZERO, 2, fl)
					if tx - dx >= SHOT_X_MIN and tx - dx <= SHOT_X_MAX:
						_shot(0, id, Vector2(tx - dx, y), Vector2.ZERO, 2, fl)
			else:
				_shot(0, id, o, Vector2(-1.0, 1.0), 0, fl)
	elif anim_ended:
		_restart(5, true)
		return true
	return false

# ---- state 11 (0x8bf14700): the dragon dies
func _s_death(dt: float) -> bool:
	if sub == 0:
		vel = Vector2.ZERO
		_set_dir(-1.0)
		_restart(4, true)
		burst_clock = 0.0
		burst_n = 4
		burst_base = 3
		latch_b = false
		burst_emit = 0.1
		sub = 1
		box_on = false
		flag_3f = true
	elif sub == 1 and not _burst_step(dt):
		flag_41 = true
		finished = true
		removed = true
		return true
	return false

# DLL +0x42 (hit-region push 0x8bf12610 in the pre-update: 1 while part 0 plays anim 5..8, written only while the dead flag +0x40 is clear) -> host +0x221 (sync-out 0x822555b8 and
# Think 0x82252e88). The hit routine 0x82246df0 with +0x221 set only writes +0x1b4 and plays the guard look 0x82228d38(mode 2) at the contact point
# 0x823c70a8: effect 0x8222d7b8 type 0 (the GUARD text) + p_com00 anim 0x3e, SE 0x31; no damage, no hit callbacks.
var flag_42 := false
var hit_from := Vector2.INF   # HitCheck.mark_attack: attacker region centre
var hit_knock := 0.0
var hit_vec := Vector2.ZERO

func _update_flag_42() -> void:
	if state < S_DEATH:
		var a := _anim_id()
		flag_42 = a >= 5 and a <= 8

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	_update_flag_42()
	if flag_42 and not removed and hp > 0.0:
		var hb := hurt_boxes()
		var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else position
		var c := (vc + hit_from) * 0.5 if hit_from != Vector2.INF else vc   # 0x823c70a8 weights by the two regions' half diagonals: midpoint here (the attacker's size is not handed over)
		GuardText.spawn(get_parent(), c)
		FxSprite.spawn(get_parent(), 0x3e, c)
		SePlayer.enemy_play(self, 0x31, c)
		hit_from = Vector2.INF
		hit_vec = Vector2.ZERO
		return 0.0
	hit_from = Vector2.INF
	hit_vec = Vector2.ZERO
	return super(power, flags, dragon_helm, berserker)

# Aim point 0x8bf12ea8 (every update; Init 0x8bf11e20 sets the export flag +0x440e via vt+0x4c): +0x4410 = position + (dx, dy) by part 0's anim, NOT mirrored:
# anims 0, 1 (0, -14); 2, 3, 12, 13 (0, -30); 4..10 (-30, -104); others (0, 0). The wrapper sync-out (category 0x40000) copies it to host +0xf37c while +0x440e
# is set: the point homing shells aim at (shell tracker 0x82495ab8). The second output vt+0x4d0 -> DLL +0xd4 = (dx, dy - 40) (anims 4..10: dy - 55) goes to host
# +0x8c / +0x90 (category 0x80000, vt+0x298 = PS3 EnemyDll_DllBase::SetTargetUIOffset / GetTargetUIOffset); its host reader is the boss Target
# label draw 0x825b2fa8 (docs/CAMERA.md "Boss Target label"): target_ui_point() below.
func target_ui_point() -> Vector2:
	var a := _anim_id()
	target_ui_offset = aim_point() - position + Vector2(0.0, -55.0 if (a >= 4 and a <= 10) else -40.0)   # 0x8bf01d60 / 0x8bf01d50
	return position + target_ui_offset

func aim_point() -> Vector2:
	var a := _anim_id()
	var o := Vector2.ZERO
	if a < 2:
		o = Vector2(0, -14)
	elif a <= 3 or a == 12 or a == 13:
		o = Vector2(0, -30)
	elif a <= 10:
		o = Vector2(-30, -104)
	return position + o

func _on_hit_alive() -> void:   # 0x8bf12fe0
	hit_flag = true
	_clamp_hp()

func _on_death() -> void:   # DLL vt+0x80 is the base stub: the death comes from the host's dead flag (+0x40 = hp <= 0)
	pass

func kill() -> void:
	if state < 8 and state != S_DEATH and state != S_GONE:   # the host death is undone by the clamp (HP phases)
		hp = maxf(hp, 0.0)
		_clamp_hp()
		return
	super()

# Body boxes: generic body region 0x82245af8 on part 0's current frame while the region flag (+0x1e4) is on: 1 box = hurt + contact (flags host part words +0x3c | +0x40 |
# 0x40000009); 2+ boxes = box 0 hurt only (+0x40 | 0x40000008), box 1 contact only (+0x3c | 0x40000001) (EnemyBase.hurt_boxes / contact_boxes). The DLL pre-update writes
# part word +0x3c (vt+0x320 -> record +0x7c) = 0x40000001 every update and 0x40022041 in anim 9 frames with 2+ boxes (hit-region push 0x8bf12610): the slam box 1 hits with
# 0x20000 (strong knock-back), 0x2000 and 0x40. The pushed hit regions are contact only, with their own flags.
func boxes() -> Array:
	if not spr.visible or not box_on:
		return []
	return super.boxes()

func hurt_boxes() -> Array:
	if not box_on or not spr.visible:
		return []
	return super.hurt_boxes()

var _cf := 0x40000009   # flags of the region that touched the player this frame (contact_flags)

func body_contact_flags() -> int:   # flags of the body region that damages on contact (box 0 of a 1-box frame, else box 1)
	if boxes().size() >= 2:
		return 0x40022041 if _anim_id() == 9 else 0x40000001
	return 0x40000009

func contact_flags() -> int:
	return _cf

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], _flags := 0x40000009) -> float:
	_cf = body_contact_flags()
	var d := super(player_rect, player_def, player_mnd, player_max_hp, p_resist, _cf)
	if removed or state >= S_DEATH:
		return d
	for r in regions:
		if HitCheck.overlap(r.rect, player_rect):
			var rd := CvDamage.enemy_hits_player(atk, int(r.flags), player_def, player_mnd, player_max_hp, p_resist)
			if rd > d:
				d = rd
				_cf = int(r.flags)
	return d

func fight_started_3e() -> bool:   # DLL +0x3e: state 0 sub 1 (started); +0x3f at the entry of state 11
	return flag_3e

func defeated_3f() -> bool:   # DLL +0x3f
	return flag_3f

func _reset() -> void:
	super._reset()
	sub = 0
	last_pick = 0
	repeat = 0
	prev_byte = 0
	started = false
	blink = false
	box_on = true
	hp = max_hp
	shot_log.clear()
	shots_requested = 0
	regions.clear()
	for p in parts:
		p.visible = false
	_set_dir(1.0 if facing >= 0 else -1.0)
	_anim(14, 1.0)
	_state(S_NEW)

## These contact-only regions belong to the pre-update animation. The
## current animation can already have changed by the time the host sends.
func net_extra() -> Array:
	return [regions.duplicate(true), origin_shift]

func net_apply_extra(a: Array) -> void:
	regions = a[0]
	origin_shift = a[1]
	_place_sprite()
