# suite-timeout: 60
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/characters/alucard_sword_outline_test.gd
# Alucard Sword art: the 8 red outlines of the double (draw 0x82557470, scales 0x82556758): fixed at the start of the dash, 0.9 -> 1.9 one after the other, back at the end.
extends SceneTree
var th := TestHarness.new(self)

func _initialize() -> void:
	await process_frame
	var world := Node2D.new()
	root.add_child(world)
	var sw = AlucardSwordArt.new()
	sw.setup_art(1, Callable(), Vector2(100, 100))
	world.add_child(sw)
	sw.set_physics_process(false)
	var ol = sw.get("outline")
	th.check("the outlines exist, additive edge shader", ol != null and ol.material.shader.resource_path.ends_with("palette_sprite_edge.gdshader"))
	if ol == null:
		th.finish()
		return
	th.check_near("start: outline 0 at 0.9", sw.outline_scale(0), 0.9, 0.0001)
	for i in 9:
		sw._update(1.0 / 60.0)
	th.check_near("0.15 s: outline 0 full (1.9)", sw.outline_scale(0), 1.9, 0.0001)
	th.check_near("0.15 s: outline 4 half way", sw.outline_scale(4), 0.9 + (0.15 - 0.1) * 10.0, 0.001)
	th.check_near("0.15 s: outline 7 still 0.9", sw.outline_scale(7), 0.9, 0.0001)
	th.check("the double moved on, the outlines did not", sw.position.x > 180.0 and ol.global_position.distance_to(Vector2(100, 100)) < 0.01, "%s %s" % [sw.position, ol.global_position])
	while sw.phase == 0:
		sw._update(1.0 / 60.0)
	th.check_near("phase 1: all at 1.9", sw.outline_scale(7), 1.9, 0.0001)
	while sw.phase == 1:
		sw._update(1.0 / 60.0)
	for i in 9:
		sw._update(1.0 / 60.0)
	th.check_near("phase 2, 0.15 s: outline 0 back at 0.9", sw.outline_scale(0), 0.9, 0.0001)
	th.check_near("phase 2, 0.15 s: outline 7 still 1.9", sw.outline_scale(7), 1.9, 0.0001)
	th.finish()
