# DLL_FCnomi (Extra Stage "Origins" flea man), docs/enemies/DLL_FCnomi.md. DLL `Origins/dll/enemy/DLL_FCnomi.dll` (base 0x88880000, PE _scratch/dllpe/DLL_FCnomi.pe,
# annotated _scratch/dllpe/FCnomi.c): factory 0x888913f0 (object 0x457c, vtable 0x88881e20), preload spec 0x88891720 (vt+0x4, (8, 0x17): never spawned), Load 0x88891808,
# Init 0x88891a48, set.dat param 0x888917e0 (vt+0x10: bit 0 -> rider +0x44e4, else bit 4 -> franc mode +0x4508), pre-update 0x88891c88 (vt+0x14, event 4), pre-think
# 0x88891d28 (vt+0x18: wrapper slot +0x6c 0x82252de8, called by the base Update 0x82241300 after the mover, before the Think), Think 0x88891e18 (vt+0x1c; franc mode:
# 0x88892a50), damaged 0x88893a60 (vt+0x7c, +0x44d3), death 0x88893a70 (vt+0x80, +0x44d4); Reset (vt+0x144) = the base no-op 0x88894810.
# States (+0x44c0): 0 wait, 1 crouch 0.1 s, 2 low hop, 3 high hop, 4 ride the eagle (DLL_FCaltair), 5 drop, 6 death flame, 7..12 franc mode (on DLL_FCfranc).
# Walker on EnemyDllBase (gravity, body rect, floor / ceiling / wall probe slots).
class_name EnemyDllFcNomi extends EnemyDllBase
const S_WAIT := 0
const S_CROUCH := 1
const S_HOP_LOW := 2
const S_HOP_HIGH := 3
const S_RIDE := 4
const S_DROP := 5
const S_DYING := 6
const S_FRANC := 7
const WAKE := 128.0          # 0x88881d30: same room, |dx| and |dy| < 128 (franc mode: same room only)
const CROUCH_T := 0.1        # 0x88881ce0
const NEAR := 32.0           # 0x88881d38: same room, |dx| and |dy| < 32 -> high hop
const LOST_T := 5.0          # 0x88881d48: not in the target's room this long (counted in the hops and the crouch) -> state 0
const LOW_V := Vector2(140.0, -90.0)    # 0x88881ce4 / 0x88881ce8 (vx x dir)
const HIGH_V := Vector2(60.0, -250.0)   # 0x88881cec / 0x88881cf0
const WALL_VX := 16.0        # 0x88881cf4: a wall probe hit ahead clamps vx to 16 x dir
const FACE_P := 4000         # rand(0, 10000) < 4000 (Hard: always) -> face the player at the hop start (0x88893a00)
const RIDE_DY := 26.0        # 0x88881cf8: hangs 26 px below the eagle's point; the eagle is searched at (x, y - 26)
const DROP_DX := 64.0        # 0x88881d40: the rider lets go when the target is below (0 < dy < 256) within |dx| < 64, same room, no wall / ceiling hit
const DROP_DY := 256.0       # 0x88881d44
const FRANC_DY := 24.0       # 0x88881d04: DLL_FCfranc is searched at (x, y + 24)
const FRANC_HP := 999999.0   # 0x88881d14
const FLAGS_BODY := 0x40000009
const S_F_WAIT := 8          # franc mode (read 2026-11-15): 8 wait for the target in its room, 9 pick, 10 jump-off, 11 HP refill, 12 hold
const S_F_PICK := 9
const S_F_JUMP := 10
const S_F_REFILL := 11
const S_F_HOLD := 12
const JUMP_V := Vector2(120.0, -350.0)   # 0x88881cfc / 0x88881d00 (vx x dir)
const SHOT_T := 0.7          # 0x88881d18: a fireball volley every 0.7 s of the jump (not while blinking)
const OUT_T := 10.0          # 0x88881d20: jump started outside the home room
const OUT_RETRY := 0.5       # 0x88881d4c
const REFILL_T := 2.0        # 0x88881d08
const SPREAD := 0.5235988    # 0x888b113c: Hard adds two fireballs at +-30 degrees
const SHOT_FLAGS := 0x4000010a   # spec flags (bit 3: breakable)
const JUMP_RECT_TOP := Vector2i(-4, -17)   # state 10 body rect x0 / y0 (x1 / y1 + 1 from part 0's frame box)
const FLAME_OFF := Vector2(0.0, -8.0)   # Init: part 1 offset (UNK 0x88881d74)

