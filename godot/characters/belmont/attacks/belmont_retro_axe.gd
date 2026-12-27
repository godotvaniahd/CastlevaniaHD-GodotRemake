## R. Axe (DLC pack 04, global id 1566; shot DLL `dllshotSubFCaxe`, init 0x84691ad8, update 0x84691e08, RETRO_SUBWEAPONS.md). A lobbed axe thrown
## from the cast point: velocity (60, -330) forward / up, gravity 640 px/s^2 (no cap), 10 s life; the extra axes (level byte >= 4: one, 8: two)
## start at the same point with (100, -310) and (140, -290). Sprite: UY0a anim 2 `axe` (frames 2-5, 3 ticks each, looping; box -6,-7 13 x 13).
## RA-T1 (CONFIRMED 2026-11-17): the axe ends on a solid tile its point enters and on a guard region (stop, hit off, removed next frame); it pierces enemies and breakable shots.
class_name BelmontRetroAxe extends BelmontShot

const SET := "uy0a"
const DIR := "res://assets/fx/skill/"
const GRAVITY := 640.0
const LIFE := 10.0
const THROWS := [Vector2(60, -330), Vector2(100, -310), Vector2(140, -290)]

## Axes per throw for a subweapon level 1..9 (level byte 4..7: 2, 8: 3).
static func count_for(level: int) -> int:
	return BelmontRetroDagger.count_for(level)

var index := 0

func _init() -> void:
	base_dir = DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_anim(SET, 2)
	vel = Vector2(THROWS[index].x * dir, THROWS[index].y)

func _update(dt: float) -> void:
	vel.y += GRAVITY * dt
	probe = vel * dt   # tile offset +0x6c / +0x70 (0x84691f44): one step ahead
	_anim_step(dt, true)
	if age > LIFE:
		remove()

func _on_tile(_t: int) -> void:
	end_shot()

func _on_solid() -> void:
	end_shot()
