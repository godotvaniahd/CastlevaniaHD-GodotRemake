## The Pulse Blade pulse (dllshotFChadouken.dll, FUMA.md 3): a child of the shot the sword pushes 0.1 s into a swing. Spawn 16 px ahead and 4 px above, vx 239.76
## px/s (4 px/tick) along the facing, vy = index x -89.91 (child 0 flat, 1 and 2 rising), anim 34 (frames 57..59, loop), lives 0.46 s.
## FU-P1 (hadouken `0x84a11e38`, all four shell slots +0x38 / +0x40 / +0x44 / +0x48): it ends (hit off, removed next update) on a solid tile at its point, on a guard
## region, on the first body and on a breakable enemy shot (body contact): it does not pierce and does not pass walls.
class_name FumaPulse extends BelmontShot

const SET := "fuma"
const SPEED := 239.76
const STEP_VY := -89.91
const LIFE := 0.46
const ANIM := 34
const SPAWN := Vector2(16, -4)
## FU-R1: re-hit time of the pulse shot (spec +0x2c = `0x84a310a8`): one frame.
const REHIT := 1.0 / 59.94

var index := 0

## Pulses of one swing: whip level + 1.
func _init() -> void:
	dll_shell = true

static func count_for(level: int) -> int:
	return clampi(level, 0, 2) + 1

func setup_fuma(facing: int, dmg: float, at: Vector2) -> void:
	base_dir = "res://assets/players/"
	setup(0, 1, facing, dmg, at)
	vel = Vector2(SPEED * dir, STEP_VY * index)

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_anim(SET, ANIM)

func _update(dt: float) -> void:
	_anim_step(dt, true)
	if age > LIFE:
		_end()

func _end() -> void:
	harmful = false
	remove()

func _on_tile(_t: int) -> void:
	_end()

func _on_solid() -> void:
	_end()

func _on_enemy(_e: Node2D) -> void:
	_end()
