# DLL_FuDokugan (Extra Stage "The Legend of Fuma", floating skull that collects the souls of DLL_FuKyokotsu / DLL_FuRyukibi), docs/enemies/DLL_FuDokugan.md. DLL
# `The_Legend_of_Fuma/dll/enemy/DLL_FuDokugan.dll` (base 0x89180000, decompile `_scratch/dllpe2/FuDokugan.c`): factory 0x891914c0 (object 0x4638 bytes, name "DLL_FuDokugan",
# vtable 0x89181ea0), Load 0x891918a8 (vt+0x8), Init 0x89191990 (vt+0xc), event-4 copy of the position 0x89191af8 (vt+0x14), pre-think 0x89191b10 (vt+0x18: copies the three words of
# each linked companion's published record), Update 0x89191b68 (vt+0x1c) with the state functions 0x89191d20 (0 init) / inline (1, 2 wait) / 0x891921a8 (3 appear) / 0x89192378
# (4 hover + shoot) / 0x89192668 (5 shot rain) / 0x891928e8 (6 death) / 0x89192b88 (7 hold), the souls 0x89193c10, shot builders 0x89193788 / 0x89193938 / 0x89194140 / 0x891941d8.
# Fields: +0x44c0 state, +0x44c4 sub-state, +0x44c8 clock, +0x44cc dir (+-1), +0x44d0 entered, +0x44d1 done, +0x44e8/ec position offset, +0x44f0/f4 anchor (y weave), +0x44f8 weave clock,
# +0x4504 shot ready, +0x4508 target index, +0x4510 rain timer, +0x4528 souls arrived, +0x452c.. soul 1, +0x454c.. soul 2, +0x4588 / +0x458c companion links.
class_name EnemyDllFuDokugan extends EnemyDllBase
const S_INIT := 0
const S_WAIT := 1       # waits (visible) until the target is in the home room
const S_APPEAR := 3     # fade-in with particles; no offline path enters it (net message only)
const S_HOVER := 4
const S_RAIN := 5
const S_DYING := 6
const S_HOLD := 7
const DIR_SOUL := "res://assets/enemies_dlc/03/dll_mbossoul/mbossoul"
const BOOM_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const BOOM_ANIM := "a004"   # effect record anim id 4 (bossfire), list 1 = fumacom
const SPEED := 60.0         # 0x89181cfc; Hard 80 (0x89181d00): hover speed
const SPEED_HARD := 80.0
const RAIN_SPEED := 90.0    # 0x89181d4c; Hard 130 (0x89181d50)
const RAIN_SPEED_HARD := 130.0
const HOVER_AMP := 36.0     # 0x89181d04: weave y = sin(clock x 2 pi x 0.6667) x 36
const HOVER_T := 1.5        # 0x89181d08: weave period (clock wraps)
const ANIM_SPEED := 0.8     # 0x89181d64; Hard 1.2 (0x89181d68): part 0 anim speed
const ANIM_SPEED_HARD := 1.2
const FIRE_AT := 0.7        # 0x89181e68: the shot leaves 0.7 / anim speed seconds into the open frame
const OPEN_FRAME := 5       # OPD frame ids of anim 3 "head": 4 close, 5 open
const CLOSE_FRAME := 4
const RAIN_PERIOD := 0.4    # 0x89181d54; Hard 0.3 (0x89181d58)
const RAIN_PERIOD_HARD := 0.3
const RAIN_T := 8.0         # 0x89181d48: state 5 lasts 8 s
const RAIN_ARM := 15.0      # 0x89181d38: seconds with an eligible player before the rain is armed
const RAIN_DELAY := 1.5     # then 1.5 s later state 5 starts
const HOLD_T := 1.5         # 0x89181d08 (Hard 1.0 = 0x89181d14): state 7
const AIM_T := 0.3          # 0x89181d58: facing toward the target refreshed every 0.3 s while the head is open
const SOUL_FOLLOW := 3.0    # 0x89181d30: soul position follow rate (per second)
const SOUL_DX := 32.0       # 0x89181d20 / 0x89181ce8: souls hover at (+-32, -48) from the head
const SOUL_DY := -48.0
const SOUL1_WAIT := 9.0     # 0x89181d8c: seconds from the particle show to arrival (soul 2: 4.0 = 0x89181d88)
const SOUL2_WAIT := 4.0
const SOUL_PARTICLES := 20  # 0x14 particles, one per 0.1 s
const SE_DEATH := 0x35     # sound record {0x35, x, y} of the death state
const DEATH_T := 3.0        # 0x89181d30
const PROBE_STEP := 8.0     # 0x89181d48: the four room probes grow 8 px per update
const LINK_Y := [Vector2(3872.0, 1248.0), Vector2(608.0, 688.0)]   # 0x891b113c / 0x891b1144: the find points = the set.dat positions of DLL_FuKyokotsu / DLL_FuRyukibi
const LINK_NAMES := ["DLL_FuKyokotsu", "DLL_FuRyukibi"]   # 0x89181e44 / 0x89181e54
const FLASH_POS := [Vector2.ZERO, Vector2(352, 1584), Vector2(352, 1616)]   # 0x89181d6c table indexed by the souls arrived (1, 2)
const SHOT_AIMED_FLAGS := 0x40001102   # 0x89193788 spec flags (bit 3 clear: not breakable by the project rule)
const SHOT_RAIN_FLAGS := 0x40001042    # 0x89193938
const SHOT_SOUL_FLAGS := 0x40000042    # 0x89194140 / 0x891941d8 / 0x89193338 (0x59 soul wisps)

