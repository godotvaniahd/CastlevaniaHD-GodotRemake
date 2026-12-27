## The glow disc behind (or over) a weapon art, the engine's vector disc 0x82234c70 (draw 0x82235de0 -> fan 0x82235a20, 32 segments at this size): radius 48, layer 5, normal
## alpha, a vertex colour gradient from the centre (whose alpha the art drives) to a clear rim. Used by Agni, Laevatain, Rahab and Holy Sword.
class_name ArtGlowDisc extends Node2D

const RADIUS := 48.0
const SEGMENTS := 32

var centre := Color.WHITE
var rim := Color.WHITE
var alpha := 0.0:          # 0..255
	set(v):
		alpha = clampf(v, 0.0, 255.0)
		queue_redraw()

static func make(host: Node2D, p_centre: Color, p_rim: Color, z: int) -> ArtGlowDisc:
	var g := ArtGlowDisc.new()
	g.centre = p_centre
	g.rim = p_rim
	g.z_as_relative = false
	g.z_index = z
	host.add_child(g)
	return g

func _draw() -> void:
	if alpha <= 0.0:
		return
	var cols := PackedColorArray([Color(centre, alpha / 255.0), rim, rim])
	for i in SEGMENTS:
		var a := Vector2.from_angle(TAU * i / SEGMENTS) * RADIUS
		var b := Vector2.from_angle(TAU * (i + 1) / SEGMENTS) * RADIUS
		draw_polygon(PackedVector2Array([Vector2.ZERO, a, b]), cols)
