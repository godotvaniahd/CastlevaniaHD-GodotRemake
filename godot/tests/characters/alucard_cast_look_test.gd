# suite-timeout: 60
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/characters/alucard_cast_look_test.gd
# Draw values of Alucard's cast objects: Vorpal Blade (0x8258dfa0, 0x8258e1f0), Laevatain flame (0x82585708), Rahab's Frost crystal (0x8258b8c0): all additive (part vt+0xb8(1)).
extends SceneTree
var th := TestHarness.new(self)

func _add(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]

func _initialize() -> void:
	await process_frame
	var w := Node2D.new()
	root.add_child(w)
	var vb := AlucardVorpalBlade.new()
	vb.setup_blade(1, Callable(), Vector2(100, 100), 0)
	w.add_child(vb)
	vb.set_physics_process(false)
	var sp: Sprite2D = vb.part.sprite
	th.check("Vorpal Blade: additive", _add(sp.material))
	th.check_near("Vorpal Blade: alpha 200 when it starts (0xffffffc8)", sp.modulate.a, 200.0 / 255.0, 0.001)
	vb.age = 0.05
	vb._update(0.0)
	th.check_near("half way: height 0.65", sp.scale.y, 0.65, 0.001)
	# the frame's pivot (32, 31) sits on the object point (0x823d2648): picture 11..75 x -39..25, the exe's boxes 8..72 x -38..25; scale and turn act about that point
	th.check_eq("Vorpal Blade: picture on the object point", [sp.position, sp.offset], [Vector2.ZERO, Vector2(11, -39)])
	var vl := AlucardVorpalBlade.new()
	vl.setup_blade(-1, Callable(), Vector2(100, 100), 1)
	w.add_child(vl)
	vl.set_physics_process(false)
	th.check_eq("... left and flipped vertically: mirrored about the same point", vl.part.sprite.offset, Vector2(-75, -25))
	for fc in [1, -1]:
		var hs := AlucardHeavensSword.new()
		hs.setup_sword(fc, Callable(), Vector2(100, 100), false)
		w.add_child(hs)
		hs.set_physics_process(false)
		th.check_eq("Heaven's Sword (facing %d): 48 x 16 picture centred, turns about its middle" % fc, [hs.part.sprite.position, hs.part.sprite.offset], [Vector2.ZERO, Vector2(-24, -7)])
		th.check_eq("... box 32 x 8 on the blade", hs.hit_rects(), [Rect2(hs.position + Vector2(-14 if fc > 0 else -18, -3), Vector2(32, 8))])
	var fl := AlucardStreamChild.new()
	fl.setup_child(0x19, 1, Vector2(200, 100))
	w.add_child(fl)
	fl.set_physics_process(false)
	await process_frame
	await process_frame
	th.check("Laevatain flame: additive", fl._fx != null and _add(fl._fx.material))
	var fm := fl._fx.material as ShaderMaterial
	var pal: Image = (fm.get_shader_parameter("palette") as Texture2D).get_image()
	var img: Image = fl._fx.sprite_frames.get_frame_texture(fl._fx.animation, 3).get_image()
	var px := Color()
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				px = img.get_pixel(x, y)
	var row := (((px.r8 + px.g8 * 256) >> 4) + int(fm.get_shader_parameter("palette_offset"))) & 0xff
	th.check_eq("Laevatain flame: the picture's own row 111 + shift 0x9d = row 12, orange", [row, pal.get_pixel(row * 16 + 7, 0).r8 > 200, pal.get_pixel(row * 16 + 7, 0).b8 < 80], [12, true, true])
	var cr := AlucardStreamChild.new()
	cr.setup_child(0x20, 1, Vector2(300, 100))
	w.add_child(cr)
	cr.set_physics_process(false)
	th.check("Rahab's Frost crystal: additive", cr.spr != null and _add(cr.spr.material))
	cr._update(1.0 / 60.0)
	var offs: Array = cr.spr.sprite_frames.get_meta("offsets")[cr.spr.animation]
	th.check("crystal drawn on its point (frame offset)", cr.spr.offset == Vector2(offs[cr.spr.frame]) and cr.spr.offset.x < 0.0, str(cr.spr.offset))
	th.finish()
