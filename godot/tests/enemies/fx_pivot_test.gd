# suite-timeout: 60
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/enemies/fx_pivot_test.gd
# Frame pivots (header +0x21 / +0x23, subtracted by the frame draw 0x823d2648 and the box getter 0x823d34e0) of effects and shots: the small p_com00 flames (0, -8),
# Slogra's thrown spear (83, 79), the Creature's chunks (16, 8).
extends SceneTree
var th := TestHarness.new(self)

func _initialize() -> void:
	await process_frame
	var w := Node2D.new()
	root.add_child(w)
	for n in [0, 1, 2, 3, 4, 5, 10, 11]:
		var f := FxSprite.spawn(w, n, Vector2(50, 50))
		var h := float(f.sprite_frames.get_frame_texture(f.animation, f.frame).get_height())
		th.check("p_com00 flame %d is centred on its point" % n, absf(f.offset.y + h * 0.5) <= 4.0, "top %.0f of %.0f" % [f.offset.y, h])
	var fx := FxSprite.spawn(w, 0, Vector2(50, 50))
	th.check_eq("ani_fire00 frame 28: offset", fx.offset.y, float(_com_frame(28).oy) + 8.0)
	for d in [1, -1]:
		var s := DllShotPsBerrigan.make({"pos": Vector2(200, 100), "dir": d, "facing": d < 0, "atk": 10.0, "power": 10.0, "flags": 0x4000010a})
		w.add_child(s)
		s.set_physics_process(false)
		var b := s.box_local()
		th.check("Slogra's spear: the box lies on the spear's point (dir %s)" % s.dir, b.grow(6.0).has_point(Vector2.ZERO), str(b))
		th.check("... and the picture too", Rect2(s.spr.position, s.spr.sprite_frames.get_frame_texture(s.spr.animation, s.spr.frame).get_size()).grow(1.0).has_point(Vector2.ZERO), str(s.spr.position))
	# Grenade blast (0x82527f78): p_com01 anim 0, additive (part vt+0xb8(1)), x +- 3, y 0..6 above the spot
	var gr := BelmontGrenade.new()
	w.add_child(gr)
	gr._fx_at(Vector2(300, 100))
	var bl: Node = w.get_child(w.get_child_count() - 1)
	th.check("Grenade blast: additive", bl is StepSprite and (bl.material as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD])
	th.check("Grenade blast: within 3 x 6 px of its spot", absf(bl.position.x - 300.0) <= 3.0 and bl.position.y <= 100.0 and bl.position.y >= 94.0, str(bl.position))
	# Soma's Sniper soul (p_ub00): the archer's art is -32..48 x -64..0 about his point, his arrow's -35..5 x -4..4 about its own; it leaves at the bow, (30, -32)
	for fc in [1, -1]:
		var sn := SomaSoulSniper.new()
		sn.s = float(fc)
		w.add_child(sn)
		sn.set_physics_process(false)
		th.check_eq("Sniper soul (facing %d): the archer stands on his point" % fc, [sn.spr.centered, sn.spr.offset], [false, Vector2(-32 if fc > 0 else -48, -64)])
		sn._set_frame(2)
		th.check_eq("... the next frame too", sn.spr.offset, Vector2(-31 if fc > 0 else -36, -64))
		var ar := SomaSoulSniper.Arrow.new()
		ar.dir = Vector2(fc, 0)
		w.add_child(ar)
		ar.set_physics_process(false)
		th.check_eq("... the arrow lies behind its point", ar.spr.offset, Vector2(-35 if fc > 0 else -5, -4))
	th.finish()

func _com_frame(i: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/fx/common/com00/object.json")).frames[i]
