## Javelin (DLC pack 02, global id 1563; shot DLL `dllshotSubJavelin`, init 0x84a91ab8, update 0x84a91c00, RETRO_SUBWEAPONS.md). A spear thrown from the
## cast point - 8 px up with (350 forward, -100) and gravity 640 px/s^2; it turns to its velocity (normalised direction, atan2 of the y part). Sprite:
## uy00 frame 17 (80 x 16, box 14,-4 24 x 8), frame 18 (104 x 16, box 16,-6 32 x 12) from level byte 8. 30 s cap. A tile contact (host, slot
## +0x6c) sticks it: it stops after 0.5 s, then fades out over 0.5 s (alpha 255 -> 0) and is gone.
## Pierces enemies (contact and hit slots are stubs). The tile contact is tested 35 px ahead along the velocity (0x84a91e88).
class_name BelmontJavelin extends BelmontShot

const SPAWN := Vector2(0, -8)
const SPEED := Vector2(350, -100)
const GRAVITY := 640.0
const LIFE := 30.0
const PROBE := 35.0            # tile probe along the flight, [0x84a81d08] (0x84a91f14 writes DLL +0x6c / +0x70)
const STICK_TIME := 0.5
const FADE_TIME := 0.5

enum { FLY, STUCK, FADE }
var state := FLY
var t := 0.0

func _init() -> void:
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_frame("uy00", 18 if b >= 8 else 17)
	vel = Vector2(SPEED.x * dir, SPEED.y)
	_turn()

func _turn() -> void:
	rotation = atan2(vel.y, absf(vel.x)) * float(dir)
	probe = Vector2(PROBE * dir, 0.0).rotated(rotation)

func _update(dt: float) -> void:
	if age > LIFE:
		remove()
		return
	match state:
		FLY:
			vel.y += GRAVITY * dt
			_turn()
		STUCK:
			t += dt
			if t >= STICK_TIME:
				state = FADE
				t = 0.0
				harmful = false
		FADE:
			t += dt
			modulate.a = clampf(1.0 - t / FADE_TIME, 0.0, 1.0)
			if t >= FADE_TIME:
				remove()

## The tip is the box: rotate its centre with the spear.
func world_box() -> Rect2:
	var r := super()
	var c := r.get_center() - position
	return Rect2(position + c.rotated(rotation) - r.size * 0.5, r.size)

func _on_tile(_t: int) -> void:
	if state == FLY:
		state = STUCK
		vel = Vector2.ZERO
		t = 0.0

## RJ-G1: a guard region ends it (stop, hit off, removed next frame). RJ-S1: while stuck (0.5 s) the box stays on; the fade turns it off.
func _on_solid() -> void:
	end_shot()
