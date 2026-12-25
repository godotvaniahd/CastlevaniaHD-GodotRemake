## Paper Airplane (row 9, global id 1560; ctor 0x8252dac8, update 0x8252df58, JONATHAN.md 4 "The other eleven objects"). 300 px/s along an
## angle a (vx = cos a forward, vy = -sin a): it rises a quarter turn at 2.5pi rad/s, loops on at 6.25pi rad/s to 2pi x 0.98333, then
## glides at that angle (300 forward, 31 down). The sprite turns with it. Level 1-4: frame 8 (`paperp`); 5-8: anim 1 or 2 at random; 9:
## anim 3. A tile (types without bits 0x10 / 0x20) stops it with a hop (vy -100), a solid object or an enemy stops it (no further hits);
## then it falls (588 to 300), spins pi rad/s and fades over 0.3 s. Gone after 5 s. One hit, then it drops.
class_name BelmontPaperAirplane extends BelmontShot

func _init() -> void:
	wall_fx = true
	tile_precheck = true   # ctor 0x8252dac8 sets shell +0x15e = 1 (SO-P6-2)

const SPAWN := Vector2(25, -10)
const SPEED := 300.0
const RISE := 2.5 * PI       ## 0x82900f18
const RISE_END := PI / 2.0   ## 0x8292d614
const LOOP_END := TAU * 0.983333   ## 0x8292d618
const LIFE := 5.0

enum { RISING, LOOPING, GLIDING, FALLING }
var state := RISING
var a := 0.0                 ## +0x17c
var fall_t := 0.0
var animated := false

func _start() -> void:
	if b < 4:
		set_frame("uy04", 8)
	else:
		set_anim("uy04", 3 if b == 8 else (2 if randi_range(-10, 9) >= 1 else 1))
		animated = true
	Player.attack_se(self, 0xb4, position)   # SE_PL_ATK_KNIFE
	_steer()

func _steer() -> void:
	vel = Vector2(cos(a) * SPEED * dir, -sin(a) * SPEED)
	rotation = -a * dir

func _update(dt: float) -> void:
	if animated:
		_anim_step(dt, true)
	if age > LIFE:
		remove()
		return
	match state:
		RISING:
			a += RISE * dt
			if a >= RISE_END:
				state = LOOPING
			_steer()
		LOOPING:
			a += RISE * 2.5 * dt
			if a >= LOOP_END:
				a = LOOP_END
				state = GLIDING
			_steer()
		FALLING:
			fall_t += dt
			harmful = false
			fall(dt)
			a += PI * dt * dir
			rotation = -a * dir
			fade(fall_t, 850.0)
			if fall_t > 0.3:
				remove()

func _drop(vy: float) -> void:
	if state == FALLING:
		return
	state = FALLING
	fall_t = 0.0
	vel = Vector2(0.0, vy)

## Slot +0x6c (0x8252e200).
func _on_tile(t: int) -> void:
	if (t & 0x30) == 0:
		_drop(-100.0)

## +0x90 (0x8252e260).
func _on_solid() -> void:
	harmful = false
	_drop(-100.0)

## +0x94 (0x8252e2b0).
func _on_enemy(_e: Node2D) -> void:
	harmful = false
	_drop(0.0)
