## One segment of Holy Lightning's electric chain (HL-C1; effect class ctor 0x82546168, update 0x82546290, holy-lightning.md): a p_com00 frame 214..216 (32 px wide, pivot at
## its left end) at P_i, rotated along the segment, x-scaled by |d| / 26; colour 0x9090FF, alpha = 170 - 500 t (/255), removed at alpha <= 0 (0.34 s). A world object, not attached to the bolt.
class_name YokoChainSeg extends Sprite2D

const ALPHA0 := 170.0
const FADE := 500.0
var t := 0.0

## A segment from `a` to `b` with p_com00 frame `frame`; null without the asset.
static func make(frame: int, a: Vector2, b: Vector2) -> YokoChainSeg:
	var o := BelmontShot.opd("com00", "res://assets/fx/common/")
	if o.is_empty() or frame >= o.frames.size() or o.frames[frame].get("png") == null:
		return null
	var f: Dictionary = o.frames[frame]
	var s := YokoChainSeg.new()
	s.texture = OpdLoader.held("res://assets/fx/common/com00/" + f.png)
	s.material = OpdLoader.make_material("res://assets/fx/common/com00", OpdLoader.BLEND_ADD)   # 0x82546230
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)
	var d := b - a
	s.position = a
	s.rotation = atan2(d.y, d.x)
	s.scale = Vector2(d.length() / 26.0, 1.0)
	s.modulate = Color(0x90 / 255.0, 0x90 / 255.0, 1.0, ALPHA0 / 255.0)
	s.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 65535 (0x82546168)
	return s

func _physics_process(delta: float) -> void:
	t += minf(delta, Player.DT_MAX)
	var a := ALPHA0 - FADE * t
	if a <= 0.0:
		queue_free()
		return
	modulate.a = a / 255.0
