# Gurkha Master ("troop", sprite set troop) per docs/enemies/troop.md. A jnt2 walker (skeleton.json through JntPlayer) driven by a
# state-function pointer (+0xf3c8, Think 0x823643d8). Wakes when the player is within 250 px (or when hit), then after a 2 s idle (or the end of a
# walk cycle) turns to face the player and picks: walk forward / back (root motion), a dagger slash (anim 2), or throws its forearm and kukri
# (joint 24): straight up and back (anim 4) or out 125 px and back like a boomerang (anim 5). Body = the 13 pts8 attachment boxes.
class_name EnemyGurkhaMaster extends EnemyBase

const S_WAIT := 0       # 0x82364c60: until the skeleton is ready
const S_IDLE := 1       # 0x82364cf0 anim 0
const S_FWD := 2        # 0x82364dc8 anim 1
const S_BACK := 3       # 0x82364ee0 anim 3
const S_SLASH := 4      # 0x82364ff8 anim 2
const S_THROW_UP := 5   # 0x823651a8 anim 4
const S_THROW := 6      # 0x82365880 anim 5
const S_DEATH := 7      # 0x82366698 anim 6
const S_PIECES := 8     # 0x82366808
const S_GONE := 9       # object removed (+0x1d2); a hand still away keeps flying (0x823661e0)

const A_IDLE := 0
const A_FWD := 1
const A_SLASH := 2
const A_BACK := 3
const A_THROW_UP := 4
const A_THROW := 5
const A_DEATH := 6

const HAND := 24                    # joint of the forearm + kukri (pts8 records 11, 12)
const IDLE_WAIT := 2.0              # 0x821d8f38
const WAKE_DIST := 250.0            # 0x821c4440, same room
const NEAR := 128.0                 # 0x821c0708: farther ahead -> walk forward or throw
const SELF_DY := -40.0              # vt+0x6c 0x82364338: +0xf37c = position + (0, -40) (0x821f8e80), the point the decider measures from
const PATH_AHEAD := 64.0            # 0x82366fa8: probe 64 px along the walk direction (0x821d6c94), 10 px up
const UP_V := -300.0                # 0x821d82c0: anim 4 hand launch speed (x = facing x 0)
const OUT_V := Vector2(500.0, 16.0) # 0x821cbb08, 0x821bdd38: anim 5 hand launch (x by facing)
const OUT_SPINS := 6.0              # 0x821bd5bc: anim 5 hand turns per flight (anim 4: 1)
const HAND_PROBE := 10.0            # 0x821f89d0: tile probe 10 px ahead of the flying hand along its velocity
const WALL_PROBES := [-16.0, -32.0, -48.0, -64.0, -72.0]   # 0x82367848: wall probes (8, y) (0x821d8270) while |vel.x| > 1e-5
const FOOT_DX := [0.0, 8.0, -8.0]   # 0x82367848: 3 floor probes at the anchor foot - 1 px, x 0 / +8 / -8
const SE_SPIN := 0xcb               # SE_EN_GURUKA_KAITEN_NAGE: slash step 4, anim 4 step 5, each anim 5 / dead hand turn
const SE_LAUNCH := 0xcc             # SE_EN_GURUKA_KAITEN_TEMOTO: anim 4 release
const SE_DEATH := 0x55              # SE_EN_YOROI_SMALL_OUT: death anim step 3
const SE_PIECE := 0xab              # SE_EN_FIRE_OUT: a piece lands
const SE_SPARK := 0x2a              # SE_HIT_NL: hit effect 0x82228d38 mode 1 (hand hits a tile)
const PIECE_JOINTS := [0, 1, 2, 4, 6, 8, 10, 12, 14, 16, 17, 18, 20, 21, 22, 24]   # 0x821d82d0
const PIECE_HOLD := 1.0             # piece +0x2c (0x82102fdc): pieces wait, then fly
const PIECE_G := 500.0              # 0x821f96b0
const PIECE_FADE := 0.3             # 0x821c1240: fade after landing (alpha 1 - t x 3.33)
const HAND_G := 500.0               # 0x823661e0: a = (0, 0x821cbb08)
const HAND_FADE := 1.0              # 0x823661e0: fades 1 s after it hits a tile

