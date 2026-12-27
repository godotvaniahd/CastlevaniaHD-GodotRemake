## Throwing Star shot (dllshotFCgshuriken.dll, FUMA.md 3): n stars (3 / 4 / 5 by the level byte < 4 / < 8 / == 8), star i at 269.73 px/s (4.5 px/tick) along the
## facing and -269.73 x i / n vertically (a fan upward, star 0 flat); the vertical speed is cleared at age 0.25 s; anim 31 (frame 54); lives 1.0 s. Sound 0xb4 once.
## FU-S1 (gshuriken `0x84991e80`, all four shell slots): ends on a solid tile at its point, on a guard region, on the first body and on a breakable shot.
class_name FumaStar extends BelmontShot

const SET := "fuma"
const SPEED := 269.73
const FLAT_AT := 0.25
const LIFE := 1.0
const ANIM := 31

var index := 0
var count := 3

func _init() -> void:
	dll_shell = true

static func count_for(level: int) -> int:
	var lb := clampi(level, 1, 9) - 1
	return 3 if lb < 4 else (4 if lb < 8 else 5)

func setup_fuma(r: int, lvl: int, facing: int, dmg: float, at: Vector2, i: int) -> void:
	base_dir = "res://assets/players/"
	setup(r, lvl, facing, dmg, at)
	index = i
	count = count_for(lvl)
	vel = Vector2(SPEED * dir, -SPEED * float(i) / float(count))

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_anim(SET, ANIM)
	if index == 0:
		Player.attack_se(self, 0xb4, position)   # SE_PL_ATK_KNIFE

func _update(dt: float) -> void:
	_anim_step(dt, true)
	if vel.y != 0.0 and age >= FLAT_AT:
		vel.y = 0.0
	if age > LIFE:
		_end()

func _end() -> void:
	harmful = false
	remove()

## V-OBSERVED (Xenia 2026-10-28), CONFIRMED (+0x44 / +0x48): a star vanishes when it hits an enemy (it does not pierce).
func _on_enemy(_e: Node2D) -> void:
	_end()

func _on_tile(_t: int) -> void:
	_end()

func _on_solid() -> void:
	_end()
