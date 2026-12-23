# Summon Spirit's comet trail: the spark emitter 0x825490d8 (vtable 0x821f0394) the spirit creates in 0x82547dd8 (roadmap M2/06, CHARACTERS.md "Alucard spells").
# CONFIRMED (default.xex title update, listings of 0x82547dd8 / 0x825492c8 / 0x82549638 / 0x825499d0 with the vmx128 overlay):
# - Every update of the spirit (0x82547dd8, once per tick, not per dt) emits 2 particles (0x825492c8) while the spirit lives:
#   centre = spirit pos + (rand[-6, 6], rand[-6, 6]); d = normalize(spirit velocity); particle velocity v = (-a * d.x, -b * d.y), a = rand[2, 4], b = rand[-4, 4];
#   start = centre - (v.x * rand[0.1, 0.3], v.y * rand[0.1, 0.3]); angle = signed angle of the spirit velocity to (1, 0) (0x825c0d50); life rand[0.6, 0.8] s; size 1.5.
# - Update (0x82549638): life -= dt; size -= 1.5 * dt (floor 0.5); while life > 0: pos -= v * dt (so a drift of 2..4 px/s: the trail is the spirit's own flight); else removed.
# - Draw (0x825499d0): one textured quad per particle, half-extent (10 * size, 6 * size) rotated by the angle, texture data/opd/common/spirit0.dds (32 x 32 cloud),
#   vertex colour white, alpha byte = trunc(life * 255) (0.8 -> 204 at birth, linear to 0), render layer 5 (FRONT).
# CONFIRMED 2026-11-27 (docs/attacks/spell/summon-spirit.md "Trail quad and ripple tint"): UV order (v = 0 on the lower screen edge: texture flipped vertically, SP-T1),
# angle sign (atan2(-v.y, v.x) in y-up = Godot's vel.angle() in y-down) and depth 25000 (FRONT).
# INFERRED / GAP: blend flags (`+0x198 |= 0x1c0`, state 0x82931b60 is a runtime global): additive, chosen because plain alpha stays grey while V's Xenia capture
# is saturated white (tests/tools/spirit_render.gd). The ribbon 0x82548090 the spirit also creates is not drawn (CHARACTERS.md).
class_name AlucardSpiritTrail extends Node2D
const TEXTURE := "res://assets/fx/common/spirit0.png"
const PER_TICK := 2
const SPREAD := 6.0
const LIFE_MIN := 0.6
const LIFE_MAX := 0.8
const SIZE_START := 1.5
const SIZE_RATE := 1.5
const SIZE_MIN := 0.5
const HALF := Vector2(10.0, 6.0)

class Spark:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var angle := 0.0
	var life := 0.0
	var size := SIZE_START

const NET_SKIP := ["spirit"]   # online replica (NetVisuals): not read by _draw
var spirit: Node2D = null   # AlucardSpirit; emits while it lives
var sparks: Array[Spark] = []
var tex: Texture2D = null

func _ready() -> void:
	z_index = DrawOrder.FRONT
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	if ResourceLoader.exists(TEXTURE):
		tex = load(TEXTURE)

func emit(at: Vector2, vel: Vector2) -> void:
	var d := vel.normalized() if vel.length() > 0.0 else Vector2.ZERO
	var ang := vel.angle() if vel.length() > 0.0 else 0.0
	for i in PER_TICK:
		var s := Spark.new()
		var centre := at + Vector2(randf_range(-SPREAD, SPREAD), randf_range(-SPREAD, SPREAD))
		s.vel = Vector2(-randf_range(2.0, 4.0) * d.x, -randf_range(-4.0, 4.0) * d.y)
		s.pos = centre - Vector2(s.vel.x * randf_range(0.1, 0.3), s.vel.y * randf_range(0.1, 0.3))
		s.angle = ang
		s.life = randf_range(LIFE_MIN, LIFE_MAX)
		sparks.append(s)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	for s in sparks:
		s.life -= dt
		s.size = maxf(s.size - SIZE_RATE * dt, SIZE_MIN)
		if s.life > 0.0:
			s.pos -= s.vel * dt
	sparks = sparks.filter(func(s: Spark) -> bool: return s.life > 0.0)
	var live: bool = is_instance_valid(spirit) and not spirit.dead
	if live:
		emit(spirit.position, spirit.vel)
	elif sparks.is_empty():
		queue_free()
	queue_redraw()

func _draw() -> void:
	for s in sparks:
		var c := Color(1, 1, 1, floorf(s.life * 255.0) / 255.0)
		draw_set_transform(s.pos, s.angle, Vector2.ONE)
		var r := Rect2(-HALF * s.size, HALF * 2.0 * s.size)
		if tex != null:
			draw_texture_rect(tex, Rect2(r.position.x, -r.position.y, r.size.x, -r.size.y), false, c)   # SP-T1: v = 0 on the lower edge
		else:
			draw_rect(r, c)