var rider := false           # +0x44e4 (param bit 0)
var franc_mode := false      # +0x4508 (param bit 4, only when bit 0 is clear)
var prev := 0                # +0x44c4
var timer := 0.0             # +0x44c8
var lost := 0.0              # +0x4500
var keep_dir := false        # +0x44fc: the next hop keeps its direction (Init; a low hop that landed against a wall)
var turn_next := false       # +0x44fd: the next hop reverses (a high hop that landed against a wall)
var high_next := false       # +0x44fe: the next hop is the high one (a low hop that landed against a wall)
var pre_done := false        # +0x44d2: the event 4 pre-update finished
var eagle: Node2D = null     # +0x44e8: the linked DLL_FCaltair (host handle)
var eagle_pt := Vector2.ZERO # +0x44ec / +0x44f0
var franc: Node2D = null     # +0x4518: the DLL object of DLL_FCfranc (link handle +0x447c -> +0x4480 one Think later)
var franc_link: Node2D = null
var hit_blink := false       # +0x4509 (franc mode: damaged)
var blink_on := false        # +0x4510
var state6_wait := 1.5       # +0x4544: 1.5, Hard 1.0 (franc state 0xc)
var home_room := 0           # +0x21f (vt+0xa4 in state 7)
var home_pos := Vector2.ZERO # +0x44dc / +0x44e0 (state 7)
var next_state := S_F_WAIT   # +0x450c: the state after the hold (12)
var pick_id := -1            # +0x4504: 0x888937a8 (no player list: the host's target when it is in this room, else -1)
var move_dir := 1.0          # +0x4558: the facing of the hold (sign)
var shot_t := 0.0            # +0x4514
var out_t := 0.0             # +0x44d8
var jump_rect := false       # +0x229: body rect registered (first jump)
var shots: Array = []        # fireballs spawned (tests)
var spawn_shot: Callable = Callable()   # stage_objects: adds the shot to the stage and the damage list
var find_enemy: Callable = Callable()   # host +0x4474 = 0x8225aba0 (name, point, self) -> the first enemy with that class name in the room at the point

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Init: depth u16 +0x43fe x 0.002 + 10000 (0x888b14c8)
	walker = true
	dying_state = S_DYING
	art_dir = 1   # part 0 flip 2 (mirrored) when dir < 0: the art faces right

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	rider = (param & 1) != 0             # vt+0x10 0x888917e0
	franc_mode = not rider and (param & 0x10) != 0
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x88891808
	p_floor = true
	p_floor_ofs = Vector2(0.0, 1.0)
	p_ceil = true
	p_ceil_ofs = Vector2(0.0, -21.0)
	p_wall_l = true
	p_wall_l_ofs = Vector2(-10.0, -12.0)
	p_wall_r = true
	p_wall_r_ofs = Vector2(10.0, -12.0)
	state6_wait = 1.0 if hard else 1.5
	if franc_mode:   # event 0 mask 0x1400a, max HP / HP 999999, no gravity, state 7
		max_hp = FRANC_HP
		hp = FRANC_HP
		set_gravity(false)
		prev = state
		state = S_FRANC
	elif rider:      # event 4 mask 0x4002, no gravity, state 4
		set_gravity(false)
		prev = state
		state = S_RIDE
	else:            # event 4 mask 0x24012 (the spawn drop), gravity, state 0
		set_gravity(true)
		prev = state
		state = S_WAIT
	entered = false

func _init_state() -> void:   # Init 0x88891a48
	_face(1.0 if facing >= 0 else -1.0)
	fx_mirror = rng.randi_range(0, 999) < 500
	fx_off = FLAME_OFF
	flags = FLAGS_BODY
	_anim(0, 1.0)
	keep_dir = true   # +0x44fc = 1: the first hop keeps the set.dat facing
	if not rider and not franc_mode:
		register_body_from_frame("a000", 0, 1)   # (int x0, int y0 + 1, int x1, int y1 + 1)

func _face(d: float) -> void:   # +0x44cc and part 0 flip
	dir = d
	if facing != int(d):
		facing = int(d)
		_place_sprite()   # the flip changes without a frame change (one-frame anims)

func _face_target() -> void:   # 0x88893a00
	_face(1.0 if _tp().x - position.x >= 0.0 else -1.0)

func _same_room() -> bool:   # +0x221 == +0x220
	return _room(position) == _room(_tp())

# vt+0x14 (event 4, run until the DLL clears its mask): walker = the spawn drop (+8 px per call until not airborne); rider = y + 26 once; franc mode = nothing.
func _spawn_drop() -> void:
	if franc_mode or pre_done:
		return
	if rider:
		pre_done = true
		position.y += RIDE_DY
		return
	airborne = _floor_airborne()
	if not airborne:
		pre_done = true
		drop_done = true
		return   # The event mask clears before the final writeback.
	position.y += 8.0

