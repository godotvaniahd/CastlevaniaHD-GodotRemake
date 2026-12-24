# Treant ("ent", sprite set ent00) per docs/enemies/ent.md. Think 0x8230aa28 (state +0x133dc, sub +0x13404, timer +0x13420), 8.5 KB.
# A jnt2 walker (skeleton.json through JntPlayer, anim ids = skeleton anim indices): it never turns, it only walks along its facing.
# Latches awake when the player is inside a 600 x 300 box, then at the end of every idle / walk cycle picks a club swing (A or B) if the
# player is close ahead, else walks forward toward a player in front or backward toward one behind (it never turns).
# Boxes (vt+0x9c 0x8230cb90): with a player near (sensor rect) the 8 pts8 attachment boxes (hurt and contact, ATK x 1.0, half per
# frame), else one hurt-only body rect.
#
# Reference point: the exe object position (+0x58 / +0x5c) is the skeleton ROOT joint (jnt point +0x3c, copied back at the end of every Think,
# 0x8230cb70), about 56 px above the floor; the foot joint is pinned `anchorY` (14) px above the floor line (0x823d0e48). Godot's `position` is
# the floor line (JntPlayer.anchor_off lifts the body), so every exe rect / offset below is relative to `ep()` = position + (0, anchor_off.y).
class_name EnemyTreant extends EnemyBase

const S_INIT := 0
const S_IDLE := 1
const S_FWD := 2        # anim 1: walk along the facing (root motion)
const S_BACK := 3       # anim 2: the same stride backwards
const S_ATK_B := 4      # anim 5
const S_ATK_A := 5      # anim 3
const S_DEATH := 7      # anim 4, smoke + SE 0xab, then the parts
const S_PIECES := 8
const S_GONE := 10

const A_IDLE := 0
const A_FWD := 1
const A_BACK := 2
const A_ATK_A := 3
const A_DEATH := 4
const A_ATK_B := 5

const AGGRO := Vector2(300.0, 150.0)         # 0x8224eeb8(me +0x58, target +0x33e0, -300, -150, 300, 150, room check)
const REACH_A := 100.0                       # 0x8224f0f8(100, -150, 150)
const REACH_B := 150.0                       # 0x8224f0f8(150, -150, 150)
const REACH_CHASE := 300.0                   # 0x821d9470 after a walk / swing
const BAND_Y := 150.0
const FOOT_SE := 0x7e                        # walk step 2 at joint 6, step 5 at joint 3
const SWING_SE_B := 0x12d                    # state 4 anim step 2, joint 14
const SWING_SE_A := 0x82                     # state 5 anim step 2, joint 14
const SE_DEATH := 0xab
const DEATH_HOLD := 2.25                     # 0x821da874: the death anim is held, then the parts fall
const PIECES_LIFE := 1.7                     # 0x821de35c
const PIECE_G := 9.8                         # 0x821c9b20
const PIECE_FADE := 240.0                    # alpha per second after landing (0x82103b5c, +-50 jitter)
const SPAWN_DY := -30.0                      # Init 0x8230a950: y + (-30) (0x821f8c30, vaddfp128)
const FLOOR_DX := [0.0, 16.0, -16.0]         # floor probes 0x8230d220: anchor foot x + {0, 16, -16}, anchor y - 1 (relative to the position)
# Wall probes 0x8230d220 (8 points relative to the root point, x mirrored by the velocity sign as (x + 1) * s; registered only while |vel.x| > 1e-5)
const WALL_PROBES := [Vector2(0, 48), Vector2(7, 32), Vector2(14, 16), Vector2(21, 0), Vector2(28, -16), Vector2(35, -32), Vector2(42, -48), Vector2(48, -64)]
const PATH_RAY := 4096.0                     # 0x8224e890 ray length (0x821f91c0)

