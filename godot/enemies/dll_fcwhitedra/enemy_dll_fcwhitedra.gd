# DLL_FCwhitedra (Extra Stage "Origins" white dragon, a wall-mounted neck of 6 segments), docs/enemies/DLL_FCwhitedra.md. Class code = the DLC DLL
# (re/dllFCwhitedra_decompiled.c): vtable 0x88601dc8: preload spec 0x886115d8, Load 0x88611698, Init 0x886117e0, spawn nudge 0x88611ad0 (vt+0x14), Update 0x88611b38,
# state 1 0x88611ca0, state 2 0x88611da8, state 3 0x88611fe0, state 4 0x88612150, view test 0x88612240, chain 0x886122c0, parts + regions 0x88612558, breath 0x886127a0.
# Sprites = its own OPD (anim 0 head closed, 1 head open (39 + 26 ticks), 3 body); flames = FCcommon anim 3 (head) / anim 2 (segments). Placed by 00_10 (3x).
# No gravity (Load never raises +0x229), no probes: the spawn nudge only creeps it back into the wall behind it. Breath = fireball (8, 0x17) = DllShotFireball.
class_name EnemyDllFcWhitedra extends EnemyDllBase
const S_WAIT := 0
const S_EXTEND := 1           # the neck extends 44 px over 1.0 s (Hard 0.5)
const S_ATTACK := 2           # head open / closed loop, the head bobs, breath on every 2nd (Hard every) mouth opening
const S_IDLE := 3             # head closed, the head bobs, back to state 2 when the player is in view
const S_DYING := 4
const REACH := 44.0           # UNK 0x88601d4c
const EXTEND_T := 1.0         # DAT 0x88601d00 (Hard 0.5 = 0x88601d04)
const EXTEND_T_HARD := 0.5
const BOB_V := 50.0           # DAT 0x88601d08 (Hard 100 = 0x88601d0c)
const BOB_V_HARD := 100.0
const PERIOD := 0.5           # DAT 0x88601d04 (Hard 0.3 = 0x88601d14): the head's new bob target time
const PERIOD_HARD := 0.3
const LOST_T := 5.0           # DAT 0x88601cfc: 5 s without the player in view -> state 3
const VIEW_DX := 208.0        # DAT 0x88601d2c
const VIEW_DY := 176.0        # DAT 0x88601d30
const TARGET_RAND_A := Vector2(-48.0, -16.0)   # state 2: head target = (target y - y) + rand(-48, -16)
const TARGET_RAND_B := Vector2(-48.0, 48.0)    # state 3: head target = rand(-48, 48)
const HEAD_DY := 4.0          # 0x88612558: the head / head flame offset = (head x, head y + 4)
const BAND := 8.0             # the neck links stay within 8 px (DAT 0x88601cf4 / 0x88601d48) of each other in y
const SHOT_FLAGS := 0x4000010a   # 0x886127a0: breakable (bit 3)
const SEG_FLAGS := 0x40000041    # the region records of the 6 segments (0x88612558)
const SEG_RECT := Rect2(-4.0, -2.0, 8.0, 10.0)   # (x - 4, y - 2) .. (x + 4, y + 8) around the segment point
const FLAGS_BODY := 0x40000009

var timer := 0.0              # +0x44c8
var prev_state := 0           # +0x44c4
var head := Vector2.ZERO      # +0x44e0 / +0x44e4: head offset (x = extension x dir, y = bob)
var head_moving := false      # +0x44e8
var seg := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])   # +0x44f4 + 20 k, +0x44f8 + 20 k
var seg_flag := PackedByteArray([0, 0, 0, 0, 0, 0])   # +0x44fc + 20 k
var tgt_y := 0.0              # +0x4564: the head's bob target
var open_flag := false        # +0x4568
var shot_ctr := 0             # +0x456c
var lost := 0.0               # +0x4570
var segs: Array = []          # 6 body part sprites
var seg_fx: Array = []        # 6 segment flames (death)
var last_dt := 1.0 / 60.0
var anim_t := 0.0             # part 0 anim time (+0x54): the host-written frame id is derived from it (anim 1 = frame 1 for 39 ticks, frame 0 for 26, 60 ticks/s)
var shots: Array = []         # fired fireballs (tests)
var spawn_shot: Callable = Callable()   # stage_objects: adds the shot to the stage and the damage list

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5 on its parts, depth (index) x 7 x 0.001 + 25000 (0x886314ec)
	walker = true
	dying_state = S_DYING
	wake_from = -1            # the damaged transitions are done in _think

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x88611698: part 0 anim 0 looped, part 1 FCcommon anim 3, 6 x (body anim 3 looped, flame FCcommon anim 2); gravity stays off
	set_gravity(false)
	for k in 6:
		var s := StepSprite.new()
		s.sprite_frames = sf
		s.material = spr.material
		s.centered = false
		s.z_index = spr.z_index
		add_child(s)
		sf.set_animation_loop("a003", true)
		s.play("a003")
		segs.append(s)

