## R. Dagger (DLC pack 04 "Origins", global id 1567; shot DLL `dllshotSubFCknife`, init 0x84711ad8, update 0x84711e20, RETRO_SUBWEAPONS.md). A slow
## straight dagger: 300 px/s, 5 s life. The thrown dagger is moved by (+8 x facing, -8) from the cast point; at level byte >= 4 one extra dagger
## is spawned, at level byte 8 two: the extras start at the cast point + (-4, 0) and (-12, +4) (x forward). Sprite: UY0a anim 3 `knife` (frame 0,
## 16 x 16, box -8,-2 16 x 4).
## INFERRED (the DLL has no hit code, the host decides): the dagger is gone on an enemy hit or a tile contact, as the Knife.
class_name BelmontRetroDagger extends BelmontShot

const SET := "uy0a"
const DIR := "res://assets/fx/skill/"
const SPEED := 300.0
const LIFE := 5.0
const SPAWN := Vector2(8, -8)
const EXTRA := [Vector2(-4, 0), Vector2(-12, 4)]

## Daggers per throw for a subweapon level 1..9 (level byte 4..7: 2, 8: 3).
static func count_for(level: int) -> int:
	var lb := clampi(level, 1, 9) - 1
	return 1 if lb < 4 else (2 if lb < 8 else 3)

## Spawn points of a throw, the thrown dagger first.
static func spawn_points(cast: Vector2, facing: int, level: int) -> Array:
	var s := -1 if facing < 0 else 1
	var out := [cast + Vector2(SPAWN.x * s, SPAWN.y)]
	for i in count_for(level) - 1:
		out.append(cast + Vector2(EXTRA[i].x * s, EXTRA[i].y))
	return out

func _init() -> void:
	base_dir = DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_frame(SET, 0)
	vel = Vector2(SPEED * dir, 0.0)
	probe = Vector2(8.0 * dir, 0.0)

func _update(_dt: float) -> void:
	if age > LIFE:
		end_shot()   # RD-E1: every end stops it and removes it on the next update (UY0a anim 3 end: one frame)

func _on_tile(_t: int) -> void:
	end_shot()

func _on_solid() -> void:
	end_shot()

func _on_enemy(_e: Node2D) -> void:
	end_shot()