var sub := 0
var t := 0.0                                 # +0x13420 state timer
var latched := false                         # +0x13434 "awake": the player was inside the box once
var near := false                            # +0x13450: a player touches the sensor rect (or a pts8 box): the pts8 boxes are live
var parity := 0                              # +0x13448: which half of the pts8 records is registered this frame (xor 1 per frame)
var jp: JntPlayer
var sounds: Array = []                       # tests: ids played
var puffs := 0                               # tests: smoke puffs spawned
var on_se: Callable = Callable()
var _prev_step := 0
var _tick_seen := -1
var _cycle := false                          # the loop wrapped this frame (obj+0x48 bit 2)
var _stepped := false                        # a new anim step began this frame (bit 3)
var _pieces: Array = []

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-6: the exe point is the position (floor line); the probes are offset from it each Think

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.visible = false   # the OPD frames are joint parts; the skeleton draws the body
	jp = JntPlayer.new()
	add_child(jp)
	jp.ground_anchor = true   # play flags 0x62 / 0x60: the planted foot pins the object (0x823d0e48)
	jp.load_dir(dir)          # the ent00 frames have pivot (0, 0) (object.json px / py), so no use_pivot
	_place_sprite()

func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir   # art walks toward -x in anim 1 (root motion), i.e. faces left like the other enemies

# Load 0x8230a6e0 + Init 0x8230a950: the object (root point) is put at the set.dat point + (0, -30). No first-frame drop (the probes are registered
# at the end of Think, after the base update's drop test), so the body stands where the pose puts the floor line below that point (idle pose: root
# 56.3 px above the floor line -> the floor line is 26.3 px below the set.dat y) and the base collision lifts / drops it onto the floor.
func _init_state() -> void:
	jp.play(A_IDLE, true)   # pose for the anchor offset; the exe plays it in the state's sub 0
	jp.take_root_dx()
	position = Vector2(spawn_pos.x, spawn_pos.y + SPAWN_DY - jp.anchor_off.y)
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	state = S_INIT
	sub = 0
	t = 0.0
	_prev_step = 0
	_cycle = false
	_stepped = false

func ep() -> Vector2:   # the exe object position: the skeleton root point
	return position + Vector2(0.0, jp.anchor_off.y if jp != null else 0.0)

# Transitions write the state and sub 0 (stw state / stw 0, +0x13404); the state's sub 0 makes the play request on the NEXT update.
func _enter(s: int) -> void:
	state = s
	sub = 0

# Sub 0 of a state: play request (anim, flags 0x62 loop / 0x60 once), timer 0, sub 1. The state body runs from the next update.
func _request(anim: int, loop: bool) -> void:
	jp.play(anim, loop)
	jp.take_root_dx()
	_prev_step = 0
	_cycle = false
	_stepped = false
	t = 0.0
	sub = 1

func _se(id: int, joint := -1) -> void:
	sounds.append(id)
	var at := ep()
	if joint >= 0:
		at = position + jp.joint_pos(joint)   # 0x8230e018: object point + the joint's solved point
	if on_se.is_valid():
		on_se.call(id, at)
	else:
		SePlayer.play(id, at)

# --- sensors -------------------------------------------------------------------------------------------------------------
func _tp() -> Vector2:   # +0x60 / +0x33e0: the target player's point (body middle)
	if target == null:
		return ep()
	return target.target_point() if target.has_method("target_point") else target.position

func _same_room(a: Vector2, b: Vector2) -> bool:   # 0x823c3150 at both points
	return hit == null or hit.room_px(a) == hit.room_px(b)

func _rel() -> Vector2:   # target offset from the root point, x positive in front of the Treant
	var d := _tp() - ep()
	return Vector2(d.x * facing, d.y)

func _in_aggro_box() -> bool:   # 0x8224eeb8(position, target, -300, -150, 300, 150) with the room test; inclusive
	if target == null:
		return false
	var d := _tp() - ep()
	return d.x >= -AGGRO.x and d.x <= AGGRO.x and d.y >= -AGGRO.y and d.y <= AGGRO.y and _same_room(ep(), _tp())

