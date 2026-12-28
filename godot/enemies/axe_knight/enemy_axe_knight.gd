# Axe Knight ("axe_am"), docs/enemies/axe_am.md (checklist 2026-11-01, every value from the exe unless tagged). Class: factory 0x822f2820, ctor 0x822f2598,
# vtable 0x821e3b00. Slots: +0x08 load 0x822e3d28 (frame part = OPD frame 30, the shield), +0x1c 0x822f2f70, +0x4c param 0x822f2870, +0x68 Init 0x822f28d8,
# +0x6c axe release 0x822f3030, +0x70 Think 0x822f32d8 (states 0..8, bdzf chain at 0x822f35d4), +0x84 0x822f5ca8, +0x88 OnDeath 0x822f5cd8,
# +0x8c guard hit 0x822f5d38, +0x9c boxes 0x822f6010, +0xb0 dash dust 0x822f5180, +0xb4 shield fall 0x822f53f8.
# Coordinates: the exe object point (+0x58) is the OPD frame pivot (60, 71) = sprite part 0; the Godot position is the floor point 25 px below it (PART0).
# Hooks (stage_objects): spawn_bone Callable(axe) (adds it to stage.bones), hit (StageHit) for the probes.
class_name EnemyAxeKnight extends EnemyBase

const S_SETUP := 0
const S_PATROL := 1
const S_APPROACH := 2
const S_ATTACK := 3
const S_CHARGE := 4
const S_DEAD := 7
const S_GONE := 8
# State 5 (0x822f4394: guard off, shield velocity (-2 facing, -4) per frame, back to 2) has no writer in the class (all 0x822f* routines searched): unused.

const PART0 := Vector2(0, -25)       # 0x822400e0(this, 0, 0) = +0x58 = pivot (60, 71); Init floor probes at y + 24 -> the floor row is pivot + 25
const WALK := 30.0                   # +0xf400 (0x821bfa84)
const AIR_G := 500.0                 # Think start, airborne: vy += 499.99 dt (0x821e0180), on top of the base fall (+0x11d = 1)
const THROW_OFF := [Vector2(10, 10), Vector2(20, -16), Vector2(10, -20)]   # 0x822f3030 subs 1 / 2 / 3 -> axe types 2 / 1 / 0, x * facing
const SHIELD_FRAME := 30             # load 0x822e3d28: 0x82242c88(this, 0x1e)
const SHIELD_AHEAD := 10.0           # Think start: +0xf3b8 = part 0 + (10 facing, 0) while the guard is up
# OPD frame pivots (header +0x21 / +0x23; draw and boxes are canvas - pivot, 0x823d34e0). Frames not listed: (60, 71).
const PIVOT_X := {17: 46, 27: 40, 28: 40, 29: 40, 30: 8, 31: 47, 32: 47, 33: 47, 34: 47, 35: 47, 36: 47, 37: 47, 38: 47}
const PIVOT_Y := {27: 40, 28: 40, 29: 40, 30: 16, 31: 47, 32: 47, 33: 47, 34: 47, 35: 47, 36: 47, 37: 47, 38: 47}

