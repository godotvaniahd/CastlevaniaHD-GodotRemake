## R. Fire Bomb (DLC pack 04, global id 1565; shot DLL `dllshotSubFCholywater`, init 0x84611ae8, update 0x84611e00 / 0x846120b8, RETRO_SUBWEAPONS.md).
## The bomb spawns 8 px above the cast point, flies 100 px/s forward and falls at 640 px/s^2 (30 s cap). On a tile contact it is replaced by a fire
## pillar (BelmontRetroPillar) at the contact point; each pillar lights the next one 14 px further forward after 0.5 s while the generation is
## below `PILLARS[level byte]` (0, 0, 1, 1, 1, 2, 2, 2, 3 more pillars), so 1 / 2 / 3 / 4 pillars in all. Sprite UY0a anim 1 `holy w` (frame 1,
## 8 x 8 box -4,-4 8 x 8).
## The bomb itself hurts while flying and pierces (contact slots are stubs); every tile contact, a wall too, lights the pillar.
class_name BelmontRetroFireBomb extends BelmontShot

const SET := "uy0a"
const DIR := "res://assets/fx/skill/"
const SPAWN := Vector2(0, -8)
const SPEED := 100.0
const GRAVITY := 640.0
const LIFE := 30.0
const PILLARS := [0, 0, 1, 1, 1, 2, 2, 2, 3]   ## table 0x84601d0c, by level byte: pillars after the first

## Pillars lit by one throw at subweapon level 1..9.
static func pillar_count(level: int) -> int:
	return 1 + int(PILLARS[clampi(level, 1, 9) - 1])

const FC_DIR := "res://assets/enemies_dlc/02/dll_fccommon/"
const FC_SET := "fccommon"

var lit := false
var popping := false   ## the guard end / 30 s cap: p_FCcommon anim 2 `fire small` plays once before the removal (AT-P1-3)

func _init() -> void:
	base_dir = DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_frame(SET, 1)
	vel = Vector2(SPEED * dir, 0.0)

func _update(dt: float) -> void:
	if popping:
		_anim_step(dt, false)
		if anim_done:
			# 84611e00 state3: hide part1 and request state4. State4
			# calls vt158 (remove) on the following update, not here.
			spr.visible = false
			end_shot()
		return
	if lit:
		_light_pillar()
		return
	vel.y += GRAVITY * dt
	if age > LIFE:
		_pop()

func _on_tile(_t: int) -> void:
	if popping:
		return
	_light()

func _on_solid() -> void:   # RF-G1: a guard region puts the bomb out, no pillar; the pop plays
	_pop()

## State 2 -> 3 of 0x84611de8: velocity 0, box off, the bomb part hidden, part 1 (FCcommon anim 2) shown, flip 2 half of the time.
func _pop() -> void:
	if popping or lit or dead:
		return
	popping = true
	vel = Vector2.ZERO
	harmful = false
	_box = Rect2()
	base_dir = FC_DIR
	dir = -1 if randi_range(0, 999) < 500 else 1
	z_index = DrawOrder.FRONT
	spr.texture = null
	set_anim(FC_SET, 2)

## Slot +0x38 (0x846123c8): the bomb stops; its next update (state 1) lights the pillar and removes it.
func _light() -> void:
	if lit or dead:
		return
	lit = true
	vel = Vector2.ZERO

## State 1 of 0x84611e00: free 16 px above -> child 1 on the floor surface; a block there -> child 2 at the bomb's own point, which never spreads.
func _light_pillar() -> void:
	if ceil_probe(position + Vector2(0, -16)) == 0:
		BelmontRetroPillar.light(self, position + Vector2(0, floor_probe(position)), 0)
	else:
		BelmontRetroPillar.light(self, position, BelmontRetroPillar.LAST)
	remove()