func _ahead(reach: float) -> bool:   # 0x8224f0f8 side = jnt facing (2 right / 0 left): x in [me, me + reach] on that side, y +-150, same room
	if target == null:
		return false
	var r := _rel()
	return r.x >= 0.0 and r.x <= reach and absf(r.y) <= BAND_Y and _same_room(ep(), _tp())

func _behind(reach: float) -> bool:   # 0x8224f0f8 with the other side
	if target == null:
		return false
	var r := _rel()
	return r.x <= 0.0 and r.x >= -reach and absf(r.y) <= BAND_Y and _same_room(ep(), _tp())

# x-only side tests of Think (vcmpgtfp128 / vcmpgefp128 of my x and the target x). The ties differ per facing as in the code.
func _in_front_strict() -> bool:   # idle: dir > 0 and my x < target x, or dir < 0 and target x < my x
	return target != null and _rel().x > 0.0

func _behind_walk() -> bool:   # walk end: target x <= my x facing right, my x < target x facing left
	if target == null:
		return false
	return _rel().x <= 0.0 if facing > 0 else _rel().x < 0.0

func _in_front_back() -> bool:   # walk-back end: my x <= target x facing right, target x < my x facing left
	if target == null:
		return false
	return _rel().x >= 0.0 if facing > 0 else _rel().x > 0.0

# Probe 0x8230d420 (read from the listing 2026-11-02): side 0 forward (+1), side 1 back (-1). A short ray (0x8224e7c0: 1 px down, tiles only)
# at the root point + (dir x 80 forward / dir x -40 back, 58) must HIT (floor ahead: the floor line is 56 below the root), and the horizontal
# ray 0x8224e890 from (x, y + 50) along dir / -dir (4096 px, line probe 0x823c37d0 mode 3) must hit a wall at least 120 (forward) / 70 (back)
# px away; no hit at all gives 0 and fails.
func _path_ok(side: int) -> bool:
	var d := float(side * facing)
	var e := ep()
	var tile := e + Vector2(d * (80.0 if side > 0 else 40.0), 58.0)
	if not _ray_hit(tile, tile + Vector2(0.0, 1.0)):
		return false
	var a := e + Vector2(0.0, 50.0)
	return _ray_len(a, d) >= (120.0 if side > 0 else 70.0)

func _ray_hit(a: Vector2, b: Vector2) -> bool:
	if hit != null:
		return hit.ray_hit(a, b, 3)
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
	for i in n + 1:
		if _solid(a.lerp(b, float(i) / maxf(float(n), 1.0))):
			return true
	return false

func _ray_len(a: Vector2, d: float) -> float:   # distance to the first wall cell along d, 0 when there is none within 4096 px
	if hit != null:
		var h := hit.ray_cast(a, a + Vector2(d * PATH_RAY, 0.0), 3)
		return 0.0 if h == Vector2.INF else a.distance_to(h)
	for i in int(PATH_RAY):
		if _solid(a + Vector2(d * float(i), 0.0)):
			return float(i)
	return 0.0

