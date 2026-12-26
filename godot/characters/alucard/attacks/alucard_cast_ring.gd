class_name AlucardCastRing extends Node2D
## The circle of Alucard's Hellfire / Dark Inferno: DLL effect event 4 (PLAYER::EFFECT::Circle on PS3), pushed with the fire by his cast state's Update 0x83011ec0 and by nothing
## else; only a player with ability bit 0x20 has the effect. Host 0x82466388: a 1 px ring of 32 lines at the body-rect middle + (8 behind, 1 up), where it stays;
## 0x824662a8: over 0.5 s the radius goes 8 -> 64 and the alpha 1 -> 0.
const LIFE := 0.5
const COLOUR := Color(1.0, 1.0, 170.0 / 255.0)   # 0xffffaaff, RGBA
const LINES := 32                                # 0x822359a8: max(32, radius / 4) for a full turn
var t := 0.0

static func spawn(p: Node2D) -> AlucardCastRing:
	if p.get_parent() == null:
		return null
	var r := AlucardCastRing.new()
	r.position = p.body_rect().get_center() + Vector2(-8.0 * p.facing, -1.0)
	r.z_index = DrawOrder.EFFECT_ORTHO + 1   # layer 3, depth 65535
	p.get_parent().add_child(r)
	return r

func radius() -> float:
	return 8.0 + 56.0 * t / LIFE

func colour() -> Color:
	return Color(COLOUR, 1.0 - t / LIFE)

func _physics_process(dt: float) -> void:
	advance(minf(dt, Player.DT_MAX))

func advance(dt: float) -> void:
	t += dt
	if t >= LIFE:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	draw_arc(Vector2.ZERO, radius(), 0.0, TAU, LINES + 1, colour(), 1.0)