var sub := 0                        # +0xf3d0
var t := 0.0                        # +0xf3b4 state timer
var awake := false                  # +0xf3c0
var jp: JntPlayer
var sounds: Array = []              # tests: ids played
var on_se: Callable = Callable()
var _entry := false                 # +0xf3cc: the new state's entry runs on its first update (0x82364788)
var _prev_step := 0
var _cycle := false                 # loop wrapped this frame (obj+0x48 bit 2)
var _stepped := false               # a new anim step began (bit 3)
var _anchor_prev := -1              # +0xf3bc: anchor joint of the last update's pose
var near := false                   # +0xf3c1: a player region was in the broad rect (EnemyBase.touch_switch 0x82367100)
var parity := 0                     # +0xf40c: pts8 records, even / odd half per update
var _reg: Array = []                # [type, Rect2] registered this update (0x82367268)
# thrown hand (+0xf3e8 pos, +0xf3dc start, +0xf3f0 v, +0xf3f8 a, +0xf3e4 angle field, +0xf400 spin, +0xf404 away, +0xf405 landed)
var hand_away := false
var hand_pos := Vector2.ZERO
var hand_start := Vector2.ZERO
var hand_v := Vector2.ZERO
var hand_a := Vector2.ZERO
var hand_field := 0.0               # +0xf3e4: the joint's angle field (drawn mirrored when facing right)
var hand_angle := 0.0               # drawn angle (Godot rotation)
var hand_spin := 0.0
var hand_flight := 0.0              # +0xf3d4: time the hand is away (durations of the two arm-less steps)
var _hand_landed := false
var _hand_fade := 0.0
var _pieces: Array = []

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-6: the exe point is the position (the ground contact); the probes are registered at the end of every Think

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.visible = false   # the OPD frames are joint parts; the skeleton draws the body
	jp = JntPlayer.new()
	add_child(jp)
	jp.ground_anchor = true   # play flags 0x62 / 0x60
	jp.use_pivot = true       # 0x823d01a0 -> 0x823d2648: each joint frame's OPD pivot on its joint point
	jp.load_dir(dir)
	_place_sprite()

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir   # load 0x82364030: obj+0x28 = facing right (the art faces left)

# Load 0x82364030 / Init (vt+0x68 stub): the skeleton sits on the set.dat point, no first-frame drop (+0x1b0 = 0 on the first update).
func _init_state() -> void:
	state = S_WAIT
	_entry = true

# FUN_82364788: a new state function (same one: nothing), timer 0, entry flag.
func _enter(s: int) -> void:
	if s == state and not _entry:
		return
	state = s
	t = 0.0
	_entry = true

# The state's entry block (first update of the state function): play request, velocity +0x80, sub-state 0.
func _do_entry() -> void:
	_entry = false
	sub = 0
	var fwd := Vector2(float(facing), 0.0)   # (+-1, 0): +1 when mirrored (facing right)
	match state:
		S_IDLE: jp.blend(A_IDLE, true); vel = Vector2.ZERO
		S_FWD: jp.blend(A_FWD, true); vel = fwd
		S_BACK: jp.blend(A_BACK, true); vel = -fwd
		S_SLASH: jp.blend(A_SLASH, false); vel = fwd
		S_THROW_UP: jp.blend(A_THROW_UP, false); vel = fwd; hand_flight = 0.0
		S_THROW: jp.blend(A_THROW, false); vel = fwd; hand_flight = 0.0
		S_DEATH: jp.blend(A_DEATH, false); vel = Vector2.ZERO
		S_PIECES: _start_pieces()
	_prev_step = jp.step
	_cycle = false
	_stepped = false

func _se(id: int, at = null) -> void:
	sounds.append(id)
	var p: Vector2 = position if at == null else at
	if on_se.is_valid():
		on_se.call(id, p)
	else:
		SePlayer.play(id, p)

func _watch_anim() -> void:
	_cycle = jp.step < _prev_step
	_stepped = jp.step != _prev_step
	_prev_step = jp.step

func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

# Hit effect 0x82228d38(pos, 0x20, 0, mode 1): generic spark (anim 0x3f) + SE_HIT_NL.
func _spark(at: Vector2) -> void:
	HitSpark.spawn_hit(_fx_parent(), at, 0)
	_se(SE_SPARK, at)

# --- probes --------------------------------------------------------------------------------------------------------------
func self_point() -> Vector2:
	return position + Vector2(0.0, SELF_DY)

func _tp() -> Vector2:   # +0x60: the target player's body middle
	if target == null:
		return Vector2.ZERO
	return target.target_point() if target.has_method("target_point") else target.position