var sub := 0                 # +0x44c4
var off := Vector2.ZERO      # +0x44e8 / +0x44ec: the position offset (the position itself at Init; anchor +0x44f0 / +0x44f4 = (0, weave y))
var weave_y := 0.0           # +0x44f4
var weave_clock := 0.0       # +0x44f8
var look_flip := 2           # +0x44d4 (ctor 2): the last look toward the target
var part_flip := 2           # part 0 record +0x30 (2 = mirrored)
var find_enemy: Callable = Callable()   # host +0x4474 = 0x8225aba0
var comp: Array = [null, null]          # +0x4588 / +0x458c: the linked companions (Kyokotsu, Ryukibi)
var comp_dead := [false, false]         # +0x4590 / +0x459c: word 0 of the companion's published record (nonzero once it died)
var comp_pos := [Vector2.ZERO, Vector2.ZERO]   # +0x4594 / +0x45a0: words 1 / 2 of the record (its position)
var link_wait := 0           # +0x45a8 counter (10 updates for the host to resolve a handle)
var bound_min := 0.0         # +0x456c: left wall x + 16
var bound_max := 0.0         # +0x4570: right wall x - 32
var top_y := 0.0             # +0x4574
var floor_y := 0.0           # +0x4578
var home_room := 0           # +0x21f (vt+0xa4)
var shot_ready := false           # +0x4504: a shot is armed
var target_idx := 99         # +0x4508
var aim_clock := 0.0         # +0x44d8
var shot_clock := 0.0        # +0x44c8 while the head is open / the rain timer
var prev_frame := -1         # +0x450c: the part's frame id of the last Update
var rain_clock := 0.0        # +0x4510
var rain_armed := false      # +0x4519
var rain_delay := 0.0        # +0x4514
var rain_go := false         # +0x4518
var souls_active := false    # +0x4529
var souls := 0               # +0x4528: souls arrived
var soul_state := [0, 0]     # +0x452c / +0x454c
var soul_clock := [0.0, 0.0] # +0x4530 / +0x4550
var soul_spawn := [0.0, 0.0] # +0x4544 / +0x4564
var soul_count := [0, 0]     # +0x4548 / +0x4568
var soul_pos := [Vector2.ZERO, Vector2.ZERO]   # +0x4534 / +0x4554: absolute
var soul_sprite: Array = [null, null]          # parts 1 / 2 (mbossoul anims 2 / 3)
var soul_vis := [false, false]                 # part records +0xad / +0x131
var shots_requested := 0
var shot_log: Array = []     # {id, mode, pos, vel, flags, power, life, face_left}
var spawn_shot: Callable = Callable()   # stage: adds a shot node to the stage and the damage list (StageObjects wires it)
var shots: Array = []            # shot nodes spawned (id 0x59 = DllShotFumaSoul)
var tp_override := Vector2.INF
var anim_speed_now := 1.0

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: part 0 record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x891b14ec); the other parts layer 3 / 5
	dying_state = S_DYING
	wake_from = -1           # the damaged-alive flag is cleared and never read

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	want_players = true      # the DLL reads the player record list
	_make_souls()

