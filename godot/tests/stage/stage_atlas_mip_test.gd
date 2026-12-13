# Headless test: godot --headless --path godot --script res://tests/stage/stage_atlas_mip_test.gd
# PS3-stages-4: below zoom 1 the bg / fg atlases show their half-size level at scale 2 over the same world rect; at zoom >= 1 mip 0.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var host := Node2D.new()
	root.add_child(host)
	var ld := StageLoader.new()
	ld.build(host, "00_00", [{"char": 1, "color": 0}])
	ld.cam.set_physics_process(false)
	var halves := []
	for base in host.get_children():
		if base is Sprite2D and base.get_child_count() > 0 and base.get_child(0).get_script() == StageLoader.AtlasMip:
			halves.append(base.get_child(0))
	th.check_eq("bg and fg have a half-size child", halves.size(), 2)
	th.check_eq("00_00 bg is 4320 x 2432", ld.bg.texture.get_size(), Vector2(4320, 2432))
	ld.cam.zoom = Vector2(0.5, 0.5)
	await th.wait_until(func() -> bool: return halves[0].visible, 30, "half level shown")
	for half: Sprite2D in halves:
		var base := half.get_parent() as Sprite2D
		th.check_eq("zoom 0.5: half texture 2160 x 1216 over the same 4320 x 2432 rect", [half.texture.get_size(), half.get_rect().size * half.scale, half.visible, base.self_modulate.a], [Vector2(2160, 1216), Vector2(4320, 2432), true, 0.0])
		th.check_eq("the atlas sprite keeps its mip 0 texture for other readers", base.texture.get_size(), Vector2(4320, 2432))
	ld.cam.zoom = Vector2.ONE
	await th.wait_until(func() -> bool: return not halves[0].visible and not halves[1].visible, 30, "mip 0 again")
	th.check_eq("zoom 1: mip 0", [ld.bg.self_modulate.a, halves[1].get_parent().self_modulate.a], [1.0, 1.0])
	th.finish()
