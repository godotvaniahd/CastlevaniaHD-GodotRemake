# Soma's R. Skeleton soul (DLC local 0x47; SO-B2-25, docs/attacks/soul/r-skeleton.md): `dllshotSoulFCbone`. A thrown spinning bone made at the cast point: v (60 dir, -330), gravity
# 640 (no cap). Levels 5..8 push one more bone (child 1: v (80 dir, -330), spin clock 0.04 s / index 4), level 9 two more (child 2: v (100 dir, -330), clock 0.02 s / index 2).
# Spin: every 0.06 s the index steps (mod 6): 0 anim 6 / flip x, 1 anim 7 / x, 2 anim 7 / x + y, 3 anim 6 / y, 4 anim 7 / y, 5 anim 7 / x (facing right; facing left the x bit is
# swapped), each step restarts the p_FCskl anim (one turn per 0.36 s). The shell tile test at position + v dt, a guard region or an attack ends it: stop -> pop (p_FCcommon anim 2),
# removed; 300 s also stops it. Pierces enemies. Flags 0x80000042 (row), knock 150, re-hit 20 f.
# Rule 9: BREAKABLE NO (the shell flags have no bit 8 and the DLL adds no hurt record).
class_name SomaSoulSkeleton extends SomaDllShot
const FLAGS := 0x80000042
const V0 := [Vector2(60.0, -330.0), Vector2(80.0, -330.0), Vector2(100.0, -330.0)]
const CLOCK0 := [0.0, 0.04, 0.02]
const INDEX0 := [0, 4, 2]
const GRAVITY := 640.0
const STEP := 0.06
const LIFE := 300.0
## spin index -> [anim, flip x (facing right), flip y]
const SPIN := [[6, true, false], [7, true, false], [7, true, true], [6, false, true], [7, false, true], [7, true, false]]
var child := 0
var spin_index := 0
var spin_clock := 0.0
var stopped := false

static func extra_bones(level: int) -> int:   # rank 4..7 -> 1, 8 -> 2 (tables 0x84101cf4 / d14 / d20)
	return 0 if level - 1 < 4 else (1 if level - 1 < 8 else 2)

func _init() -> void:
	sheet = "res://assets/enemies_dlc/02/dll_fcskl/fcskl"
	anim = 6

func setup_child(c: int) -> void:
	child = clampi(c, 0, 2)

func _init_soul() -> void:
	tile_precheck = true   # SO-P7-4: DLL vt+0x1b8(1) = shell +0x15e; launch_room = the spawn room (first step)
	var v: Vector2 = V0[child]
	vel = Vector2(v.x * dir, v.y)
	spin_index = INDEX0[child]
	spin_clock = CLOCK0[child]
	_apply_spin()
	tag(FLAGS, 150.0)

func _apply_spin() -> void:
	var s: Array = SPIN[spin_index]
	var fx: bool = s[1] if dir > 0 else not s[1]
	flip_x = fx
	flip_y = s[2]
	play(s[0])

func _stop() -> void:
	if not stopped:
		stopped = true
		vel = Vector2.ZERO
		box_on = false

func _on_solid() -> void:   # guard region
	_stop()

func _update(dt: float) -> void:
	if state == 0:
		if t > LIFE:
			_stop()
		elif shell_tile(position + (vel + Vector2(0.0, GRAVITY * dt)) * dt):   # tile offset = this update's new v x dt (0x84111f80); SO-P7-3: the position is already moved by the base tick
			_stop()
	if stopped and state == 0:
		state = 1
		shown = false
		start_pop()
	match state:
		0:
			spin_clock += dt
			if spin_clock >= STEP:
				spin_clock -= STEP
				spin_index = (spin_index + 1) % 6
				_apply_spin()
			vel.y += GRAVITY * dt
		1:
			if pop_done:
				state = 2
		2:
			remove()