func _pre_think() -> void:   # vt+0x18 0x88891d28
	if franc_mode:
		if not removed and hp > 0.0:
			if hp < max_hp:
				hit_blink = true
			if franc != null and is_instance_valid(franc) and franc.link_object().dead:   # the franc block's dead byte (rewritten each frame from vt+0x84, host dead at HP 0): kill itself
				death_flag = true
	elif state == S_RIDE:
		_ride_link()

func _ride_link() -> void:   # 0x888925a0
	if not entered:
		var found: Node2D = find_enemy.call("DLL_FCaltair", position - Vector2(0.0, RIDE_DY), self) if find_enemy.is_valid() else null
		eagle = found
		if found == null:
			rider = false
	if rider:   # host +0x4478 = 0x8225ae50: the handle's object position (+0x58) while it is a live enemy
		if eagle != null and is_instance_valid(eagle) and eagle.get("removed") != true:
			eagle_pt = eagle.position
		else:
			rider = false

func _think(dt: float) -> void:   # Think 0x88891e18
	_sync_in()
	_fill_players()
	_pre_think()
	if franc_mode:
		_franc_think(dt)
		return
	if done:
		return
	if death_flag:
		death_flag = false
		_go(S_DYING)
	elif hit_flag and state == S_WAIT:
		prev = S_WAIT
		_enter(S_CROUCH)
		lost = 0.0
	hit_flag = false
	match state:
		S_WAIT: _wait(dt)
		S_CROUCH: _crouch(dt)
		S_HOP_LOW: _hop(dt, LOW_V, false)
		S_HOP_HIGH: _hop(dt, HIGH_V, true)
		S_RIDE: _ride()
		S_DROP: _drop()
		S_DYING: _dying()

func _go(s: int) -> void:
	prev = state
	_enter(s)

func _wait(dt: float) -> void:   # 0x88891f08
	if not entered:
		timer = 0.0
		vel.x = 0.0
		_anim(0, 1.0)
		entered = true
	var tp := _tp()
	if _same_room() and (franc_mode or (absf(tp.x - position.x) < WAKE and absf(tp.y - position.y) < WAKE)):
		timer += dt
		if timer > 0.0:
			_go(S_CROUCH)
	else:
		timer = 0.0

func _crouch(dt: float) -> void:   # 0x88891ff8
	if not entered:
		timer = 0.0
		vel.x = 0.0
		_anim(1, 1.0)
		entered = true
	timer += dt
	var same := _same_room()
	if not same:
		lost += dt
		if lost > LOST_T:
			_go(S_WAIT)
			return
	else:
		lost = 0.0
	if timer <= CROUCH_T:
		return
	var nxt := S_HOP_LOW
	if high_next:
		high_next = false
		nxt = S_HOP_HIGH
	else:
		var tp := _tp()
		if same and absf(tp.x - position.x) < NEAR and absf(tp.y - position.y) < NEAR:
			nxt = S_HOP_HIGH
	_go(nxt)

func _blocked() -> bool:   # the wall probe on the facing side reports a hit
	return (r_wall_r != 0) if dir >= 0.0 else (r_wall_l != 0)

func _hop(dt: float, v: Vector2, high: bool) -> void:   # 0x88892130 (low) / 0x88892368 (high)
	if not entered:
		if keep_dir:
			keep_dir = false
		elif turn_next:
			turn_next = false
			_face(-1.0 if dir >= 0.0 else 1.0)
		elif hard or rng.randi_range(0, 10000) <= FACE_P - 1:
			_face_target()
		vel = Vector2(dir * v.x, v.y)
		sf.set_animation_loop("a002", false)
		spr.play("a002")
		spr.speed_scale = 1.0
		_place_sprite()
		entered = true
	if _blocked():
		vel.x = dir * WALL_VX
	if vel.y < 0.0 and r_ceil != 0:
		vel.y = 0.0
	if vel.y > -0.00001 and not airborne:
		if _blocked():
			if high:
				turn_next = true
			else:
				keep_dir = true
				high_next = true
		_go(S_CROUCH)
	if _same_room():
		lost = 0.0
	else:
		lost += dt

func _probes_clear() -> bool:   # probe slots +0x26a / +0x26b / +0x269 on and their results +0x260 / +0x264 / +0x25c all 0
	return p_wall_l and p_wall_r and p_ceil and r_wall_l == 0 and r_wall_r == 0 and r_ceil == 0

