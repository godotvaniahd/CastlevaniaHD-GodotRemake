## Shell casing ejected by a gun shot (firearm.md "Shell casing"; ctor 0x8258d250, init 0x8258d4a0, start 0x8258d4f8, update 0x8258d628, tile 0x8258d9c8; category -1: no hit).
## Sprite p_com00 element 0x20d (525), flipped for dir < 0; v = (dir x rand(-37, -27), rand(-152, -104)); gravity 600; rotation += dir x 15 rad per frame (unit CONFIRMED radians
## ); the first floor contact flips vy x -0.6, plays SE 110 and starts the fade (alpha = 1 - min(1, 1.25 t), 0.8 s, then removed); 10 s cap without a contact.
## CONFIRMED: the bounce does not damp vx (vy only).
class_name WeaponShellCase extends Node2D

const FRAME := 525               # 0x20d
const GRAVITY := 600.0
const SPIN_RAD := 15.0
const BOUNCE := -0.6
const FADE := 0.8
const MAX_LIFE := 10.0           # 0x82103b00
const SE_BOUNCE := 110           # 0x6e

var dir := 1
var vel := Vector2.ZERO
var age := 0.0
var fading := false
var fade_t := 0.0
var dead := false
var is_solid: Callable = Callable()
var spr: Sprite2D = null
var bounces := 0

func setup(p_dir: int, at: Vector2) -> void:
	dir = -1 if p_dir < 0 else 1
	position = at
	vel = Vector2(float(dir) * randf_range(-37.0, -27.0), randf_range(-152.0, -104.0))
	z_index = DrawOrder.EFFECT
	spr = AlucardCastObject.com00_sprite(FRAME, dir)
	if spr != null:
		add_child(spr)

func step(dt: float) -> void:
	if dead:
		return
	age += dt
	if age > MAX_LIFE and not fading:
		_free()
		return
	position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	vel.y += GRAVITY * dt
	rotation -= SPIN_RAD * float(dir) * dt * 60.0   # exe sprite angle += dir x 15 rad per update; Godot rotation = -angle
	if not fading and vel.y > 0.0 and is_solid.is_valid() and is_solid.call(position):
		vel.y *= BOUNCE
		fading = true
		bounces += 1
		SePlayer.play(SE_BOUNCE, position)
	if fading:
		fade_t += dt
		modulate.a = 255.0 * (1.0 - minf(1.0, 1.25 * fade_t)) / 255.0
		if fade_t >= FADE:
			_free()

func _free() -> void:
	dead = true
	queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
