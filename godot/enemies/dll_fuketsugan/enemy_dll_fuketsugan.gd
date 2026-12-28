# DLL_FuKetsugan (Extra Stage "The Legend of Fuma" hovering head with a stretching tail), docs/enemies/DLL_FuKetsugan.md. DLL `The_Legend_of_Fuma/dll/enemy/DLL_FuKetsugan.dll` (base 0x89080000,
# decompile `_scratch/dllpe2/FuKetsugan.c`): factory 0x890913f0 (object 0x44f8 bytes, name "DLL_FuKetsugan", vtable 0x89081da0), Load 0x89091598 (vt+0x8), Init 0x890915f8 (vt+0xc),
# Think 0x89091750 (vt+0x1c) with the state functions 0x89091890 (1 idle weave) / 0x89091b00 (2 chase) / 0x89091fe8 (3 tail attack) / 0x890922d8 (4 return home) / 0x89092798 (5 death),
# in-range test 0x89092a10, aim vector 0x89092918. Fields: +0x44c0 state, +0x44c4 previous state, +0x44c8 attack sub-state, +0x44cc weave clock, +0x44d0 entered, +0x44d1 done, +0x44d4 chase
# timer, +0x44d8 target id, +0x44dc/e0 weave start, +0x44e4/e8 weave goal, +0x44ec/f0 home position, +0x44f4 lost timer. A hovering flier (walker = false): drifts at 50 px/s (Hard 80)
# toward a point 80 px above the player, extends a vertical tail (anims 1 / 3) when the player is straight below, flies back home when the player leaves the room.
class_name EnemyDllFuKetsugan extends EnemyDllBase
const S_INIT := 0
const S_IDLE := 1
const S_CHASE := 2
const S_ATTACK := 3
const S_RETURN := 4
const S_DYING := 5
const WEAVE_R := 8.0        # 0x89081cec: the draw offset is a random point on a circle of radius 8
const WEAVE_T := 0.4        # 0x89081cd4: a new goal point (and, flying, a new velocity) every 0.4 s
const WEAVE_RATE := 2.5     # 0x89081d1c: the offset blends start -> goal at clock x 2.5, clamped to 1
const JITTER := 0.3         # 0x89081d18 / 0x89081ce8: rand(-0.3, 0.3) added to each component of the unit aim vector
const SPEED := 50.0         # 0x89081cd8; Hard 80 (0x89081cdc)
const SPEED_HARD := 80.0
const RANGE := 128.0        # 0x89081cf4: in-range box |dx| < 128, |dy| < 128 in the home room (0x89092a10)
const ABOVE := 80.0         # 0x89081cdc: the aim point is 80 px above the player
const CHASE_T := 3.0        # 0x89081ce0: the tail is not used before 3 s of chasing
const LOST_T := 2.0         # 0x89081cf0 (0x89091f1c): the player out of the home room for more than 2 s ends the chase
const ATTACK_DX := 32.0     # 0x89081cfc: the player is within 32 px sideways ...
const ATTACK_DY := 112.0    # 0x89081d04: ... and 0 < dy < 112 below
const TAIL_FLAGS := 0x40000081   # the DLL hit region (0x24-byte record) flags
const BOOM_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const BOOM_ANIM := "a005"

var prev_state := 0         # +0x44c4
var sub := 0                # +0x44c8: attack sub-state (0 = tail out, 1 = tail back)
var weave_clock := 0.0      # +0x44cc
var chase_t := 0.0          # +0x44d4
var lost_t := 0.0           # +0x44f4
var w_cur := Vector2.ZERO   # +0x44dc / +0x44e0
var w_nxt := Vector2.ZERO   # +0x44e4 / +0x44e8
var weave := Vector2.ZERO   # part record +0x40 / +0x44 (draw offset)
var home := Vector2.ZERO    # +0x44ec / +0x44f0
var home_room := 0          # +0x21f (vt+0xa4)
var anim_done := false      # part record +0x28
var tail_on := false        # the tail region pushed by the last update

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x890b14ec)
	dying_state = S_DYING
	wake_from = -1          # the damaged-alive flag is cleared and never read
	art_dir = 1             # no part flip: the sprite is always drawn as baked

