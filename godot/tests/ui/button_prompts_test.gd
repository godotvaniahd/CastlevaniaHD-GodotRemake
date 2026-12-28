# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/button_prompts_test.gd
# ButtonPrompts autoload (docs/roadmap/M3/15-Button-Prompts.md phase 1): Xbox glyphs per action = the exact old ranktex regions / convsym characters,
# a remapped action changes its glyph, layout_changed makes a bound canvas redraw, the main menu legend uses the real A / B cells.
extends SceneTree
var th := TestHarness.new(self)
var redraws := 0

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var bp = ButtonPrompts
	th.check_eq("layout XBOX", bp.layout, bp.Layout.XBOX)
	var cells := {&"menu_ok": Rect2(0, 32, 48, 48), &"menu_cancel": Rect2(48, 32, 48, 48), &"menu_x": Rect2(96, 32, 48, 48), &"menu_y": Rect2(144, 32, 48, 48)}
	for a in cells:
		var g: Dictionary = bp.glyph(a)
		th.check_eq("cell of %s" % a, [g.region, g.texture != null and g.texture.resource_path == "res://assets/ui/menu/ranktex_0.png"], [cells[a], true])
	var chars := {&"menu_ok": "A", &"menu_cancel": "B", &"menu_x": "X", &"menu_y": "Y", &"menu_lb": "_", &"menu_rb": "`", &"menu_lt": "]", &"menu_rt": "^"}
	for a in chars:
		th.check_eq("convsym char of %s" % a, bp.glyph_char(a), chars[a])
	th.check_eq("exe button codes 0..8 + out of range", [bp.code_char(0), bp.code_char(1), bp.code_char(2), bp.code_char(3), bp.code_char(4), bp.code_char(5), bp.code_char(6), bp.code_char(7), bp.code_char(8), bp.code_char(9)], ["A", "B", "X", "Y", "_", "`", "]", "^", "<", " "])
	th.check_eq("martial arts command through the service", MartialArtsPage.command_string(2, null), "`")
	th.check_eq("LB / RB cells from the ranktex top row, LT has none", [bp.glyph(&"menu_lb").region, bp.glyph(&"menu_rb").region, bp.glyph(&"menu_lt").texture], [Rect2(0, 0, 80, 32), Rect2(80, 0, 80, 32), null])
	# a remap follows
	InputMap.action_erase_events(&"menu_ok")
	var j := InputEventJoypadButton.new()
	j.button_index = JOY_BUTTON_Y
	InputMap.action_add_event(&"menu_ok", j)
	th.check_eq("remapped menu_ok shows the Y cell / char", [bp.glyph(&"menu_ok").region, bp.glyph_char(&"menu_ok")], [Rect2(144, 32, 48, 48), "Y"])
	InputMap.action_erase_events(&"menu_ok")
	th.check_eq("menu_ok without a pad binding: no glyph", bp.glyph(&"menu_ok").texture, null)
	MenuInput.setup()
	th.check_eq("setup restores A", bp.glyph(&"menu_ok").region, Rect2(0, 32, 48, 48))
	# layout_changed redraws a bound canvas
	var c := Control.new()
	c.draw.connect(func(): redraws += 1)
	root.add_child(c)
	bp.bind_redraw(c)
	bp.bind_redraw(c)
	await process_frame
	var before := redraws
	bp.bus.layout_changed.emit()
	await process_frame
	th.check_eq("layout_changed redraws the canvas once", redraws - before, 1)
	# a screen redraws on layout_changed
	var mm := MainMenu.new()
	root.add_child(mm)
	await process_frame
	th.check_eq("main menu legend: real cells, positions of the text - (36, 24.67)", [mm.legend_glyphs, (mm.legend[0][2] + Vector2(-12, -14.67)).snapped(Vector2(0.1, 0.1)), (mm.legend[1][2] + Vector2(-12, -14.67)).snapped(Vector2(0.1, 0.1))], [true, Vector2(849.33, 600.0).snapped(Vector2(0.1, 0.1)), Vector2(849.33, 632.0).snapped(Vector2(0.1, 0.1))])
	# every MenuFrame legend (Select Character / Chapter, lobbies, online, compendiums) uses the real cells; the Shop X cell too (no stand-in circles left)
	th.check_eq("MenuFrame legend glyphs default on", MenuFrame.new().legend_glyphs, true)
	th.check_eq("no stand-in circle in menu_frame / shop", [FileAccess.get_file_as_string("res://ui/widgets/menu_frame.gd").contains("draw_circle"), FileAccess.get_file_as_string("res://ui/menus/shop.gd").contains("draw_circle")], [false, false])
	await _phase2(bp)
	# a keycap wider than its cell grows to the left: the legend text starts right behind the cell (ENTER lay over the O of "OK", 2026-12-28)
	var was: int = ButtonPrompts.layout
	var cell := Rect2(100, 50, 32, 32)
	ButtonPrompts.layout = ButtonPrompts.Layout.KEYBOARD
	th.check_eq("wide keycap ends with its cell", ButtonPrompts.glyph_corner(cell, Vector2(48, 32)), Vector2(84, 50))
	th.check_eq("a narrow one is centred", ButtonPrompts.glyph_corner(cell, Vector2(20, 32)), Vector2(106, 50))
	th.check_eq("centred on request (difficulty cells)", ButtonPrompts.glyph_corner(cell, Vector2(48, 32), true), Vector2(92, 50))
	ButtonPrompts.layout = ButtonPrompts.Layout.XBOX
	th.check_eq("the original's wide LB / RB cells stay centred", ButtonPrompts.glyph_corner(cell, Vector2(48, 32)), Vector2(92, 50))
	ButtonPrompts.layout = was
	# the page-turn tabs of the book (PromptTab): the original's picture on an Xbox pad, the device's own button else; both leave with the page
	var icon := TextureRect.new()
	icon.size = Vector2(64, 32)
	root.add_child(icon)
	ButtonPrompts.set_layout(ButtonPrompts.Layout.XBOX)
	var tab := PromptTab.on(icon, &"menu_lb")
	th.check("tab, Xbox: the page art", icon.self_modulate.a == 1.0 and not tab.own())
	ButtonPrompts.set_layout(ButtonPrompts.Layout.KEYBOARD)
	th.check("tab, keyboard: the key instead", icon.self_modulate.a == 0.0 and tab.own())
	icon.free()
	ButtonPrompts.set_layout(ButtonPrompts.Layout.XBOX)   # a freed page must not answer the signal any more
	ButtonPrompts.set_layout(was)
	th.finish()

