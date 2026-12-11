# DLL_FCmummy (Extra Stage "Origins" mummy), docs/enemies/DLL_FCmummy.md. Class code = the DLC DLL (re/dllFCmummy_decompiled.c): factory 0x88b913f8, ctor 0x88b914a8,
# vtable 0x88b81dd8: Load 0x88b917e8 (vt+0x8), Init 0x88b918d0 (vt+0xc), spawn drop 0x88b91b50 (vt+0x14), Update 0x88b91ba8 (vt+0x1c, jump table over states 0..7),
# walk 0x88b91dd0, turn + throw 0x88b91f38, decision 0x88b922f0, target pick 0x88b927d8, direction to target 0x88b929d0, throw 0x88b92ab0, turn helper 0x88b92bf0.
# Sprites = its own OPD (anim 0 wait, 1 walk, 2 attack); death flame = FCcommon anim 4 (bossfire) at (0, -24). Walker on EnemyDllBase, gravity ON (host default; Load never calls vt+0x28c);
# the death entry calls vt+0x28c (gravity off) so the flame stays put. Placed by 00_10 as enemies[] (2x). The throw (type 0, id 0x4c) = shot DLL dllshotSoulFCmummy = DllShotSoulFcMummy (dll_common): the spec is recorded in `shots`, the node in `shot_nodes`.
class_name EnemyDllFcMummy extends EnemyDllBase
const S_START := 0
const S_WAIT := 1             # wait until the target is in the room, then decide
const S_DECIDE := 2           # decide again after a throw
const S_WALK := 3
const S_TURN := 4             # turn to the picked direction, attack anim 1 s, throw, then walk
const S_THROW := 5            # attack anim 1 s, throw, then decide
const S_DYING := 6
const S_PAUSE := 7            # the "interpolation" state (online); offline an idle pause of 2 s (Hard 1.5 s) that ends in the queued state
const SPEED := 50.0           # DAT 0x88b81cc4 (Hard 100 = 0x88b81cc8)
const SPEED_HARD := 100.0
const ACT_T := 1.0            # DAT 0x88b81cdc: the attack anim phase of states 4 / 5
const PAUSE_T := 2.0          # DAT 0x88b81ce0 (Hard 1.5 = 0x88b81ce4), Load -> +0x4520
const PAUSE_T_HARD := 1.5
const WALK_MIN := 0.5         # DAT 0x88b81ccc / 0x88b81ce0: walk time = rand(0.5, 2.0), Hard rand(0.3, 1.5) (0x88b81cd4 / 0x88b81ce4)
const WALK_MAX := 2.0
const WALK_MIN_HARD := 0.3
const WALK_MAX_HARD := 1.5
const FLAGS_BODY := 0x40000009   # the wrapper default (the DLL never calls vt+0x220)
const FLAME_OFF := Vector2(0.0, -24.0)   # Init: part 1 offset (UNK 0x88b81d04)
const SHOT_OFF := Vector2(0.0, -24.0)    # 0x88b92ab0: spec position (x, y - 24)
const SHOT_V := [Vector2(1.0, 0.0), Vector2(1.0, -0.3), Vector2(1.0, -0.6)]   # table 0x88b81cec: 1 spec on Normal, 3 on Hard
const SHOT_FLAGS := 0x4000000a   # bit 3 set = breakable by the project rule (the object itself unread)
const SHOT_POWER := 1.2          # DAT 0x88b81d0c x vt+0x260
const SHOT_LIFE := 5.0           # record int word 14 = the draw layer (host 0x82485f88), logged only; not a lifetime

