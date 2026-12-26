# DLL_FCaltair (Extra Stage "Origins" eagle that carries a DLL_FCnomi rider), docs/enemies/DLL_FCaltair.md. DLL `Origins/dll/enemy/DLL_FCaltair.dll` (base 0x88980000, PE
# _scratch/dllpe/DLL_FCaltair.pe, decompile re/dllFCaltair_decompiled.c, annotated _scratch/dllann/FCaltair.c): factory 0x889913e8 (object 0x44e0 bytes), vtable 0x88981d60: Load
# 0x88991578 (vt+0x8), Init 0x88991660 (vt+0xc), Update 0x889917a8 (vt+0x1c), state 1 0x889918c0, state 2 0x88991ac0, state 3 0x88991b80, damaged 0x88991c28 (vt+0x7c), death
# request 0x88991c38 (vt+0x80). Sprites = the DLL_FCnomi OPD anim 3 (looped). No terrain probes, no gravity, no spawn drop (event masks 0), no shots, no sounds.
# States (+0x44c0): 0 init pass (v 0, home room = its room, -> 1 in the same update), 1 patrol (sub-state +0x44c8: 0 flies at 130 px/s, 1 hovers; Normal alternates 1.0 s / 0.5 s,
# Hard flies without stopping), 2 blink-out (0.3 s, then hidden + done; NOT reachable from the DLL: nothing sets it), 3 death flame.
class_name EnemyDllFcAltair extends EnemyDllBase
const S_INIT := 0
const S_PATROL := 1
const S_LEAVE := 2
const S_DYING := 3
const SPEED := 130.0         # DAT 0x88981cd8
const FLY_T := 1.0           # DAT 0x88981ce8: flying time of a patrol leg (Normal)
const HOVER_T := 0.5         # DAT 0x88981ce0: hovering time
const TURN_T := 1.0          # DAT 0x88981ce8: the timer reloaded when the eagle is outside its home room
const LEAVE_T := 0.3         # DAT 0x88981ce4
const FLAGS_BODY := 0x40000089   # Load: vt+0x220(0x40000009) then vt+0x220(0x40000089): the last store wins (as DLL_FCcrow)
const FLAGS_LEAVE := 0x40000008  # state 2 entry: contact only

var sub := 0                 # +0x44c8: 0 = fly, 1 = hover
var timer := 0.0             # +0x44cc
var turn_t := 0.0            # +0x44dc: room-turn timer
var home_room := -1          # +0x21f
var prev_state := 0          # +0x44c4
var blink := false           # +0x44d8
var dmg_flag := false        # +0x44d6 (vt+0x7c)

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x889b144c)
	dying_state = S_DYING
	wake_from = -1           # the damaged transition (state 0 -> 1) is done in _think

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	set_gravity(false)       # Load 0x88991578: event masks 0 (no pre-update / spawn drop), +0x229 never raised, flags 0x40000089

func _init_state() -> void:   # Init 0x88991660: dir / flip from the facing vector (flip 2 = mirrored when facing right: the art faces left), part 1 hidden with a random flip
	_init_common()
	_anim(3, 1.0)           # Load: part 0 = vt+0x388(3, 1, 0): anim 3 "washi" of the FCnomi OPD (frames 2, 3 at 14 ticks each), looped
	flags = FLAGS_BODY

func contact_flags() -> int:
	return flags

func _think(dt: float) -> void:   # Update 0x889917a8
	_fill_players()
	if done:
		return
	if death_flag:
		death_flag = false
		prev_state = state
		_enter(S_DYING)
	elif hit_flag and state == S_INIT:
		prev_state = S_INIT
		_enter(S_PATROL)
	hit_flag = false
	if state == S_DYING:
		_dying()
	else:
		_run(dt)

func _run(dt: float) -> void:
	match state:
		S_INIT: _init_pass()
		S_PATROL: _patrol(dt)
		S_LEAVE: _leave(dt)

func _init_pass() -> void:   # state 0: v = 0, home room = its room (vt+0xa4(+0x221)), then state 1 in the same update
	if not entered:
		vel = Vector2.ZERO
		home_room = _room(position)
		entered = true
	prev_state = state
	_enter(S_PATROL)

func _turn() -> void:   # 0x889918c0: dir 0 <= dir -> -1 (flip 0), else +1 (flip 2)
	_face_dir(-1.0 if dir >= 0.0 else 1.0)

func _patrol(dt: float) -> void:   # state 1 0x889918c0
	if not entered:
		if not hard:
			if rng.randi_range(0, 9999) < 5000:   # callback +0x43f4(0, 10000)
				sub = 0
				timer = rng.randf_range(0.0, FLY_T)    # +0x43f8(0, 1.0)
			else:
				sub = 1
				timer = rng.randf_range(0.0, HOVER_T)  # +0x43f8(0, 0.5)
		else:
			timer = 0.0
			sub = 0
		vel.y = 0.0
		entered = true
	if sub == 1:   # hover
		vel.x = 0.0
		timer += dt
		if timer > HOVER_T:
			sub = 0
			timer = 0.0
		return
	var turn := false   # fly: the room-turn timer
	if turn_t <= 0.0:
		if home_room != _room(position):
			turn_t = TURN_T
			turn = true
	else:
		turn_t -= dt
	if turn:
		_turn()
	vel.x = dir * SPEED
	if hard:
		return
	timer += dt
	if timer > FLY_T:
		sub = 1
		timer = 0.0

func _leave(dt: float) -> void:   # state 2 0x88991ac0 (unreachable from the DLL: kept as read)
	if not entered:
		vel.x = dir * SPEED
		timer = 0.0
		vel.y = 0.0
		flags = FLAGS_LEAVE
		entered = true
	timer += dt
	if timer >= LEAVE_T:
		done = true
		spr.visible = false
	else:
		blink = not blink
		spr.visible = blink

func _reset() -> void:
	super._reset()
	sub = 0
	timer = 0.0
	turn_t = 0.0
	blink = false
	flags = FLAGS_BODY
	vel = Vector2.ZERO