func _make_souls() -> void:
	var sfr := OpdLoader.load_object(DIR_SOUL)
	for i in 2:
		var s := StepSprite.new()
		s.sprite_frames = sfr
		s.material = OpdLoader.make_material(DIR_SOUL)
		s.centered = false
		s.z_as_relative = false   # soul part records 1 / 2: Load creates them with the record defaults layer 3, depth 25000 (Init writes layer / depth for part 0 only): effect band, behind the layer 5 head
		s.z_index = DrawOrder.layer_depth(3, 25000.0)
		s.visible = false
		add_child(s)
		var n := "a%03d" % (2 + i)
		sfr.set_animation_loop(n, true)
		s.play(n)
		s.frame_changed.connect(_place_souls)
		soul_sprite[i] = s

func _place_souls() -> void:   # part 1 / 2 draw offset (+0x40 / +0x44) = the soul position - the head position; mirrored with the head flip
	for i in 2:
		var s: AnimatedSprite2D = soul_sprite[i]
		if s == null or s.sprite_frames == null:
			continue
		var o: Vector2 = s.sprite_frames.get_meta("offsets")[s.animation][s.frame]
		SpriteFlip.place(s, o + (soul_pos[i] - position), dir > 0.0, 0.0)
		s.visible = soul_vis[i] and spr.visible

func _init_state() -> void:   # Load 0x891918a8 + Init 0x89191990: anim 1 first (part 0), anim speed 0.8 (Hard 1.2), souls hidden, gravity off, facing from the set.dat flip
	flags = 0x40000009
	_face(1.0 if facing >= 0 else -1.0)
	anim_speed_now = ANIM_SPEED_HARD if hard else ANIM_SPEED
	_anim(1, anim_speed_now)
	spr.visible = true
	set_gravity(false)

func _face(d: float) -> void:   # 0x891932b0: d >= 0 -> dir +1, all three parts flip 2 (mirrored); else -1, flip 0
	dir = 1.0 if d >= 0.0 else -1.0
	facing = int(dir)
	part_flip = 2 if d >= 0.0 else 0

func _place_sprite() -> void:
	super()
	_place_souls()

func _go(s: int) -> void:
	_enter(s)

func _frame_id() -> int:   # the OPD frame id of part 0's current step (rec +8)
	var steps: Dictionary = sf.get_meta("steps") if sf.has_meta("steps") else {}
	if not steps.has(spr.animation) or spr.frame >= steps[spr.animation].size():
		return -1
	return int(steps[spr.animation][spr.frame])

func _set_part_anim(a: int, loop: bool) -> void:   # part 0: id, time 0, loop flag, ended flag 0
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	spr.speed_scale = anim_speed_now
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _speed() -> float:
	return SPEED_HARD if hard else SPEED

# vt+0x18 pre-think 0x89191b10: the words of a linked companion's published record -> +0x4590.. (word 0 nonzero = the companion has died).
func _pre_think() -> void:
	for i in 2:
		var c = comp[i]
		if c != null and is_instance_valid(c):
			comp_dead[i] = bool(c.get("pub_dead")) if "pub_dead" in c else false
			comp_pos[i] = c.get("pub_pos") if "pub_pos" in c else c.position

func _think(dt: float) -> void:
	if done:
		return
	last_dt = dt
	_pre_think()
	super(dt)

func _run(dt: float) -> void:
	_sync_in()   # the probe slots are filled before the DLL Update (wrapper Think 0x82252e88)
	match state:
		S_INIT: _s_init()
		S_WAIT, 2: _s_wait()
		S_APPEAR: _s_appear(dt)
		S_HOVER: _s_hover(dt)
		S_RAIN: _s_rain(dt)
		S_HOLD: _s_hold(dt)
	position = Vector2(off.x, off.y + weave_y)   # 0x89191b68: position = anchor + offset
	_souls(dt)
	prev_frame = _frame_id()
	_place_sprite()

func _dying() -> void:   # state 6 0x891928e8
	if not entered:
		clock = 0.0
		souls_active = false
		_set_part_anim(2, true)
		vel = Vector2.ZERO
		var offs := [Vector2.ZERO, Vector2(20, 20), Vector2(-20, 20), Vector2(20, -20), Vector2(-20, -20)]
		for o in offs:   # five effect records (fumacom anim 4, layer 5, life = anim length) at the position and the four diagonals
			spawn_effect(BOOM_DIR, BOOM_ANIM, position + o)
		SePlayer.play(SE_DEATH, position)   # sound record {0x35, x, y}
		pub_dead = true
		entered = true
	clock += last_dt
	if clock > DEATH_T:   # parts 0 / 1 / 2 hidden, done
		spr.visible = false
		soul_vis = [false, false]
		done = true
		removed = true   # INFERRED: the DLL never requests removal (vt+0x29c); the dead, hidden object is dropped here
	_souls(last_dt)

