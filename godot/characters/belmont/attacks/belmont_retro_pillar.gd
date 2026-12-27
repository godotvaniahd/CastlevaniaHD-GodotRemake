## One fire pillar of the R. Fire Bomb (the bomb's children, type 14; the DLL init 0x84611ae8 with child index >= 1, update 0x846120b8,
## RETRO_SUBWEAPONS.md). Stands still and hurts; after 0.5 s of age it lights the next pillar 14 px forward on the floor while its generation
## is below `BelmontRetroFireBomb.PILLARS[level byte]`. Gone when its animation ends.
## Sprite = p_FCcommon anim 5 `holy water` (AT-P1-3, read 2026-11-22: sprite list 1 of the DLL; frames 12..16 twice, 90 ticks = 1.5 s, once), boxes = those frames',
## layer 5, mirrored when thrown left; no SE (the DLL plays none).
## The next spot: one cell down to one cell up, `_seek`.
class_name BelmontRetroPillar extends BelmontShot

const NEXT_AFTER := 0.5
const STEP := 14.0
const LAST := 99              ## generation of a pillar that never spreads

const FC_DIR := "res://assets/enemies_dlc/02/dll_fccommon/"
const FC_SET := "fccommon"
const ANIM := 5   ## `holy water`

var generation := 0

func _init() -> void:
	base_dir = FC_DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # layer 5
	set_anim(FC_SET, ANIM)

## State of the search for the next spot (+0x31c): 0 first probe, 1 one cell up, 2 found, 3 no more.
var seek := 0
var next_at := Vector2.ZERO

func _update(dt: float) -> void:
	_anim_step(dt, false)
	if generation < int(BelmontRetroFireBomb.PILLARS[b]):
		_seek()
	if anim_done:
		remove()

## 0x846120b8 with the shot shell's floor and ceiling probes, 14 px ahead (this point lies 2 px below the free row over the floor, so on flat ground the first
## ceiling probe is inside the floor cell and the second try decides). A jump-through floor has no ceiling bit and nothing below it: the fire ends there.
func _seek() -> void:
	var ahead := position + Vector2(STEP * dir, 0.0)
	match seek:
		0:
			if ceil_probe(ahead) != 0:
				seek = 1
			else:
				var down := floor_probe(ahead + Vector2(0, 16))
				next_at = ahead + Vector2(0, 16 + down)
				seek = 2 if down != 0 else 3
		1:
			next_at = ahead + Vector2(0, floor_probe(ahead))
			seek = 2 if ceil_probe(ahead + Vector2(0, -16)) == 0 else 3
		2:
			if age > NEXT_AFTER:
				seek = 3
				BelmontRetroPillar.light(self, next_at, generation + 1)

## A pillar for the free row at `at` over the floor: the init 0x84611ae8 sets it 2 px lower.
static func light(from: BelmontShot, at: Vector2, gen: int) -> void:
	var p := BelmontRetroPillar.new()
	from.adopt(p)
	p.generation = gen
	p.position = at + Vector2(0, 2)
	if from.has_host():
		from.add_shot.call(p)
	elif from.get_parent() != null:
		from.get_parent().add_child(p)