# --- Think ---------------------------------------------------------------------------------------------------------------
func _watch_anim() -> void:
	_cycle = jp.step < _prev_step
	_stepped = jp.step != _prev_step
	_prev_step = jp.step

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	if state < S_DEATH:
		_watch_anim()
		_update_near()
	match state:
		S_INIT:
			_enter(S_IDLE)
		S_IDLE:
			if sub == 0:
				vel = Vector2.ZERO
				_request(A_IDLE, true)
			elif _cycle:   # the box test runs only on cycle-end frames (0x48 bit 2)
				if _in_aggro_box():
					latched = true
				if latched:
					_decide_idle()
		S_FWD, S_BACK:
			if sub == 0:
				_request(A_FWD if state == S_FWD else A_BACK, true)
			else:
				t += dt
				vel = Vector2(float(facing) if state == S_FWD else -float(facing), 0.0)   # +0x80 = +-1 by the jnt facing
				_walk_dust()
				if _stepped:
					if jp.step == 2:
						_se(FOOT_SE, 6)
					elif jp.step == 5:
						_se(FOOT_SE, 3)
				if _cycle:
					if state == S_FWD:
						_decide_fwd()
					else:
						_decide_back()
		S_ATK_A, S_ATK_B:
			if sub == 0:
				_request(A_ATK_A if state == S_ATK_A else A_ATK_B, false)
			else:
				if state == S_ATK_B:
					t += dt
					_swing_dust()
				if _stepped and jp.step == 2:
					_se(SWING_SE_A if state == S_ATK_A else SWING_SE_B, 14)
				if jp.finished:   # 0x48 bit 1
					if _path_ok(1) and _ahead(REACH_CHASE):
						_enter(S_FWD)
					elif _path_ok(-1) and _behind(REACH_CHASE):
						_enter(S_BACK)
					else:
						_enter(S_IDLE)
		S_DEATH:
			_death_think(dt)
		S_PIECES:
			_pieces_think(dt)
	if state < S_PIECES:
		_root_move()    # 0x8230cb70: position = the skeleton point after the tick
	if state < S_GONE:
		_register_probes()   # 0x8230d220 at the end of Think; the base collision answers after it

# rand(0, 2) = 0x825c08c8: a + r % (b - a), so 0 or 1.
func _roll() -> int:
	return rng.randi_range(0, 1)

# End of an idle cycle (0x8230aa28 case 1): r 0 + player 0..100 ahead -> swing A (no probe); r 1 + 0..150 ahead -> swing B if the
# forward probe passes, else stay idle; otherwise the player anywhere in front -> walk forward, or walk back when only the back
# probe passes; player behind -> stay idle (it never turns).
func _decide_idle() -> void:
	var r := _roll()
	if r == 0 and _ahead(REACH_A):
		_enter(S_ATK_A)
		return
	if r == 1 and _ahead(REACH_B):
		if _path_ok(1):
			_enter(S_ATK_B)
		return
	if not _in_front_strict():
		return
	if _path_ok(1):
		_enter(S_FWD)
	elif _path_ok(-1):
		_enter(S_BACK)

# End of a forward walk cycle (case 2): the same swing picks (both need the forward probe); else the player behind within 300 ->
# walk back toward it, behind but farther -> keep walking, in front -> idle. Forward probe failed -> back (back probe) or idle.
func _decide_fwd() -> void:
	var r := _roll()
	if r == 0 and _path_ok(1) and _ahead(REACH_A):
		_enter(S_ATK_A)
		return
	if r == 1 and _ahead(REACH_B):
		if _path_ok(1):
			_enter(S_ATK_B)
			return
	elif not _behind_walk():
		_enter(S_IDLE)
		return
	elif _behind(REACH_CHASE):
		_enter(S_BACK)
		return
	if not _path_ok(1):
		_enter(S_BACK if _path_ok(-1) else S_IDLE)

# End of a backward walk cycle (case 3): forward probe failed -> idle; player in front (any distance) -> walk forward; else keep
# backing while the back probe passes, then forward (forward probe) or idle.
func _decide_back() -> void:
	if not _path_ok(1):
		_enter(S_IDLE)
		return
	if _in_front_back():
		_enter(S_FWD)
		return
	if not _path_ok(-1):
		_enter(S_FWD)

# Root motion: the object moves by the planted foot's travel (docs/JNT2.md); the base collision answers the 8 wall probes (while |vel.x| > 1e-5)
# and the 3 floor probes registered at the end of Think (BT-6, EnemyBase._terrain_frame).
func _root_move() -> void:
	position.x += jp.take_root_dx()