var last_dt := 0.0

var pub_dead := false        # +0x457c: the byte the death state sets (the companions read it as word 0 of this record)
var pub_pos := Vector2.ZERO  # +0x4580 / +0x4584: the position copied by vt+0x14

func _physics_process(dt: float) -> void:
	pub_pos = position
	super(dt)

# ---------------------------------------------------------------- states
func _s_init() -> void:   # 0x89191d20
	match sub:
		0:
			if not entered:
				clock = 0.0
				sub = 0
				home_room = _room(position)
				entered = true
				off = position
			p_wall_l = true
			p_wall_r = true
			p_ceil = true
			p_floor = true
			p_wall_r_ofs = Vector2(PROBE_STEP, 0.0)
			p_floor_ofs = Vector2(0.0, PROBE_STEP)
			p_wall_l_ofs = Vector2(-PROBE_STEP, 0.0)
			p_ceil_ofs = Vector2(0.0, -PROBE_STEP)
			sub = 1
		1:
			if r_wall_l == 0:
				p_wall_l_ofs.x -= PROBE_STEP
			if r_wall_r == 0:
				p_wall_r_ofs.x += PROBE_STEP
			if r_ceil == 0:
				p_ceil_ofs.y -= PROBE_STEP
			if r_floor == 0:
				p_floor_ofs.y += PROBE_STEP
			if r_wall_l != 0 and r_wall_r != 0 and r_ceil != 0 and r_floor != 0:
				var y := position.y
				p_wall_l = false
				p_wall_r = false
				p_ceil = false
				p_floor = false
				sub = 2
				var lx := p_wall_l_ofs.x + r_wall_l + position.x
				top_y = p_ceil_ofs.y + r_ceil + y
				floor_y = p_floor_ofs.y + r_floor + y
				bound_min = lx + 16.0
				bound_max = (p_wall_r_ofs.x + r_wall_r + position.x) - 32.0
		2, 4:
			link_wait = 0
			var k := 0 if sub == 2 else 1
			var found = find_enemy.call(LINK_NAMES[k], LINK_Y[k], self) if find_enemy.is_valid() else null
			if found == null:
				return
			comp[k] = found   # vt+0x494 stores the handle
			sub += 1
		3, 5:
			sub += 1   # the host resolves the handle to the DLL object one Think later (0 for 10 updates = no link; Godot resolves at once)
		_:
			pass
	if sub >= 6:
		_enter(S_WAIT)
		sub = 0

func _s_wait() -> void:   # states 1 / 2 (0x89191c08 / 0x89191c5c) + the offline net branch 0x89192c68: target in the home room -> state 7 (hold) -> 4
	if not entered:
		clock = 0.0
		if state == S_WAIT:
			souls_active = true
			spr.visible = true
		else:
			spr.visible = false
		entered = true
	if _room(_tp()) == _room(position):
		_request(S_HOVER)

func _request(next: int) -> void:   # 0x89193070 (param != 5): record the next state; the hold target = the current offset; state 7
	hold_next = next
	hold_dur = 1.0 if hard else HOLD_T
	_enter(S_HOLD)

var hold_next := S_HOVER
var hold_dur := HOLD_T

func _s_hold(dt: float) -> void:   # 0x89192b88: face the stored direction, wait the duration (the offset target = the offset itself), then the next state
	if not entered:
		clock = 0.0
		_face(dir)
		entered = true
	clock += dt
	if clock >= hold_dur:
		entered = false
		_enter(hold_next)
		entered = false

func _s_appear(dt: float) -> void:   # 0x891921a8 (not entered offline): 1 s + 1 s of wisps, alpha 0 -> 1 over 2 s, 1 s, then state 4
	if not entered:
		sub = 0
		clock = 0.0
		soul_spawn[0] = 0.0
		spr.visible = true
		entered = true
	clock += dt
	match sub:
		0, 1:
			while float(soul_count[0]) * 0.1 < clock and soul_count[0] < 100:
				_wisp_burst()
				soul_count[0] += 1
			if sub == 0 and clock >= 1.0:
				soul_count[0] = 0
				sub = 1
			elif sub == 1 and clock >= 2.0:
				sub = 2
				clock = 0.0
		2:
			if clock > 1.0:
				sub = 3
		3:
			_enter(S_HOVER)