var spawn_bone: Callable = Callable()
var on_se: Callable = Callable()   # on_se(id, pos), wired by stage_objects
var param := 0               # set.dat param (0x822f2870)
var init_pos := Vector2.INF  # exe object point at Init (set by stage_objects)
var guard := false           # +0xf3e8: param low nibble 0 -> 1, 1 -> 0 (ctor 0)
var edge_mode := true        # +0xf3e9: param bits 4..7: 0 -> 0, 1 -> 1 (ctor 1); edge ray mode 3 (true) / 0x103 (false); copied to the axe +0x191
var guard_pool := 0.0        # +0xf3e0 = max HP x 0.5 (state 0)
var guard_cd := false        # +0xf3eb: set by a guard hit, cleared once +0xf408 > 0.25 s
var guard_cd_t := 0.0        # +0xf408
var damaged := false         # +0xf40c (set by +0x84; no reader found in the class)
var sub := 0                 # +0xf3d4
var tp := Vector2.ZERO       # +0xf3a8: target point (+0x60, the player's body middle)
var dir := Vector2.ZERO      # +0xf3c0: walk direction (state 0: (set.dat facing, 0))
var speed := 0.0             # +0xf400: 30, 0 on the paused walk ticks
var at := 0.0                # +0xf3f8: anim time carried over between anims (s)
var turn_t := 0.0            # +0xf3fc: patrol turn timer
var loops := 0               # +0xf41c: walk passes in state 2
var counter := 2             # +0xf418: rand(2, 5) (hard rand(1, 4)), b exclusive
var crouch_n := 0            # +0xf3d8: anim 8 passes in state 4
var released := false        # +0xf3ea
var fade := 0.0              # +0xf3dc (death)
var shield: Sprite2D = null
var sp := Vector2.ZERO       # +0xf3b8: shield point (world)
var sv := Vector2.ZERO       # +0xf3c8: shield velocity, px per frame
var s_spin := 0.0            # +0xf3f4
var s_bounces := 0           # +0xf3ec
var s_t := 0.0               # +0xf404
var s_fade := 0.0            # +0xf3e4
var s_angle := 0.0
var forced_pick := -1        # tests: force the attack roll (-1 = rand)
var sounds: Array = []       # cue ids in order (tests)
var dust_n := 0              # dash dust puffs made (tests)
var hit_part := -1           # HitCheck.mark_part: 0 = the shield region (guard box) when the guard is up
# Sprite clock (the exe sprite: +4/+0x14 tick, +0x4a pass end): driven here so the anim start times of 0x8225cec0(t, ...) are kept.
var a_id := 0
var a_t := 0.0               # s since the anim start (incl. the start time)
var a_loop := true
var a_stop := false          # sprite +0x4c = 0 (death sub 2)
var a_end := false           # the anim ended a pass this frame (+0x4a clear)
## Init 0x822f28d8: y = set.dat y - 24 (0x821f8ee0) before the drop; the exe point is part 0 (Godot position - PART0)
func place_at(set_point: Vector2) -> void:
	init_pos = set_point - Vector2(0, 24)
	position = init_pos - PART0

func _init() -> void:
	origin_shift = Vector2(-60, -96)
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame) on the exe point = part 0
	exe_pt = PART0

# --- Init 0x822f28d8 -------------------------------------------------------------------------------------------------------------------------------------
# Sprite lists mirrored by the set.dat facing; y = spawn y - 24 (0x821f8ee0) (stage_objects does this before the first-frame drop); floor probes
# (0, 24) (-8, 24) (10, 24), wall probes (8, 10) (8, -5) (8, -12), top probe (0, -18); no +0x11d write -> the generic first-frame drop puts the
# probe row y + 24 on the floor (StageObjects.EXE_DROP); anim 0 starts at (int((x + y) x 0.1) % 12 + 1) x 0.1 s; +0xf3b8 = part 0 + (10 facing, 0);
# counter rand(2, 5) (hard rand(1, 4)).
func _init_state() -> void:
	if not _param_read:
		_read_param()
	var p := init_pos if init_pos != Vector2.INF else part0()   # the exe point at Init: set.dat (x, y - 24), before the first-frame drop
	_play_from(0, float(int((p.x + p.y) * 0.1) % 12 + 1) * 0.1, true)
	sp = position + PART0 + Vector2(SHIELD_AHEAD * facing, 0)
	counter = _rand(1, 4) if hard else _rand(2, 5)
	state = S_SETUP
	_make_shield()
	_register_probes()

func _register_probes() -> void:   # Init 0x822f28d8: feet (0, 24) (-8, 24) (10, 24) 0x82243ac0, walls (8, 10) (8, -5) (8, -12) 0x82243a78, head (0, -18) inline; +0x11d is the ctor 1
	for f in [Vector2(0, 24), Vector2(-8, 24), Vector2(10, 24)]:
		exe_terrain.add_foot(f)
	for w in [Vector2(8, 10), Vector2(8, -5), Vector2(8, -12)]:
		exe_terrain.add_wall(w)
	exe_terrain.add_head(Vector2(0, -18))

