class_name CharlotteCastCircle extends Node2D
## The magic circle of a spell cast: DLL effect event 9, pushed by Charlotte's stand and air cast Enters (0x831c16a0 / 0x831c1920, kinds 2..5; no other character
## uses it). Host handler 0x82467840: p_com00 frame 0x20b (`magic_circle`), additive, just in front of her sprite; update 0x82233280: at her body middle + (25 ahead, -4)
## every update, alpha 0.5 sin(pi/2 min(t, 0.2) / 0.2) (1 - cos(pi/2 min(0.5 - t, 0.2) / 0.2)), gone after 0.5 s. The side is the one of the cast.
const DIR := "res://assets/fx/common/com00"
const FRAME := 0x20b
const OFFSET := Vector2(25.0, -4.0)   # +0x68 / +0x6c
const LIFE := 0.5                     # +0x70
const FADE := 0.2                     # +0x74
const STRENGTH := 0.5                 # +0x78
var player: Node2D
var side := 1.0
var t := 0.0
var spr := Sprite2D.new()

static func spawn(p: Node2D) -> CharlotteCastCircle:
	if p.get_parent() == null or not FileAccess.file_exists(DIR + "/object.json"):
		return null
	var c := CharlotteCastCircle.new()
	c.player = p
	c.side = float(p.facing)
	p.get_parent().add_child(c)
	return c

func _ready() -> void:
	z_index = StoneDust.Z_CHIPS   # her depth + 65.536
	var f: Dictionary = (OpdLoader.load_object(DIR, true).get_meta("frames") as Array)[FRAME]
	spr.texture = OpdLoader.held(DIR + "/" + str(f.png))
	spr.material = FxSprite.spark_material(0)
	spr.centered = false
	spr.flip_h = side < 0.0
	spr.position = Vector2(SpriteFlip.mirror_x(float(f.ox), float(f.w), side < 0.0), float(f.oy))
	add_child(spr)
	advance(0.0)

func _physics_process(dt: float) -> void:
	advance(minf(dt, Player.DT_MAX))

func advance(dt: float) -> void:
	t += dt
	if t >= LIFE or not is_instance_valid(player) or player.is_queued_for_deletion():
		queue_free()
		return
	position = player.body_rect().get_center() + Vector2(OFFSET.x * side, OFFSET.y)
	modulate.a = STRENGTH * sin(PI / 2.0 * minf(t, FADE) / FADE) * (1.0 - cos(PI / 2.0 * minf(LIFE - t, FADE) / FADE))