func _same_room(a: Vector2, b: Vector2) -> bool:   # 0x823c3150 at both points
	return hit == null or hit.room_px(a) == hit.room_px(b)

func _type(p: Vector2) -> int:   # 0x823c31d8: collision type of the tile under a pixel
	if hit != null:
		return hit.type_at(int(floor(p.x)) >> 4, int(floor(p.y)) >> 4)
	return 3 if _solid(p) else 0

# --- decider 0x82364808 --------------------------------------------------------------------------------------------------
func _decide() -> void:
	if target == null:
		_enter(S_IDLE)
		return
	for i in 2:   # the exe loops while d <= 0 (d = 0 never ends there); Godot stops after one turn
		var sp := self_point()
		var tp := _tp()
		if not awake and _same_room(sp, tp) and sp.distance_to(tp) < WAKE_DIST:
			awake = true
		if not awake:
			_enter(S_IDLE)
			return
		var d := (tp.x - sp.x) * float(facing)
		if d > NEAR:
			_enter(S_FWD if _path_ok(1) else S_THROW)
			return
		if d > 0.0:
			break
		facing = -facing   # the player is behind: turn on the spot and test again
	match (rng.randi() >> 3) % 5:
		0: _enter(S_SLASH if _path_ok(1) else S_THROW)
		1: _enter(S_THROW_UP)
		2: _enter(S_THROW)
		3: _enter(S_FWD if _path_ok(1) else S_THROW)
		_: _enter(S_BACK if _path_ok(-1) else S_THROW)

# 0x82366fa8 (listing): point = position + (0, -10) + (side x facing x 64, 0); false when the tile there is type 3 (wall), true when the tile 12 px
# lower (r5 + 0xc) is type 3 (floor).
func _path_ok(side: int) -> bool:
	var p := position + Vector2(float(side * facing) * PATH_AHEAD, -10.0)
	if _type(p) == 3:
		return false
	return _type(p + Vector2(0, 12.0)) == 3

# --- Think ---------------------------------------------------------------------------------------------------------------
func _think(dt: float) -> void:
	if state < S_DEATH:
		near = touch_switch(near, Rect2(_root() + BROAD.position, BROAD.size))
	if state == S_GONE:
		_dead_hand(dt)
		return
	if state < S_PIECES:
		_watch_anim()
	if _entry and state != S_WAIT:
		_do_entry()
	match state:
		S_WAIT:   # 0x82364c60: idle at once, its first update in the same call
			_entry = false
			state = S_IDLE
			_do_entry()
			_idle(dt)
		S_IDLE:
			_idle(dt)
		S_FWD, S_BACK:
			if _cycle:
				_decide()
		S_SLASH:
			if _stepped and jp.step == 4:
				_se(SE_SPIN)
			if jp.finished:
				_enter(S_IDLE)
		S_THROW_UP:
			_throw_up(dt)
		S_THROW:
			_throw_out(dt)
		S_DEATH:
			if _stepped and jp.step == 3:
				_se(SE_DEATH)
			if jp.finished:
				_enter(S_PIECES)
		S_PIECES:
			_pieces_think(dt)
	if state < S_PIECES:
		_root_move()   # Think copies the skeleton point every update (the death anim moves him too)
	if state < S_GONE:
		_register_probes()   # 0x82367848 registers the probes every Think
		if hand_away and state >= S_DEATH:
			_dead_hand(dt)   # 0x823661e0 (end of Think) falls from the killing hit on: +0x1d2 is set by the hit itself (0x82246df0)
			_place_hand()
	_reg_boxes()

func _idle(dt: float) -> void:   # 0x82364cf0: the decider once the timer has reached 2 s, else timer += dt
	if t >= IDLE_WAIT:
		_decide()
	else:
		t += dt

# Root motion (0x823d0e48) taken into the object after the skeleton update; an update whose pose anchor joint differs from the last one keeps the
# object where it was (Think 0x823643d8: +0xf3bc vs 0x823cf6f8). Walls and floors are the base collision's (BT-6, `_register_probes`).
func _root_move() -> void:
	var rm := jp.take_root_dx()
	var a := int(jp.sk.poses[jp.from_pose].anchor)
	var same := _anchor_prev == -1 or a == _anchor_prev
	_anchor_prev = a
	if rm == 0.0 or not same:
		return
	position.x += rm

