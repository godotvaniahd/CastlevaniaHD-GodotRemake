## One fire pillar of the R. Fire Bomb (the bomb's children, type 14; the DLL init 0x84611ae8 with child index >= 1, update 0x846120b8,
## RETRO_SUBWEAPONS.md). Stands still and hurts; after 0.5 s of age it lights the next pillar 14 px forward on the floor while its generation
## is below `BelmontRetroFireBomb.PILLARS[level byte]`. Gone when its animation ends.
## Sprite = p_FCcommon anim 5 `holy water` (AT-P1-3, read 2026-11-22: sprite list 1 of the DLL; frames 12..16 twice, 90 ticks = 1.5 s, once), boxes = those frames',
## layer 5, mirrored when thrown left; no SE (the DLL plays none).
## INFERRED: the next pillar needs floor within 16 px below the spot, otherwise the chain stops.
class_name BelmontRetroPillar extends BelmontShot

const NEXT_AFTER := 0.5
const STEP := 14.0

const FC_DIR := "res://assets/enemies_dlc/02/dll_fccommon/"
const FC_SET := "fccommon"
const ANIM := 5   ## `holy water`

var generation := 0
var spread := false

func _init() -> void:
	base_dir = FC_DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # layer 5
	set_anim(FC_SET, ANIM)

func _update(dt: float) -> void:
	_anim_step(dt, false)
	if not spread and age > NEXT_AFTER and generation < int(BelmontRetroFireBomb.PILLARS[b]):
		spread = true
		_next()
	if anim_done:
		remove()

func _next() -> void:
	var at := position + Vector2(STEP * dir, 0.0)
	var fy := -1.0
	for i in 17:
		if solid_at(at + Vector2(0, i)):
			fy = at.y + i
			break
	if fy < 0.0:
		return
	while solid_at(Vector2(at.x, fy - 1.0)) and fy > at.y - 16.0:
		fy -= 1.0
	var p := BelmontRetroPillar.new()
	adopt(p)
	p.generation = generation + 1
	p.position = Vector2(at.x, fy)
	if has_host():
		add_shot.call(p)
	elif get_parent() != null:
		get_parent().add_child(p)
