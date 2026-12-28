## Ignis spark (IG-S1, docs/attacks/glyph/ignis.md fix 3): a world p_com00 frame 0xb0 / 0xb1 that drifts at `speed` along `d` and fades by `rate` alpha units per second, freed at alpha <= 0.
class_name ShanoaSpark extends Sprite2D

var d := Vector2.RIGHT
var speed := 0.0
var rate := 800.0
var t := 0.0

## Null without the p_com00 asset.
static func make(frame: int, at: Vector2, heading: float, spd: float, fade_rate: float) -> ShanoaSpark:
	var o := BelmontShot.opd("com00", "res://assets/fx/common/")
	if o.is_empty() or frame >= o.frames.size() or o.frames[frame].get("png") == null:
		return null
	var f: Dictionary = o.frames[frame]
	var s := ShanoaSpark.new()
	s.texture = OpdLoader.held("res://assets/fx/common/com00/" + f.png)
	s.material = OpdLoader.make_material("res://assets/fx/common/com00")
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)
	s.position = at
	s.d = Vector2.from_angle(heading)
	s.speed = spd
	s.rate = fade_rate
	s.z_index = DrawOrder.FRONT - 1   # layer 5, in front of the players
	return s

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	t += dt
	position += d * speed * dt
	var a := 255.0 - rate * t
	if a <= 0.0:
		queue_free()
		return
	modulate.a = a / 255.0
