# Half-size level of a bg / fg atlas below zoom 1 (docs/STAGES.md "Stage values settled", PS3-stages-4): the exe sets mip_min_level 1 while the render
# zoom is under 1 (0x82593788 / 0x82473390), mag / min stay at point sampling. A child drawn over the mip 0 sprite at scale 2; the parent keeps its
# texture (other code reads it) and is only hidden through self_modulate.
extends Sprite2D

static func attach(base: Sprite2D, path: String) -> Sprite2D:
	if not ResourceLoader.exists(path):   # assets built before the _m1 pictures: mip 0 at every zoom
		return null
	var half := new()
	half.texture = load(path)
	half.centered = false
	half.scale = Vector2(2, 2)
	half.visible = false
	base.add_child(half)
	return half

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var below := cam != null and cam.zoom.x < PlayerCamera.canvas_k(get_viewport()) - 0.0001   # the original's zoom < 1; Actual Size keeps mip 0
	visible = below
	(get_parent() as Sprite2D).self_modulate.a = 0.0 if below else 1.0