func _init_state() -> void:   # Init 0x890915f8: anim 0, a random start offset on the circle, event masks 0
	facing = art_dir
	flags = 0x40000009
	var a := rng.randf_range(0.0, TAU)
	weave = Vector2(cos(a), sin(a)) * WEAVE_R
	_anim(0, 1.0)

# The part offset (+0x40 / +0x44) moves the picture AND the host boxes: 0x82256b88 takes the box at the part point (vt+0x48 = position + offset,
# read 2026-11-08, DLC_ENEMIES.md "Wrapper Load / draw / boxes / drop / removal"); origin_shift carries both (EnemyBase.boxes / _place_sprite).
func _place_sprite() -> void:
	origin_shift = weave
	super()

func _speed() -> float:
	return SPEED_HARD if hard else SPEED

func _pick_goal() -> void:   # random point on the radius-8 circle; same-quadrant goals are mirrored in y (0x89091890)
	var a := rng.randf_range(0.0, TAU)
	w_nxt = Vector2(cos(a), sin(a)) * WEAVE_R
	if w_cur.x * w_nxt.x > 0.0 and w_cur.y * w_nxt.y > 0.0:
		w_nxt.y = -w_nxt.y

func _weave_start() -> void:   # start of every moving / idle state: cur = the current offset, a new goal, clock 0
	weave_clock = 0.0
	w_cur = weave
	_pick_goal()

# One weave update; true when the 0.4 s step has just wrapped (the flying states then pick a new velocity).
func _weave_step(dt: float) -> bool:
	weave_clock += dt
	if weave_clock >= WEAVE_T:
		weave_clock = 0.0
		weave = w_nxt
		w_cur = w_nxt
		_pick_goal()
		_place_sprite()
		return true
	weave = w_cur.lerp(w_nxt, clampf(weave_clock * WEAVE_RATE, 0.0, 1.0))
	_place_sprite()
	return false

func _in_range() -> bool:   # 0x89092a10: the target is in the home room and within 128 x 128
	var tp := _tp()
	return _room(tp) == home_room and absf(tp.x - position.x) < RANGE and absf(tp.y - position.y) < RANGE

func _aim_to(p: Vector2) -> Vector2:   # 0x89092918 (with p = target - (0, 80)): the unit vector toward p
	var d := p - position
	var l := d.length()
	return d / l if l != 0.0 else d

func _jitter() -> float:
	return rng.randf_range(-JITTER, JITTER)

func _fly_vel(v: Vector2) -> void:   # speed x (aim + rand(-0.3, 0.3) per component)
	var x := v.x + _jitter()
	var y := v.y + _jitter()
	vel = Vector2(x, y) * _speed()

func _go(s: int) -> void:
	prev_state = state
	_enter(s)

# The player he locked on (+0x44d8, -1 = none, then the host's nearest player): locked at the sighting, replaced by the host target when he left the session.
var lock_id := -1

func _tp() -> Vector2:
	return _rec_pos(lock_id, super())

func _think(dt: float) -> void:
	_fill_players()
	if lock_id != -1 and _rec(lock_id).is_empty():
		lock_id = _target_id()
	super(dt)

func _lock() -> void:
	lock_id = _target_id()
	want_players = true

func _run(dt: float) -> void:
	match state:
		S_INIT: _init_run()
		S_IDLE: _idle(dt)
		S_CHASE: _chase(dt)
		S_ATTACK: _attack()
		S_RETURN: _return(dt)

func _init_run() -> void:   # state 0: remember the home position and room
	home = position
	home_room = _room(position)
	_go(S_IDLE)

func _idle(dt: float) -> void:   # 0x89091890
	if not entered:
		vel = Vector2.ZERO
		_weave_start()
		entered = true
	_weave_step(dt)
	if _in_range():
		chase_t = 0.0
		_lock()
		_go(S_CHASE)