# 0x8230d220 (end of Think): the counts are cleared and the probes registered again every update. 3 floor probes at the anchor foot x
# (int joint x) + {0, 16, -16}, one px above the floor line (relative to the position = the floor line); 8 wall probes while |vel.x| > 1e-5,
# relative to the root point (ep()); the base step mirrors them as (x + 1) * s by the move direction. The base step (exe_terrain.resolve) gives the push-out,
# the slope follow and the gravity (+0xe8 = 1.0).
func _register_probes() -> void:
	exe_terrain.clear()
	if jp.wx.is_empty():
		return
	var a := int(jp.sk.poses[jp.from_pose].anchor)
	if a < 0:
		return
	var ax := float(int(jp.joint_pos(a).x))
	for dx in FLOOR_DX:
		exe_terrain.add_foot(Vector2(ax + dx, -1.0))
	if absf(vel.x) > 1e-5:
		for p in WALL_PROBES:
			exe_terrain.add_wall(Vector2(p.x, p.y + jp.anchor_off.y))

# --- effects -------------------------------------------------------------------------------------------------------------
func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

# 0x8230d0b8(at, bias): one p_com00 smoke 0x8222dd18 (ani_smoke02, depth 65535) from the block {life frand(0.1, 1.2), start scale
# frand(bias + 0.1, bias + 0.5), end scale frand(bias + 0.5, bias + 1.0), colour 0xffffff80 + rand(-60, 60) (alpha byte), rise frand(0, 10), type 2}.
func _puff(at: Vector2, bias: float) -> void:
	var life := rng.randf_range(0.1, 1.2)
	var s0 := rng.randf_range(bias + 0.1, bias + 0.5)
	var s1 := rng.randf_range(bias + 0.5, bias + 1.0)
	var rise := rng.randf_range(0.0, 10.0)
	var alpha := 128 + rng.randi_range(-60, 59)
	if FxSprite.smoke(_fx_parent(), at, life, s0, s1, rise, alpha) != null:
		puffs += 1

func _dust(x_off: float, y_off: float) -> void:   # one dust puff at the root point + (dir x x_off, y_off), bias frand(0.1, 0.5)
	_puff(ep() + Vector2(float(facing) * x_off, y_off), rng.randf_range(0.1, 0.5))

# Walk dust (0x8230b034 forward, 0x8230b6b0 back): every update while 0.9 < t < 1.0 and again 2.1 < t < 2.2, two puffs at the root point + 52
# (the floor line is 56 below it): forward x offsets frand(0, 17.5) / frand(17.5, 35) (window 2: frand(5, 17.5) / frand(17.5, 40)); back
# frand(-12.5, 5) / frand(-30, -12.5) in both windows.
func _walk_dust() -> void:
	var w1 := t > 0.9 and t < 1.0
	var w2 := t > 2.1 and t < 2.2
	if not (w1 or w2):
		return
	if state == S_FWD:
		if w1:
			_dust(rng.randf_range(0.0, 17.5), 52.0)
			_dust(rng.randf_range(17.5, 35.0), 52.0)
		else:
			_dust(rng.randf_range(5.0, 17.5), 52.0)
			_dust(rng.randf_range(17.5, 40.0), 52.0)
	else:
		_dust(rng.randf_range(-12.5, 5.0), 52.0)
		_dust(rng.randf_range(-30.0, -12.5), 52.0)

# Swing B dust (0x8230bc9c): 1.85 < t < 1.95, two puffs at the root point + 35 (club on the ground): x offsets frand(12, 17.5) / frand(17.5, 47).
func _swing_dust() -> void:
	if t > 1.85 and t < 1.95:
		_dust(rng.randf_range(12.0, 17.5), 35.0)
		_dust(rng.randf_range(17.5, 47.0), 35.0)

