# DLL_FCmedusa (Extra Stage "Origins" boss, name unknown), docs/enemies/DLL_FCmedusa.md. DLL `Origins/dll/enemy/DLL_FCmedusa.dll` (base 0x88b00000, vtable 0x88b01de0):
# Load 0x88b117b8, Init 0x88b11920, Update 0x88b11a08, wind-up / flight 0x88b11be0, pause 0x88b11da0, decide 0x88b12088, wake test 0x88b127c8, direction 0x88b128a0,
# target pick 0x88b12658, bob 0x88b12a10, snakes 0x88b12ad8. A floater (event masks 0: no spawn drop, no gravity). Snakes = DllShotSoulFcMedusa (dll_common).
# States (+0x44c0): 0 dormant (part 2 drawn, no box; decide each update waits for the wake test), 1 hover (decide each update), 2 wind-up 1 s + flight, 3 death, 4 pause 1.5 s
# (Hard 1.0) before state 2. Every state runs the bob: part 0 draw offset (0, 16 sin(2 pi phase / P)), P 1.5 s (Hard 1.0).
# Anims (p_FCmedusa.opd): 0 `medusa`, 1 `medusa flush` (wind-up), 2 `snake` (the shot). Part 2 = the still frame 2 (INFERRED, in no anim, no box).
class_name EnemyDllFcMedusa extends EnemyDllBase
const S_DORMANT := 0
const S_HOVER := 1
const S_FLIGHT := 2
const S_DEATH := 3
const S_PAUSE := 4
const WAKE_DX := 80.0
const WAKE_DY := 40.0
const WIND_T := 1.0
const SPEED := 80.0
const SPEED_HARD := 120.0
const FLY_MIN := [100, 30]          # rand(100, 150) x 0.01 s; Hard rand(30, 100)
const FLY_MAX := [150, 100]
const BOB_AMP := 16.0
const BOB_P := 1.5
const BOB_P_HARD := 1.0
const PAUSE_T := 1.5
const PAUSE_T_HARD := 1.0
const FLAGS_BODY := 0x40000009
const SHOT_FLAGS := 0x4000800a
const SNAKE_V := [Vector2(60.0, 0.0), Vector2(120.0, -100.0), Vector2(60.0, -250.0)]   # table (vx, vy) at 0x88b01d0c (PE): pair i; the flag-1 push negates vx
const DORMANT_FRAME := "res://assets/enemies_dlc/02/dll_fcmedusa/fcmedusa/frames/002.png"

var prev := 0                    # +0x44c4
var phase := 0                   # state 2 phase
var timer := 0.0
var bob_phase := 0.0             # +0x44e4
var home := 0                    # +0x21f
var start := Vector2.ZERO        # +0x44dc / +0x44e0
var lock := false                # +0x4541
var room_lock := false           # +0x44d8
var dvec := Vector2.ZERO         # +0x44e8 / +0x44ec
var fly_t := 0.0                 # +0x44f0
var tid := -1                    # +0x44fc
var dormant: Sprite2D = null     # part 2
var shots: Array = []
var shot_nodes: Array = []
var spawn_shot: Callable = Callable()

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: part 0 layer 5, depth u16 x 0.002 + [0x88b315ac] (INFERRED 25000)
	min_rehit = 0.33   # Load: vt+0x2a4(0.33, 1): the player's attacks re-hit no faster than 0.33 s (host 0x82254240; CharacterAttack._rehit_for), CONFIRMED in the four DLC bosses 2026-11-10
	dying_state = S_DEATH
	wake_from = -1
	fx_anim = "a004"
	art_dir = -1
	walker = false

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	want_players = true
	flags = FLAGS_BODY
	dormant = Sprite2D.new()
	dormant.texture = load(DORMANT_FRAME)
	dormant.centered = false
	dormant.position = Vector2(-16, -19)   # frame 2's own offset (-16, -19) (CONFIRMED 2026-11-10)
	dormant.material = OpdLoader.make_material(dir_path)
	dormant.z_index = DrawOrder.layer_depth(3, 10000.0) - z_index   # part 2: layer 3, depth 10000 = the regular enemy band (absolute z ENEMY); part 0 / death fire stay layer 5 (FRONT)
	add_child(dormant)

func _init_state() -> void:   # Init 0x88b11920: part 2 shown (layer 3), part 0 and 1 hidden
	fx_mirror = false
	dir = 1.0
	_anim(0, 1.0)
	spr.visible = false

func _bob_p() -> float:
	return BOB_P_HARD if hard else BOB_P

func _go(s: int) -> void:
	prev = state
	_enter(s)