var _param_read := false
func _read_param() -> void:   # vt+0x4c 0x822f2870 (other nibble values keep the ctor values: guard 0, edge 1)
	_param_read = true
	var lo := param & 0xf
	if lo == 0: guard = true
	elif lo == 1: guard = false
	var hi := (param >> 4) & 0xf
	if hi == 0: edge_mode = false
	elif hi == 1: edge_mode = true

func _rand(a: int, b: int) -> int:   # 0x825c08c8: a + r % (b - a), b exclusive
	return rng.randi_range(a, b - 1)

func _make_shield() -> void:
	if shield != null:
		return
	var f = sf.get_meta("frames")[SHIELD_FRAME]
	shield = Sprite2D.new()
	shield.texture = OpdLoader.held(asset_dir + "/" + f.png)
	shield.material = spr.material
	shield.centered = false
	shield.offset = Vector2(float(f.ox) - 8.0, float(f.oy) - 16.0)   # frame 30 pivot (8, 16): the part point is the oval's centre
	add_child(shield)   # list +0xf8 depth = body depth + 0.002 (0x821dfc38): drawn over the body
	_place_shield()

func _place_shield() -> void:
	if shield == null:
		return
	shield.position = sp - position
	shield.rotation = -s_angle   # part angles are counter-clockwise
	shield.flip_h = facing >= 0   # 0x822f53f8: vt+0x70(2) when facing >= 0

func shield_rect() -> Rect2:   # 0x822f6010 list +0xf8: frame 30 box (4, 2, 8, 28) - pivot, x0 - 10 facing right / x1 + 10 facing left
	var r := Rect2(sp + Vector2(-4, -14), Vector2(8, 28))
	if facing > 0:
		r = r.grow_side(SIDE_LEFT, 10.0)
	else:
		r = r.grow_side(SIDE_RIGHT, 10.0)
	return r

func shield_up() -> bool:
	return guard and shield != null and shield.visible and not removed and state != S_DEAD

# --- sprite clock -------------------------------------------------------------------------------------------------------------------------------------
var _len_sf: SpriteFrames = null     # the frames the caches below were built for
var _len_cache := {}                 # anim id -> length in ticks (frame durations never change at run time)
var _offsets_meta: Dictionary = {}   # sf meta "offsets" / "steps", read once
var _steps_meta: Dictionary = {}

func _cache_for_sf() -> void:
	if _len_sf == sf:
		return
	_len_sf = sf
	_len_cache = {}
	_offsets_meta = sf.get_meta("offsets") if sf != null and sf.has_meta("offsets") else {}
	_steps_meta = sf.get_meta("steps") if sf != null and sf.has_meta("steps") else {}

func _len(anim: int) -> float:   # ticks
	_cache_for_sf()
	if _len_cache.has(anim):
		return _len_cache[anim]
	var n := "a%03d" % anim
	var t := 0.0
	for i in sf.get_frame_count(n):
		t += sf.get_frame_duration(n, i)
	t = maxf(t - 1.0, 0.0)   # the clock 0x823d3330 ends / wraps one tick before the last step is over
	_len_cache[anim] = t
	return t

func _play_from(anim: int, t: float, loop: bool) -> void:   # 0x8225cec0(t, sprite, anim, loop, 1, 1)
	a_id = anim
	a_t = t
	a_loop = loop
	a_stop = false
	a_end = false
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	spr.animation = n
	spr.stop()
	_show()

func tick() -> int:   # sprite +4 -> +0x14: ticks into the current pass
	var total := _len(a_id)
	var ticks := a_t * 60.0
	if a_loop and total > 0.0:
		ticks = fmod(ticks, total)
	return int(minf(ticks, total))

func _advance(dt: float) -> void:
	a_end = false
	if a_stop:
		return
	var total := _len(a_id) / 60.0
	var before := a_t
	a_t += dt
	if total > 0.0:
		if a_loop:
			a_end = floor(a_t / total) > floor(before / total)
		else:
			a_end = a_t >= total
	_show()