func _ride() -> void:   # 0x88892678
	if not entered:
		vel = Vector2.ZERO
		entered = true
	if rider:
		var old := position
		position = eagle_pt + Vector2(0.0, RIDE_DY)
		if position.x != old.x:
			_face(-1.0 if position.x < old.x else 1.0)
		if not _probes_clear() or not _same_room():
			return
		var d := _tp() - position
		if d.y > 0.0 and d.y < DROP_DY and absf(d.x) < DROP_DX:
			_go(S_DROP)
		return
	_go(S_DROP if _probes_clear() else S_DYING)

func _drop() -> void:   # 0x88892868: v = 0, anim 2 (once), gravity on, body rect (int x0, int y0, int x1, int y1 + 1); landed -> state 1
	if not entered:
		vel = Vector2.ZERO
		sf.set_animation_loop("a002", false)
		spr.play("a002")
		set_gravity(true)
		register_body_from_frame("a000", 0, 0)
		entered = true
	if not airborne:
		_go(S_CROUCH)

func _dying() -> void:   # 0x888929b0: v = 0, timer 0, part 0 hidden, part 1 shown, gravity and the four probe slots off; done when the part 1 anim ends
	if not entered:
		timer = 0.0
		set_gravity(false)
		p_wall_l = false
		p_wall_r = false
		p_ceil = false
		p_floor = false
	super()

# ---- franc mode (Think 0x88892a50; states 8..12 read 2026-11-15, docs/enemies/DLL_FCnomi.md "Franc mode"). They use only FCnomi's own fields; the
# franc block gives the dead byte (pre-think) and the power (state 7). The online branch of 0x888933d0 (+0x440a: queued host messages, latency-corrected
# hold time, interpolated move +0x4548 -> +0x4550) is M5; offline the hold keeps the position.
func _franc_think(dt: float) -> void:
	if done:
		return
	if death_flag:
		death_flag = false
		_go(S_DYING)
	hit_flag = false   # (the wake-on-hit test of this branch also needs +0x4508 clear: never true here)
	if hit_blink:   # +0x4448 = 1, part 0 visible toggles every Think
		blink_on = not blink_on
		spr.visible = blink_on
	elif state != S_DYING:
		spr.visible = true
	if hp <= 0.0:   # vt+0x84 (dead): part 0 hidden
		spr.visible = false
	match state:
		S_DYING: _dying()
		S_FRANC: _franc_link()
		S_F_WAIT, S_F_PICK:
			if not entered:   # timer 0, v 0, part 0 anim 1 restarted
				timer = 0.0
				vel = Vector2.ZERO
				_anim(1, 1.0)
				entered = true
			_franc_pick()
		S_F_JUMP: _franc_jump(dt)
		S_F_REFILL:
			if not entered:
				timer = 0.0
				entered = true
			if timer >= REFILL_T:   # vt+0x25c / vt+0x228: HP back to max, blink off -> state 9
				hit_blink = false
				hp = max_hp
				spr.visible = true
				_go(S_F_PICK)
			else:
				timer += dt
		S_F_HOLD: _franc_hold(dt)

func _pick_target() -> int:   # 0x888937a8 with an empty player list (+0x4484 never set): the host's target when it is in this room
	return _target_id() if _same_room() else -1

# 0x888933d0 (offline): blinking -> next 11; state 8: the target in its room (franc mode skips the 128 px box) -> next 10, else wait; state 9: outside
# the home room -> next 10 facing the home point (home x <= x -> left), else next 8 when no target, 10 with one. Then the hold (12) with start = end = position.
func _franc_pick() -> void:
	var nxt := -1
	if hit_blink:
		pick_id = _pick_target()
		nxt = S_F_REFILL
	elif state == S_F_WAIT:
		if not _same_room():
			return
		pick_id = _pick_target()
		nxt = S_F_JUMP
	else:
		pick_id = _pick_target()
		if home_room != _room(position):
			_face(-1.0 if home_pos.x <= position.x else 1.0)
			nxt = S_F_JUMP
		else:
			nxt = S_F_WAIT if pick_id == -1 else S_F_JUMP
	move_dir = dir
	next_state = nxt
	_go(S_F_HOLD)

func _franc_hold(dt: float) -> void:   # 0x888930b8: v 0, face by +0x4558; after +0x4544 s (1.5, Hard 1.0) -> +0x450c (position = the end point = itself offline)
	if not entered:
		timer = 0.0
		vel = Vector2.ZERO
		_face(1.0 if move_dir >= 0.0 else -1.0)
		entered = true
	timer += dt
	if timer >= state6_wait:
		_go(next_state)