func _wisp_burst() -> void:   # 0x89193338: a 0x59 wisp at the head with a random velocity
	_record_shot(0x59, 4, position, Vector2(rng.randf_range(100.0, 300.0), 0.0), SHOT_SOUL_FLAGS)

func _bounds_turn() -> void:   # the turn at the room bounds (0x89192440 / 0x891927a8)
	if dir >= 0.0:
		if bound_max <= off.x:
			_face(-1.0)
	else:
		if off.x <= bound_min:
			_face(1.0)

func _s_hover(dt: float) -> void:   # 0x89192378
	if not entered:
		clock = 0.0
		_set_part_anim(3, true)
		souls_active = true
		entered = true
	_bounds_turn()
	if _frame_id() != OPEN_FRAME:
		shot_clock = 0.0
	else:
		var tp = _eligible_target()
		if tp != null:
			aim_clock += dt
			if aim_clock > AIM_T:
				aim_clock -= AIM_T
				look_flip = 2 if tp.x - off.x >= 0.0 else 0
			part_flip = look_flip   # part 0 flip toward the target, on every open update (a turn at the bound does not show)
			facing = 1 if part_flip == 2 else -1
		if shot_clock >= FIRE_AT / maxf(anim_speed_now, 0.001):
			if shot_ready:
				shot_ready = false
				_fire_aimed()
				target_idx = 99
		else:
			shot_clock += dt
	# the offline net branch 0x89192c68 for state 4: arm the target pick when the frame turns to the close frame, count the rain timer
	if prev_frame != _frame_id() and _frame_id() == CLOSE_FRAME and not shot_ready:
		_pick_target()
	if souls >= 2:
		if not _eligible().is_empty():
			rain_clock += dt
			if rain_clock > RAIN_ARM:
				rain_clock = 0.0
				rain_armed = true
				rain_delay = RAIN_DELAY
	if not rain_go:
		if rain_armed:
			rain_delay -= dt
			if rain_delay < 0.0:
				rain_delay = 0.0
				rain_go = true
	else:
		rain_go = false
		rain_armed = false
		_enter(S_RAIN)
	weave_clock += dt
	off.x += _speed() * dt * dir
	if weave_clock > HOVER_T:
		weave_clock -= HOVER_T
	weave_y = sin(weave_clock * TAU * 0.6666667) * HOVER_AMP

func _eligible() -> Array:   # 0x89193a30: indices of the players whose room equals +0x21f (the home room)
	var out := []
	for i in player_recs.size():
		if player_recs[i].room == home_room:
			out.append(i)
	return out

func _eligible_target() -> Variant:   # the record chosen by +0x4508, or null
	if target_idx >= player_recs.size() or target_idx < 0:
		return null
	return player_recs[target_idx].pos

func _pick_target() -> void:   # 0x89193558: a uniformly random eligible player
	var l := _eligible()
	if l.is_empty():
		return
	var n := l.size()
	var r := rng.randi_range(0, n * 10000 - 1) / 10000
	shot_ready = true
	target_idx = l[mini(r, n - 1)]

func _s_rain(dt: float) -> void:   # 0x89192668
	var period := RAIN_PERIOD_HARD if hard else RAIN_PERIOD
	if not entered:
		clock = 0.0
		_set_part_anim(1, true)
		vel = Vector2.ZERO
		sub = 0
		shot_clock = 0.0
		entered = true
	match sub:
		0:
			clock += dt
			if clock > 0.5:
				clock = 0.0
				sub = 1
				rain_save_y = weave_y
		1:
			clock += dt
			if clock < 1.0:
				var t := clampf(clock, 0.0, 1.0)
				weave_y = (1.0 - t) * rain_save_y - t * HOVER_AMP
			else:
				clock = 0.0
				sub = 2
				weave_y = -HOVER_AMP
				_set_part_anim(2, true)
		2:
			shot_clock += dt
			if shot_clock > period:
				shot_clock -= period
				_fire_rain()
			clock += dt
			if clock >= RAIN_T:
				clock = 0.0
				sub = 3
				weave_clock = 1.125
				_set_part_anim(1, true)
			else:
				_bounds_turn()
				off.x += (RAIN_SPEED_HARD if hard else RAIN_SPEED) * dt * dir
		3:
			_request(S_HOVER)   # the offline net branch for state 5 asks for state 4