func _init_state() -> void:   # Init 0x886117e0
	fx_mirror = rng.randi_range(0, 999) < 500
	flags = FLAGS_BODY
	_face(1.0 if facing >= 0 else -1.0)
	_play(0)
	_chain_pose()
	_place_segs()

func _face(d: float) -> void:
	dir = d
	facing = int(d)

func _play(a: int) -> void:
	anim_t = 0.0
	var n := "a%03d" % a
	sf.set_animation_loop(n, true)
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	spr.speed_scale = 1.0
	_place_sprite()

# 0x88611ad0 (vt+0x14, no registered probe lists: airborne = no floor point under the object): airborne -> x -= dir; the call that finds it not airborne ends
# the nudge and adds 4 dir (then the shared x -= dir): it creeps back into the wall behind it and stops 3 px out.
func _spawn_drop() -> void:
	if drop_done:
		return
	airborne = _floor_airborne()
	if not airborne:
		drop_done = true
		position.x += dir * 4.0
	position.x -= dir

func _view() -> bool:   # 0x88612240: same room, the player in front within 208 x 176
	if _room(position) != _room(_tp()):
		return false
	var tp := _tp()
	return dir * (tp.x - position.x) > 0.0 and absf(tp.x - position.x) < VIEW_DX and absf(tp.y - position.y) < VIEW_DY

func _bob_v() -> float:
	return BOB_V_HARD if hard else BOB_V

func _period() -> float:
	return PERIOD_HARD if hard else PERIOD

func _think(dt: float) -> void:
	last_dt = dt
	anim_t += dt
	if not done and not death_flag and hit_flag:   # Update: damaged: state 0 -> 1, state 3 -> 2 (+0x4570 = 0)
		if state == S_WAIT:
			_enter(S_EXTEND)
			prev_state = S_WAIT
		elif state == S_IDLE:
			prev_state = S_IDLE
			_enter(S_ATTACK)
		lost = 0.0
	super(dt)

func _run(dt: float) -> void:
	match state:
		S_WAIT:
			if not entered:
				entered = true
			if _view():
				prev_state = S_WAIT
				_enter(S_EXTEND)
		S_EXTEND: _extend(dt)
		S_ATTACK: _attack(dt)
		S_IDLE: _idle(dt)
	_chain(dt)

func _extend(dt: float) -> void:   # 0x88611ca0
	var t_end := EXTEND_T_HARD if hard else EXTEND_T
	if not entered:
		timer = 0.0
		entered = true
	timer += dt
	if timer >= t_end:
		prev_state = state
		state = S_ATTACK
		entered = false
		head.x = dir * REACH
	else:
		head.x = clampf(timer / t_end, 0.0, 1.0) * REACH * dir

func _bob(dt: float) -> void:   # the head's y offset chases +0x4564 at 50 px/s (Hard 100)
	var d := tgt_y - head.y
	if absf(d) <= _bob_v() * dt:
		head_moving = false
	else:
		head.y += (1.0 if d > 0.0 else -1.0) * _bob_v() * dt
		head_moving = true

func _attack(dt: float) -> void:   # 0x88611da8
	if not entered:
		if prev_state != S_IDLE:
			timer = _period()
		_play(1)
		entered = true
	timer += dt
	if timer > _period():
		timer -= _period()
		tgt_y = (_tp().y - position.y) + rng.randf_range(TARGET_RAND_A.x, TARGET_RAND_A.y)
	_bob(dt)
	var frame_id := _head_frame()
	if frame_id == 0:
		open_flag = false
	elif frame_id == 1 and not open_flag:   # the mouth opens (INFERRED: part record +0x08 = the OPD frame id)
		open_flag = true
		var fire := true
		if not hard:
			shot_ctr = (shot_ctr + 1) % 2
			fire = shot_ctr == 0
		if fire:
			_breath()
	if not _view():
		lost += dt
		if lost > LOST_T:
			prev_state = state
			state = S_IDLE
			entered = false
	else:
		lost = 0.0

