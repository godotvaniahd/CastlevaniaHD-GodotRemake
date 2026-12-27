# DLL_PSfishh (Extra Stage "Lord of Flies" fish man, sprite set `fmhb`), docs/enemies/DLL_PSfishh.md. Class code = the DLC DLL (_scratch/dllpe2):
# PE base 0x88680000 (code from 0x88690000), factory name "DLL_PSfishh", vtable 0x88681d88, preload spec 0x88691648 (vt+0x4: type 0xb id 1), Load 0x886916f8 (vt+0x8), set.dat param
# 0x886919f8 (vt+0x10: byte +0x44de = param != 0), Init 0x88691968 (vt+0xc), pre-think 0x886925f8 (vt+0x18), Update 0x88691a30 (vt+0x1c), states 0x88691c78 (2 attack) /
# 0x88692080 (3 death), damaged-alive 0x88691c58 (flag +0x44dc), death 0x88691c68 (flag +0x44dd).
# Fields: +0x44c0 state, +0x44c4 sub, +0x44c8 dir (+-1), +0x44cc timer, +0x44d0 attack wait, +0x44e0 / +0x44e4 home point, +0x44e8 / +0x44ec death piece offset (x, y), +0x44d4 puff timer,
# +0x44d8 puff counter. A standing fish man: it waits until the player is within 128 x 80 in its room (or it is hit), turns toward the player (anim 3), waits 1.5..2.5 s (Hard 1.0..1.5),
# breathes (anim 1, 133 ticks in) and throws one shot (type 0xb id 1), recovers (anim 2) and starts over; it dies into three body pieces that sink, puff and fade.
class_name EnemyDllPSfishh extends EnemyDllBase
const S_NEW := 0
const S_WAIT := 1
const S_ATTACK := 2
const S_DYING := 3
const S_DEAD := 4
const SEE_X := 128.0              # state 1 detect (0x88681cd4 / cd8), same room only
const SEE_Y := 80.0
const WAIT_BASE := 1.5            # attack wait = frand(0, 1) + 1.5 (Hard frand(0, 0.5) + 1.0)
const WAIT_HARD_BASE := 1.0
const FIRE_TICK := 133            # state 2 anim 1: the shot is thrown from this anim time on (0x85)
const SHOT_OFS := Vector2(24.0, 2.0)   # shot start (dir x 24, y + 2)
const SHOT_FLAGS := 0x4000010a
const SHOT_POWER_K := 1.2
const BODY_FRAME := 18            # vector B part 0: shown for a set.dat param != 0
const PIECES := [21, 20, 19]      # vector B parts 1..3 (death pieces)
const SINK := 3.0                 # pieces 2 / 3 sink by up to 3 px (59.94 dt per update)
const SINK_RATE := 59.94
const FADE := 0.8
const PUFF_GAP := 0.1
const SE_PUFF := 0x38
const FLAGS_BODY := 0x40000009
const TICK := 60.0
const MUZZLE_ANIM := 5            # effect record anim id (own OPD, frames 26..32)
const MUZZLE_X := 18.0            # 0x88681d4c
const MUZZLE_VEL := Vector2(0.0, -11.988)   # 0x88681d50

var sub := 0
var timer := 0.0                  # +0x44cc
var wait := 1.5                   # +0x44d0
var home := Vector2.ZERO          # +0x44e0 / +0x44e4
var has_base := false             # +0x44de
var anim_clock := 0.0             # host anim time of part 0 (+0x4 of the part record), seconds
var anim_len: Dictionary = {}     # anim id -> total ticks
var anim_loop := true
var piece_sink := 0.0             # +0x44ec
var puff_t := 0.0                 # +0x44d4
var puff_n := 0                   # +0x44d8
var find_enemy: Callable = Callable()   # host +0x4474 = 0x8225aba0 (StageObjects hands it to every DLL_* enemy)
var shots_requested := 0          # shot records the DLL pushed (type 0xb, id 1 = DllShotPsFishh)
var shot_log: Array = []
var muzzle_puffs: Array = []      # spawned muzzle DllPuff nodes (tests)
var shots: Array = []           # spawned DllShotPsFishh nodes (tests)
var spawn_shot: Callable = Callable()   # stage_objects: adds the shot to the stage and the damage list
var base_b: Sprite2D = null       # vector B part 0
var pieces: Array = []            # vector B parts 1..3
var piece_alpha := 1.0
var puffs := 0

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Load: depth u16 +0x43fe x 0.002 + 10000 (0x886b1440)
	walker = true
	dying_state = S_DYING
	drop_done = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	sf = OpdLoader.load_object(dir_path, true)   # per-frame pivot (67, 24)
	spr.sprite_frames = sf
	set_gravity(false)   # Load 0x886916f8: vt+0x28c(0); the wrapper Load = sync-in, DLL Load, sync-out, so it persists (host +0x11d = 0) until the pre-think of states 1 / 2 raises it (DLC_ENEMIES.md "Gravity default and the snap list")
	var d = JSON.parse_string(FileAccess.get_file_as_string(dir_path + "/object.json"))
	for i in d.anims.size():
		var t := 0
		for s in d.anims[i].steps:
			t += int(s.dur)
		anim_len[i] = t
	_make_parts()

