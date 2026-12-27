# DLL_PSkillerf (Extra Stage "The One Who Is Many" killer fish), docs/enemies/DLL_PSkillerf.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs): base 0x88700000,
# factory name "DLL_PSkillerf", vtable 0x88701d70, Load 0x88711638 (vt+0x8), Init 0x887117d8 (vt+0xc), Think 0x88711848 (vt+0x1c), states 0x88711948 (2 swim) / 0x88711cc0 (3 death),
# damaged-alive 0x88711928 (flag +0x44e4, unused), death flag 0x88711938 (+0x44e5). Fields: +0x44c0 state, +0x44c4 sub-state, +0x44c8 dir (+-1), +0x44cc clock, +0x44d0 speed,
# +0x44d4 max speed, +0x44d8 acceleration, +0x44dc wait time, +0x44e0 swim duration. The fish waits (2 s, Hard 1 s), swims sideways for 2..3 s (accelerates to 59.94 px/s,
# Hard 89.91, then brakes at 2.5 x the acceleration), turns at a wall (probes 32 px ahead) or when its forward ray is shorter than 16 px, and dies with a 0.8 s fade of its dead frame.
class_name EnemyDllPSkillerf extends EnemyDllBase
func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Load: depth u16 +0x43fe x 0.002 + 10000 (0x88731428)
const S_NEW := 0
const S_WAIT := 1
const S_SWIM := 2
const S_DYING := 3
const S_DEAD := 4
const MAX_SPEED := 59.94          # 0x88701cd0 (Hard 89.91 = 0x88701d0c)
const MAX_SPEED_HARD := 89.91
const ACCEL := 71.85606           # 0x88701d14 (Hard 0.03 x 3592.803 = 107.78409)
const ACCEL_HARD := 107.78409
const WAIT := 2.0                 # 0x88701ce8 (Hard 1.0)
const WAIT_HARD := 1.0
const BRAKE := 2.5                # 0x88701d18: deceleration = acceleration x 2.5
const PROBE_X := 32.0             # wall probes at (x -+ 32, y + 16) (Load: +0x248.. = -32, 16, 32, 16)
const PROBE_Y := 16.0
const RAY_LEN := 4096.0           # ray callback +0x449c = 0x8224e890
const RAY_MIN := 16.0             # swim on only while the forward ray is longer than this (0x88701cd8)
const DEATH_T := 0.8              # 0x88701d20
const DEATH_K := 318.75           # 0x88701d24: alpha = (0.8 - t) x 318.75
const SE_DEATH := 0x38
const DEAD_FRAME := 14            # part B0: vt+0x38c(0xe, 0) = OPD frame 14 (no animation uses it)
const DEAD_ANIM := "a900"
const PUFF_ANIM := 3                # death puffs: record default variant 3 = p_com00 anim 3 (ctor 0x8222d4d0)
const A_IDLE := 0
const A_SWIM := 1
const A_TURN := 2

var sub := 0                      # +0x44c4
var spd := 0.0                    # +0x44d0
var max_spd := MAX_SPEED
var acc := ACCEL
var wait_s := WAIT
var dur := 0.0                    # +0x44e0
var anim_ended := false           # part record +0x28
var wall_l := false               # +0x260 (probe 0x823c2468 at x - 32, y + 16)
var wall_r := false               # +0x264 (probe 0x823c2720 at x + 32, y + 16)

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	sf = OpdLoader.load_object(dir_path, true)   # frame pivot (28, 16) on the object point
	spr.sprite_frames = sf
	max_spd = MAX_SPEED_HARD if hard else MAX_SPEED
	acc = ACCEL_HARD if hard else ACCEL
	wait_s = WAIT_HARD if hard else WAIT
	_add_dead_frame()
	spr.animation_finished.connect(func() -> void: anim_ended = true)

func _add_dead_frame() -> void:   # part B0 shows OPD frame 14 (static)
	var data = JSON.parse_string(FileAccess.get_file_as_string(asset_dir + "/object.json"))
	var f = data.frames[DEAD_FRAME]
	sf.add_animation(DEAD_ANIM)
	sf.set_animation_speed(DEAD_ANIM, OpdLoader.TICK_RATE)
	sf.set_animation_loop(DEAD_ANIM, false)
	sf.add_frame(DEAD_ANIM, load(asset_dir + "/" + f.png), 1.0)
	var offs: Dictionary = sf.get_meta("offsets")
	offs[DEAD_ANIM] = [Vector2(f.ox - f.px, f.oy - f.py)]

func _init_state() -> void:   # Init 0x887117d8: dir and the record flip from the facing vector, anim 0 from Load
	flags = 0x40000009
	dying_state = S_DYING
	wake_from = -1
	_init_common()
	_face_dir(dir)

func _set_anim(a: int, loop: bool) -> void:   # vt+0x31c(0, part, anim, loop): restarts the anim (time 0, ended 0)
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_ended = false
	spr.animation = n
	spr.frame = 0
	spr.frame_progress = 0.0
	spr.speed_scale = 1.0
	spr.play(n)
	_place_sprite()