var timer := 0.0              # +0x44c8
var walk_t := 0.0             # +0x44f4: the walk time
var target_id := -1           # +0x44f8: the picked target handle
var turn_dir := 1.0           # +0x4534: the direction picked for state 4
var next_state := S_TURN      # +0x44d8: where state 7 ends
var hold_pos := Vector2.ZERO  # +0x452c / +0x4530 (offline: the position at the decision)
var shots: Array = []         # spec records pushed by 0x88b92ab0 (type 0, id 0x4c)
var shot_nodes: Array = []    # DllShotSoulFcMummy nodes spawned
var spawn_shot: Callable = Callable()   # stage: adds the shot node to the stage and the damage list (StageObjects wires it)

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Init: record +0x18 = 3, depth 10000 (0x88bb1408)
	walker = true
	dying_state = S_DYING
	wake_from = -1            # a hit never changes the state (the damaged flag is only cleared)
	fx_anim = "a004"          # Load: vt+0x388(4, 0, 1) = FCcommon anim 4 "bossfire", once

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	_load_state()

func _load_state() -> void:   # Load 0x88b917e8: part 0 anim 0 looped, part 1 FCcommon anim 4; player list on (+0x4484)
	# gravity: Load never calls vt+0x28c (only the death entry does, _enter), so the host default (+0x11d = 1, copied into the DLL by the Init sync-in) stays: gravity ON under the base resolve
	# (CONFIRMED 2026-11-09, DLC_ENEMIES.md "Gravity default and the snap list"); it falls off ledges like the other walkers
	want_players = true
	min_rehit = 0.33   # Load: vt+0x2a4(0.33, 1) (host 0x82254240 raises the hit record's re-hit time to at least this; CharacterAttack._rehit_for)

func _init_state() -> void:   # Init 0x88b918d0
	fx_mirror = false
	fx_off = FLAME_OFF
	flags = FLAGS_BODY
	p_wall_l = true
	p_wall_l_ofs = Vector2(-8.0, -14.0)
	p_wall_r = true
	p_wall_r_ofs = Vector2(8.0, -14.0)
	_turn(1.0 if facing >= 0 else -1.0)
	_play(0)
	register_body_from_frame("a000", 0)
	hold_pos = position

func _play(a: int) -> void:   # part record: anim id, anim time 0, loop 1, ended 0
	var n := "a%03d" % a
	sf.set_animation_loop(n, true)
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	spr.speed_scale = 1.0
	_place_sprite()

func _turn(d: float) -> void:   # 0x88b92bf0: dir, part flip (2 when dir >= 0), floor probe (dir x 4, 15)
	dir = d
	facing = int(d)
	p_floor = true
	p_floor_ofs = Vector2(dir * 4.0, 15.0)

func _enter(s: int) -> void:
	super(s)
	if s == S_DYING:
		set_gravity(false)   # death entry 0x88b91d48..0x88b91d94: the only vt+0x28c call (v = 0, part 0 hidden, part 1 shown: _dying); the flame stays where it died

func _speed() -> float:
	return SPEED_HARD if hard else SPEED

# 0x88b927d8: target pick. One player record: the host target while it is in the mummy's room, else -1. Several: the nearest same-room player.
func _pick_target() -> int:
	if player_recs.size() < 2:
		return _target_id() if _room(position) == _room(_tp()) else -1
	var best := -1
	var bd := 999999.0
	for r in player_recs:
		if r.room != _room(position):
			continue
		var d2: float = (r.pos - position).length_squared()
		if d2 < bd:
			bd = d2
			best = r.id
	return best

func _toward(id: int) -> float:   # 0x88b929d0: +1 when the target point is right of the mummy (record point, else the target point)
	var tx := _rec_pos(id, _tp()).x
	return 1.0 if tx - position.x > 0.0 else -1.0

func _think(dt: float) -> void:
	if not done and not death_flag and target_id != -1 and _rec(target_id).is_empty():   # Update: a vanished handle -> the host target
		target_id = _target_id()
	super(dt)

func _run(dt: float) -> void:
	match state:
		S_START:
			timer = 0.0
			_enter(S_WAIT)
		S_WAIT, S_DECIDE:
			if not entered:
				timer = 0.0
				vel.x = 0.0
				_play(0)
				entered = true
			_decide()
		S_WALK: _walk(dt)
		S_TURN: _turn_throw(dt)
		S_THROW: _throw_state(dt)
		S_PAUSE: _pause(dt)