func _idle(dt: float) -> void:   # 0x88611fe0
	if not entered:
		if prev_state != S_ATTACK:
			timer = _period()
		_play(0)
		entered = true
	timer += dt
	if timer > _period():
		timer -= _period()
		tgt_y = rng.randf_range(TARGET_RAND_B.x, TARGET_RAND_B.y)
	_bob(dt)
	if _view():
		prev_state = state
		state = S_ATTACK
		entered = false

func _head_frame() -> int:   # the OPD frame id of the head's current step
	if spr.animation == "a001":
		return 1 if fmod(anim_t, 64.0 / 60.0) < 39.0 / 60.0 else 0
	return 0

func _breath() -> void:   # 0x886127a0: the player in front -> spec {pos (x + head x + 4 dir, y + head y + 4), v = target - pos, type 8 id 0x17, flags 0x4000010a}; Hard + two at +-30 deg
	var at := position + head + Vector2(dir * 4.0, HEAD_DY)
	var v := _tp() - at
	if dir * v.x < 0.0:
		return
	_spawn(at, v)
	if hard:
		_spawn(at, v.rotated(PI / 6.0))
		_spawn(at, v.rotated(-PI / 6.0))

func _spawn(at: Vector2, v: Vector2) -> void:
	var s := DllShotFireball.make(at, v, dir < 0.0, atk, rng, SHOT_FLAGS)
	s.is_solid = is_solid
	shots.append(s)
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# 0x886122c0: the neck chain. Segment x = (5 - k) x head x / 11 x 2 (k = 0..4, k = 5 stays 0); the y links are kept within 8 px of each other by passes over the chain,
# the flagged links (pulled up) move up at the bob speed. Literal port of the pass order.
func _chain(dt: float) -> void:
	var v := _bob_v()
	var f := head.x / 11.0
	for k in 5:
		seg[k].x = (5 - k) * f * 2.0
	for k in 5:
		if seg_flag[k] != 0:
			seg[k].y -= v * dt
	if seg_flag[0] == 0:
		var d := head.y - seg[0].y
		if d >= -BAND:
			if d > BAND:
				seg[0].y = head.y - BAND
		else:
			seg[0].y = head.y + BAND
			seg_flag[0] = 1
	for k in 4:
		if seg_flag[k + 1] == 0:
			var d := seg[k].y - seg[k + 1].y
			if d >= -BAND:
				if d > BAND:
					seg[k + 1].y = seg[k].y - BAND
			else:
				seg[k + 1].y = seg[k].y + BAND
				seg_flag[k + 1] = 1
	for k in range(5, 0, -1):
		var d := seg[k - 1].y - seg[k].y
		if d >= -BAND:
			if d > BAND:
				seg[k - 1].y = seg[k].y + BAND
				seg_flag[k - 1] = 0
		else:
			seg[k - 1].y = seg[k].y - BAND
			seg_flag[k - 1] = 0
	if head_moving:
		var d2 := head.y - seg[0].y
		var ny := seg[0].y
		var skip := false
		if d2 >= -BAND:
			if d2 <= BAND:
				skip = true
			else:
				ny = seg[0].y + BAND
		else:
			ny = seg[0].y - BAND
		if not skip:
			head.y = ny
			head_moving = false
	if head_moving:
		_chain_pose()
		return
	var d3 := seg[0].y - head.y
	var skip3 := false
	var ny3 := head.y
	if d3 >= -BAND:
		if d3 <= BAND:
			skip3 = true
		else:
			ny3 = head.y + BAND
	else:
		ny3 = head.y - BAND
	if not skip3:
		seg[0].y = ny3
		seg_flag[0] = 0
	for k in 4:
		var d4 := seg[k + 1].y - seg[k].y
		if d4 >= -BAND:
			if d4 > BAND:
				seg[k + 1].y = seg[k].y + BAND
				seg_flag[k + 1] = 0
		else:
			seg[k + 1].y = seg[k].y - BAND
			seg_flag[k + 1] = 0
	_chain_pose()

func _chain_pose() -> void:   # 0x88612558: head / segment part offsets (the head flame sits 4 dir further out)
	origin_shift = Vector2(head.x, head.y + HEAD_DY)
	_place_sprite()
	_place_segs()
	if fx != null:
		fx_off = Vector2(head.x + dir * 4.0, head.y + HEAD_DY)
		_place_fx()
	for k in seg_fx.size():
		_place_seg_fx(k)