func _show() -> void:
	var n := spr.animation
	var ticks := float(tick())
	for i in sf.get_frame_count(n):
		var d := sf.get_frame_duration(n, i)
		if ticks < d or i == sf.get_frame_count(n) - 1:
			if spr.frame != i:
				spr.frame = i
			break
		ticks -= d
	_place_sprite()

func _opd_frame() -> int:
	_cache_for_sf()
	var steps := _steps_meta
	if not steps.has(spr.animation) or spr.frame >= steps[spr.animation].size():
		return 0
	return int(steps[spr.animation][spr.frame])

func _pivot() -> Vector2:
	var f := _opd_frame()
	return Vector2(PIVOT_X.get(f, 60), PIVOT_Y.get(f, 71))

func _pivot_x() -> float:   # the exe mirrors about the frame pivot = the object point (x 0 here), not the body box centre
	return 0.0

func _place_sprite() -> void:   # frame drawn at canvas - pivot about part 0 (0x823d34e0), mirrored about the pivot
	_cache_for_sf()
	if spr.sprite_frames == null or not _offsets_meta.has(spr.animation):
		return
	if spr.frame >= _offsets_meta[spr.animation].size():
		return
	var o: Vector2 = _offsets_meta[spr.animation][spr.frame]
	SpriteFlip.place(spr, o - _pivot() + PART0, facing != art_dir, 0.0)

func boxes() -> Array:   # OPD frame boxes about the pivot, mirrored by facing
	var out := []
	var pv := _pivot()
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, position, facing != art_dir, 0.0, PART0 - pv))
	return out

# Boxes 0x822f6010: one-box frames register box 0 grown 5 px down (0x821f8a10) as 0x40000009 (hurt + contact); 2+ boxes: box 0 = 0x40000008 (hurt),
# box 1 = 0x40000001 (attack); power ATK (+0xa8). The shield region (0x40000011: guard + attack) comes first so a player attack on it is a guard hit.
func hurt_boxes() -> Array:
	var bs := boxes()
	if bs.size() == 1:
		var r: Rect2 = bs[0]
		return [Rect2(r.position, r.size + Vector2(0, 5))]
	return bs.slice(0, 1)

func contact_boxes() -> Array:
	var bs := boxes()
	var out := []
	if bs.size() == 1:
		var r: Rect2 = bs[0]
		out.append(Rect2(r.position, r.size + Vector2(0, 5)))
	elif bs.size() > 1:
		out.append(bs[1])
	if shield_up():
		out.append(shield_rect())
	return out

func hurt_shapes() -> Array:
	return ([shield_rect()] if shield_up() else []) + hurt_boxes()

# --- probes -------------------------------------------------------------------------------------------------------------------------------------------
func part0() -> Vector2:
	return position + PART0

func _tp() -> Vector2:
	if target == null:
		return part0()
	return target.target_point() if target.has_method("target_point") else target.position

# 0x82240348(this, -1, 0) = the airborne flag +0x126 the base collision 0x82243ea8 keeps (EnemyTerrain.in_air; the -1 argument variant is read like the buer's 1: INFERRED)
func _airborne() -> bool:
	return exe_terrain.in_air

func _same_room(p: Vector2) -> bool:
	return hit == null or hit.room_px(part0()) == hit.room_px(p)

# 0x8224f0f8(X, y0, y1, part 0, target point, flip): box [0, X] toward the sprite facing x [y0, y1] about part 0, same room (0x823c3150).
func in_box(x: float, y0: float, y1: float) -> bool:
	if target == null:
		return false
	var p := _tp()
	var d := p - part0()
	return d.x * facing >= 0.0 and d.x * facing <= x and d.y >= y0 and d.y <= y1 and _same_room(p)

