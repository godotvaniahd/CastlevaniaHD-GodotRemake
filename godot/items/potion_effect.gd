# The effect of a used High Potion, Potion or Super Potion (0x824490c8 -> object 0x82509b08 -> effect 0x822383e8, update 0x82238780, draw 0x822389f0; docs/USE_ITEM_EFFECTS.md
# "What a used item shows"). Two pictures at the point where the player stood: the spiral potion_effect00 (128 px) and the ring potion_effect01 (256 px), for 1 s.
# t = age: spiral alpha 1275 t up to 0.2 s, then 318.75 (0.8 - (t - 0.2)); ring alpha 850 t up to 0.3 s, then 510 (0.5 - (t - 0.3)), 0 from 0.8 s. Per update: both scales - 0.005,
# the ring turns 0.02 rad, the spiral 0.1 rad and 0.0004 more each time, clockwise. Normal alpha blend (0x10706), layer 5.
class_name PotionEffect extends Node2D

const DIR := "res://assets/fx/common/potion_effect0"
const LIFE := 1.0
const LOCALS := [0, 1, 0x22]   # High Potion, Potion, Super Potion (0x824490c8)

var t := 0.0
var spin := 0.1       # +0x80
var spiral: Sprite2D = null
var ring: Sprite2D = null

static func spawn(parent: Node, at: Vector2) -> PotionEffect:
	if parent == null or not ResourceLoader.exists(DIR + "0.png"):
		return null
	var e := PotionEffect.new()
	e.position = at
	e.z_index = DrawOrder.FRONT
	e.spiral = e._picture("0.png")
	e.ring = e._picture("1.png")
	parent.add_child(e)
	return e

func _picture(file: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(DIR + file)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.modulate.a = 0.0
	add_child(s)
	return s

static func spiral_alpha(age: float) -> float:
	return clampf((age * 1275.0 if age < 0.2 else (0.8 - (age - 0.2)) * 318.75) / 255.0, 0.0, 1.0)

static func ring_alpha(age: float) -> float:
	return clampf((age * 850.0 if age < 0.3 else (0.5 - (age - 0.3)) * 510.0) / 255.0, 0.0, 1.0)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	t += dt
	if t >= LIFE - 0.0001:   # the margin absorbs the rounding of summed frame times
		queue_free()
		return
	var f := dt * 60.0
	spin += 0.0004 * f
	spiral.rotation += spin * f
	ring.rotation += 0.02 * f
	for s: Sprite2D in [spiral, ring]:
		s.scale -= Vector2.ONE * 0.005 * f
	spiral.modulate.a = spiral_alpha(t)
	ring.modulate.a = ring_alpha(t)