func _think(dt: float) -> void:
	if not done and not death_flag and tid != -1 and _rec(tid).is_empty():
		tid = _target_id()
	super(dt)
	if not done and state != dying_state:
		_bob()

func _bob() -> void:   # 0x88b12a10: part 0 draw offset = (0, 16 sin(2 pi phase / P))
	_set_off(BOB_AMP * sin(TAU * bob_phase / _bob_p()))

func _run(dt: float) -> void:
	match state:
		S_DORMANT:
			if not entered:
				vel = Vector2.ZERO
				home = _room(position)
				start = position
				entered = true
			_decide()
		S_HOVER:
			if not entered:
				dormant.visible = false
				spr.visible = true
				vel = Vector2.ZERO
				entered = true
			_decide()
		S_FLIGHT: _flight(dt)
		S_PAUSE: _pause(dt)

func _dying() -> void:
	if not entered:
		want_players = false
		dormant.visible = false
	super._dying()

# ---- targets ----
func _pick_target() -> int:   # 0x88b12658
	if player_recs.size() > 1:
		var best := -1
		var bd := 999999.0
		for r in player_recs:
			if r.room != home:
				continue
			var d2: float = (r.pos - position).length_squared()
			if d2 < bd:
				bd = d2
				best = r.id
		if best != -1:
			return best
	return _target_id()

func _t_pos() -> Vector2:
	return _rec_pos(tid, _tp())

func _t_room() -> int:
	var r := _rec(tid)
	return r.room if not r.is_empty() else _room(_tp())

func _wake() -> bool:   # 0x88b127c8: same room, |dx| < 80, |dy| < 40
	var p := _t_pos()
	return _room(position) == _t_room() and absf(p.x - position.x) < WAKE_DX and absf(p.y - position.y) < WAKE_DY

func _decide() -> void:   # 0x88b12088 (offline)
	if state == S_DORMANT:
		if not _wake():
			return
		lock = true
	else:
		lock = _t_room() == home and home == _room(position)
	tid = _pick_target()
	var tp := _t_pos()
	var v: Vector2
	if lock:   # (sign dx, clamp((start y - y) / 64, -1, 1)) normalised
		v = Vector2(1.0 if tp.x - position.x > 0.0 else -1.0, clampf((start.y - position.y) / 64.0, -1.0, 1.0))
	else:
		v = tp - position
	v = v.normalized() if v.length() != 0.0 else Vector2.ZERO
	var deg := floorf(fposmod(atan2(v.y, v.x), TAU) * 180.0 / PI)   # whole degrees
	dvec = Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))
	var h := 1 if hard else 0
	fly_t = float(rng.randi_range(FLY_MIN[h], FLY_MAX[h] - 1)) * 0.01
	_go(S_PAUSE)

func _pause(dt: float) -> void:   # 0x88b11da0
	if not entered:
		dormant.visible = false
		spr.visible = true
		timer = 0.0
		vel = Vector2.ZERO
		entered = true
	timer += dt
	if timer >= (PAUSE_T_HARD if hard else PAUSE_T):
		room_lock = lock
		_go(S_FLIGHT)

func _flight(dt: float) -> void:   # 0x88b11be0
	if not entered:
		dormant.visible = false
		spr.visible = true
		_anim(1, 1.0)
		vel = Vector2.ZERO
		timer = 0.0
		phase = 0
		entered = true
	timer += dt
	if phase == 0:
		if timer >= WIND_T:
			_anim(0, 1.0)
			vel = dvec * (SPEED_HARD if hard else SPEED)
			_snakes()
			timer = 0.0
			phase = 1
		return
	bob_phase += dt
	if bob_phase > _bob_p():
		bob_phase -= _bob_p()
	if timer >= fly_t or (room_lock and home != _room(position)):
		_go(S_HOVER)

func _snakes() -> void:   # 0x88b12ad8: 1 pair (Hard 3): FIRST the spec with the facing byte +0x18 = 1 and velocity (-vx, vy) (left), THEN byte 0 and (+vx, vy) (right): the boss negates x itself (fneg 0x88b12bbc)
	for i in (3 if hard else 1):
		for m in [true, false]:
			var v: Vector2 = SNAKE_V[i]
			if m:
				v.x = -v.x   # fneg 0x88b12bbc
			var spec := {"type": 0, "id": 0x4b, "pos": position, "vel": v, "mirror": m, "power": atk, "flags": SHOT_FLAGS}
			shots.append(spec)
			shot_nodes.append(DllShotSoulFcMedusa.emit(self, spec))

func _reset() -> void:
	super._reset()
	prev = 0
	phase = 0
	bob_phase = 0.0
	tid = -1
	lock = false
	room_lock = false
	want_players = true
	dormant.visible = true
	spr.visible = false