func _chase(dt: float) -> void:   # 0x89091b00
	var aim := _tp() - Vector2(0.0, ABOVE)
	if not entered:
		_anim(0, 1.0)
		weave_clock = 0.0
		lost_t = 0.0
		chase_t = 0.0
		w_cur = weave
		_pick_goal()
		_fly_vel(_aim_to(aim))
		entered = true
	elif _weave_step(dt):
		_fly_vel(_aim_to(aim))
	if _room(_tp()) == home_room:
		lost_t = 0.0
		if chase_t < CHASE_T:
			chase_t += dt
			return
		var d := _tp() - position
		if absf(d.x) < ATTACK_DX and d.y > 0.0 and d.y < ATTACK_DY:
			vel = Vector2.ZERO
			_go(S_ATTACK)
	else:
		lost_t += dt
		if lost_t > LOST_T:
			_go(S_RETURN)

func _attack() -> void:   # 0x89091fe8: anim 1 (tail out), then anim 3 (tail back); the tail box is a contact region while it runs
	tail_on = false
	if not entered:
		_anim_once(1)
		vel = Vector2.ZERO
		sub = 0
		clock = 0.0
		entered = true
		return
	tail_on = true
	if sub == 0:
		if anim_done:
			sub = 1
			_anim_once(3)
	elif anim_done:
		tail_on = false
		_go(S_CHASE)

func _return(dt: float) -> void:   # 0x890922d8
	if not entered:
		lock_id = -1
		_anim(0, 1.0)
		weave_clock = 0.0
		w_cur = weave
		_pick_goal()
		_fly_vel(_home_aim())
		entered = true
	elif _weave_step(dt):
		_fly_vel(_home_aim())
	var nx := position.x + vel.x * dt
	var ny := position.y + vel.y * dt
	if vel.x * (home.x - nx) > 0.0 or vel.y * (home.y - ny) > 0.0:   # still approaching on an axis
		if _in_range():
			chase_t = 0.0
			_lock()
			_go(S_CHASE)
	else:
		vel = Vector2.ZERO
		position = home
		_go(S_IDLE)

func _home_aim() -> Vector2:   # unit vector to home; (0, 1) when already there
	var d := home - position
	var l := d.length()
	return d / l if l != 0.0 else Vector2(0.0, 1.0)

func _anim_once(a: int) -> void:   # part: anim a, time 0, loop 0, ended flag 0 (set again by the host when the anim has ended)
	var n := "a%03d" % a
	sf.set_animation_loop(n, false)
	anim_done = false
	if not spr.animation_finished.is_connected(_on_anim_end):
		spr.animation_finished.connect(_on_anim_end)
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _on_anim_end() -> void:
	anim_done = true

# The DLL hit region while the tail runs: the second box of the part's current frame (vt+0x2cc(0), record 1), flags 0x40000081, power vt+0x260 = host ATK +0xa8 (CONFIRMED 2026-11-08).
func tail_rect() -> Rect2:
	var bs := HitCheck.frame_boxes(sf, spr.animation, spr.frame)
	if bs.size() < 2:
		return Rect2()
	var b = bs[1]
	return Rect2(position + Vector2(b.x, b.y), Vector2(b.w, b.h))

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], cf := 0x40000009) -> float:
	var d := super.contact_damage(player_rect, player_def, player_mnd, player_max_hp, p_resist, cf)
	if d > 0.0:
		return d
	if tail_on and not removed and hp > 0.0 and state == S_ATTACK:
		var r := tail_rect()
		if r.size != Vector2.ZERO and HitCheck.overlap(r, player_rect):
			return CvDamage.enemy_hits_player(atk, TAIL_FLAGS, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

func _dying() -> void:   # 0x89092798: v 0, clock 0, part hidden, gravity off, effect record at the position + the draw offset, done
	if entered:
		done = true
		return
	vel = Vector2.ZERO
	weave_clock = 0.0
	spr.visible = false
	tail_on = false
	spawn_effect(BOOM_DIR, BOOM_ANIM, position + weave)
	entered = true
	done = true
	removed = true   # INFERRED: the DLL never requests removal (vt+0x29c); the dead, hidden object is dropped here

func _reset() -> void:
	super._reset()
	home = position
	home_room = _room(position)
	prev_state = 0
	sub = 0
	chase_t = 0.0
	lost_t = 0.0
	tail_on = false
	vel = Vector2.ZERO
	var a := rng.randf_range(0.0, TAU)
	weave = Vector2(cos(a), sin(a)) * WEAVE_R
	_anim(0, 1.0)