# Death smoke 0x8230ded0(joint point, +0x1341c = 0): a burst emitter 0x82228780 at (x, y + 5), radius 30, 0.1 s, 1 - int(0 x -3) = 1 object
# (factory 0x8230dbd0: flame blob, drift (frand(-0.2, 0.2), frand(-1, -0.5)), damping frand(0.85, 0.95), colour 0xffcc7f99, fade after 1.2 s) and a
# second one at (x, y), radius 30, 0.1 s, 6 objects (factory 0x8230de00: p_com00 anim 0, velocity (0, -0.5), acceleration (0, frand(-400, -100))).
func _death_smoke(at: Vector2) -> void:
	var par := _fx_parent()
	FxBurst.start(par, at + Vector2(0.0, 5.0), 30.0, 0.1, 1, func(p: Vector2) -> void:
		FxBlob.spawn(par, p, Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-1.0, -0.5)),
			Vector2(rng.randf_range(0.85, 0.95), rng.randf_range(0.85, 0.95)), FxBlob.COLOR, 1.2))
	FxBurst.start(par, at, 30.0, 0.1, 6, func(p: Vector2) -> void:
		var f := FxSprite.spark(par, 0, p)
		if f != null:
			f.vel = Vector2(0.0, -0.5)
			f.accel = Vector2(0.0, rng.randf_range(-400.0, -100.0)))
	puffs += 1

# --- death ---------------------------------------------------------------------------------------------------------------
func _on_hit_alive() -> void:   # vt+0x84 0x8230d818: +0x13434 = 1 (a hit that does not kill wakes it for good, like the aggro box)
	latched = true

func _on_death() -> void:   # 0x8230d830 (only once): state 7, velocity 0
	if state == S_DEATH or state >= S_PIECES:
		return
	vel = Vector2.ZERO
	_enter(S_DEATH)

func _death_think(dt: float) -> void:
	if sub == 0:   # 0x8230c524: anim 4 once (flags 0x60)
		_request(A_DEATH, false)
		return
	var ticks := int(t * 60.0 + 0.001)
	if ticks != _tick_seen:
		_tick_seen = ticks
		if ticks % 10 == 0:
			_se(SE_DEATH)   # 0x82250ad8(0xab, int x, int y) at the root point
		if ticks % 5 == 0:   # every joint, 1 in 5 (rand(0, 5) == 0): a smoke burst at the joint
			for j in jp.sk.joints.size():
				if rng.randi_range(0, 4) == 0:
					_death_smoke(position + jp.joint_pos(j))
	t += dt
	if t > 1.65 and t < 1.75:   # leaves: two puffs per update, root point + 32, bias x 2 / x 1.5
		_puff(ep() + Vector2(float(facing) * rng.randf_range(-30.0, 0.0), 32.0), rng.randf_range(0.1, 0.5) * 2.0)
		_puff(ep() + Vector2(float(facing) * rng.randf_range(0.0, 30.0), 32.0), rng.randf_range(0.1, 0.5) * 1.5)
	if t > DEATH_HOLD:
		_start_pieces()

func _start_pieces() -> void:   # state 8 sub 0: one falling piece per drawn joint
	state = S_PIECES
	sub = 1
	t = 0.0
	jp.visible = false
	for i in jp.sprites.size():
		var s: Sprite2D = jp.sprites[i]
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
		_pieces.append({"n": c, "vy": rng.randf_range(0.1, 1.0), "T": 0.0, "hit": false, "alpha": 255.0, "start": i})

const PIECE_PROBE := 20.0   # record +0x3c (0x821f8990)

## Tile test of a falling piece (0x823c31d8): any non-zero tile type, one-way floors and slopes included, the whole cell.
func _piece_lands(at: Vector2) -> bool:
	return hit.type_at(floori(at.x) >> 4, floori(at.y) >> 4) != 0 if hit != null else _solid(at)

