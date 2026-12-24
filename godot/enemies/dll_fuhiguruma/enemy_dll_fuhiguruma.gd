# DLL_FuHiguruma "Higuruma" (Extra Stage "The Legend of Fuma" fire wheel), docs/enemies/DLL_FuHiguruma.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs): base 0x89100000,
# factory 0x891113f8 (name "DLL_FuHiguruma", vtable 0x89101d98), Load 0x89111580 (vt+0x8), Init 0x89111688 (vt+0xc), spawn drop 0x89111860 (vt+0x14), Think 0x891118b8 (vt+0x1c) with the
# state functions 0x891119b8 (1 walk) / 0x89111ae0 (2 hop) / 0x89111c08 (3) / 0x89111d30 (4) / 0x89111e58 (5 death), direction setter 0x89111fc8, room-ahead probe 0x89112048, step probe
# 0x891120b0, damaged-alive 0x89112028 (flag +0x44d3), death flag 0x89112038 (+0x44d4). Fields: +0x44c0 state, +0x44c4 previous state, +0x44cc dir (+-1), +0x44d0 entered, +0x44d1 done,
# +0x44d2 drop done. A ground walker on EnemyDllBase (walker = true): the wheel rolls at 150 px/s (hit flags 0x40000109 = fire element), turns at a wall or a room change 64 px ahead and hops
# (vy -200, host gravity) at a ledge or a step up. States 3 / 4 (hops with vy -260 / -80) have no writer in the DLL.
class_name EnemyDllFuHiguruma extends EnemyDllBase
const S_NEW := 0
const S_WALK := 1
const S_HOP := 2
const S_HOP_B := 3        # never entered
const S_HOP_C := 4        # never entered
const S_DYING := 5
const SPEED := 150.0      # 0x89101cc8
const AHEAD := 64.0       # 0x89101cf4: room probe ahead (0x89112048)
const FLOOR_X := 18.0     # 0x89101cec: floor probe (dir x 18, 6)
const FLOOR_Y := 6.0      # 0x89101cf0
const STEP_X := 40.0      # 0x89101ce0: step probe 40 px ahead (0x891120b0)
const STEP_MAX := 16.0    # 0x89101cd8: a rise below 16 px is hopped
const HOP_VY := -200.0    # 0x89101ccc (state 2)
const LAND_VY := -0.00001 # 0x89101d18: landed when vy is above this and the object is not airborne
const FLAGS_BODY := 0x40000109   # Init vt+0x220: bit 0x100 = element 3 (fire)
const BOOM_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const BOOM_ANIM := "a005"   # death effect record: sprite list 1 (fumacom), anim 5, layer 5, life mode 1, scale 1, at (x, y - 8)

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Init: depth u16 +0x43fe x 0.002 + 10000 (0x89131408)
	walker = true
	dying_state = S_DYING
	wake_from = S_NEW
	wake_state = S_WALK

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x89111580: gravity on, probes: walls (-+16, -8), ceiling (0, -32), floor (dir x 18, 6), event mask 0x24012
	set_gravity(true)
	p_wall_l = true
	p_wall_l_ofs = Vector2(-16.0, -8.0)
	p_wall_r = true
	p_wall_r_ofs = Vector2(16.0, -8.0)
	p_ceil = true
	p_ceil_ofs = Vector2(0.0, -32.0)
	p_floor = true
	p_floor_ofs = Vector2(0.0, FLOOR_Y)

func _set_dir(d: float) -> void:   # 0x89111fc8: dir, part flip (2 = mirrored when facing right), floor probe (dir x 18, 6)
	dir = d
	facing = int(d)
	p_floor = true
	p_floor_ofs = Vector2(d * FLOOR_X, FLOOR_Y)

func _init_state() -> void:   # Init 0x89111688: dir from the facing vector, anim speed 0, body rect from the first frame box, flags 0x40000109
	_set_dir(1.0 if facing >= 0 else -1.0)
	flags = FLAGS_BODY
	_anim(0, 0.0)
	register_body_from_frame("a000", 0)

