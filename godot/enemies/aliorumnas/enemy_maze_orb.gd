# Aliorumnas melee object (class 0x824ea928, vtable 0x821eca30, name "maze"), docs/enemies/maze.md "Attack object". CONFIRMED from the exe
# (decompile + listing 2026-11-09):
# - Load 0x824eaa58: anim parts +0xd8 = anim 7 (the orb, frames 44..59) and anim 8 twice (streaks, frames 60..71); 16 frame parts +0xc8
#   (frames 0x2c..0x3b) made and hidden (never shown).
# - Update 0x824eac98 state 1: part 1 flip 0 (dir >= 0) / 2, part 2 flip 2 / 0 and turned by pi (0x82103530), dir = sign of the velocity x
#   (the maze gives velocity 0: dir +1); part 0 alpha 0xcc for 0.5 s (0x82103838), then 255 - n with n += 8 per frame; ends at 10 s
#   (0x82103b00) or n > 254; then vt+0x90 (0x824eb1b8) for parts 1 and 2: alpha 204 - f (0x821c2098), f += 8 per frame (0x821c0328).
# - Hit region 0x824eb2a8: square +-10 (0x821f89d0) while part 0's alpha >= 127.5 (0x821ec750) and +0x2d0, power +0x110 = owner ATK, flags 0x40000001.
# - vt+0x6c 0x824eb188 (an event other than type 1 / 8) and vt+0x84 0x824eb280: state 2, velocity 0, box off. State 2: part 0 alpha 204 - n
#   with n += 400 dt (0x821eb7e0), parts 1 / 2 alpha 204 - f with f += 800 dt (0x821d64c4), a spark 0x824eb540 every 0.05 s (0x821bfa40);
#   removed once part 0's alpha is below 1. Godot raises state 2 from on_player_hit (which event type the exe sends there: INFERRED).
class_name EnemyMazeOrb extends EnemyProjectile
const DIR := "res://assets/enemies/maze"
const HOLD := 0.5
const FADE_STEP := 8.0
const HALF := 10.0
const HIT_ALPHA := 127.5
const LIFE := 10.0
const STREAK_A0 := 204.0
const STREAK_STEP := 8.0
const BURST_FADE := 400.0
const BURST_STREAK_FADE := 800.0
const SPARK_EVERY := 0.05

var flags := 0x40000002
var t := 0.0
var n := 0.0                 # +0x2c8
var alpha := 204.0           # part 0
var streak_f := 0.0          # slot +0x178 (both streak slots run at the same rate)
var dir := 1.0               # +0x2c0
# vel: +0x44 (the maze sets 0)
var state := 1               # +0x2a4
var spark_t := 0.0           # +0x2ac in state 2
var sparks := 0              # tests
var spr: AnimatedSprite2D = null
# is_solid: StageHit.point
var streaks: Array = []
var _sf: SpriteFrames
var _mat: ShaderMaterial

func _ready() -> void:
	_sf = OpdLoader.load_object(DIR)
	_mat = OpdLoader.make_material(DIR)
	spr = _part(7)
	for i in 2:
		streaks.append(_part(8))
	z_index = DrawOrder.FRONT - 1   # 0x824eabb0: layer 5, base depth 24934 (just behind the layer-5 enemies)
	_place()

func _part(anim: int) -> AnimatedSprite2D:
	var s := StepSprite.new()
	s.sprite_frames = _sf
	s.material = _mat
	s.centered = false
	add_child(s)
	_sf.set_animation_loop("a%03d" % anim, true)
	s.play("a%03d" % anim)
	s.frame_changed.connect(_place)
	return s

# Parts at the object point by their OPD offsets (frames 44..59 pivot (24, 24); 60..71 pivot (0, 0)); part 1 flipped when dir < 0, part 2
# flipped when dir >= 0 and turned by pi.
func _place() -> void:
	if spr == null:
		return
	var meta: Dictionary = _sf.get_meta("offsets")
	var o: Vector2 = meta[spr.animation][spr.frame]
	var f0 = _sf.get_meta("frames")[44]
	spr.position = o - Vector2(f0.px, f0.py)
	for i in streaks.size():
		var s: AnimatedSprite2D = streaks[i]
		var so: Vector2 = meta[s.animation][s.frame]
		var w := s.sprite_frames.get_frame_texture(s.animation, s.frame).get_width()
		var mirror := (dir < 0.0) if i == 0 else (dir >= 0.0)
		s.flip_h = mirror
		s.position = Vector2(SpriteFlip.mirror_x(so.x, w, mirror, 0.0), so.y)
		if i == 1:   # turned about the object point
			s.position = s.position.rotated(PI)
			s.rotation = PI

