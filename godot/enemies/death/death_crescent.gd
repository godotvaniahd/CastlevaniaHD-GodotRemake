# Death's slam crescent (state 8, class 0x822b9d18, base effect 0x82234c70, update 0x82235fc8 -> 0x822360a8, draw 0x82235de0 -> 0x82235e68; read 2026-11-09,
# docs/enemies/death.md D5). Effect pool, layer 5, no box (rule 9: N/A). Life 0.18 s; k = age / 0.18: centre (x, y - 24) fixed, outer radius 58, outer colour 0x880000, inner
# colour 0x080000 -> 0x440000, inner ratio q 0.5 -> 0.99, alpha byte = int(255 x (1 + (s - 1) k)) & 0xff with s = +1 facing left / -1 facing right (exe arithmetic as read),
# angle a = a0 + age x s x 2.777778 x 2 pi, a0 = -45 degrees facing right / 225 degrees facing left. Drawn as a triangle strip ring: the outer circle (radius 58, outer colour)
# and an inner circle of radius 58 q centred at centre + (cos a, sin a) (1 - q) 58 (inner colour): a red crescent whose thick side is opposite a. INFERRED: 32 segments
# (0x822359a8 unread), blend mode 3 drawn as normal alpha.
class_name DeathCrescent extends Node2D

const LIFE := 0.18
const RADIUS := 58.0
const SEGMENTS := 32

var facing_right := true
var age := 0.0

static func make(at: Vector2, right: bool) -> DeathCrescent:
	var c := DeathCrescent.new()
	c.position = at + Vector2(0, -24)
	c.facing_right = right
	return c

func alpha_byte(k: float) -> int:
	var s := -1.0 if facing_right else 1.0
	return int(255.0 * (1.0 + (s - 1.0) * k)) & 0xff

func angle_now() -> float:
	var s := -1.0 if facing_right else 1.0
	var a0 := deg_to_rad(-45.0 if facing_right else 225.0)
	return fposmod(a0 + age * s * 2.777778 * TAU, TAU)

func _ready() -> void:
	z_index = DrawOrder.FRONT + 5   # layer 5, depth 25011
	queue_redraw()

func _physics_process(dt: float) -> void:
	age += minf(dt, Player.DT_MAX)
	if age >= LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k := clampf(age / LIFE, 0.0, 1.0)
	var al := float(alpha_byte(k)) / 255.0
	var q := lerpf(0.5, 0.99, k)
	var a := angle_now()
	var oc := Color8(0x88, 0, 0, int(al * 255.0))
	var ic0 := Color8(0x08, 0, 0)
	var ic1 := Color8(0x44, 0, 0)
	var ic := ic0.lerp(ic1, k)
	ic.a = al
	var ci := Vector2(cos(a), sin(a)) * (1.0 - q) * RADIUS
	for i in SEGMENTS:
		var t0 := TAU * float(i) / SEGMENTS
		var t1 := TAU * float(i + 1) / SEGMENTS
		var o0 := Vector2(cos(t0), sin(t0)) * RADIUS
		var o1 := Vector2(cos(t1), sin(t1)) * RADIUS
		var i0 := ci + Vector2(cos(t0), sin(t0)) * RADIUS * q
		var i1 := ci + Vector2(cos(t1), sin(t1)) * RADIUS * q
		draw_polygon(PackedVector2Array([o0, o1, i1, i0]), PackedColorArray([oc, oc, ic, ic]))
