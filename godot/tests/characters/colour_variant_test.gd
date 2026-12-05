# Headless test: godot --headless --path godot --script res://tests/characters/colour_variant_test.gd
# Player colour variants (roadmap M2/23 step 8, docs/CHARACTERS.md "Colour variants"), CONFIRMED from the exe / DLLs:
# palette row = colour 0..7 (host +0x58 -> sprite +0x54, 0x82449c30) while DLL vt+0x3a0(anim) is true, else row 0:
# false for the stone anims 0x40..0x45 (every DLL) and Alucard's 0x17..0x1b / 0x102; the select cycles 0..7.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	var world := Node2D.new()
	root.add_child(world)
	for cid in [CharacterRegistry.SOMA, CharacterRegistry.ALUCARD, CharacterRegistry.FUMA, CharacterRegistry.YOKO]:
		var kit := CharacterRegistry.kit(cid)
		var p := Player.new()
		p.def = kit.player_def()
		p.use_script = true
		p.process_mode = Node.PROCESS_MODE_DISABLED   # palette-only fixture has no stage collision grid
		world.add_child(p)
		kit.build(p, null, SaveData.new())
		await physics_frame
		var k := p.def.key
		p.set_variant(3)
		p._play("a%03d" % Player.A_IDLE)
		th.check_eq(k + ": idle drawn with colour 3", _pal(p), 3)
		p._play_dll(0x41)
		th.check_eq(k + ": stone anim 0x41 drawn with row 0 (vt+0x3a0 false)", _pal(p), 0)
		p.set_variant(5)
		th.check_eq(k + ": a colour change during the stone look stays row 0", _pal(p), 0)
		p._play("a%03d" % Player.A_IDLE)
		th.check_eq(k + ": back to idle -> colour 5", _pal(p), 5)
		p.set_variant(9)
		th.check_eq(k + ": colours wrap 0..7", p.variant, 1)
		if k == "Alucard":
			p._play_dll(0x17)
			th.check_eq("Alucard: anim 0x17 row 0 (his vt+0x3a0 also drops 0x17..0x1b, 0x102)", _pal(p), 0)
			p._play_dll(0x102)
			th.check_eq("Alucard: Mist anim 0x102 row 0", _pal(p), 0)
		if k == "Yoko":
			p._play_dll(0xe1)
			th.check_eq("Yoko: anim 0xe1 shares OPD 38 with the stone look but keeps the colour", _pal(p), 1)
		if k == "Soma":
			p._play_dll(0x17)
			th.check_eq("Soma: slide 0x17 keeps the colour (only Alucard drops it)", _pal(p), 1)
		p.queue_free()
	th.finish()

func _pal(p: Player) -> int:
	var v = (p.spr.material as ShaderMaterial).get_shader_parameter("palette_offset")
	return int(v) if v != null else 0

