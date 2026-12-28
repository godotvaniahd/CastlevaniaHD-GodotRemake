# DLL_FCghost (Extra Stage "Origins" ghost, zone-spawned flier), docs/enemies/DLL_FCghost.md. DLL `Origins/dll/enemy/DLL_FCghost.dll` (base 0x88180000, decompile
# re/dllFCghost_decompiled.c): factory 0x881913f0 (object 0x44dc bytes), Load 0x88191580 (vt+0x8), Init 0x88191650 (vt+0xc), Update 0x88191798 (vt+0x1c), state functions
# 0x88191cb8 (wake test) / 0x88191930 / 0x881919e0, aim helpers 0x88191b28 / 0x88191be8, damaged 0x88191dc8 (vt+0x7c), death request 0x88191dd8 (vt+0x80), Reset 0x88191de8.
# States (+0x44c0): 0 wait hidden, 1 blink-in 1.0 s, 2 fly (a new heading every 0.5 s), 3 death flame. Anims: 0 (one frame). No terrain probes, no gravity, no walls.
class_name EnemyDllFcGhost extends EnemyDllBase
const S_WAIT := 0
const S_BLINK := 1
const S_FLY := 2
const S_DYING := 3
const WAKE_D := 128.0        # 0x88181cec: |dx| and |dy| below this, target in the same room (0x88191cb8)
const BLINK_TIME := 1.0      # 0x88181cd4
const PICK_TIME := 0.5       # 0x88181cdc: a new heading every 0.5 s (the timer starts at 0.5: the first pick is at once)
const JITTER := 0.1          # 0x88181d00 / 0x88181ce8: rand(-0.1, 0.1) added to each component of the unit vector
const SPEED := 40.0          # 0x88181ce0; Hard 50 (0x88181ce4)
const SPEED_HARD := 50.0
const FLAGS_BODY := 0x40001009   # Load: vt+0x220(0x40001009): hurt + contact, dark element (0x1000)

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x881b144c)
	dying_state = S_DYING
	wake_from = -1           # vt+0x7c only sets +0x44d2, which the Update clears: a hit changes nothing
	art_dir = 1              # Init: record flip 0 when the facing vector x >= 0 (art faces right), 2 (mirrored) otherwise

func _init_state() -> void:   # Init 0x88191650: dir / flip from the facing vector, part 0 hidden, part 1 (the flame) hidden and flipped at random
	_init_common()
	flags = FLAGS_BODY
	spr.visible = false

func contact_flags() -> int:
	return flags

# The player he locked on (+0x44d8, -1 = none, then the host's nearest player): locked at the sighting, replaced by the host target when he left the session.
var lock_id := -1

func _tp() -> Vector2:
	return _rec_pos(lock_id, super())

func _think(dt: float) -> void:
	_fill_players()
	if lock_id != -1 and _rec(lock_id).is_empty():
		lock_id = _target_id()
	super(dt)

func _lock() -> void:
	lock_id = _target_id()
	want_players = true

func _run(dt: float) -> void:   # Update 0x88191798 -> the state function
	match state:
		S_WAIT: _wait()
		S_BLINK: _blink(dt)
		S_FLY: _fly(dt)

func _face_target() -> void:   # 0x88191b28: dir = target x - x >= 0 -> +1 (flip 0), else -1 (flip 2)
	_face_dir(1.0 if _tp().x - position.x >= 0.0 else -1.0)

func _wake_test() -> bool:   # 0x88191cb8: same room as the target, |dx| < 128 and |dy| < 128
	var tp := _tp()
	return _room(position) == _room(tp) and absf(tp.x - position.x) < WAKE_D and absf(tp.y - position.y) < WAKE_D

func _wait() -> void:   # state 0
	if not entered:
		entered = true
		vel = Vector2.ZERO
	if _wake_test():
		_lock()
		_enter(S_BLINK)

func _blink(dt: float) -> void:   # 0x88191930: faces the target, the part toggles every update for 1.0 s, then shown
	if not entered:
		_face_target()
		entered = true
		clock = 0.0
		blink = false
	clock += dt
	if clock >= BLINK_TIME:
		spr.visible = true
		_enter(S_FLY)
	else:
		blink = not blink
		spr.visible = blink

var blink := false           # +0x44d4

func _fly(dt: float) -> void:   # 0x881919e0
	if not entered:
		clock = PICK_TIME
		entered = true
	clock += dt
	if clock > PICK_TIME:
		clock = 0.0
		var d := _tp() - position   # 0x88191be8: unit vector to the target (zero when on top of it)
		var l := d.length()
		var u := d / l if l != 0.0 else d
		var jx := rng.randf_range(-JITTER, JITTER)
		var jy := rng.randf_range(-JITTER, JITTER)
		vel = (u + Vector2(jx, jy)) * (SPEED_HARD if hard else SPEED)
		_face_target()

func _reset() -> void:   # Reset 0x88191de8 (vt+0x144): done off, timer 0, dir from the facing vector, state 0 (part 0 keeps its visibility)
	super._reset()
	blink = false
	flags = FLAGS_BODY
	spr.visible = false
	vel = Vector2.ZERO
