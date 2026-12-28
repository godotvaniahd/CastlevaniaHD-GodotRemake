# Headless test: godot --headless --path godot/godot --script res://tests/ui/solo_card_test.gd   (player card beside the book, exe 0x823ff438 / 0x82401300; shared-widgets.md "Player card")
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	await process_frame
	SaveData.sel_char = 1
	var mm := MainMenu.new()
	root.add_child(mm)
	await process_frame
	th.check_eq("main menu: six lion crests, no card", [mm.solo_card == null, mm.static_cards.size()], [true, 6])
	mm.queue_free()
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	th.check_eq("solo lobby: the card stands in slot 1 at (64, 128), five crests", [lob.solo_card != null, lob.solo_card.position, lob.static_cards.size()], [true, Vector2(64, 128), 5])
	var c := lob.solo_card
	th.check_eq("Soma: animation 1 (record +0x296) at (35.33, 81), own size, short name", [c.sprite.animation, c.sprite.position.is_equal_approx(Vector2(53.0 * 2.0 / 3.0, 81.0)), c.sprite.scale, c.short_name()], [&"a001", true, Vector2.ONE, "Soma"])
	var sh := Shop.create(SaveData.current(), 1)
	root.add_child(sh)
	var gr := Grimoire.create(SaveData.current())
	root.add_child(gr)
	await process_frame
	th.check_eq("it stays over the Shop and the Grimoire", [sh.solo_card != null, gr.solo_card != null], [true, true])
	SaveData.sel_char = 2
	await process_frame
	await process_frame
	th.check_eq("another character: his sprite, animation 9, 24 px higher (pivot art)", [c.char_id, c.sprite.animation, c.sprite.position.y, c.short_name()], [2, &"a009", 56.0, "Alucard"])
	var had := SaveData.current().char_color(2)
	SaveData.current().set_char_color(2, 3)
	await process_frame
	await process_frame
	th.check_eq("another colour: the palette follows", (c.sprite.material as ShaderMaterial).get_shader_parameter("palette_offset"), 3)
	SaveData.current().set_char_color(2, had)
	var missing := []
	for id in range(1, 12):   # every character has its card animation
		SaveData.sel_char = id
		c.refresh()
		var want := "a%03d" % int(SoloCard.CARD_ANIM[id])
		if c.sprite == null or String(c.sprite.animation) != want: missing.append([id, want])
	th.check_eq("all eleven characters have their card animation", missing, [])
	SaveData.sel_char = 1
	for n in [sh, gr, lob]: n.queue_free()
	await process_frame
	var m2 := MainMenu.new()
	root.add_child(m2)
	await process_frame
	th.check_eq("back in the main menu it is gone", [SoloCard.shown, m2.solo_card == null], [false, true])
	m2.queue_free()
	th.finish()