# 0x822f4ea8: s = sign(dir.x) (dir.x < 0 -> -1); edge = 5 px ray down from part 0 + (2 s, 25) misses (0x8224e7c0, mode 3 or 0x103 by +0xf3e9);
# wall = ray from part 0 to part 0 + (15 s, 0) hits (0x8224eaf8, mode 3). Returns true when it may go on.
func can_go() -> bool:
	var s := -1.0 if dir.x < 0.0 else 1.0
	var p := part0() + Vector2(2.0 * s, 25.0)
	var q := part0()
	var edge := false
	var wall := false
	if hit != null:
		edge = not hit.ray_hit(p, p + Vector2(0, 5), 3 if edge_mode else 0x103)
		wall = hit.ray_hit(q, q + Vector2(15.0 * s, 0), 3)
	elif is_solid.is_valid():
		edge = true
		for i in 6:
			if _solid(p + Vector2(0, i)):
				edge = false
		for i in 16:
			if _solid(q + Vector2(s * i, 0)):
				wall = true
	return not (edge or wall)

func _face_point(p: Vector2) -> void:   # 0x82242a88: normalize(p - pos).x > 1e-5 -> right, < -1e-5 -> left
	var d := p - (position + PART0)
	if d.length() < 1e-5:
		return
	var nx := d.normalized().x
	if nx > 1e-5:
		facing = 1
	elif nx < -1e-5:
		facing = -1

func _face_vel() -> void:   # 0x82242960: a non-zero velocity faces right when vel.x > 0, else left
	if vel.length() > 1e-5:
		facing = 1 if vel.x > 0.0 else -1

func _se(id: int, at_p := Vector2.INF) -> void:
	sounds.append(id)
	var p := part0() if at_p == Vector2.INF else at_p
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

# --- Think 0x822f32d8 ---------------------------------------------------------------------------------------------------------------------------------
func _think(dt: float) -> void:
	_advance(dt)
	tp = _tp()
	if not _airborne():
		vel.x = dir.x * speed
	else:
		vel.x = 0.0   # 0x821f8ad0
		vel.y += AIR_G * dt   # on top of the base fall (EnemyTerrain.resolve, +0x11d = 1)
	if guard:
		sp = part0() + Vector2(SHIELD_AHEAD * facing, 0)
	match state:
		S_SETUP:
			dir = Vector2(float(facing), 0.0)   # +0x78
			state = S_PATROL
			guard_pool = max_hp * 0.5
		S_PATROL:
			_patrol(dt)
		S_APPROACH:
			_approach(dt)
		S_ATTACK:
			_attack(dt)
		S_CHARGE:
			_charge(dt)
		S_DEAD:
			_death(dt)
		S_GONE:
			vel = Vector2.ZERO
			removed = true   # vt+0x44(0)
			visible = false
	if not guard and shield != null and shield.visible:
		_shield_fall(dt)   # vt+0xb4
	elif shield != null:
		_place_shield()
	if guard_cd:
		guard_cd_t += dt
		if guard_cd_t > 0.25:
			guard_cd = false

func _gate_walk() -> void:   # walk ticks 0..16 and 33..48 pause (0x822f3688..0x822f36b8)
	var t := tick()
	if (t >= 0 and t <= 16) or (t > 32 and t <= 48):
		speed = 0.0

func _patrol(dt: float) -> void:   # 0x822f3648
	at += dt
	turn_t += dt
	speed = WALK
	_gate_walk()
	var ok := can_go()
	if turn_t > 5.0 and speed <= 0.1:
		dir = -dir
		turn_t -= 5.0
	elif not ok:
		dir = -dir   # (+0xf3f0 is flipped too, but it is recomputed from the sprite next frame)
		turn_t -= 5.0
	if a_end:
		at -= _len(0) / 60.0
	_face_vel()
	if in_box(200.0, -100.0, 224.0):
		state = S_APPROACH