# 0x82367848 (end of Think, every update): the counts are cleared and the probes registered again: 3 floor probes at the anchor foot - 1 px (position = the
# ground contact), x 0 / +8 / -8; 5 wall probes (8, -16 .. -72) while |vel.x| > 1e-5 (the base step mirrors them by the move direction). The base
# collision (exe_terrain.resolve after Think) gives the fall, the landing, the slope follow and the wall push-out.
func _register_probes() -> void:
	exe_terrain.clear()
	for dx in FOOT_DX:
		exe_terrain.add_foot(Vector2(dx, -1.0))
	if absf(vel.x) > 1e-5:
		for y in WALL_PROBES:
			exe_terrain.add_wall(Vector2(8.0, y))

# --- the thrown hand -----------------------------------------------------------------------------------------------------
func _anim_steps_ticks(a: int, s0: int, s1: int) -> float:   # +0x84 anim bytes: the two arm-less steps' durations
	var st: Array = jp.sk.anims[a].steps
	return (float(st[s0].dur) + float(st[s1].dur)) / (jp.speed * 60.0)

# 0x823cf568 detach + the launch block of 0x823651a8 / 0x82365880: start = the joint's (int) world point and angle field, a = -2 v0 / T
# (0x82583368 vector divide of v0 x (-2, -2) by T), spin = 2 pi / T x turns.
func _release(v0: Vector2, turns: float, s0: int) -> void:
	hand_flight = _anim_steps_ticks(jp.anim, s0, s0 + 1)
	var p := position + jp.joint_pos(HAND)
	hand_pos = Vector2(int(p.x), int(p.y))
	hand_start = hand_pos
	hand_angle = jp.sprites[HAND].rotation
	hand_field = -hand_angle if jp.flip else hand_angle
	hand_v = v0
	hand_a = -2.0 * v0 / hand_flight
	hand_spin = TAU / hand_flight * turns
	hand_away = true
	_hand_landed = false
	jp.detached[HAND] = true

func _reattach() -> void:   # 0x823cf638
	hand_away = false
	jp.detached.erase(HAND)

# One flight update: pos += v dt, v += a dt (0x82367e00), angle field += sgn x spin x facing x dt wrapped by trunc (0x821df6bc / 0x821df6c0).
# The hand-up throw adds (sgn +1, 0x823655d4 fmadds), the boomerang and the dead hand subtract (sgn -1, fnmsubs). Returns true when the field
# passed a full turn the way 0x82365880 counts it (facing left: new < old, right: new > old).
func _fly_hand(dt: float, sgn: float) -> bool:
	hand_pos += hand_v * dt
	hand_v += hand_a * dt
	var old := hand_field
	var x := hand_field + sgn * hand_spin * float(facing) * dt
	hand_field = x - float(int(x / TAU)) * TAU
	hand_angle = -hand_field if jp.flip else hand_field
	_place_hand()
	return hand_field < old if facing <= 0 else hand_field > old

func _place_hand() -> void:
	var s: Sprite2D = jp.sprites[HAND]
	s.position = hand_pos - position
	s.rotation = hand_angle

func _throw_up(dt: float) -> void:   # 0x823651a8
	match sub:
		0:
			if _stepped and jp.step == 2:
				_release(Vector2(0.0, UP_V), 1.0, 2)
				_se(SE_LAUNCH, hand_pos)
				sub = 1
		1:
			if hand_pos.y - hand_start.y <= 0.0:
				_fly_hand(dt, 1.0)
			else:
				_reattach()
				jp.blend(A_THROW_UP, false, 4)
				_prev_step = 4
				sub = 2
		2:
			if _stepped and jp.step == 5:
				_se(SE_SPIN, hand_pos)
			if jp.finished:
				_enter(S_IDLE)

func _throw_out(dt: float) -> void:   # 0x82365880
	match sub:
		0:
			if _stepped and jp.step == 6:
				_release(Vector2(OUT_V.x * float(facing), OUT_V.y), OUT_SPINS, 6)
				sub = 1
		1:
			if (hand_pos.x - hand_start.x) * float(facing) < 0.0:   # came back past the start
				_reattach()
				jp.blend(A_THROW, false, 8)
				_prev_step = 8
				sub = 2
				return
			if _fly_hand(dt, -1.0):
				_se(SE_SPIN, hand_pos)
			# going out: the tile 10 px ahead along v (flags & 3, not a pure one-way 0x20 cell) -> spark, v = -v
			if hand_v.x * float(facing) > 0.0:
				var ty := _type(hand_pos + hand_v.normalized() * HAND_PROBE)
				if (ty & 3) != 0 and not ((ty & 0xc4) == 0 and (ty & 0x20) != 0):
					_spark(hand_pos + hand_v.normalized() * HAND_PROBE)
					hand_v = -hand_v
		2:
			if jp.finished:
				_enter(S_IDLE)

