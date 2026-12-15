# DLL_FCcrow (Extra Stage "Origins" crow), docs/enemies/DLL_FCcrow.md. DLL `Origins/dll/enemy/DLL_FCcrow.dll` (base 0x88480000): factory 0x884913e8 (object 0x44e8 bytes),
# Load 0x88491580, Init 0x88491650, Think 0x884917c0 + state functions 0x88491988 (1) / 0x88491ad8 (2) / 0x88491ce8 (3); no set.dat param (variant 0).
# States (+0x44c0): 0 perch, 1 hover / decide, 2 swoop toward the player, 3 charge, 4 death (flame, EnemyDllBase). Anims (p_FCcrow.opd): 0 wait, 1 fly (frames 1..3).
class_name EnemyDllFcCrow extends EnemyDllBase
func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x884b144c)
const S_PERCH := 0
const S_HOVER := 1
const S_SWOOP := 2
const S_CHARGE := 3
const WAKE_DX := 128.0       # 0x88481d14: |target x - x| below this ...
const WAKE_DY := 80.0        # 0x88481d1c: ... and |target y - y| below this, in the target's room (0x88491ee8)
const NEAR_DX := 80.0        # 0x88492000: "close enough to attack": |dx| < 80 (0x88481d1c), |dy| < 48 (0x88481d20)
const NEAR_DY := 48.0
const HOVER_T := 1.5         # 0x88481ce4; Hard 0.8 (0x88481ce8): the swoop time and the hover wait
const HOVER_T_HARD := 0.8
const CHARGE_PCT := 70       # rand(0, 100) < 0x46 -> charge, else swoop
const SWOOP_R1 := Vector2(16.0, 48.0)    # 0x88481cec / 0x88481d20: stop short of the player by rand(16, 48) px
const SWOOP_R2 := Vector2(-16.0, 32.0)   # 0x88481cf4 / 0x88481cf8: y offset rand(-16, 32)
const SWOOP_CLAMP := 64.0    # 0x88481cfc: per-axis clamp of the swoop vector
const CHARGE_SPEED := 120.0  # 0x88481d04; Hard 160 (0x88481d08): the charge acceleration (px/s^2)
const CHARGE_SPEED_HARD := 160.0
const CHARGE_D := Vector2(96.0, 144.0)   # 0x88481d0c / 0x88481d10: distance rand(96, 144)
const FLAGS_BODY := 0x40000089

var _perch_shifted: bool = false
var prev := 0                # +0x44c4 previous state
var timer := 0.0             # +0x44c8
var swoop_t := 0.0           # +0x44d8
var acc := Vector2.ZERO      # +0x44d8.. (x +0x44d8 / y +0x44dc)
var charge_t := 0.0          # +0x44e0 (sqrt(2 D / s))

func _init_state() -> void:   # Init 0x88491650
	_init_common()
	flags = FLAGS_BODY

func _t() -> float:
	return HOVER_T_HARD if hard else HOVER_T

func _go(s: int) -> void:
	prev = state
	_enter(s)

func _run(dt: float) -> void:
	# The first PreUpdate moves the perch before the wake check.
	if not _perch_shifted:
		position.y -= 6.0
		_perch_shifted = true
	match state:
		S_PERCH: _perch()
		S_HOVER: _hover(dt)
		S_SWOOP: _swoop(dt)
		S_CHARGE: _charge(dt)

# The locked target (+0x44e4, -1 = none): the DLL reads the target's point / room from the host player record list (+0x448c) through this handle (helpers 0x88493ae0 find, 0x88493a48
# copy, 0x88493b58 point) and falls back to the host target point (+0x9c) / room (+0x220) while the handle is -1 or not in the list. The wake (state 0, 0x884917c0) locks the host target
# (+0x44bc) and raises the list request (+0x4484); a handle that left the list is replaced by the host target (only while not hit).
var lock_id := -1

func _tp() -> Vector2:
	var r := _rec(lock_id)
	return r.pos if not r.is_empty() else super()

func _think(dt: float) -> void:
	_fill_players()
	if not hit_flag and not death_flag and lock_id != -1 and _rec(lock_id).is_empty():
		lock_id = _target_id()
	super(dt)

func _wake_test() -> bool:   # 0x88491ee8: the target's room is the crow's room, within 128 x 80
	var tp := _tp()
	return _room(position) == _room(tp) and absf(tp.x - position.x) < WAKE_DX and absf(tp.y - position.y) < WAKE_DY

func _near() -> bool:   # 0x88492000
	var tp := _tp()
	return _room(position) == _room(tp) and absf(tp.x - position.x) < NEAR_DX and absf(tp.y - position.y) < NEAR_DY

func _face_target() -> void:   # 0x88491e28: dir = sign(target x - x) (>= 0 -> +1), record flip
	_face_dir(1.0 if _tp().x - position.x >= 0.0 else -1.0)

func _perch() -> void:   # state 0
	if not entered:
		entered = true
		vel = Vector2.ZERO
	if _wake_test() and _target_id() != -1:
		lock_id = _target_id()
		want_players = true
		prev = state
		_enter(S_HOVER)

func _on_hit_alive() -> void:   # damaged while perched: state 1 with the previous state 0 (0x884917c0)
	if state == S_PERCH:
		prev = 0
	super._on_hit_alive()

func _hover(dt: float) -> void:   # 0x88491988
	var t1 := _t()
	if not entered:
		timer = t1 if prev == 0 else 0.0   # coming from the perch: no wait
		vel = Vector2.ZERO
		_anim(1, 1.0)
		entered = true
	_face_target()
	timer += dt
	if timer < t1:
		return
	if not _near():
		_go(S_SWOOP)
		return
	_go(S_CHARGE if rng.randi_range(0, 99) < CHARGE_PCT else S_SWOOP)

func _swoop(dt: float) -> void:   # 0x88491ad8: a parabola to a point rand(16, 48) short of the player, rand(-16, 32) below its centre
	var t1 := _t()
	if not entered:
		timer = 0.0
		_face_target()
		var tp := _tp()
		var r1 := rng.randf_range(SWOOP_R1.x, SWOOP_R1.y)
		var r2 := rng.randf_range(SWOOP_R2.x, SWOOP_R2.y)
		var d := Vector2(tp.x - r1 * dir - position.x, tp.y + r2 - position.y)
		d = Vector2(clampf(d.x, -SWOOP_CLAMP, SWOOP_CLAMP), clampf(d.y, -SWOOP_CLAMP, SWOOP_CLAMP))
		d.x *= 2.0
		vel = Vector2(0.0, (1.0 / t1) * d.y * 2.0)
		acc = Vector2(d.x / (t1 * t1), -(vel.y * (1.0 / t1)))
		entered = true
	timer += dt
	if timer >= t1:
		vel = Vector2.ZERO
		_go(S_HOVER)
	else:
		vel += acc * dt

func _charge(dt: float) -> void:   # 0x88491ce8: accelerates sideways over rand(96, 144) px
	var s := CHARGE_SPEED_HARD if hard else CHARGE_SPEED
	if not entered:
		timer = 0.0
		_face_target()
		vel = Vector2.ZERO
		acc = Vector2(dir * s, 0.0)
		charge_t = sqrt(rng.randf_range(CHARGE_D.x, CHARGE_D.y) / s * 2.0)
		entered = true
	timer += dt
	if charge_t <= timer:
		vel = Vector2.ZERO
		_go(S_HOVER)
	else:
		vel += acc * dt

func _reset() -> void:
	super._reset()
	_perch_shifted = false   # The host restored the raw spawn point.
	prev = 0
	lock_id = -1
	want_players = false
	flags = FLAGS_BODY