func _approach(dt: float) -> void:   # 0x822f3824
	at += dt
	if a_end:
		_face_point(tp)
		at -= _len(0) / 60.0
		loops += 1
	speed = WALK
	var goal_x := tp.x - 100.0 if tp.x > part0().x else tp.x + 100.0   # 0x821f8f10
	var dx := goal_x - part0().x
	if a_end:
		dir = Vector2(signf(dx), 0.0) if absf(dx) > 0.0 else Vector2.ZERO   # normalize (dx, 0)
		crouch_n = 0
		if loops >= counter:
			loops = 0
			state = S_ATTACK
			counter = _rand(1, 4) if hard else _rand(2, 5)
	_gate_walk()
	if not _airborne():
		if dx * dx > 100.0:
			vel = dir * speed
		elif a_end:
			dir.x = 0.0
			vel = dir
		if not can_go():
			dir.x = 0.0
			vel = dir
	else:
		vel.x = 0.0
		vel.y += AIR_G * dt

func _back_to_walk(t: float) -> void:
	state = S_APPROACH
	sub = 0
	_play_from(0, t, true)

func _attack(dt: float) -> void:   # 0x822f3cd4, sub +0xf3d4
	match sub:
		0:
			released = false
			vel.x = 0.0
			var r := forced_pick if forced_pick >= 0 else _rand(0, 5)
			if r == 0:
				if in_box(200.0, -50.0, 20.0):
					_play_from(1, at, false); sub = 1
			elif r == 1:
				if in_box(200.0, -50.0, 20.0):
					_play_from(2, at, false); sub = 2
			elif r == 2:
				if in_box(200.0, -100.0, 224.0):
					_play_from(2, at, false); sub = 3
			elif r == 3:
				if not guard and in_box(200.0, -50.0, 20.0):
					_play_from(2, at, false); sub = 4
					_face_point(tp)
			elif not guard and in_box(30.0, -50.0, 20.0):
				_play_from(4, at, false); sub = 5
				_face_point(tp)
				var d := Vector2(tp.x - part0().x, 0.0)
				dir = d.normalized() if d.length() > 0.0 else d
			_face_point(tp)
		1:
			at += dt
			if guard:
				sp = Vector2(sp.x, sp.y + (10.0 if tick() >= 5 else 0.0))   # the shield drops 10 px with the low throw (0x822f3ebc)
			if a_end:
				at -= _len(1) / 60.0
				_back_to_walk(at)
		2, 3:
			at += dt
			if a_end:
				at -= _len(2) / 60.0
				_back_to_walk(at)
		4:
			if not can_go():
				_back_to_walk(at)
			sub = 0
			state = S_CHARGE
		5:
			if not can_go():
				_back_to_walk(at)
			at += dt
			var v := maxf(0.0, 30.0 - 10.0 * at)
			dir = Vector2(facing * v, 0.0)
			vel = dir
			if a_end:
				vel.x = 0.0
				at = 0.0
				dir = Vector2.ZERO
				_back_to_walk(0.0)
	_release()

# vt+0x6c 0x822f3030 (after Think): state 3, sub 1 at tick >= 43 -> type 2 at (10 f, 10); sub 2 at tick >= 20 -> type 1 at (20 f, -16);
# sub 3 at tick >= 20 -> type 0 at (10 f, -20); once per throw (+0xf3ea); facing flag = sprite flip (vt+0x74).
func _release() -> void:
	if state != S_ATTACK or released or sub < 1 or sub > 3:
		return
	if tick() < (43 if sub == 1 else 20):
		return
	released = true
	_throw([2, 1, 0][sub - 1], THROW_OFF[sub - 1])

func _throw(type: int, off: Vector2) -> void:   # 0x822f6de0 -> ctor 0x82498ea8
	if not spawn_bone.is_valid():
		return
	var a := EnemyAxe.new()
	a.position = part0() + Vector2(off.x * facing, off.y)
	a.atk = atk
	a.on_se = on_se
	a.flag191 = edge_mode   # +0x191 = 1 when +0xf3e9 != 0
	a.room_of = func(p: Vector2) -> int: return hit.room_px(p) if hit != null else 0
	a.overlay_at = func(p: Vector2) -> bool: return hit != null and hit.overlay_point(p)
	a.stage_hit = hit
	a.launch(facing, type)
	spawn_bone.call(a)