# Part offsets (+0x40 / +0x44) are world offsets, not mirrored with the part flip (the DLL signs head x with dir itself): the art mirrors about the object point,
# the offset is added after. Also the host box (INFERRED: it follows the part offset).
func _place_sprite() -> void:
	if spr.sprite_frames == null or not sf.get_meta("offsets").has(spr.animation) or spr.frame >= sf.get_meta("offsets")[spr.animation].size():
		return
	var o: Vector2 = sf.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o, facing != art_dir, 0.0)
	spr.position += origin_shift

func boxes() -> Array:
	if not spr.visible or state == S_DYING:
		return []
	var out := []
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		var r := SpriteFlip.box(b, position, facing != art_dir, 0.0)
		r.position += origin_shift
		out.append(r)
	return out

func _place_segs() -> void:
	for k in segs.size():
		var s: AnimatedSprite2D = segs[k]
		if not is_instance_valid(s) or s.sprite_frames == null:
			continue
		var o: Vector2 = sf.get_meta("offsets")["a003"][0]
		SpriteFlip.place(s, o, dir >= 0.0, 0.0)
		s.position += seg[k]

func _place_seg_fx(k: int) -> void:
	var s: AnimatedSprite2D = seg_fx[k]
	if s.sprite_frames == null:
		return
	var o: Vector2 = s.sprite_frames.get_meta("offsets")[s.animation][s.frame]
	SpriteFlip.place(s, o, s.flip_h, 0.0)
	s.position += seg[k]

func _dying() -> void:   # 0x88612150: part 0 and the bodies hidden, the head flame (FCcommon anim 3) and the 6 segment flames (anim 2) shown; done at the head flame's end
	if not entered:
		vel = Vector2.ZERO
		timer = 0.0
		spr.visible = false
		for s in segs:
			s.visible = false
		fx = StepSprite.new()
		var fsf := OpdLoader.load_object(COMMON_DIR)
		fsf.set_animation_loop("a003", false)
		fx.sprite_frames = fsf
		fx.material = OpdLoader.make_material(COMMON_DIR)
		fx.centered = false
		fx.z_index = 1
		add_child(fx)
		fx.frame_changed.connect(_place_fx)
		fx.animation_finished.connect(func() -> void: fx_done = true)
		fx.play("a003")
		for k in 6:
			var e := StepSprite.new()
			var esf := OpdLoader.load_object(COMMON_DIR)
			esf.set_animation_loop("a002", false)
			e.sprite_frames = esf
			e.material = OpdLoader.make_material(COMMON_DIR)
			e.centered = false
			e.flip_h = rng.randi_range(0, 999) < 500
			e.z_index = 1
			add_child(e)
			e.play("a002")
			seg_fx.append(e)
			e.frame_changed.connect(_place_seg_fx.bind(k))
		entered = true
		_chain_pose()
	elif fx_done:
		fx.visible = false
		for e in seg_fx:
			e.visible = false
		done = true
		removed = true
	_chain(last_dt)

func seg_regions() -> Array:   # the 6 region rects (world) pushed every Update
	var out := []
	for k in 6:
		out.append(Rect2(position + seg[k] + SEG_RECT.position, SEG_RECT.size))
	return out

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], cf := 0x40000009) -> float:
	var d := super(player_rect, player_def, player_mnd, player_max_hp, p_resist, cf)
	if removed or hp <= 0.0 or state == S_DYING:
		return d
	for r in seg_regions():
		if HitCheck.overlap(r, player_rect):
			return maxf(d, CvDamage.enemy_hits_player(atk, SEG_FLAGS, player_def, player_mnd, player_max_hp, p_resist))
	return d

func _reset() -> void:   # the host re-runs Load + Init
	done = false
	drop_done = false
	death_flag = false
	hit_flag = false
	entered = false
	state = S_WAIT
	head = Vector2.ZERO
	head_moving = false
	seg = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	seg_flag = PackedByteArray([0, 0, 0, 0, 0, 0])
	open_flag = false
	shot_ctr = 0
	lost = 0.0
	for e in seg_fx:
		e.queue_free()
	seg_fx.clear()
	if fx != null:
		fx.queue_free()
		fx = null
	fx_done = false
	for s in segs:
		s.visible = true
	spr.visible = true
	origin_shift = Vector2.ZERO
	position = spawn_pos
	_first = true