# 0x823661e0: once the body is removed, a hand still away falls (a = (0, 500)), spins (SE 0xcb per turn) and, at the first tile 10 px ahead
# (flags & 3), sparks and stops; then it fades over 1 s (joint colour alpha 255 x (1 - t)). While the Master dies it hangs where it was.
func _dead_hand(dt: float) -> void:
	if not hand_away:
		_finish()
		return
	if _hand_landed:
		_hand_fade += dt
		jp.sprites[HAND].modulate.a = clampf(1.0 - _hand_fade, 0.0, 1.0)
		if _hand_fade >= HAND_FADE and state == S_GONE:
			_finish()
		return
	hand_a = Vector2(0.0, HAND_G)
	if _fly_hand(dt, -1.0):
		_se(SE_SPIN, hand_pos)
	var ahead := hand_pos + hand_v.normalized() * HAND_PROBE
	if (_type(ahead) & 3) != 0:
		_spark(ahead)
		_hand_landed = true

# --- death ---------------------------------------------------------------------------------------------------------------
func _on_hit_alive() -> void:   # vt+0x84 0x82364718: +0xf3c0 = 1 (a hit wakes him)
	awake = true

func _on_death() -> void:   # 0x82364730
	if state >= S_DEATH:
		return
	_enter(S_DEATH)

# 0x82366808 entry: velocity 0, every joint detached (the hand only if it is attached), one piece per listed joint: v (frand(-50, 50),
# frand(-120, 120)), a (0, 500), spin frand(-2 pi, 2 pi), hold 1 s.
func _start_pieces() -> void:
	vel = Vector2.ZERO
	for j in PIECE_JOINTS:
		if hand_away and j == HAND:
			continue
		var s: Sprite2D = jp.sprites[j]
		if not s.visible:
			continue
		var c := Sprite2D.new()
		c.centered = false
		c.texture = s.texture
		c.material = s.material
		c.flip_h = s.flip_h
		c.flip_v = s.flip_v
		c.offset = s.offset
		c.position = s.position
		c.rotation = s.rotation
		c.z_index = s.z_index
		add_child(c)
		s.visible = false
		jp.detached[j] = true
		_pieces.append({"n": c, "v": Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(-120.0, 120.0)),
			"w": rng.randf_range(-TAU, TAU), "t": 0.0, "go": false, "landed": false, "done": false})
	for j in jp.sprites.size():   # 0x82366808 detaches every joint: the skeleton no longer places them
		jp.detached[j] = true

# 0x823679b8 per piece: t += dt; after the hold (or once going): v += a dt, pos += v dt, angle += spin dt; a tile under the piece point (any
# collision type) -> the first time: one of the p_com00 anims 0..5 (table 0x821e5350, (rand >> 3) % 6) + SE 0xab, t = 0; v = 0 every such
# update (gravity still pulls it 500 dt^2 per update); after landing it fades over 0.3 s and stops.
func _pieces_think(dt: float) -> void:
	var alive := false
	for p in _pieces:
		if p.done:
			continue
		alive = true
		var c: Sprite2D = p.n
		p.t += dt
		if not p.go and p.t <= PIECE_HOLD:
			continue
		if not p.go:
			p.go = true
			p.t = 0.0
		p.v += Vector2(0.0, PIECE_G) * dt
		c.position += p.v * dt
		c.rotation += p.w * dt
		var wp: Vector2 = position + c.position
		if _type(wp) != 0:
			if not p.landed:
				FxSprite.spark(_fx_parent(), (rng.randi() >> 3) % 6, wp, 5, 5)   # 0x823679b8: ctor 0x8222d4d0 type rand % 6, palette row 5, layer 5
				_se(SE_PIECE, wp)
				p.landed = true
				p.t = 0.0
			p.v = Vector2.ZERO
		if p.landed:
			if p.t >= PIECE_FADE:
				p.done = true
				c.visible = false
			else:
				c.modulate.a = 1.0 - p.t * (1.0 / PIECE_FADE)
	if not alive:
		for p in _pieces:
			p.n.queue_free()
		_pieces.clear()
		state = S_GONE   # +0x15 = 0, vt+0x44: removed; the boxes routine skips a removed object
		for j in jp.sprites.size():
			if j != HAND or not hand_away:
				jp.sprites[j].visible = false