func _charge(dt: float) -> void:   # state 4, 0x822f4448
	match sub:
		0:
			vel.x = 0.0
			crouch_n = 0
			at = 0.0
			_play_from(8, 0.0, true)
			sub = 1
			var d := Vector2(tp.x - part0().x, 0.0)
			dir = d.normalized() if d.length() > 0.0 else d
		1:
			at += dt
			if a_end:
				at -= _len(8) / 60.0
				crouch_n += 1
			if crouch_n > 2:
				_play_from(4, at, false)
				sub = 2
		2:
			at += dt
			var n := int(at / 0.0166834)   # 0x82902fd4 = 1 / 59.94
			if n % 3 == _rand(2, 3) and n > 5:
				_dust()
			vel = Vector2(dir.x * (210.0 - 4.0 * n), vel.y)   # 0x821beeb4
			if not can_go():
				sub = 3
			if a_end:
				crouch_n = 0
				_back_to_walk(at)
		3:
			vel.x *= pow(0.95, dt * 60.0)   # 0x821f8ac0, per frame
			if a_end:
				crouch_n = 0
				_back_to_walk(at)

# vt+0xb0 0x822f5180: p_com00 smoke (0x8222dd18, depth 65535) at part 0 + (frand(-3, 3) - 13 facing, 25 + frand(-3, 3)), life frand(0.2, 0.8),
# scale frand(0.1, 0.4) -> frand(0.6, 1.0), colour 0xffffff80, rise frand(16, 24).
func _dust() -> void:
	var at_p := part0() + Vector2(rng.randf_range(-3.0, 3.0) - 13.0 * facing, 25.0 + rng.randf_range(-3.0, 3.0))
	if FxSprite.smoke(get_parent(), at_p, rng.randf_range(0.2, 0.8), rng.randf_range(0.1, 0.4), rng.randf_range(0.6, 1.0), rng.randf_range(16.0, 24.0)) != null:
		dust_n += 1

# --- death 0x822f4890 ---------------------------------------------------------------------------------------------------------------------------------
func _death(dt: float) -> void:
	match sub:
		0:
			at = 0.0
			_se(0x55)   # SE_EN_YOROI_SMALL_OUT at part 0
			vel = Vector2.ZERO
			exe_terrain.air_t = 0.0
			_play_from(5, 0.0, true)
			guard = false
			s_spin = float(facing)
			sv = Vector2(facing, -1.0)
			_death_fx()
			sub = 1
		1:
			at += dt
			if int(at * 60.0) % 8 == 0:
				_se(0xab)   # SE_EN_FIRE_OUT
			exe_terrain.air_t = 0.0
			vel = Vector2.ZERO
			sv = Vector2(s_spin, -1.0)
			if tick() > 30:
				sub = 2
				a_stop = true   # sprite +0x4c = 0
		2:
			at += dt
			if int(at * 60.0) % 8 == 0 and at < 2.0:
				_se(0xab)
			exe_terrain.air_t = 0.0
			fade += dt * 30.0
			vel = Vector2.ZERO
			var a := int(255.0 - 8.0 * fade)
			if a < 0:
				state = S_GONE
			else:
				var c := float(a) / 255.0
				modulate = Color(c, c, c, c)   # vt+0x8c (a, a, a, a): darkens and fades

# Death effects (sub 0): sparks = burst emitter 0x82228780 at part 0 + (0, 10), radius 20, 0.8 s, 60 objects (factory 0x822f5968: p_com00 0x8222d4d0
# type 0 = anim 0, velocity (0, -5), acceleration (0, -frand(100, 400))); flames = 0x822f5a50(part 0 + (0, 20)): emitter at + (0, 5), radius 8, 0.7 s,
# int(scale x 40) + 1 = 41 flame blobs (factory 0x822f5b88: 0x824970a0, drift (frand(-0.5, 0.5), -frand(1, 2)) px per tick, damping frand(0.85, 0.95)
# per axis, colour 0xffcc7f99, fade after 0.6 s).
func _death_fx() -> void:
	var par := get_parent()
	if par == null:
		return
	var r := rng
	FxBurst.start(par, part0() + Vector2(0, 10), 20.0, 0.8, 60, func(p: Vector2) -> void:
		var f := FxSprite.spark(par, 0, p)
		if f != null:
			f.vel = Vector2(0, -5)
			f.accel = Vector2(0, -r.randf_range(100.0, 400.0)))
	FxBurst.start(par, part0() + Vector2(0, 25), 8.0, 0.7, int(scale.x * 40.0) + 1, func(p: Vector2) -> void:
		FxBlob.spawn(par, p, Vector2(r.randf_range(-0.5, 0.5), -r.randf_range(1.0, 2.0)),
			Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.6))