func _decide() -> void:   # 0x88b922f0 offline path: pick target and direction, queue the next state, then the pause state
	var walk_min := WALK_MIN_HARD if hard else WALK_MIN
	var walk_max := WALK_MAX_HARD if hard else WALK_MAX
	var nxt := S_TURN
	if state == S_WAIT:
		if _room(position) != _room(_tp()):   # waits until the target's room equals its own
			return
		target_id = _pick_target()
		walk_t = rng.randf_range(walk_min, walk_max)
		if rng.randi_range(0, 9999) >= 5000:
			turn_dir = 1.0 if rng.randi_range(0, 9999) < 5000 else -1.0
		else:
			turn_dir = _toward(target_id)
	else:
		target_id = _pick_target()
		if target_id != -1:
			walk_t = rng.randf_range(walk_min, walk_max)
			if rng.randi_range(0, 9999) < 5000:
				turn_dir = _toward(target_id)
			else:
				turn_dir = 1.0 if rng.randi_range(0, 9999) < 5000 else -1.0
		else:
			nxt = S_WAIT
	next_state = nxt
	hold_pos = position
	_enter(S_PAUSE)

func _pause(dt: float) -> void:   # state 7 (0x88b91ff8, offline): idle anim, v 0; after 2 s (Hard 1.5) the queued state and the position of the decision
	if not entered:
		timer = 0.0
		vel.x = 0.0
		_play(0)
		entered = true
	timer += dt
	if timer >= (PAUSE_T_HARD if hard else PAUSE_T):
		entered = false
		position = hold_pos
		state = next_state

func _walk(dt: float) -> void:   # 0x88b91dd0: walks dir x 50 (Hard 100) for walk_t; wall / ledge ahead turns it round; then state 5
	if not entered:
		timer = 0.0
		vel.x = dir * _speed()
		_play(1)
		entered = true
	timer += dt
	var blocked := (r_wall_r != 0) if dir >= 0.0 else (r_wall_l != 0)
	if blocked or r_floor == 0:
		_turn(-dir)
		vel.x = dir * _speed()
	if timer >= walk_t:
		entered = false
		state = S_THROW

func _turn_throw(dt: float) -> void:   # 0x88b91f38: turn to the picked direction, attack anim for 1 s, throw, then walk
	if not entered:
		timer = 0.0
		vel.x = 0.0
		_play(2)
		_turn(turn_dir)
		entered = true
	timer += dt
	if timer >= ACT_T:
		_shoot()
		entered = false
		state = S_WALK

func _throw_state(dt: float) -> void:   # state 5 (inline in the Update): attack anim for 1 s, throw, then decide again
	if not entered:
		timer = 0.0
		vel.x = 0.0
		_play(2)
		entered = true
	timer += dt
	if timer >= ACT_T:
		_shoot()
		entered = false
		state = S_DECIDE

func _shoot() -> void:   # 0x88b92ab0: spec {pos (x, y - 24), velocity, type 0, id 0x4c, facing flag dir <= 0, power x 1.2, flags 0x4000000a, life 5}; 1 spec, 3 on Hard
	for i in (3 if hard else 1):
		var spec := {"type": 0, "id": 0x4c, "pos": position + SHOT_OFF, "vel": SHOT_V[i], "left": dir <= 0.0, "power": SHOT_POWER, "flags": SHOT_FLAGS, "life": SHOT_LIFE}
		shots.append(spec)
		shot_nodes.append(DllShotSoulFcMummy.emit(self, {"pos": spec.pos, "vel": spec.vel, "face_left": dir <= 0.0, "power": float(atk) * SHOT_POWER, "flags": SHOT_FLAGS}))

func _reset() -> void:   # Reset vt+0x144 = the base no-op: the host re-runs Load + Init
	done = false
	drop_done = false
	death_flag = false
	hit_flag = false
	entered = false
	state = S_START
	target_id = -1
	_load_state()
	if fx != null:
		fx.queue_free()
		fx = null
	fx_done = false
	terrain.in_air = false
	terrain.air_t = 0.0
	vel = Vector2.ZERO
	spr.visible = true
	_prev_pos = Vector2.INF
	position = spawn_pos