func contact_flags() -> int:
	return flags

func _ahead_room() -> int:   # 0x89112048: the room at (dir x 64 + x, y), ints
	return _room(Vector2(int(dir * AHEAD + position.x), int(position.y)))

func _blocked() -> bool:   # the wall probe on the side of the motion (+0x264 right / +0x260 left)
	return (r_wall_r != 0) if dir >= 0.0 else (r_wall_l != 0)

func _step_up() -> bool:   # 0x891120b0: floor probe chain 40 px ahead from y - 2 (callback +0x5c = StageHit.floor_ofs); a rise of 1..15 px
	if hit == null:
		return false
	var x := dir * STEP_X + position.x
	var y := position.y - 2.0
	var sum := 0
	var n := 0
	while n < 5:
		var d := hit.floor_ofs(int(x), int(y), false, true)
		if d == 0:
			break
		n += 1
		sum += d
		y += float(d)
	return sum < 0 and float(-sum) < STEP_MAX

func _turn(d: float, speed: float) -> void:
	_set_dir(d)
	vel.x = dir * speed

func _run(_dt: float) -> void:   # Think 0x891118b8 -> the state function
	match state:
		S_NEW: _new()
		S_WALK: _walk()
		S_HOP: _hop(HOP_VY, 0)
		S_HOP_B: _hop(-260.0, 0)
		S_HOP_C: _hop(-80.0, 1)

func _new() -> void:   # 0x8911197c: stop, anim speed 0, then straight to the walk state
	if not entered:
		vel.x = 0.0
		spr.speed_scale = 0.0
		entered = true
	_enter(S_WALK)

func _walk() -> void:   # 0x891119b8
	if not entered:
		vel.x = dir * SPEED
		spr.speed_scale = 1.0
		entered = true
	var here := _room(position)
	if _ahead_room() == here and not _blocked():
		if r_floor != 0 and not _step_up():
			return   # ground ahead, no step: keep rolling
		_enter(S_HOP)   # ledge or step: hop
		return
	_turn(-1.0 if dir >= 0.0 else 1.0, SPEED)   # a wall or another room 64 px ahead: turn

func _hop(vy0: float, variant: int) -> void:   # 0x89111ae0 / 0x89111c08 / 0x89111d30
	if not entered:
		entered = true
		vel.y = vy0
	var here := _room(position)
	var differs := _ahead_room() != here
	if variant == 0:
		if differs:
			_turn(-1.0 if dir >= 0.0 else 1.0, SPEED)
		elif _blocked():
			vel.x = 0.0
	elif differs or _blocked():   # state 4: turns on a wall as well
		_turn(-1.0 if dir >= 0.0 else 1.0, SPEED)
	if vel.y < 0.0 and r_ceil != 0:
		vel.y = 0.0
	if LAND_VY < vel.y and not airborne:
		_enter(S_WALK)

func _dying() -> void:   # 0x89111e58: velocity 0, part hidden, gravity and probes off, effect record at (x, y - 8), done
	if entered:
		done = true
		return
	vel = Vector2.ZERO
	clock = 0.0
	spr.visible = false
	set_gravity(false)
	p_wall_l = false
	p_wall_r = false
	p_floor = false
	spawn_effect(BOOM_DIR, BOOM_ANIM, position + Vector2(0.0, -8.0))
	entered = true
	done = true
	removed = true   # INFERRED: the DLL never requests removal (vt+0x29c); the dead, hidden object is dropped here

func _reset() -> void:
	super._reset()
	set_gravity(true)
	_load_state()
	_set_dir(1.0 if facing >= 0.0 else -1.0)
	flags = FLAGS_BODY
	drop_done = false
	terrain.in_air = false
	terrain.air_t = 0.0
	vel = Vector2.ZERO
	_prev_pos = Vector2.INF
