## Boomerang (row 6, global id 1557; ctor 0x82515e30, update 0x82516210, JONATHAN.md 4 "The other eleven objects"). Speed 400; an angle
## from 2pi/3 grows pi rad/s: vx = -cos(min(angle, 2pi)) x speed forward, vy = 0.4 x speed x sin(angle) (the first frame's state 0 uses
## twice that vy): it flies out slightly down, turns and comes back; past 2pi + pi/3 it speeds up 100 px/s^2 to 600 and flies on straight.
## Not caught by the thrower; gone after 5 s. A tile (types without bits 0x10 / 0x20) or a solid object bounces it: 80 against its
## motion, vy x -0.7, sound 0x32, no hit, falls, fades over 0.2 s. Spins 6 pi rad/s; sound 0x18 every 0.2 s. Pierces.
## The trail is drawn (BO-T1 ribbon, boomerang.md).
class_name BelmontBoomerang extends BelmontShot

func _init() -> void:
	wall_fx = true
	tile_precheck = true   # ctor 0x82515e30 sets shell +0x15e = 1 (SO-P6-2)

const SPAWN := Vector2(12, -12)
const START := TAU / 3.0     ## 0x821dfdec
const TURN := PI             ## 0x829008c4
const SPEED := 400.0
const MAX_SPEED := 600.0
const LIFE := 5.0            ## 0x824f5258
const SPIN := 3.0 * TAU      ## 0x8292c880

enum { FIRST, ARC, SPEEDUP, FALLING, CRUISE }
var state := FIRST
var a := START               ## +0x188
var speed := SPEED           ## +0x190
var sound_t := 0.0
var fall_t := 0.0

func _start() -> void:
	set_frame("uy02", 1 if b == 8 else 0)
	rotation = -PI / 4.0   # BO-S1: the blade starts turned 45 deg (sprite angle +0x184 = pi/4 - accumulator, counter-clockwise: Godot = -angle)
	vel = Vector2(-cos(START) * SPEED * dir, sin(START) * SPEED * 2.0 / 7.0)   # init 0x82516090: (200, 98.97); cos of the double 0x821dfdf0 = 2 pi / 3

func _steer(k: float) -> void:
	vel = Vector2(-cos(minf(a, TAU)) * speed * dir, sin(a) * k * speed * 0.2)

func _update(dt: float) -> void:
	if age > LIFE:
		remove()
		return
	_feed_ribbon()
	var k := 2.0
	if state == FIRST or state == ARC:
		a += TURN * dt
	if state < FALLING:
		sound_t += dt
		if sound_t > 0.2:
			sound_t = 0.0
			Player.attack_se(self, 0x18, position)   # SE_SW_BOOMERANG
	match state:
		FIRST:
			if speed * cos(a) < 0.0:
				state = ARC
			else:
				k = 1.0
		ARC:
			if a - TAU > PI / 3.0:
				state = SPEEDUP
		SPEEDUP:
			speed = minf(speed + 100.0 * dt, MAX_SPEED)
			if speed >= MAX_SPEED:
				state = CRUISE
		FALLING:
			fall_t += dt
			fall(dt)
			fade(fall_t, 1275.0)
			if ribbon != null and is_instance_valid(ribbon):   # falling: the new colours fade with 255 - 1275 t
				var c := Color8(0x44, 0x88, 0xcc, clampi(int(255.0 - 1275.0 * fall_t), 0, 255))
				ribbon.c0 = c
				ribbon.c2 = c
			if fall_t > 0.2:
				remove()
			return
	rotation += SPIN * dt * float(dir) * spin_sign
	_steer(k)

## Slot +0x6c (0x82516928): tiles without bit 0x10 / 0x20 bounce it.
func _on_tile(t: int) -> void:
	if (t & 0x30) == 0:
		_on_solid()

## +0x90 (0x825169b0).
func _on_solid() -> void:
	if state == FALLING:
		return
	spin_sign = -1.0   # BO-S1: b = -1 after a bounce
	vel = Vector2(-80.0 if vel.x > 0.0 else 80.0, vel.y * -0.7)
	state = FALLING
	harmful = false
	Player.attack_se(self, 0x32, position)

var spin_sign := 1.0
var ribbon: EdgeRibbon = null

## BO-T1: the blade-swept ribbon (class 0x82234d08): made on the first update, fed with position +- (cos t, sin t) x 10 x k (t = sprite angle, k = 1.5 at level 9).
func _feed_ribbon() -> void:
	if ribbon == null:
		ribbon = AttackFx.tag(EdgeRibbon.make(get_parent(), 0.9, [0x4488cc88, 0x2266aa00, 0x4488cc88, 0x2266aa00], 0.1, 0.3)) as EdgeRibbon
	elif not is_instance_valid(ribbon) or ribbon.is_queued_for_deletion():
		return
	var e := Vector2(cos(-rotation), sin(-rotation)) * 10.0 * (1.5 if b == 8 else 1.0)
	ribbon.add(position + e, position - e)
