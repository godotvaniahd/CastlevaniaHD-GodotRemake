## Weapon art row 8, Agni's Flame ring (docs/attacks/art/weapon-art-alucard.md row 8, flame ctor 0x825543e0, update 0x82554ad8, boxes 0x82554f00): six p_ub11 anim 1 flames on a
## circle around cast + (5 f, -26): for 0.5 s the radius closes from 48 to 6 px (r = 48 (1 - k) + 6 k, k = clamp(2 t, 0, 1), t before the step) while each flame's angle a runs at
## 2.0944 rad/s. Flame i sits at (cos a s, sin a) r (0x822d2870 is a sine), s = -1 facing left; it is mirrored facing right and turned by p s, p = a - pi/4 (1 - k): the head points
## inwards. Box 16 x 16 at the head = flame - 8 (cos p s, sin p). Behind the flames a disc of radius 48 (0x82234c70): rim 0xff4400 clear, centre 0xffdd00 with alpha 221 k, then
## 255 (1 - 4 t) for 0.25 s. SE 0x36.
class_name AgniFlameArt extends AlucardCastObject

const PHASE0 := 0.5
const PHASE1 := 0.25
const TURN := 2.0944

var angles: Array = []
var radius := 48.0
var parts: Array = []
var phase := 0
var phase_t := 0.0
var turn := 0.0            # pi/4 (1 - k)
var glow_alpha := 0.0      # centre of the disc, 0..255
var _glow := Node2D.new()

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -26.0))
	for i in 6:
		angles.append(float(i) * TAU / 6.0)

func _ready() -> void:
	Player.attack_se(self, 0x36, position)
	z_index = DrawOrder.layer_depth(5, 25000.001)   # AL-P5-2: layer 5 depth 25000.001 (0x8292e448) = DrawOrder.FRONT
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	for i in 6:
		var pt := WeaponArtPart.new()
		pt.blend = OpdLoader.BLEND_ADD   # additive, row 0 (0x82554860)
		pt.play(self, WeaponArtPart.UB, "ub11", 1, -dir, true)
		if pt.pivot != null:
			pt.pivot.z_index = 0
		parts.append(pt)
	_ring(0.0)
	_place()

func _ring(t: float) -> void:
	var k := clampf(2.0 * t, 0.0, 1.0)
	radius = 48.0 * (1.0 - k) + 6.0 * k
	turn = PI / 4.0 * (1.0 - k)
	glow_alpha = 221.0 * k

func _offset(i: int) -> Vector2:
	var a: float = angles[i]
	return Vector2(cos(a) * dir, sin(a)) * radius

## From the flame's point to its head.
func _head(i: int) -> Vector2:
	var p: float = angles[i] - turn
	return Vector2(cos(p) * dir, sin(p)) * -8.0

func _place() -> void:
	for i in parts.size():
		var pt: WeaponArtPart = parts[i]
		if pt.pivot != null:
			pt.pivot.position = _offset(i)
			pt.pivot.rotation = (angles[i] - turn) * dir
			pt.pivot.visible = phase == 0
	_glow.queue_redraw()

const GLOW_R := 48.0
const GLOW_SEGMENTS := 32
func _draw_glow() -> void:
	var centre := Color(1.0, 0xdd / 255.0, 0.0, clampf(glow_alpha, 0.0, 255.0) / 255.0)
	var rim := Color(1.0, 0x44 / 255.0, 0.0, 0.0)
	var cols := PackedColorArray([centre, rim, rim])
	for i in GLOW_SEGMENTS:
		var a0 := TAU * i / GLOW_SEGMENTS
		var a1 := TAU * (i + 1) / GLOW_SEGMENTS
		_glow.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(a0) * GLOW_R, Vector2.from_angle(a1) * GLOW_R]), cols)

func _update(dt: float) -> void:
	_follow()
	if phase == 0:
		_ring(age - dt)
		for i in angles.size():
			angles[i] += TURN * dt
		for pt in parts:
			pt.advance(dt)
		if age >= PHASE0:
			phase = 1
			phase_t = 0.0
	else:
		glow_alpha = 255.0 * (1.0 - clampf(4.0 * phase_t, 0.0, 1.0))
		phase_t += dt
		if phase_t >= PHASE1:
			finish()
			return
	_place()

func hit_rects() -> Array:
	if dead or phase != 0:
		return []
	var out := []
	for i in 6:
		out.append(Rect2(position + _offset(i) + _head(i) - Vector2(8, 8), Vector2(16, 16)))
	return out

func finish() -> void:
	for pt in parts:
		pt.free_part()
	super.finish()