var rain_save_y := 0.0

# ---------------------------------------------------------------- shots (host shot object unread: the records are logged, none appears)
func _record_shot(id: int, mode: int, pos: Vector2, vel_v: Vector2, fl: int) -> void:
	shots_requested += 1
	var rec := {"own": position, "off_x": off.x, "id": id, "mode": mode, "pos": pos, "vel": vel_v, "flags": fl, "power": float(atk), "life": 5.0, "face_left": dir < 0.0}
	shot_log.append(rec)
	if id == 0x59:   # dllshotSoulFumaRyukibi (type 0)
		shots.append(DllShotFumaSoul.emit(self, rec))
	elif id == 0x56:   # dllshotSoulFumaDokugan (type 0)
		shots.append(DllShotFumaDokugan.emit(self, rec))

func _fire_aimed() -> void:   # 0x89193788: spec {pos (x + dir x 10, y + 16), velocity = target - pos, type 0 id 0x56, mode 1 / 0x11 / 0x21 by the souls arrived, flags 0x40001102, life 5}
	var p := Vector2(off.x + dir * 10.0, position.y + 16.0)
	var tp = _eligible_target()
	if tp == null:
		return
	var mode := 1
	if souls == 1:
		mode = 0x11
	elif souls == 2:
		mode = 0x21
	_record_shot(0x56, mode, p, tp - p, SHOT_AIMED_FLAGS)

func _fire_rain() -> void:   # 0x89193938: spec {pos (x + dir x 10, y + 16), velocity (0, 40), id 0x56, mode 4, flags 0x40001042, life 5}
	_record_shot(0x56, 4, Vector2(off.x + dir * 10.0, position.y + 16.0), Vector2(0.0, 40.0), SHOT_RAIN_FLAGS)

# ---------------------------------------------------------------- souls (0x89193c10)
func _souls(dt: float) -> void:
	var anchors := [Vector2(dir * SOUL_DX, SOUL_DY), Vector2(-dir * SOUL_DX, SOUL_DY)]
	if state == S_DYING:
		anchors = [Vector2.ZERO, Vector2.ZERO]
	for i in 2:
		if soul_state[i] == 4:
			soul_pos[i] += ((position + anchors[i]) - soul_pos[i]) * dt * SOUL_FOLLOW
			if state == S_DYING and absf(soul_pos[i].x - position.x - anchors[i].x) + absf(soul_pos[i].y - position.y - anchors[i].y) < 5.0:
				soul_vis[i] = false
		else:
			soul_pos[i] = position
	if souls_active:
		for i in 2:
			_soul_step(i, dt)
	_place_souls()

func _soul_step(i: int, dt: float) -> void:
	match soul_state[i]:
		0:
			soul_state[i] = 1
		1:
			if comp_dead[i]:   # the companion died: its soul is released
				soul_state[i] = 2
		2:
			if soul_count[i] < SOUL_PARTICLES:
				soul_spawn[i] += dt
				if soul_spawn[i] > 0.1:
					soul_spawn[i] -= 0.1
					var v := Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-16.0, 16.0))
					var p: Vector2 = comp_pos[i] + v + Vector2(0.0, -32.0 if i == 0 else 0.0)
					_record_shot(0x59, 4, p, v, SHOT_SOUL_FLAGS)
					soul_count[i] += 1
			soul_clock[i] += dt
			if soul_clock[i] > (SOUL1_WAIT if i == 0 else SOUL2_WAIT):
				soul_clock[i] = 0.0
				soul_state[i] = 3
		3:
			soul_state[i] = 4
			souls += 1
			soul_vis[i] = true
			_record_shot(0x59, 5, FLASH_POS[mini(souls, 2)], Vector2.ZERO, SHOT_SOUL_FLAGS)   # 0x891941d8: the arrival flash

func contact_flags() -> int:
	return 0x40000009

func _reset() -> void:
	super._reset()
	sub = 0
	souls = 0
	soul_state = [0, 0]
	soul_vis = [false, false]
	pub_dead = false
	comp = [null, null]
	comp_dead = [false, false]
	rain_clock = 0.0
	rain_armed = false
	rain_go = false
	weave_y = 0.0
	weave_clock = 0.0