func _opaque(g: Dictionary) -> int:   # number of visible pixels of a generated glyph
	var img: Image = g.texture.get_image()
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n

func _phase2(bp) -> void:
	var L = bp.Layout
	bp.settings_path = "user://button_prompts_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bp.settings_path))
	# layout from pad info (vendor id and names), unknown = Xbox
	th.check_eq("vendor Sony", bp.layout_for_pad_info(0x054C, "x"), L.PLAYSTATION)
	th.check_eq("vendor Nintendo", bp.layout_for_pad_info(0x057E, "x"), L.NINTENDO)
	th.check_eq("names", [bp.layout_for_pad_info(0, "Wireless DualSense"), bp.layout_for_pad_info(0, "PS4 Controller"), bp.layout_for_pad_info(0, "Nintendo Switch Pro Controller"), bp.layout_for_pad_info(0, "Joy-Con (L)"), bp.layout_for_pad_info(0, "Xbox 360 Controller"), bp.layout_for_pad_info(0, "Weird Pad")],
		[L.PLAYSTATION, L.PLAYSTATION, L.NINTENDO, L.NINTENDO, L.XBOX, L.XBOX])
	# auto layout from fake events
	var pads := {1: {"vendor": 0x054C, "name": ""}, 2: {"vendor": 0x057E, "name": ""}, 3: {"vendor": 0x045E, "name": "Xbox Controller"}}
	bp.pad_info_fn = func(d): return pads[d]
	var changes := [0]
	var cb := func(): changes[0] += 1
	bp.bus.layout_changed.connect(cb)
	var jb := func(dev, pressed := true):
		var e := InputEventJoypadButton.new()
		e.device = dev
		e.button_index = JOY_BUTTON_A
		e.pressed = pressed
		return e
	bp.note_event(jb.call(1))
	th.check_eq("Sony pad -> PLAYSTATION", [bp.layout, changes[0]], [L.PLAYSTATION, 1])
	bp.note_event(jb.call(2))
	th.check_eq("Nintendo pad -> NINTENDO", bp.layout, L.NINTENDO)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_Z
	k.pressed = true
	bp.note_event(k)
	th.check_eq("key press -> KEYBOARD", bp.layout, L.KEYBOARD)
	var m := InputEventJoypadMotion.new()
	m.device = 1
	m.axis = JOY_AXIS_LEFT_X
	m.axis_value = 0.1
	bp.note_event(m)
	th.check_eq("stick noise below the dead zone ignored", bp.layout, L.KEYBOARD)
	m.axis_value = 0.9
	bp.note_event(m)
	th.check_eq("stick past the dead zone -> by the pad", bp.layout, L.PLAYSTATION)
	bp.note_event(jb.call(3))
	th.check_eq("unknown / Xbox pad -> XBOX", bp.layout, L.XBOX)
	bp.note_event(jb.call(1, false))
	th.check_eq("a release does not switch", bp.layout, L.XBOX)
	# manual override wins over auto, is saved and reloaded
	bp.set_override(L.NINTENDO)
	bp.note_event(k)
	th.check_eq("override wins over a later key press", bp.layout, L.NINTENDO)
	bp.override = bp.AUTO
	bp.auto_layout = L.KEYBOARD
	bp.layout = L.XBOX
	bp.load_settings()
	th.check_eq("override loaded from the settings file", [bp.override, bp.layout], [L.NINTENDO, L.NINTENDO])
	bp.set_override(bp.AUTO)
	th.check_eq("Auto again follows the last device (keyboard)", bp.layout, L.KEYBOARD)
	bp.bus.layout_changed.disconnect(cb)
	# PlayStation glyphs
	bp.set_override(L.PLAYSTATION)
	for a in [&"menu_ok", &"menu_cancel", &"menu_x", &"menu_y", &"menu_lb", &"menu_rb", &"menu_lt", &"menu_rt"]:
		var g: Dictionary = bp.glyph(a)
		var gf: Dictionary = bp.glyph(a, bp.Style.FONT)
		th.check_eq("PS %s glyph + font variant" % a, [g.texture != null, gf.texture != null, gf.char], [true, true, ""])
	th.check_eq("PS cross / circle differ", bp.glyph(&"menu_ok").texture != bp.glyph(&"menu_cancel").texture, true)
	th.check_eq("PS cell sizes", [bp.glyph(&"menu_ok").region.size, bp.glyph(&"menu_lb").region.size], [Vector2(48, 48), Vector2(72, 32)])
	th.check_eq("PS glyphs are drawn", _opaque(bp.glyph(&"menu_ok")) > 800 and _opaque(bp.glyph(&"menu_lt")) > 500, true)
	th.check_eq("PS Start / Back labels", [bp.label_of(L.PLAYSTATION, "Start"), bp.label_of(L.PLAYSTATION, "Back"), bp.glyph_for_button("Start").region.size.x >= 72], ["OPTIONS", "CREATE", true])
	# Nintendo position labels
	bp.set_override(L.NINTENDO)
	th.check_eq("Nintendo labels by position (bottom B, right A, left Y, top X)", [bp.label_of(L.NINTENDO, "A"), bp.label_of(L.NINTENDO, "B"), bp.label_of(L.NINTENDO, "X"), bp.label_of(L.NINTENDO, "Y")], ["B", "A", "Y", "X"])
	th.check_eq("Nintendo shoulders / triggers / + -", [bp.label_of(L.NINTENDO, "LB"), bp.label_of(L.NINTENDO, "RB"), bp.label_of(L.NINTENDO, "LT"), bp.label_of(L.NINTENDO, "RT"), bp.label_of(L.NINTENDO, "Start"), bp.label_of(L.NINTENDO, "Back")], ["L", "R", "ZL", "ZR", "+", "-"])
	th.check_eq("Nintendo menu_ok and menu_cancel glyphs differ", bp.glyph(&"menu_ok").texture != null and bp.glyph(&"menu_ok").texture != bp.glyph(&"menu_cancel").texture, true)
	# keyboard shows the bound key and follows a remap
	bp.set_override(L.KEYBOARD)
	th.check_eq("keyboard menu_ok = first key (ENTER)", bp.key_of(&"menu_ok"), "ENTER")
	th.check_eq("keyboard glyph is a wide keycap (ENTER), single key 48 wide", [bp.glyph(&"menu_ok").region.size.x > 48, bp.glyph(&"menu_x").region.size], [true, Vector2(48, 48)])
	th.check_eq("arrow keys use arrow symbols", [bp.key_of(&"menu_up"), bp.key_of(&"menu_left")], ["^", "<"])
	var before_tex = bp.glyph(&"menu_cancel").texture
	InputMap.action_erase_events(&"menu_cancel")
	var ke := InputEventKey.new()
	ke.physical_keycode = KEY_F
	InputMap.action_add_event(&"menu_cancel", ke)
	th.check_eq("remap shows the new key", bp.key_of(&"menu_cancel"), "F")
	th.check_eq("remap changes the glyph texture", bp.glyph(&"menu_cancel").texture != before_tex, true)
	MenuInput.setup()
	InputMap.action_erase_events(&"menu_lb")
	th.check_eq("no keyboard event at all: no glyph", bp.glyph(&"menu_lb").texture, null)
	MenuInput.setup()
	# text swap
	var t1 := "Press the START button"
	var t2 := "then press RT to enter Dual Crush; hold up on the D-pad"
	bp.set_override(L.XBOX)
	th.check_eq("Xbox text unchanged", [bp.swap_text(t1), bp.swap_text(t2), bp.swap_text("A: Select")], [t1, t2, "A: Select"])
	bp.set_override(L.PLAYSTATION)
	th.check_eq("PS text", [bp.swap_text(t1), bp.swap_text(t2), bp.swap_text("A: Select"), bp.swap_text("B: Back"), bp.swap_text("Back-dash"), bp.swap_text("Press right stick")],
		["Press the OPTIONS button", "then press R2 to enter Dual Crush; hold up on the D-pad", "Cross: Select", "Circle: Back", "Back-dash", "Press right stick"])
	bp.set_override(L.NINTENDO)
	th.check_eq("Nintendo text (A: -> B:)", [bp.swap_text(t1), bp.swap_text("A: Select"), bp.swap_text("B: Back"), bp.swap_text("press RT, LB or RB")], ["Press the + button", "B: Select", "A: Back", "press ZR, L or R"])
	bp.set_override(L.KEYBOARD)
	th.check_eq("keyboard text uses the bound keys", [bp.swap_text(t1), bp.swap_text(t2), bp.swap_text("A: Select")], ["Press the ENTER button", "then press E to enter Dual Crush; hold up on the arrow keys", "ENTER: Select"])
	# martial arts commands in another layout
	bp.set_override(L.PLAYSTATION)
	var cmd := MartialArtsPage.command_string(2, null)
	th.check_eq("martial arts command carries a glyph character", cmd.unicode_at(0) >= bp.PUA and cmd.unicode_at(0) < bp.PUA + 9, true)
	# redraw on layout change
	var c := Control.new()
	var n := [0]
	c.draw.connect(func(): n[0] += 1)
	root.add_child(c)
	bp.bind_redraw(c)
	await process_frame
	var b0: int = n[0]
	bp.set_override(L.XBOX)
	await process_frame
	th.check_eq("layout change redraws a bound canvas", n[0] - b0, 1)
	bp.set_override(L.PLAYSTATION)
	th.check_eq("controller picture: PS falls back to the Xbox picture", bp.controller_picture().resource_path, "res://assets/ui/menu/controller.png")
	# Xbox output exactly unchanged after all this
	bp.set_override(L.XBOX)
	bp.pad_info_fn = Callable()
	bp.auto_layout = L.XBOX
	th.check_eq("Xbox unchanged after the layout round trip", [bp.glyph(&"menu_ok").region, bp.glyph_char(&"menu_lb"), bp.code_char(3)], [Rect2(0, 32, 48, 48), "_", "Y"])
	bp.set_override(bp.AUTO)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bp.settings_path))
