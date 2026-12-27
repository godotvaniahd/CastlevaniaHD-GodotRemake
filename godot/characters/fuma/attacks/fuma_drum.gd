## War Drum shot (dllshotFCmdaiko.dll, FUMA.md 3): one sound wave, spawn 6 px ahead and 4 px above the cast point, 209.79 px/s (3.5 px/tick) along the facing,
## anim 30 (frame 53), lives 0.7 s. Pierces bodies, breakable shots and walls (slots +0x38 / +0x44 / +0x48 are `blr`); only a guard region (+0x40 `0x84891cc8`) ends it.
## FU-D1: at level 9 (level byte 8) the init calls vt+0x264(2.0): the sprite is drawn at scale 2.0 and, with host +0x15a = 1 (vt+0x178(1)), the hit box scales by 2
## about the shot point: (-14, -14) 28 x 28.
class_name FumaDrum extends BelmontShot

const SET := "fuma"
const SPEED := 209.79
const LIFE := 0.7
const ANIM := 30
const SPAWN := Vector2(6, -4)
const BIG_SCALE := 2.0

func _init() -> void:
	dll_shell = true

func setup_fuma(r: int, lvl: int, facing: int, dmg: float, at: Vector2) -> void:
	base_dir = "res://assets/players/"
	setup(r, lvl, facing, dmg, at)
	vel = Vector2(SPEED * dir, 0.0)

func box_scale() -> float:
	return BIG_SCALE if level == 9 else 1.0

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_anim(SET, ANIM)
	art_scale = box_scale()   # about the shot point
	Player.attack_se(self, 499, position)   # SE_PL_ICENEEDLE_01, also in the original (war-drum.md)

func world_box() -> Rect2:
	var r := super()
	var s := box_scale()
	if s == 1.0:
		return r
	var rel := r.position - position
	return Rect2(position + rel * s, r.size * s)

func _update(dt: float) -> void:
	_anim_step(dt, true)
	if age > LIFE:
		remove()

## Slot +0x40: a guard region ends the wave.
func _on_solid() -> void:
	harmful = false
	remove()