func _probes() -> void:   # host Think prelude: the DLL-requested terrain probes at the start of every update
	if hit == null:
		wall_l = false
		wall_r = false
		return
	wall_l = hit.edge_l(int(position.x - PROBE_X), int(position.y + PROBE_Y), true) != 0
	wall_r = hit.edge_r(int(position.x + PROBE_X), int(position.y + PROBE_Y), true) != 0

func _wall_ahead() -> bool:   # [0x99] when dir >= 0 else [0x98]
	return wall_r if dir >= 0.0 else wall_l

func _ray_ahead() -> float:   # callback +0x449c(origin, dir) -> 0x8224e890: distance to the first solid cell along (dir, 0), 0 when nothing is hit
	if hit == null:
		return 0.0
	var o := Vector2(position.x + dir * PROBE_X, position.y + PROBE_Y)
	var h: Vector2 = hit.ray_cast(Vector2(int(o.x), int(o.y)), Vector2(int(o.x) + dir * RAY_LEN, int(o.y)), 3, true)
	return 0.0 if h == Vector2.INF else h.distance_to(Vector2(int(o.x), int(o.y)))

func _run(dt: float) -> void:   # Think 0x88711848
	_probes()
	match state:
		S_NEW:
			_next(S_WAIT)
		S_WAIT:   # clock counts up to the wait time
			clock += dt
			if clock >= wait_s:
				_next(S_SWIM)
		S_SWIM:
			if _swim(dt):
				_next(S_WAIT)

func _next(s: int) -> void:   # clock := 0, sub := 0
	state = s
	clock = 0.0
	sub = 0

func _enter(s: int) -> void:   # the death flag handler: clock 0, state 3, sub 0
	super._enter(s)
	clock = 0.0
	sub = 0

func _swim(dt: float) -> bool:   # 0x88711948 (true = finished)
	match sub:
		0:
			clock = 0.0
			dur = rng.randf() + 2.0   # callback +0x43f8(0, 1) + 2
			spd = 0.0
			_set_anim(A_SWIM, true)
			sub = 1
		1:
			if not _wall_ahead():
				var go := true
				if spd > max_spd * 0.5:
					go = _ray_ahead() > RAY_MIN
				if go:
					spd = minf(acc * dt + spd, max_spd)
					vel = Vector2(spd * dir, 0.0)
					clock += dt
					if clock < dur:
						return false
				sub = 3
				return false
			spd = 0.0
			vel = Vector2.ZERO
			sub = 2
			_set_anim(A_TURN, false)
		2:   # turn anim, then the other way
			if not anim_ended:
				return false
			_face_dir(-dir)
			_set_anim(A_SWIM, true)
			sub = 1
			if dur - clock >= 2.0:
				return false
			_set_anim(A_IDLE, true)
			return true
		3:   # brake
			spd -= acc * dt * BRAKE
			if spd > 0.0 and not _wall_ahead():
				vel = Vector2(spd * dir, 0.0)
				return false
			spd = 0.0
			vel = Vector2.ZERO
			if dur <= clock:
				_set_anim(A_IDLE, true)
				return true
			sub = 2
			_set_anim(A_TURN, false)
	return false

func _dying() -> void:   # 0x88711cc0
	if sub == 0:
		spr.visible = true
		if spr.animation == "a%03d" % A_TURN:
			dir = -dir   # a fish caught in its turn dies facing the way it was turning
		_face_dir(dir)
		vel = Vector2.ZERO
		spr.animation = DEAD_ANIM
		spr.frame = 0
		spr.modulate = Color(1, 1, 1, 1)
		_place_sprite()
		sub = 1
		_death_fx()
	else:
		var before := clock
		clock += _dying_dt
		if clock >= DEATH_T:
			spr.visible = false
			state = S_DEAD
			done = true
			removed = true   # INFERRED: the DLL never requests removal (vt+0x29c)
		else:
			var a := int((DEATH_T - before) * DEATH_K) & 0xff
			spr.modulate = Color(1, 1, 1, float(a) / 255.0)

func _death_fx() -> void:   # three p_com00 puffs at x + (i - 1) x 20 + frand(-8, 8), y + frand(-8, 8) and SE 0x38
	var par := get_parent()
	if par == null:
		return
	for i in 3:
		var fx := rng.randf_range(-8.0, 8.0)
		var fy := rng.randf_range(-8.0, 8.0)
		var pf := FxSprite.spawn(par, PUFF_ANIM, Vector2((float(i) - 1.0) * 20.0 + position.x + fx, position.y + fy))
		if pf != null:
			pf.z_index = z_index   # the record's depth and layer are its own part's (0x88711cc0)
	SePlayer.play(SE_DEATH, position)

func _think(dt: float) -> void:
	if done:
		return
	if death_flag:
		death_flag = false
		_enter(dying_state)
	hit_flag = false
	if state == dying_state:
		_dying_dt = dt
		_dying()
	else:
		_run(dt)

var _dying_dt := 0.0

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
	spd = 0.0
	anim_ended = false
