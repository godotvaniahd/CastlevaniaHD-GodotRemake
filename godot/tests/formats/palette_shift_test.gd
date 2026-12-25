# Headless test: godot --headless --path godot --script res://tests/formats/palette_shift_test.gd
# Sprite +0x54 (0x823d2648 / 0x823d31c8) shifts the palette row of every pixel (modulo 256). Only the player bodies keep the rule "rows 0..7 are the colour variants" (V: Alucard's wolf).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	for dir in ["res://assets/fx/common/com00", "res://assets/ui/opd_menu/ui_guid00", "res://assets/enemies_dlc/01/dll_psgaibon/gyaibo", "res://assets/fx/weapon/ar/arsw01"]:
		var m := OpdLoader.make_material(dir)
		th.check(dir.get_file() + ": every pixel shifts", m != null and m.get_shader_parameter("shift_all") == true)
	for dir in ["res://assets/players/aru_00", "res://assets/soma"]:
		var m := OpdLoader.make_material(dir)
		th.check(dir.get_file() + " (player body): rows 0..7 only", m != null and m.get_shader_parameter("shift_all") != true)
	var parent := Control.new()
	root.add_child(parent)
	var r := GuidFrame.make(parent, MonsterEntry.RESIST_FRAMES[0], Vector2.ZERO, 0, MonsterEntry.RESIST_ROWS["weak"])
	th.check("bestiary resistance icon: row 5 shifts its pixels (rows 17 and up)", r.material.get_shader_parameter("palette_offset") == 5 and r.material.get_shader_parameter("shift_all") == true)
	parent.queue_free()
	th.finish()