func _pieces_think(dt: float) -> void:
	t += dt
	for p in _pieces:
		var c: Sprite2D = p.n
		if p.hit:
			p.alpha = maxf(p.alpha - (PIECE_FADE + rng.randf_range(-50.0, 50.0)) * dt, 0.0)
			c.modulate.a = p.alpha / 255.0
		elif _piece_lands(position + c.position + Vector2(0.0, PIECE_PROBE)):   # 0x8230c70c: tested before the start tick, so a joint near the floor never falls
			p.hit = true
			_puff(position + c.position + Vector2(rng.randf_range(-10.0, 10.0) + rng.randf_range(-10.0, 10.0), PIECE_PROBE * 0.8), rng.randf_range(0.1, 0.5) * 1.5)
		elif t * 60.0 >= float(p.start):   # piece i starts at tick i
			p.T += dt
			c.position.y += p.vy * dt
			p.vy += (p.T * PIECE_G + rng.randf_range(0.0, 3.0)) * 60.0 * dt   # per-frame terms of 0x8230aa28 state 8
	if t > PIECES_LIFE:
		state = S_GONE
		visible = false
		removed = true
		for p in _pieces:
			p.n.queue_free()
		_pieces.clear()

# --- boxes ---------------------------------------------------------------------------------------------------------------
# vt+0x9c 0x8230cb90 (listing, 2026-10-30): relative to the jnt point (+0x3c = the object position = the ROOT joint, ep()) it registers a
# sensor rect x +-90, y -100..+55 (flags 0x40000000, handle +0x1344c), then either a hurt-only rect x +-40, y -80..+55 (0x40000008: can be hit,
# no contact damage) while +0x13450 is clear, or the pts8 records of j_ent.jnt2 (type 3 = 0x40000009, power ATK) from index
# +0x13448 in steps of 2; +0x13448 ^= 1 at the end of every call, so the even and odd halves alternate per frame.
const SENSOR := Rect2(-90, -100, 180, 155)   # 0x821f9330 = 90, 0x821f8f10 = 100, 0x821f9150 = 55
const BODY := Rect2(-40, -80, 80, 135)       # 0x821f8910 = 40, 0x821f9230 = 80, 0x821f9150 = 55

# 0x8230e108 (from Think): +0x13450 stays set while any registered pts8 box touches a player body (mask 1); otherwise it becomes
# "the sensor rect touches a player body" (mask 0x40000003). Godot tests the target's body rect (a node without one: its position).
func _update_near() -> void:
	var pr = _target_rect()
	if pr == null:
		near = false
		return
	if near:
		for b in _pts_half():
			if HitCheck.overlap(b, pr):
				return
	near = Rect2(ep() + SENSOR.position, SENSOR.size).intersects(pr)

func _target_rect():
	if target == null or not is_instance_valid(target):
		return null
	if target.has_method("body_rect"):
		return target.body_rect()
	return Rect2(target.position, Vector2(1, 1))

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	parity ^= 1

func _pts_half() -> Array:
	var out: Array = []
	if jp == null or jp.wx.is_empty():
		return out
	var i := parity
	while i < jp.sk.points8.size():
		out.append(_pts_box(jp.sk.points8[i]))
		i += 2
	return out

func boxes() -> Array:
	if state >= S_DEATH or jp == null or jp.wx.is_empty():
		return []
	if near:
		return _pts_half()
	return [Rect2(ep() + BODY.position, BODY.size)]

func hurt_boxes() -> Array:
	return boxes()

func contact_boxes() -> Array:
	return boxes() if near else []

# Same record layout as Gergoth's (docs/enemies/gergoth.md "Attack boxes", docs/JNT2.md pts8).
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, position)

func _reset() -> void:
	for p in _pieces:
		p.n.queue_free()
	_pieces.clear()
	jp.visible = true
	modulate.a = 1.0
	latched = false
	near = false
	sounds.clear()
	position = spawn_pos
	_tick_seen = -1
	_init_state()

# EnemyAimPoint (AIM-4): the exe position P = the skeleton root point (part 0 has no frame box: p_ent.opd is not in the package).
func aim_point() -> Vector2:
	return ep()