func _franc_jump(dt: float) -> void:   # 0x88892df0
	if not entered:
		if not jump_rect:   # vt+0x28c(1) gravity on; body rect (-4, -17, int x1, int y1 + 1) of part 0's frame box
			set_gravity(true)
			var bs := HitCheck.frame_boxes(sf, "a001", 0)
			if not bs.is_empty():
				var b = bs[0]
				terrain.register_rect(JUMP_RECT_TOP.x, JUMP_RECT_TOP.y, int(b.x + b.w), int(b.y + b.h) + 1)
			jump_rect = true
		out_t = 0.0 if home_room == _room(position) else OUT_T
		shot_t = 0.0
		vel = Vector2(dir * JUMP_V.x, JUMP_V.y)
		sf.set_animation_loop("a002", false)
		spr.play("a002")
		spr.speed_scale = 1.0
		_place_sprite()
		entered = true
	shot_t += dt
	if shot_t > SHOT_T:
		shot_t -= SHOT_T
		if not hit_blink:
			_fire()
	if vel.y < 0.0 and r_ceil != 0:
		vel.y = 0.0
	var turn := false
	if out_t <= 0.0:
		if home_room != _room(position):   # left the home room: turn back, retry after 0.5 s
			turn = true
			out_t = OUT_RETRY
	else:
		out_t -= dt
	if not turn:
		turn = (r_wall_r != 0) if dir >= 0.0 else (r_wall_l != 0)
	if turn:
		_face(-1.0 if dir >= 0.0 else 1.0)
		vel.x = -vel.x
		return
	if vel.y <= -0.00001 or airborne:
		return
	vel = Vector2.ZERO   # landed -> state 9
	_go(S_F_PICK)

# 0x88893a80: spec {own position, v = aim - position (the shot normalises it to 150), type 8, id 0x17, facing-left flag, power vt+0x260, flags 0x4000010a,
# part 0 layer, 5}; aim = the picked player's point (no list: the target point +0x9c); Hard: two more at +-30 degrees.
func _fire() -> void:
	var d := _tp() - position
	_spawn(d)
	if hard:
		for a in [SPREAD, -SPREAD]:
			var c := cos(a)
			var n := sin(a)
			_spawn(Vector2(d.x * c - d.y * n, d.y * c + d.x * n))

func _spawn(v: Vector2) -> void:
	var shot := DllShotFireball.make(position, v, dir < 0.0, atk, rng, SHOT_FLAGS)
	shot.is_solid = is_solid
	shots.append(shot)
	if spawn_shot.is_valid():
		spawn_shot.call(shot)
	elif get_parent() != null:
		get_parent().add_child(shot)

func _franc_link() -> void:   # 0x88892c98: anim 1, v 0, home room = own room; finds DLL_FCfranc at (x, y + 24) and stores its handle (vt+0x494); the host hands its DLL object one Think later
	if not entered:
		timer = 0.0
		vel = Vector2.ZERO
		_anim(1, 1.0)
		home_room = _room(position)   # vt+0xa4(own room) -> +0x21f
		home_pos = position           # +0x44dc / +0x44e0
		var found: Node2D = find_enemy.call("DLL_FCfranc", position + Vector2(0.0, FRANC_DY), self) if find_enemy.is_valid() else null
		franc_link = found
		entered = true
		return
	if franc_link != null and is_instance_valid(franc_link):   # vt+0x498 != 0: +0x4518 = the franc object, its +0x4 float -> vt+0x230, state 8
		franc = franc_link
		franc_link = null
		if franc.has_method("link_object"):   # own vt+0x230(franc +0x4): the franc's power becomes its ATK
			atk = float(franc.link_object().power)
		prev = state
		_enter(8)

func _reset() -> void:   # Reset vt+0x144 = the base no-op: the zone / room reset re-runs Load + Init
	done = false
	drop_done = false
	pre_done = false
	death_flag = false
	hit_flag = false
	entered = false
	rider = (param & 1) != 0
	keep_dir = false
	turn_next = false
	high_next = false
	lost = 0.0
	eagle = null
	jump_rect = false
	hit_blink = false
	_load_state()
	if fx != null:
		fx.queue_free()
		fx = null
	fx_done = false
	flags = FLAGS_BODY
	terrain.in_air = false
	terrain.air_t = 0.0
	vel = Vector2.ZERO
	spr.visible = true
	_prev_pos = Vector2.INF
	position = spawn_pos
	_first = true
