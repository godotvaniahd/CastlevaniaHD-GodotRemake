# DLL_FCredskl (Extra Stage "Origins" red skeleton, zone-spawned; it shares the sprite set of DLL_FCskl: anims 3 walk, 4 die, 5 revive), docs/enemies/DLL_FCredskl.md.
# Class code = the DLC DLL (re/dllFCredskl_decompiled.c): factory 0x885913e8 / ctor 0x88592038, Load 0x88591568 (vt+0x8), Init 0x88591688 (vt+0xc), spawn drop 0x88591760
# (vt+0x14), Update 0x885917b0 (vt+0x1c), pile state 0x885919d8, active state 0x88591ae8, direction setter 0x88591d68, Reset 0x88591e08 (vt+0x144).
# States (+0x44c0): 0 bone pile (anim 5 held at its first frame), 1 revive (anim 5, 0.43 s), 2 active (hops toward the player), 3 collapse (anim 4), 4 death (part 1 = anim 4).
# A killed skeleton collapses and, after the zone's respawn wait, the DLL Reset puts it back in state 0 at its death spot with prev state 4 -> it revives at once.
class_name EnemyDllFcRedSkl extends EnemyDllBase
const S_PILE := 0
const S_REVIVE := 1
const S_ACTIVE := 2
const S_COLLAPSE := 3
const S_DYING := 4
const WAKE_DX := 80.0         # 0x885919d8: pile wakes in its room at |dx| < 80, |dy| < 64
const WAKE_DY := 64.0
const SPEED := 50.0           # DAT 0x88581cd8; Hard 100 (0x88581cdc)
const SPEED_HARD := 100.0
const PERIOD := 1.0           # DAT 0x88581ce0 (wait between hops, and the entry value); Hard 0.2 (0x88581ce4)
const PERIOD_HARD := 0.2
const ANIM_RATE := 0.02       # 0x88581d20: hop anim speed = speed x 0.02 (anim 3 = 24 ticks: 0.4 s, Hard 0.2 s)
const HOP_VY := 64.0          # DAT 0x88581d00
const SLEEP := 5.0            # DAT 0x88581ce8: unaware for 5 s -> collapse
const FLAGS_BODY := 0x40000009
# Body rect registration: Init sets +0x2af / +0x298 = 0 -> host 0x82243b08(this, 0): the short is a FRAME number, the rect = box 0 of OPD frame 0 (-8, -32, 16, 32) as is (READ 2026-11-09,
# DLC_ENEMIES.md "Gravity default and the snap list"), registered by 0x82243b90 (EnemyDllBase.register_snap_frame; the object rests 1 px lower than with the old +1 / -1 rect).

var prev_state := 0           # +0x44c4
var sub := 0                  # +0x44c8
var timer := 0.0              # +0x44cc
var unaware := 0.0            # +0x44dc
var saved_dir := 1.0          # +0x44e8
var saved_pos := Vector2.ZERO # +0x44e0 / +0x44e4
var saved_ok := false
var anim_ended := false       # part 0 +0x28
var anim_n := ""
var anim_t := 0.0
var anim_speed := 1.0
var anim_loop := false

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Init: depth u16 +0x43fe x 0.002 + 10000 (0x885b1428)
	walker = true
	dying_state = S_DYING
	wake_from = -1             # a damaged-alive hit only resets the unaware timer

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x88591568: part 0 anim 5 looped, part 1 anim 4; gravity on; wall probes (-8 / 8, -14), floor probe (dir x 4, 12)
	set_gravity(true)
	p_floor = true
	p_floor_ofs = Vector2(dir * 4.0, 12.0)
	p_wall_l = true
	p_wall_l_ofs = Vector2(-8.0, -14.0)
	p_wall_r = true
	p_wall_r_ofs = Vector2(8.0, -14.0)

func _play(a: int, speed: float, loop: bool) -> void:   # part record: anim id, time 0, loop flag, ended flag 0, speed (stepped by hand: _step_anim)
	anim_n = "a%03d" % a
	anim_t = 0.0
	anim_speed = speed
	anim_loop = loop
	anim_ended = false
	spr.animation = anim_n
	spr.frame = 0
	spr.pause()
	_place_sprite()

func _step_anim(dt: float) -> void:   # host part animation: time += dt x speed, frame by the step durations, "ended" at the last step's end (non-looping)
	if anim_n == "" or sf == null or not sf.has_animation(anim_n):
		return
	var rate := sf.get_animation_speed(anim_n)
	var total := 0.0
	for i in sf.get_frame_count(anim_n):
		total += sf.get_frame_duration(anim_n, i) / rate
	total = maxf(total - 1.0 / rate, 0.0)   # 0x823d3330
	anim_t += dt * anim_speed
	if anim_t >= total and total > 0.0:
		if anim_loop:
			anim_t = fmod(anim_t, total)
		else:
			anim_t = total
			anim_ended = true
	var acc := 0.0
	var fr := sf.get_frame_count(anim_n) - 1
	for i in sf.get_frame_count(anim_n):
		acc += sf.get_frame_duration(anim_n, i) / rate
		if anim_t < acc:
			fr = i
			break
	if spr.frame != fr:
		spr.frame = fr

