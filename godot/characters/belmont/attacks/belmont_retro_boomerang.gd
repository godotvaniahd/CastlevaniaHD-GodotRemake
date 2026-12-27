## R. Boomerang (DLC pack 04, global id 1564; shot DLL `dllshotSubFCcross`, init 0x84591ad8, update 0x84591c70, RETRO_SUBWEAPONS.md). Spawns at the cast
## point - 8 px up and flies straight: 120 px/s forward for 0.8 s, then 0.6 s of braking at 400 px/s^2 (speed -120 at the end), then back at 120 px/s
## until it is within 6 x 16 px of the thrower, where it is gone (a catch); at the latest after 5 s. No level effect (damage only).
## Sprite UY0a anim 0 `cros` (frames 6-8, 3 ticks each; box -7,-6 14 x 13).
## Pierces (contact slots are stubs, CONFIRMED); the return target is the thrower's position at the throw height (the DLL reads a host position, +0x48).
class_name BelmontRetroBoomerang extends BelmontShot

const SET := "uy0a"
const DIR := "res://assets/fx/skill/"
const SPAWN := Vector2(0, -8)
const SPEED := 120.0
const OUT_TIME := 0.8
const BRAKE := 400.0
const BRAKE_TIME := 0.6
const LIFE := 5.0
const CATCH := Vector2(6, 16)

enum { OUT, TURN, BACK }
var state := OUT
var t := 0.0
const LOOP := 8.0 / 59.94    ## anim loop length (total ticks - 1)
var spin := 1.0              ## part anim speed (exe: 1 OUT, 1 -> 0 -> -1 over the TURN, -1 BACK)
var clock := 0.0
var anchor := 0.0           ## y of the throw relative to the thrower

func _init() -> void:
	base_dir = DIR
	dll_shell = true

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	set_anim(SET, 0)
	vel = Vector2(SPEED * dir, 0.0)
	if thrower != null:
		anchor = position.y - thrower.position.y

func _update(dt: float) -> void:
	if age > LIFE:
		remove()
		return
	t += dt
	match state:
		OUT:
			spin = 1.0
			vel.x = SPEED * dir
			if t > OUT_TIME:
				state = TURN
				t = 0.0
		TURN:
			vel.x -= BRAKE * dt * float(dir)
			if t < 0.3:
				spin = 1.0 - clampf(t / 0.3, 0.0, 1.0)
			else:
				spin = -clampf((t - 0.3) / 0.3, 0.0, 1.0)
			if t >= BRAKE_TIME:
				state = BACK
				t = 0.0
				spin = -1.0
		BACK:
			spin = -1.0
			vel.x = -SPEED * dir
			if thrower != null:
				var d := position - (thrower.position + Vector2(0, anchor))
				if absf(d.x) < CATCH.x and absf(d.y) < CATCH.y:
					remove()
	probe = vel * dt   # tile offset +0x6c / +0x70 (0x84591f14): one step ahead
	# exe anim clock (AT-P2-1): clock += speed * dt, wraps at L once per frame, no wrap below 0
	clock += spin * dt
	if clock >= LOOP:
		clock -= LOOP
	var f := 6
	if clock >= 0.0:
		f = 6 if clock < 3.0 / 59.94 else (7 if clock < 6.0 / 59.94 else 8)
	if f != frame:
		set_frame(SET, f)

## RB-T1: a solid tile or a guard region ends it (stop, hit off, removed next frame); it pierces enemies.
func _on_tile(_t: int) -> void:
	end_shot()

func _on_solid() -> void:
	end_shot()