func _finish() -> void:
	visible = false
	removed = true

# vt+0x9c 0x82367268: nothing from the killing hit on (+0x1d2). Broad rect about the root (0x40000000, the sensor of `near`). Not near: a thin hurt column
# (0x40000008) x root +- 8 from joint 2 - 12 px down to the ground contact. pts8 records from index +0xf40c in steps of 2 (+0xf40c ^= 1 each update), by type
# byte 6: 1 = attack (0x40000021, power ATK), 2 = body (0x40000008), 3 = body + contact (0x40000009); all only while near, the attack records also during
# the boomerang state 0x82365880.
const BROAD := Rect2(-90, -120, 180, 150)   # 0x821f9330 = 90, 0x821f8eb0 = 120, + 30
const COLUMN_X := 8.0                       # 0x821f8980
const COLUMN_UP := 12.0                     # 0x821f8a00

func _root() -> Vector2:
	return position + (jp.anchor_off if jp != null else Vector2.ZERO)

func _reg_boxes() -> void:
	_reg.clear()
	if jp == null or jp.wx.is_empty() or state >= S_DEATH:
		return
	if not near:
		var top := position.y + jp.joint_pos(2).y - COLUMN_UP
		var r := _root()
		_reg.append([2, Rect2(r.x - COLUMN_X, top, COLUMN_X * 2.0, maxf(float(int(position.y)) - top, 0.0))])
	var recs: Array = jp.sk.points8
	var i := parity
	while i < recs.size():
		var rec: Array = recs[i]
		var ty := int(rec[6])
		i += 2
		if ty < 1 or ty > 3 or (not near and not (ty == 1 and state == S_THROW)):
			continue
		_reg.append([ty, _pts_box(rec)])
	parity ^= 1

func _records(kind: String) -> Array:
	var out: Array = []
	for e in _reg:
		var ty: int = e[0]
		if kind == "hurt" and ty != 2 and ty != 3:
			continue
		if kind == "contact" and ty != 1 and ty != 3:
			continue
		out.append(e[1])
	return out

func boxes() -> Array:
	return _records("all")

func hurt_boxes() -> Array:
	return _records("hurt")

func contact_boxes() -> Array:
	return _records("contact")

# Record layout as Gergoth's / the Treant's (docs/JNT2.md pts8); a detached joint uses the hand's own position and angle.
func _pts_box(r: Array) -> Rect2:
	if hand_away and int(r[5]) == HAND:
		return jp.attachment_box(r, position, hand_pos, hand_angle, jp.sprites[HAND].flip_v)
	return jp.attachment_box(r, position)

func _reset() -> void:
	for p in _pieces:
		p.n.queue_free()
	_pieces.clear()
	jp.detached.clear()
	for s in jp.sprites:
		s.modulate.a = 1.0
	hand_away = false
	_hand_landed = false
	_hand_fade = 0.0
	awake = false
	near = false
	sounds.clear()
	position = spawn_pos
	visible = true
	state = S_WAIT
	_entry = true
	_anchor_prev = -1
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	vel = Vector2.ZERO

## Guard-region clash (AL-P2-2; vt+0x30 `0x82366ca8`, base `0x82246df0`; shield.md "Enemy bodies / melee boxes on the guard"): only the boomerang hand going out (state S_THROW sub 1,
## speed > 0) and only its attack records (flags 0x40000021, joint HAND, not the body's 0x40000009): hit spark at the hand + 10 x the unit direction, velocity reversed
## (it then returns by the normal sub 1 rule). `guard` = the shield's guard rect.
func on_guarded(guard: Rect2) -> void:
	if state != S_THROW or sub != 1 or not hand_away or hand_v.x * facing <= 0.0:   # going out only
		return
	for r in jp.sk.points8:
		if int(r[6]) != 1 or int(r[5]) != HAND:
			continue
		if HitCheck.overlap(_pts_box(r), guard):
			_spark(hand_pos + hand_v.normalized() * HAND_PROBE)
			hand_v = -hand_v
			return

# EnemyAimPoint (AIM-2, vt+0x6c 0x82364338): the self point.
func aim_point() -> Vector2:
	return self_point()