func _frame_sprite(frame: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(asset_dir + "/" + sf.get_meta("frames")[frame].png)
	s.material = spr.material
	s.centered = false
	s.visible = false
	add_child(s)
	return s

func _make_parts() -> void:
	base_b = _frame_sprite(BODY_FRAME)
	base_b.z_as_relative = false   # vector B part 0 (frame 18, the param base piece) keeps the part record defaults layer 3 / depth 25000 (Load sets the depth of B1..B3 only): effect band
	base_b.z_index = DrawOrder.layer_depth(3, 25000.0)
	for f in PIECES:
		pieces.append(_frame_sprite(f))

func _place_b(s: Sprite2D, frame: int, off := Vector2.ZERO) -> void:   # a static OPD frame at the object point with the part flip (mirrored when dir >= 0)
	var f = sf.get_meta("frames")[frame]
	var ox := float(f.ox)   # load_object(dir, true) already subtracted the frame pivot from ox / oy
	var oy := float(f.oy)
	var mirrored := dir > 0.0
	s.scale.x = -1.0 if mirrored else 1.0
	s.offset = Vector2(-ox - float(f.w) if mirrored else ox, oy)
	s.position = off

func _set_anim(a: int, loop: bool) -> void:   # vt+0x31c(0, part 0, anim, loop)
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_clock = 0.0
	anim_loop = loop
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _anim_id() -> int:
	return int(String(spr.animation).substr(1))

func _anim_ended() -> bool:   # host flag rec +0x28: a once-anim that has played all its steps
	return not anim_loop and anim_clock * TICK >= float(anim_len.get(_anim_id(), 0))

func _init_state() -> void:      # Load 0x886916f8 + set.dat param + Init 0x88691968
	flags = FLAGS_BODY
	_init_common()
	has_base = param != 0
	_face(float(facing) if facing != 0 else 1.0)
	home = position
	_set_anim(0, true)
	base_b.visible = has_base
	_place_b(base_b, BODY_FRAME)

func _face(v: float) -> void:    # 0x88691968: >= 0 -> dir +1 flip 2 (mirrored; art faces left), else -1 flip 0
	dir = 1.0 if v >= 0.0 else -1.0
	facing = int(dir)
	_place_sprite()
	if has_base:
		_place_b(base_b, BODY_FRAME)

func _think(dt: float) -> void:  # pre-think 0x886925f8 then Update 0x88691a30
	_sync_in()
	if done:
		return
	anim_clock += dt
	_pre_think()
	if death_flag:
		death_flag = false
		timer = 0.0
		state = S_DYING
		sub = 0
	match state:
		S_NEW:
			register_snap_frame(0, Vector2.ZERO, dir >= 0.0)   # snap list (+0x298 = frame 0, flag +0x2af, host 0x82243b08): box 0 of frame 0 as is (sf is loaded with the frame pivot (67, 24) already subtracted), mirrored with the part flip (READ 2026-11-09)
			_go(S_WAIT)
		S_WAIT:
			_wait()
		S_ATTACK:
			if _attack(dt):
				_go(S_WAIT)
		S_DYING:
			if _die(dt):
				_go(S_DEAD)
		S_DEAD:
			done = true
			removed = true   # the host never removes a set.dat DLL enemy and the DLL idles hidden here (no box): `removed` is the same on screen (DLC_ENEMIES.md "Removal")
	hit_flag = false

func _go(s: int) -> void:
	timer = 0.0
	sub = 0
	state = s

# 0x886925f8 (states 1, 2 and > 4): ask the host for another DLL_PSfishh at (x, row + 14), row = home y + 24 x int((y - home y) / 24): none -> gravity on; found while gravity is on -> gravity off,
# vy 0, y = row.
func _pre_think() -> void:
	if state == S_NEW or (state >= S_DYING and state <= S_DEAD):
		return
	var row := float(int((position.y - home.y) / 24.0) * 24) + home.y
	var other: Node2D = find_enemy.call("DLL_PSfishh", Vector2(position.x, row + 14.0), self) if find_enemy.is_valid() else null
	if other == null:
		set_gravity(true)
	elif terrain.gravity_on:
		set_gravity(false)
		vel.y = 0.0
		position.y = row

func _wait() -> void:            # state 1
	if not hit_flag:
		var tp := _tp()
		if not (target != null and _room(position) == _room(tp) and absf(tp.x - position.x) < SEE_X and absf(tp.y - position.y) < SEE_Y):
			return
	if hard:
		wait = rng.randf_range(0.0, 0.5) + WAIT_HARD_BASE
	else:
		wait = rng.randf_range(0.0, 1.0) + WAIT_BASE
	var side := -1.0 if _tp().x - position.x < 0.0 else 1.0
	if dir * side < 0.0:
		_set_anim(3, false)
	_go(S_ATTACK)

func _attack(dt: float) -> bool: # 0x88691c78
	match _anim_id():
		0:
			if timer < wait:
				timer += dt
				return false
			_set_anim(1, false)
		1:
			if anim_clock * TICK < float(FIRE_TICK) and not _anim_ended():
				return false
			_set_anim(2, false)
			shots_requested += 1
			# spec {type 0xb, id 1, pos (x + dir x 24, y + 2), facing flag, power = vt+0x260 x 1.2, flags 0x4000010a, life 5} -> DllShotPsFishh (dllshotPSfishhshot); the second
			# record is the muzzle puff (PS3-dll-psfishh-1), see _muzzle_puff
			_muzzle_puff()
			var at := position + Vector2(dir * SHOT_OFS.x, SHOT_OFS.y)
			shot_log.append({"pos": at, "face_left": dir < 0.0, "flags": SHOT_FLAGS, "power": SHOT_POWER_K})
			var shot := DllShotPsFishh.make(at, dir < 0.0, atk * SHOT_POWER_K, rng, SHOT_FLAGS)
			shot.is_solid = is_solid
			shots.append(shot)
			if spawn_shot.is_valid():
				spawn_shot.call(shot)
			elif get_parent() != null:
				get_parent().add_child(shot)
		2:
			if _anim_ended():
				_set_anim(0, true)
				return true
		3:
			if _anim_ended():
				_face(-dir)
				_set_anim(0, true)
	return false

func _muzzle_puff() -> void:     # 0x58-byte effect record (host 0x82259bf0): own OPD anim 5 once, (x + dir x 18, y), v (0, -11.988) px/s, part 0's layer / depth + 0.01, flip 0 (never mirrored), life mode 0 = ends with the anim
	var par := get_parent()
	if par == null:
		return
	var p := DllPuff.spawn(par, asset_dir, "a%03d" % MUZZLE_ANIM, position + Vector2(dir * MUZZLE_X, 0.0), z_index, MUZZLE_VEL, true)
	muzzle_puffs.append(p)

func _die(dt: float) -> bool:    # 0x88692080
	match sub:
		0:
			spr.visible = false
			if _anim_id() == 3:
				dir = -dir
			facing = int(dir)
			for i in 3:
				pieces[i].visible = true
				_place_b(pieces[i], PIECES[i])
				pieces[i].modulate = Color(1, 1, 1, 1)
			piece_sink = 0.0
			set_gravity(true)
			sub = 1
		1:
			if _floor_airborne():
				return false
			sub = 2
		2:
			piece_sink += dt * SINK_RATE
			if piece_sink >= SINK:
				piece_sink = SINK
				sub = 3
			for i in [1, 2]:
				_place_b(pieces[i], PIECES[i], Vector2(0.0, piece_sink))
		3:
			timer += dt
			if timer >= 0.2:
				timer = 0.0
				puff_n = 0
				puff_t = 100.0
				sub = 4
		4:
			var prev := timer
			timer += dt
			piece_alpha = float(int((FADE - prev) * 318.75) & 0xff) / 255.0
			if timer < FADE:
				for p in pieces:
					p.modulate = Color(1, 1, 1, piece_alpha)
				if puff_t >= PUFF_GAP:
					_puff()
					puff_t = 0.0
					puff_n += 1
				else:
					puff_t += dt
			else:
				for p in pieces:
					p.visible = false
				return true
	return false

func _puff() -> void:            # effect record {type 0, kind 5, blend 1} (p_com00 anim 5, additive) at (x + dir x 8 + slot x 8 + frand(-4, 4), y + frand(-2, 2)), slot = counter % 3 (2 -> -1), SE 0x38
	var par := get_parent()
	if par == null:
		return
	var slot := puff_n % 3
	if slot == 2:
		slot = -1
	var px := dir * 8.0 + float(slot) * 8.0 + rng.randf_range(-4.0, 4.0) + position.x
	var py := rng.randf_range(-2.0, 2.0) + position.y
	DllPuff.record(par, 0, 5, Vector2(px, py), 0, z_index)
	puffs += 1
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
	timer = 0.0
	piece_sink = 0.0
	for p in pieces:
		p.visible = false
	set_gravity(false)
