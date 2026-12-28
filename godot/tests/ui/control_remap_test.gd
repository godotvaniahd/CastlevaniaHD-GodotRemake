# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/control_remap_test.gd
# Control remap (docs/roadmap/M3/17-Control-Remap.md): pad map swap in the save block + InputMap, Defaults (map only), Vibration byte,
# Controller Settings page input (action rows assign, Back button, triggers on the press edge, Done / B save rule), keyboard binds (swap,
# reserved keys, file round trip, Defaults), the Keyboard Settings capture, prompts follow the new binds, Grimoire / Help & Options open the page.
extends SceneTree
var th := TestHarness.new(self)

func _key(kc: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = kc
	e.pressed = true
	return e

func _has_key(a: StringName, kc: int) -> bool:
	for e in InputMap.action_get_events(a):
		if e is InputEventKey and e.physical_keycode == kc:
			return true
	return false

func _init() -> void:
	Controls.use_file = true
	Controls.keys_path = "user://test_controls.cfg"
	DirAccess.remove_absolute(Controls.keys_path)
	await th.setup()
	MenuInput.setup()
	ButtonPrompts.set_layout(ButtonPrompts.Layout.XBOX)
	var s := SaveData.new_game()
	SaveData.set_current(s)
	Controls.apply_pad(s)
	# ---- pad map
	th.check_eq("defaults X Y RB B A LT LB RT Back", Controls.pad_map(s), [2, 3, 5, 1, 0, 6, 4, 7, 8])
	th.check_eq("default prompts follow the map", [ButtonPrompts.button_of(&"attack"), ButtonPrompts.button_of(&"jump"), ButtonPrompts.button_of(&"item"), ButtonPrompts.button_of(&"phrases")], ["X", "A", "LT", "Back"])
	th.check_eq("Jump <- X swaps with Attack 1", [Controls.assign_pad(s, 4, 2), Controls.pad_map(s)], [true, [0, 3, 5, 1, 2, 6, 4, 7, 8]])
	th.check_eq("InputMap + prompts follow", [ButtonPrompts.button_of(&"jump"), ButtonPrompts.button_of(&"attack")], ["X", "A"])
	th.check_eq("same button again: no change", Controls.assign_pad(s, 4, 2), false)
	Controls.assign_pad(s, 0, 6)   # Attack 1 <- LT (trigger), Use item gets A
	th.check_eq("trigger bind: attack on LT axis, item on A", [ButtonPrompts.button_of(&"attack"), ButtonPrompts.button_of(&"item")], ["LT", "A"])
	var lt_events := InputMap.action_get_events(&"attack").filter(func(e): return e is InputEventJoypadMotion or e is InputEventJoypadButton)
	th.check_eq("attack has exactly one pad bind", lt_events.size(), 1)
	Controls.assign_pad(s, 2, 0)   # Personal Skill <- A
	th.check_eq("martial arts command glyph follows the save map (art 2 = step code 5 = Personal Skill)", MartialArtsPage.command_string(2, s), "A")
	s.block[SaveData.O_VIBRATION] = 0
	Controls.set_vibration(s, true)
	Controls.reset_pad(s)
	th.check_eq("Defaults resets the 9 bytes, keeps vibration", [Controls.pad_map(s), Controls.vibration(s)], [[2, 3, 5, 1, 0, 6, 4, 7, 8], true])
	s.block[SaveData.O_VIBRATION] = 0
	# ---- Controller Settings page
	var cs := ControllerSettings.create(s, true)
	root.add_child(cs)
	await process_frame
	th.check_eq("rows: 9 actions, Vibration, Defaults, Keyboard Settings (ours), Done", [cs.list.rows.size(), cs.list.rows[9].text, cs.list.rows[11].text, cs.list.rows[12].text], [13, "Vibration", "Keyboard Settings", "Done"])
	th.check_eq("bottom rows y 912 / 960 / 1008 (ours), Keyboard Settings on the Defaults widget (x 640)", [cs.row_y(10), cs.row_y(11), cs.row_y(12), ControllerSettings.widget_of(11)], [912.0, 960.0, 1008.0, 12])
	th.check_eq("the cursor starts on Done (exe 0x823e6af8)", cs.list.index, 12)
	var pen_tips: Dictionary[int, Vector2] = {
		0: Vector2(524, 323), 9: Vector2(524, 827),
		10: Vector2(620, 899), 11: Vector2(620, 947), 12: Vector2(620, 995),
	}
	for r: int in pen_tips:
		cs.list.index = r
		cs.list._place_pen()
		var tip: Vector2 = cs.list.position + cs.list.pen.position
		th.check_near("pen row %d x" % r, tip.x, pen_tips[r].x * ControllerSettings.K)
		th.check_near("pen row %d y" % r, tip.y, pen_tips[r].y * ControllerSettings.K)
	cs.list.index = ControllerSettings.ROW_DONE
	cs.list.handle("menu_up")
	var up := cs.list.index
	cs.list.handle("menu_up")
	th.check_eq("cursor order: Defaults, Keyboard Settings, Done", [up, cs.list.index], [11, 10])
	cs.list.index = 12
	cs._on_moved(12)
	th.check_eq("hints: actions 12/45, Defaults 12/181, Done 12/180", [cs.hint_label.text, cs.list.rows[0].hint, cs.list.rows[10].hint], ["Accept these settings and exit.", "Change your button settings.", "Restore the default settings."])
	var tab := MenuWidgetTable.load_page("controller_settings")
	th.check_eq("table: title x 816 (static init), rows x 544 y 336 + 56 k, Vibration y 840, Defaults 928 at x 640, Done 992, tracking unit 36", [tab.at(1).x, tab.at(2).x, tab.at(10).y, tab.at(11).y, tab.at(12).y, tab.at(12).x, tab.at(13).y, tab.track_unit], [816.0, 544.0, 784.0, 840.0, 928.0, 640.0, 992.0, 36.0])
	cs.list.index = 0
	cs._on_moved(0)
	th.check_eq("the Vibration arrows show on every row and do not bob", [cs.markers[0].is_visible_in_tree(), cs.markers[0].sprite.visible, cs.markers[0].animated], [true, true, false])
	th.check("highlight draws under the picture (key 1.0 < 1.1)", cs.hilite.get_index() < cs.pic.get_index())
	th.check_eq("cursor on Attack 1, highlight = controller01_x", [cs.list.index, cs.hilite.texture != null and cs.hilite.texture.resource_path.ends_with("controller01_x.png")], [0, true])
	cs.list.handle("menu_cancel")   # B on an action row assigns B (does not leave)
	th.check_eq("B on Attack 1 assigns B (Hunter Skills gets X)", [Controls.pad_map(s)[0], Controls.pad_map(s)[3], is_instance_valid(cs) and not cs.is_queued_for_deletion()], [1, 2, true])
	cs.list.index = 2
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	th.check_eq("Back button on Personal Skill assigns Back", [cs.raw_input(back), Controls.pad_map(s)[2], Controls.pad_map(s)[8]], [true, 8, 5])
	cs.list.index = 5
	var trig := InputEventJoypadMotion.new()
	trig.axis = JOY_AXIS_TRIGGER_RIGHT
	trig.axis_value = 1.0
	cs.raw_input(trig)
	var m1 := Controls.pad_map(s)
	cs.list.index = 6
	cs.raw_input(trig)   # still held: no second assign
	th.check_eq("RT assigns on the press edge only", [m1[5], Controls.pad_map(s)[6]], [7, 4])
	cs.list.index = 9
	cs._on_moved(9)
	th.check_eq("the arrows on the Vibration row", cs.markers[1].visible, true)
	cs.list.handle("menu_right")
	th.check_eq("Vibration toggles on left / right, the pressed marker pulses 0.5 s", [Controls.vibration(s), cs.markers[1].pulse_t], [true, 0.5])
	cs.list.handle("menu_ok")
	th.check_eq("A on Vibration does nothing", Controls.vibration(s), true)
	cs.list.handle("menu_cancel")
	th.check_eq("B on Vibration is ignored", is_instance_valid(cs) and not cs.is_queued_for_deletion(), true)
	cs.list.index = 10
	cs.list.handle("menu_ok")
	th.check_eq("Defaults on A", Controls.pad_map(s), [2, 3, 5, 1, 0, 6, 4, 7, 8])
	th.check_eq("changed (vibration) -> true", cs.changed(), true)
	var closed_with := []
	cs.closed.connect(func(c): closed_with.append(c))
	cs.list.index = 12
	MenuList.record = true
	MenuList.recorded.clear()
	cs.list.handle("menu_cancel")   # B on Done leaves; in a stage no save
	th.check_eq("B on Done closes, reports changed; SE 0 then 6", [closed_with, MenuList.recorded], [[true], [0, 6]])
	MenuList.record = false
	await process_frame
	# ---- keyboard
	th.check_eq("default keyboard: attack X / J / CTRL", Controls.key_label(&"attack"), "X / J / CTRL")
	th.check_eq("bind attack <- K: attack2 keeps P", [Controls.assign_key(&"attack", KEY_K), Controls.keys_of(&"attack"), Controls.keys_of(&"attack2")], [true, [KEY_K], [KEY_P]])
	th.check_eq("InputMap follows", [_has_key(&"attack", KEY_K), _has_key(&"attack", KEY_X), _has_key(&"attack2", KEY_K)], [true, false, false])
	Controls.assign_key(&"soul", KEY_K)   # soul had only ', attack loses K and gets soul's old key
	th.check_eq("swap when the other action is left without a key", [Controls.keys_of(&"soul"), Controls.keys_of(&"attack")], [[KEY_K], [KEY_APOSTROPHE]])
	th.check_eq("reserved F5 / Esc refused", [Controls.assign_key(&"jump", KEY_F5), Controls.assign_key(&"jump", KEY_ESCAPE)], [false, false])
	ButtonPrompts.set_layout(ButtonPrompts.Layout.KEYBOARD)
	th.check_eq("keyboard prompt follows the bind", ButtonPrompts.key_of(&"soul"), "K")
	ButtonPrompts.set_layout(ButtonPrompts.Layout.XBOX)
	th.check_eq("save keys", Controls.save_keys(), true)
	Controls.key_override = {}
	GameInput.setup()   # stage start: setup re-reads the defaults, apply() keeps the loaded binds only after load
	Controls.load_keys()
	Controls.apply_keys()
	th.check_eq("file round trip", [Controls.keys_of(&"soul"), _has_key(&"soul", KEY_K)], [[KEY_K], true])
	Controls._loaded = false
	GameInput.setup()   # apply() loads the file itself the first time
	th.check_eq("GameInput.setup applies the saved keys", _has_key(&"soul", KEY_K), true)
	Controls.reset_keys()
	th.check_eq("Defaults restores the dev key set", [Controls.key_label(&"attack"), _has_key(&"soul", KEY_APOSTROPHE)], ["X / J / CTRL", true])
	# ---- Keyboard Settings page
	var ks := KeyboardSettings.new()
	root.add_child(ks)
	await process_frame
	th.check_eq("keyboard rows: 14 actions + Defaults + Done", [ks.list.rows.size(), ks.list.rows[0].text, ks.list.rows[13].text], [16, "Move up", "Open menu"])
	ks.start_capture(8)   # Jump
	ks.capture_key(_key(KEY_F3))
	th.check_eq("F3 refused, still waiting", ks.capturing, 8)
	ks.capture_key(_key(KEY_N))
	th.check_eq("N bound to Jump, wait over", [Controls.keys_of(&"jump"), ks.capturing, ks.list.active], [[KEY_N], -1, true])
	ks.start_capture(8)
	ks.capture_key(_key(KEY_ESCAPE))
	th.check_eq("Esc cancels", [Controls.keys_of(&"jump"), ks.capturing], [[KEY_N], -1])
	var kclosed := []
	ks.closed.connect(func(c): kclosed.append(c))
	ks.leave()
	th.check_eq("leave saves when changed", [kclosed, FileAccess.file_exists(Controls.keys_path)], [[true], true])
	Controls.reset_keys()
	await process_frame
	# ---- entry points
	var g := Grimoire.create(s, false)
	root.add_child(g)
	await process_frame
	g._open_controller_settings()
	th.check_eq("Grimoire opens Controller Settings", g.compendium is ControllerSettings, true)
	g.queue_free()
	var h := HelpOptions.new()
	root.add_child(h)
	await process_frame
	th.check_eq("Help & Options top rows, all enabled (How to Play built 2026-11-28)", [h.list.rows.size(), h.list.is_enabled(2), h.list.is_enabled(0)], [5, true, true])
	h._on_confirm(2)
	await process_frame
	var hs: HelpOptions = h.sub
	th.check_eq("Settings list (own page 0x38): Controller + Sound Settings enabled", [hs.mode, hs.list.rows[0].text, hs.list.is_enabled(0), hs.list.is_enabled(1)], [HelpOptions.Mode.SETTINGS, "Controller Settings", true, true])
	th.check_eq("Settings page pictures play1_L0 / play1_R0", [hs.pic_l != null, hs.pic_r != null], [true, true])
	hs._on_confirm(0)
	th.check_eq("opens Controller Settings", hs.sub is ControllerSettings, true)
	h.queue_free()
	await process_frame
	DirAccess.remove_absolute(Controls.keys_path)
	th.finish()
