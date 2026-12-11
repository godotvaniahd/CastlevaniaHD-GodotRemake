# Witch broom sparkle (class vtable 0x821e3950, ctor 0x822e9a10, 0xb4 B; update +0x0c 0x822e9c68, destructor 0x822e9c00). The witch's
# Think 0x822e8900 makes one every 0.1 s while her anim is not 2 (turn) or 3 (death), at part 0 + (-dir x (16 + frand(0, 8)),
# frand(-4, 8) - 12), i.e. behind her. Ctor: majo OPD frame 3 + rand(0, 1) (the exe's rand excludes the top: always 3), life frand(0.2, 0.6),
# speed frand(5, 10) along the witch's velocity direction (normalize(+0x80); zero while she hovers), deceleration speed x 0.2 per s.
# Update: age += dt, gone past the life; speed -= decel dt, pos += dir x speed dt; frames 3 / 4 swap every 0.08 s. Layer 5 (vt+0xb0(5)),
# in front of the players. No boxes. Frees itself.
class_name EnemyWitchSparkle extends Node2D

const DIR := "res://assets/enemies/majo"
const SWAP := 0.08             # 0x821c5f20

static var _tex: Array = []    # [{tex, off}] for frames 3 and 4
static var _mat: ShaderMaterial = null

var dir := Vector2.ZERO        # +0x44 (unit)
var speed := 0.0               # +0x50
var decel := 0.0               # +0x4c
var life := 0.0                # +0x58
var age := 0.0                 # +0x54
var swap_t := 0.0              # +0x60
var flip := 0                  # +0x68: 0 -> frame 3, 1 -> frame 4
var spr: Sprite2D = null

static func make(at: Vector2, witch_vel: Vector2, rng: RandomNumberGenerator) -> EnemyWitchSparkle:
	var s := EnemyWitchSparkle.new()
	s.position = at
	s.life = rng.randf_range(0.2, 0.6)
	s.speed = rng.randf_range(5.0, 10.0)
	s.decel = s.speed * 0.2
	s.dir = witch_vel.normalized()
	s.z_index = DrawOrder.FRONT
	return s

func _ready() -> void:
	if _tex.is_empty() and FileAccess.file_exists(DIR + "/object.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
		for i in [3, 4]:
			var f = data.frames[i]
			_tex.append({"tex": load(DIR + "/" + f.png), "off": Vector2(f.ox, f.oy)})
		_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)   # PS3-majo-1: part vt+0xb8(1) = sprite +0x8c = additive (sparkle update 0x822e9c68)
	spr = Sprite2D.new()
	spr.centered = false
	spr.material = _mat
	add_child(spr)
	_show()

func _show() -> void:
	if _tex.is_empty():
		return
	spr.texture = _tex[flip].tex
	spr.offset = _tex[flip].off

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	age += dt
	if age > life:
		queue_free()
		return
	speed -= decel * dt
	position += dir * speed * dt
	swap_t += dt
	if swap_t > SWAP:
		swap_t = 0.0
		flip ^= 1
		_show()