# --- shield fall vt+0xb4 0x822f53f8 (guard off, shield still shown) -----------------------------------------------------------------------------------
# Per frame: (state 7 before the first bounce: sv.x = 0) sp += sv; sp.x -= 1.5 facing; sp.y += -3 + 12 T + 0.3 n (T = +0xf404 += dt, n = bounces);
# angle += (n + 1) x 0.1 when sv.x < 0, else -=; floor (0x823c2d80 at sp + (0, 10)) -> T = 0, SE 0x56 for the first two, n += 1; after the first
# bounce the colour (v, v, v, v), v = 255 - 600 t, hidden at v < 1.
func _shield_fall(dt: float) -> void:
	var k := dt * 60.0
	if state == S_DEAD and s_bounces == 0:
		sv.x = 0.0
	sp += sv * k
	sp.x += float(facing) * -1.5 * k
	sp.y += (-3.0 + 12.0 * s_t + 0.3 * s_bounces) * k
	s_t += dt
	if sv.x < 0.0:
		s_angle += (s_bounces + 1) * 0.1 * k
	else:
		s_angle -= (s_bounces + 1) * 0.1 * k
	if _solid(sp + Vector2(0, 10)):
		s_t = 0.0
		if s_bounces < 2:
			_se(0x56, sp)
		s_bounces += 1
	if s_bounces > 0:
		s_fade += dt * 600.0
		var v := maxf(0.0, 255.0 - s_fade)
		if v < 1.0:
			shield.visible = false
		else:
			var c := v / 255.0
			shield.modulate = Color(c, c, c, c)
	_place_shield()

# --- hits ---------------------------------------------------------------------------------------------------------------------------------------------
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var part := hit_part
	hit_part = -1
	if part == 0 and shield_up():
		guard_hit(power, flags, dragon_helm, berserker)
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

# vt+0x8c 0x822f5d38 (a player attack on the 0x10 shield region): once per 0.25 s, normal damage (0x82227b70) off the pool; pool <= 0 -> SE 0x56 at
# part 0, guard off (the shield falls, vt+0xb4); otherwise the block effect 0x822f5ea0 at the contact point: GUARD text (0x8222d7b8 type 0 = p_com00
# frame 531 + language), guard spark (0x8222d6d0 type 5 = anim 0x3e) and SE 0x31 SE_HIT_M_AVOID.
func guard_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> void:
	if guard_cd:
		return
	var d := CvDamage.player_hits_enemy(power, flags, def, max_hp, resist, dragon_helm, berserker, petrified)
	guard_pool -= d
	guard_cd = true
	guard_cd_t = 0.0
	if guard_pool <= 0.0 and guard:
		_se(0x56)   # SE_EN_A_ARMER_TATE
		guard = false
	if guard and guard_pool > 0.0:
		var c := sp   # contact point 0x823c70a8 (INFERRED: the shield centre)
		GuardText.spawn(get_parent(), c)
		FxSprite.spawn(get_parent(), 0x3e, c)
		_se(0x31, c)

func _on_hit_alive() -> void:   # vt+0x84 0x822f5ca8
	if state == S_PATROL:
		state = S_APPROACH
	damaged = true

func _on_death() -> void:   # 0x822f5cd8: base OnDeath, state 7, sub 0, +0xf3f8 = 0
	state = S_DEAD
	sub = 0
	at = 0.0
	fade = 0.0
