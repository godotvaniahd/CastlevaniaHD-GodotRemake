# Harpy death feather (docs/enemies/harpy.md "Death feathers"): effect class 0x822d64a0, vtable 0x821e3190, base effect 0x822334a8.
# The game loads `data/opd/skill/harpy/p_harpy.opd` (a file the game data lacks) and sets +0x60 = 0x19 (frame 25); Godot draws the
# enemy OPD's frame 25 (a 24 x 8 feather; the registry resolves the missing file to the enemy OPD, harpy.md, CONFIRMED). Start (vt+0x40 0x822d6588): angle frand(-pi, pi) wrapped, speed
# rand(30, 60) x 0.1 (rotation rate, decaying), drift direction = the argument, phase frand(2500, 3000) x 0.1 (drift magnitude,
# decaying), sway frand(20, 80) x period rand(5, 10) x 0.1 (constant y drift), damping rand(93, 98) x 0.01, fade start frand(0, 5)
# x 0.1 and fade end +0.5. Update (vt+0xc 0x822d6800): layer 5, angle += speed dt, speed x (damping + 0.01) and phase x damping per
# 60 Hz frame, position += direction x phase dt (+ sway y), alpha 1 -> 0 after the fade start, removed after the fade end. Frees
# itself (added to the effect list, outlives the enemy).
class_name EnemyHarpyFeather extends Node2D

const DIR := "res://assets/enemies/harpy"
const FRAME := 25
const LAYER := 50                # layer 5 (DrawOrder.EFFECT)

var direction := Vector2.RIGHT   # argument direction (the ctor param, +0x7c / +0x80)
var start := Vector2.ZERO        # spawn point
var angle := 0.0                 # +0x88
var speed := 0.0                 # +0x64 rotation rate rad/s
var phase := 0.0                 # +0x84 drift magnitude px/s
var sway := 0.0                  # +0x90 x period: constant y drift px/s
var damping := 0.95              # +0xb8
var fade_start := 0.0            # +0x98
var fade_end := 0.5              # +0xc4
var _age := 0.0
var _fade := 0.0
var spr := Sprite2D.new()

static func make(at: Vector2, dir: Vector2, rng: RandomNumberGenerator) -> EnemyHarpyFeather:
	var f := EnemyHarpyFeather.new()
	f.position = at
	f.start = at
	f.direction = dir.normalized() if dir.length() > 0.0 else Vector2.RIGHT
	f.angle = wrapf(rng.randf_range(-PI, PI), -PI, PI)
	f.speed = rng.randf_range(30.0, 60.0) * 0.1
	f.phase = rng.randf_range(2500.0, 3000.0) * 0.1
	f.sway = rng.randf_range(20.0, 80.0) * rng.randf_range(5.0, 10.0) * 0.1
	f.damping = rng.randf_range(93.0, 98.0) * 0.01
	f.fade_start = rng.randf_range(0.0, 5.0) * 0.1
	f.fade_end = f.fade_start + 0.5
	return f

func _ready() -> void:
	var data = JsonCache.read(DIR + "/object.json") if FileAccess.file_exists(DIR + "/object.json") else null
	if data != null and FRAME < data.frames.size():
		var f = data.frames[FRAME]
		spr.texture = OpdLoader.held(DIR + "/" + f.png)
		spr.material = OpdLoader.make_material(DIR)
		spr.centered = false
		spr.offset = Vector2(-(float(f.ox) + float(f.w)), f.oy)   # frame 25 is centered on its (0, 0) pivot
		spr.flip_h = true   # update 0x822d6800: +0x5a = 2, always mirrored
	add_child(spr)
	z_index = LAYER
	rotation = angle

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	var frames := dt * 60.0   # the exe decays per 60 Hz frame
	_age += dt
	angle += speed * dt
	speed *= pow(damping + 0.01, frames)
	phase *= pow(damping, frames)
	position += direction * (phase * dt) + Vector2(0.0, sway * dt)
	rotation = angle
	if _age > fade_start:
		_fade += dt
		modulate.a = clampf(1.0 - _fade / fade_end, 0.0, 1.0)
		if _fade >= fade_end:
			queue_free()
