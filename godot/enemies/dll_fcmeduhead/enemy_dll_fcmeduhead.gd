# DLL_FCmeduhead (Extra Stage "Origins" Medusa head, zone-spawned flier), docs/enemies/DLL_FCmeduhead.md. DLL `Origins/dll/enemy/DLL_FCmeduhead.dll` (base 0x88800000): factory
# 0x888113f0 (object 0x44e8 B), Load 0x88811588 (vt+0x8), Init 0x88811650 (vt+0xc), Update 0x88811848 (vt+0x1c), states 0x88811928 / 0x88811a78 / 0x88811b58 / 0x88811c50 /
# 0x88811e20, weave 0x88811ec8, damaged 0x88811f90 (vt+0x7c), death request 0x88811fa0 (vt+0x80), Reset 0x88811fb0 (vt+0x144), zone rect 0x88810398 (vt+0x148).
# States (+0x44c0): 0 snap to the near zone edge and wait (distance / 45 s) hidden, 1 blink-in 1 s while flying 90 px/s, 2 fly (hurt box + petrify), 3 blink out 0.3 s past
# the far edge then respawn on a random side at a random y of the zone, 4 death flame. The zone rect = +0x4464.. = x0 y0 x1 y1 (zone_rect).
class_name EnemyDllFcMeduhead extends EnemyDllBase
const S_WAIT := 0
const S_IN := 1
const S_FLY := 2
const S_OUT := 3
const S_DYING := 4
const SPEED := 90.0          # 0x88801ce8
const WAIT_K := 0.02222222   # 0x88801d0c = 1 / 45: wait = distance to the edge x K
const BLINK_IN := 1.0        # 0x88801cec
const BLINK_OUT := 0.3       # 0x88801cf0
const PERIOD := 2.0          # 0x88801cf4; Hard 1.5 (0x88801cf8): the vertical weave
const PERIOD_HARD := 1.5
const AMP := 48.0            # 0x88801cfc
const FLAGS_HIDDEN := 0x40000008   # contact only (states 0, 1, 3)
const FLAGS_BODY := 0x40008009     # Load / state 2: hurt + contact + petrify (0x8000)

var limit := 0.0             # +0x44d4: the state 0 wait
var phase := 0.0             # +0x44d8: the weave phase (seconds)
var blink := false           # +0x44dc

func _init() -> void:
	part_layer = 5; part_depth = 25000.0   # Init: record +0x18 = 5, depth u16 +0x43fe x 0.002 + 25000 (0x888314ec)
	dying_state = S_DYING
	wake_from = -1           # vt+0x7c only sets +0x44d2, which the Update clears
	art_dir = 1              # Init: record flip 0 when the facing vector x >= 0 (art faces right), 2 otherwise

func _period() -> float:
	return PERIOD_HARD if hard else PERIOD

func _x0() -> float:
	return zone_rect.position.x if has_zone else 0.0

func _x1() -> float:
	return zone_rect.end.x if has_zone else 0.0

func _weave() -> void:   # 0x88811ec8 / Init: part 0 draw offset (0, 48 sin(2 pi phase / period)); part 1 copies it after every Update
	_set_off(AMP * sin(TAU * phase / _period()))

func _init_state() -> void:   # Init 0x88811650: dir / flip from the facing vector, part 0 hidden, random weave phase
	_init_common()
	flags = FLAGS_BODY
	spr.visible = false
	phase = rng.randf_range(0.0, _period())
	_weave()

func contact_flags() -> int:
	return flags

func _run(dt: float) -> void:   # Update 0x88811848 -> the state function, then part 1 offset = part 0 offset
	match state:
		S_WAIT: _wait(dt)
		S_IN: _in(dt)
		S_FLY: _fly(dt)
		S_OUT: _out(dt)
	fx_off = Vector2(0.0, off_y)

func _advance_weave(dt: float) -> void:
	phase += dt
	if phase > _period():
		phase -= _period()
	_weave()

func _wait(dt: float) -> void:   # 0x88811928
	if not entered:
		var mid := (_x0() + _x1()) * 0.5
		if mid <= position.x:   # right half: snap to the right edge, fly left
			limit = (_x1() - position.x) * WAIT_K
			position.x = _x1()
			_face_dir(-1.0)
		else:
			limit = (position.x - _x0()) * WAIT_K
			position.x = _x0()
			_face_dir(1.0)
		vel = Vector2.ZERO
		clock = 0.0
		spr.speed_scale = 0.0   # part record +0x10 = 0: the anim is held on frame 0 for good (no state restores it)
		spr.visible = false
		flags = FLAGS_HIDDEN
		entered = true
	if limit <= clock:
		_enter(S_IN)
	else:
		clock += dt

func _in(dt: float) -> void:   # 0x88811a78: flies at once, blinks for 1 s without a hurt box
	if not entered:
		vel = Vector2(dir * SPEED, 0.0)
		clock = 0.0
		flags = FLAGS_HIDDEN
		entered = true
	_advance_weave(dt)
	clock += dt
	if clock >= BLINK_IN:
		spr.visible = true
		_enter(S_FLY)
	else:
		blink = not blink
		spr.visible = blink

func _fly(dt: float) -> void:   # 0x88811b58: leaves state 2 past the far zone edge
	if not entered:
		clock = 0.0
		vel = Vector2(dir * SPEED, 0.0)
		flags = FLAGS_BODY
		entered = true
	_advance_weave(dt)
	var past := (_x1() < position.x) if dir >= 0.0 else (position.x < _x0())
	if past:
		_enter(S_OUT)

func _out(dt: float) -> void:   # 0x88811c50: blink 0.3 s, then hidden at a random zone edge / y, back to state 1 (the host state reset vt+0x29c(1) does not remove it)
	if not entered:
		vel = Vector2(dir * SPEED, 0.0)
		clock = 0.0
		flags = FLAGS_HIDDEN
		entered = true
	_advance_weave(dt)
	clock += dt
	if clock >= BLINK_OUT:
		spr.visible = false
		if rng.randi_range(0, 9999) < 5000:
			position.x = _x0()
			_face_dir(1.0)
		else:
			position.x = _x1()
			_face_dir(-1.0)
		position.y = rng.randf_range(zone_rect.position.y, zone_rect.end.y) if has_zone else 0.0
		_enter(S_IN)
	else:
		blink = not blink
		spr.visible = blink

func hurt_boxes() -> Array:
	return super() if state == S_FLY else []

func _reset() -> void:   # Reset 0x88811fb0: done off, timer 0, dir from the facing, state 0
	super._reset()
	blink = false
	flags = FLAGS_BODY
	spr.visible = false
	vel = Vector2.ZERO

## The pool weaves by moving the part origin, not the enemy position.
func net_extra() -> Array:
	return [off_y, flags]

func net_apply_extra(a: Array) -> void:
	flags = int(a[1])
	_set_off(float(a[0]))
	fx_off = origin_shift
