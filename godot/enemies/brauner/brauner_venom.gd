# Venom droplet of Brauner's poison shot (PS3 `ShotBrauPoi_Venom`; Xenon class vtable 0x821eaa08, ctor 0x824a7510, Load 0x824a7678, Init 0x824a76e0, update 0x824a77f0,
# OnHitObject vt+0x6c 0x824a3598; spawned by the shot's vt+0x64 0x824a5920 through 0x824a6f68; PS3-brau-2). CONFIRMED.
# Box flag +0xb0 = 0x40000002 (attack only: derived by the base ctor 0x82481d60 from the owner's type word, no bit 3: NOT breakable, rule 9: no), power = the poison
# shot's ATK x 1.0. Sprite doku (p_doku.opd) anims 3 (spawn), 1 (fall loop), 2 (the splat); the frame boxes are the hit regions (anim 1 frames 10..13: 8 x 8).
# State 0: rotation = rand(0, pi), anim 3, speed rand(0, 60) along the heading -> 1. State 1: anim 3 -> 1 when it has ended; rotation -= 0.01 per frame (+= while vx < 0);
# vy += 9.8 per frame; a tile probe 5 px along the unit velocity: on a hit it snaps to the surface, velocity 0, state 3. State 3: anim 2 once, removed when it ended.
# Any contact with a player (OnHitObject) -> state 3. Gap (~99 %): the exe picks the splat rotation by its three tile probes (0x823c2720 / 0x823c2468 / 0x823c2d80, rotations
# 3 pi / 2, pi / 2, 0); here a floor hit (solid just below) = 0, a wall hit = 3 pi / 2 when vx < 0 else pi / 2. The 8 s guard is not in the exe (stages with no solid in reach).
class_name BraunerVenom extends Node2D

const DIR := "res://assets/enemies/doku"
const GRAVITY := 9.8        # 0x821f9240, per 60 Hz update
const TURN := 0.01          # 0x821c8af0, per update
const PROBE := 5.0          # 0x821f8a10
const GUARD := 8.0

var heading := Vector2.DOWN
var atk := 0.0
var flags := 0x40000002
var is_solid: Callable = Callable()
var harmful := true
var dead := false
var vel := Vector2.ZERO
var state := 0
var t := 0.0
var _part: BraunerShot.Part = null

func _ready() -> void:
	z_index = DrawOrder.WEAPON
	_part = BraunerShot.Part.new()
	_part.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")))
	add_child(_part)
	_part.visible = true

func hit_rects() -> Array:   # the shown frame's boxes (base registrar), not turned with the part angle
	if dead or not harmful or _part == null or _part.cur < 0:
		return []
	var out := []
	for b in _part.data.frames[_part.cur].get("boxes", []):
		out.append(Rect2(position + Vector2(float(b.x), float(b.y)), Vector2(float(b.w), float(b.h))))
	return out

func on_player_hit() -> void:   # OnHitObject 0x824a3598: any contact -> the splat
	if state != 3:
		_splat()

func _splat() -> void:
	state = 3
	vel = Vector2.ZERO
	_part.set_anim(2, false)

func _physics_process(dt: float) -> void:
	t += dt
	var f := dt * 60.0
	match state:
		0:
			_part.rotation = randf_range(0.0, PI)
			_part.set_anim(3, false)
			vel = heading * randf_range(0.0, 60.0)
			state = 1
		1:
			_part.tick()
			if _part.anim == 3 and _part.done:
				_part.set_anim(1, true)
			_part.rotation -= (-TURN if vel.x >= 0.0 else TURN) * f   # exe angle, counter-clockwise
			vel.y += GRAVITY * f
			_move(dt)
		3:
			_part.tick()
			if _part.done:
				_remove()
	if t >= GUARD:
		_remove()

func _move(dt: float) -> void:
	var u := vel.normalized()
	if is_solid.is_valid() and is_solid.call(position + u * PROBE):
		var p := position
		for i in int(PROBE):
			if is_solid.call(p + u):
				break
			p += u
		position = p
		_part.rotation = -_splat_rotation(vel.x)   # exe angle, counter-clockwise: the foot of the splat lies on the wall
		_splat()
		return
	position += vel * dt

func _splat_rotation(vx: float) -> float:
	if is_solid.call(position + Vector2(0.0, 2.0)):
		return 0.0
	return 3.0 * PI / 2.0 if vx < 0.0 else PI / 2.0

func _remove() -> void:
	dead = true
	queue_free()