func _think(dt: float) -> void:
	_step_anim(dt)
	super(dt)

func _set_dir(d: float) -> void:   # 0x88591d68: dir, part flips (2 = mirrored when facing right), floor probe (dir x 4, 12)
	dir = d
	facing = int(d)
	p_floor = true
	p_floor_ofs = Vector2(d * 4.0, 12.0)

func _init_state() -> void:   # Init 0x88591688
	fx_mirror = false
	flags = FLAGS_BODY
	_play(5, 0.0, false)
	_set_dir(1.0 if facing >= 0 else -1.0)
	register_snap_frame(0, Vector2.ZERO, dir >= 0.0)   # Init: snap list +0x2af = 1, +0x298 = 0 (0x88581..): box 0 of OPD frame 0 (-8, -32, 16, 32) as is, mirrored with the flip (READ 2026-11-09; was an INFERRED frame 3 rect with the +1 / -1)

func _next(s: int) -> void:
	prev_state = state
	_enter(s)

func _on_hit_alive() -> void:
	hit_flag = true
	unaware = 0.0

func _run(dt: float) -> void:
	match state:
		S_PILE: _pile()
		S_REVIVE: _revive()
		S_ACTIVE: _active(dt)
		S_COLLAPSE: _collapse()

func _pile() -> void:   # 0x885919d8
	if not entered:
		vel.x = 0.0
		unaware = 0.0
		_play(5, 0.0, false)
		entered = true
		return
	spr.visible = true
	if prev_state == S_DYING:
		_next(S_REVIVE)
		return
	var tp := _tp()
	if _room(position) == _room(tp) and absf(tp.x - position.x) < WAKE_DX and absf(tp.y - position.y) < WAKE_DY:
		_next(S_REVIVE)

func _revive() -> void:   # state 1: anim 5 once at speed 1, then active
	if not entered:
		vel.x = 0.0
		_play(5, 1.0, false)
		entered = true
	if anim_ended:
		_next(S_ACTIVE)

func _collapse() -> void:   # state 3: anim 4 once at speed 1, then the pile
	if not entered:
		vel.x = 0.0
		timer = 0.0
		_play(4, 1.0, false)
		entered = true
	if anim_ended:
		_next(S_PILE)

func _wall_ahead(d: float) -> bool:
	return (r_wall_r != 0) if d >= 0.0 else (r_wall_l != 0)

func _active(dt: float) -> void:   # 0x88591ae8
	var spd := SPEED_HARD if hard else SPEED
	var period := PERIOD_HARD if hard else PERIOD
	if not entered:
		timer = period
		sub = 0
		_play(3, 0.0, false)
		vel.x = 0.0
		entered = true
	if _wall_ahead(dir) or r_floor == 0:   # wall or no floor ahead: turn around and reverse vx
		_set_dir(1.0 if dir < 0.0 else -1.0)
		vel.x = -vel.x
	if sub == 0:
		timer += dt
		if timer > period:
			_set_dir(-1.0 if _tp().x - position.x < 0.0 else 1.0)
			vel.y = HOP_VY
			vel.x = spd * dir
			_play(3, spd * ANIM_RATE, false)
			sub = 1
	elif sub == 1 and anim_ended:
		timer = 0.0
		vel = Vector2.ZERO
		_play(3, 0.0, false)
		sub = 0
	if _room(position) == _room(_tp()):
		unaware = 0.0
	else:
		unaware += dt
		if unaware > SLEEP:
			_next(S_COLLAPSE)

func _dying() -> void:   # state 4: part 1 = anim 4 (the die frames) at the death spot; ends when the anim ends
	if not entered:
		vel.x = 0.0
		timer = 0.0
		saved_dir = dir
		saved_pos = position
		saved_ok = true
		_play(4, 1.0, false)
		p_wall_l = false
		p_wall_r = false
		p_floor = false
		entered = true
	elif anim_ended:
		done = true
		removed = true

func _reset() -> void:   # Reset 0x88591e08: facing / position from the saved death spot, probes on, state 0 with the previous state kept (4 -> revives at once)
	done = false
	drop_done = true
	death_flag = false
	hit_flag = false
	entered = false
	prev_state = state
	state = S_PILE
	if saved_ok:
		position = saved_pos
		_set_dir(saved_dir)
	else:
		position = spawn_pos
	timer = 0.0
	unaware = 0.0
	_load_state()
	_set_dir(dir)
	flags = FLAGS_BODY
	terrain.in_air = false
	terrain.air_t = 0.0
	vel = Vector2.ZERO
	spr.visible = true
	_prev_pos = Vector2.INF
	_play(5, 0.0, false)