func hit_rects() -> Array:
	if dead or state != 1 or alpha < HIT_ALPHA:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func on_player_hit() -> void:   # vt+0x6c 0x824eb188 (a tile, not the types 1 and 8) / vt+0x84 -> state 2
	if state == 1:
		state = 2
		vel = Vector2.ZERO
		spark_t = 0.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	var f := dt * 60.0
	if state == 1:
		dir = -1.0 if vel.x < 0.0 else 1.0
		if t <= HOLD:
			alpha = 204.0
		else:
			n += FADE_STEP * f
			alpha = 255.0 - n
		if t > LIFE or n > 254.0:
			_end()
			return
		t += dt
		for s in streaks:   # vt+0x90 x 2
			(s as CanvasItem).modulate.a = clampf(STREAK_A0 - streak_f, 0.0, 255.0) / 255.0
		streak_f += STREAK_STEP * f
	else:
		alpha = STREAK_A0 - n
		if int(alpha) < 1:
			_end()
			return
		var sa := clampf(STREAK_A0 - streak_f, 0.0, 255.0)
		for s in streaks:
			(s as CanvasItem).modulate.a = sa / 255.0
		streak_f += BURST_STREAK_FADE * dt
		n += BURST_FADE * dt
		if spark_t >= SPARK_EVERY:
			spark_t -= SPARK_EVERY
			_spark()
		spark_t += dt
	spr.modulate.a = clampf(alpha, 0.0, 255.0) / 255.0
	position += vel * dt
	if ShotTileHit.touch(is_solid, position + vel.normalized() * 15.0, false) != 0:   # probe +0x34 = unit(v) x 15 (0x824eb050)
		on_player_hit()
	_place()

func _end() -> void:
	dead = true
	queue_free()

# Spark 0x824eb540 (init 0x824eb680, update 0x824eb7f0): frame 0x2d + 2 rand(0, 7) (45..57), layer 5, direction (sin a, cos a) with
# a = frand(0, 2 pi), speed rand(1500, 2000) x 0.1 px/s slowed by rand(1500, 2000) x 0.1 px/s^2 (not below 0), alpha 255 - rand(3000, 5000)
# x 0.1 x age (removed at 0); the frame shows its pair base - 1 when (age x 60) % 8 != 0 and % 4 == 0. A random angle is stored at +0x80,
# but neither the update nor the draw reads it: the spark is not turned (2026-12-27).
func _spark() -> void:
	var p := get_parent()
	if p == null:
		return
	var s := MazeOrbSpark.new()
	s.setup(_sf, _mat, position)
	p.add_child(s)
	sparks += 1

class MazeOrbSpark extends Node2D:
	var spr := Sprite2D.new()
	var base := 45
	var v_dir := Vector2.ZERO
	var speed := 0.0
	var decel := 0.0
	var fade := 0.0
	var age := 0.0
	var _sf: SpriteFrames
	var rng := RandomNumberGenerator.new()

	func setup(sf: SpriteFrames, mat: Material, at: Vector2) -> void:
		rng.randomize()
		_sf = sf
		position = at
		z_index = DrawOrder.FRONT   # made on layer 3 (0x824eb540), its on-load slot sets layer 5 (0x824eb680)
		base = 0x2d + rng.randi_range(0, 6) * 2
		var a := rng.randf_range(0.0, TAU)
		v_dir = Vector2(sin(a), cos(a))
		speed = rng.randi_range(1500, 1999) * 0.1
		decel = rng.randi_range(1500, 1999) * 0.1
		fade = rng.randi_range(3000, 4999) * 0.1
		spr.material = mat
		spr.centered = false
		add_child(spr)
		_show(base)

	func _show(fr: int) -> void:
		var f = _sf.get_meta("frames")[fr]
		spr.texture = OpdLoader.held("res://assets/enemies/maze/" + f.png) as Texture2D
		spr.offset = Vector2(f.ox - f.px, f.oy - f.py)

	func _physics_process(dt: float) -> void:
		var k := int(age * 60.0)
		if k % 8 == 0:
			_show(base)
		elif k % 4 == 0:
			_show(base - 1)
		speed = maxf(speed - decel * dt, 0.0)
		position += v_dir * speed * dt
		age += dt
		var a := 255.0 - fade * age
		if a <= 0.0:
			queue_free()
			return
		modulate.a = a / 255.0

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824eb280): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
