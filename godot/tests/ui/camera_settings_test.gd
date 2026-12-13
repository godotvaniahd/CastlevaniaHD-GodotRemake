# Camera Settings page 0x3a (docs/menus/camera-settings.md MN-camera-settings-1..5): rows, unique zoom swap, transition clamp, Defaults,
# commit only when changed, hint per state, PlayerCamera reads the save, entry from the Settings list.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var sv := SaveData.new_game()
	SaveData.set_current(sv)
	th.check_eq("save defaults: slots Full / Actual / 3x / Off, transition 3", [sv.camera_slot(0), sv.camera_slot(1), sv.camera_slot(2), sv.camera_slot(3), sv.camera_transition()], [3, 0, 2, -1, 3])
	var c := CameraSettings.create(sv)
	root.add_child(c)
	await process_frame
	th.check_eq("page values from the save", [c.vals, c.trans, c.state, c.row], [[0, 2, -1], 2, CameraSettings.ROWS, 0])
	th.check_eq("hint 0 at open", c.hint_label.text, "Set the amount of time it takes to switch cameras.")
	var left: MenuMarker = c.arrows[0]
	var right: MenuMarker = c.arrows[1]
	th.check_eq("idle arrows visible and frozen", [left.sprite.visible, right.sprite.visible, left.sprite.speed_scale, right.sprite.speed_scale], [true, true, 0.0, 0.0])
	if MenuMarker.available():
		th.check_eq("camera uses looping arrows", [left.sprite.animation, right.sprite.animation], [&"a010", &"a012"])
	th.check_eq("OK glyph", CameraSettings.legend_cell(0), Rect2(864, 608, 32, 32))
	th.check_eq("Back glyph", CameraSettings.legend_cell(1), Rect2(1056, 608, 32, 32))
	th.check_eq("OK and Back label anchors", CameraSettings.LEGEND_LABELS, [Vector2(896, 1904.0 / 3.0), Vector2(1088, 1904.0 / 3.0)])
	th.check_eq("native arrab legend", [CameraSettings.LEGEND_STYLE, c.legend_size], [1, 32])
	c.handle("menu_up")
	th.check_eq("up from row 0 wraps to Done", [c.row, c.hint_label.text], [3, "Accept these settings and exit."])
	c.handle("menu_down")
	c.handle("menu_ok")
	th.check_eq("A on Transition Time: state 4, hint stays 0", [c.state, c.hint_id], [CameraSettings.TRANSITION, 0])
	th.check_eq("both directions available", [left.sprite.speed_scale, right.sprite.speed_scale], [1.0, 1.0])
	for i in 12:
		c.handle("menu_right")
	th.check_eq("transition clamps at 9 (1.0 s), the right arrow highlights", [c.trans, c.arrow_t[1] > 0.0, c.arrow_t[0] < 0.0], [9, true, true])
	th.check_eq("right frozen and highlighted at max", [left.sprite.speed_scale, right.sprite.speed_scale, left.row, right.row], [1.0, 0.0, 0, 2])
	for i in 12:
		c.handle("menu_left")
	th.check_eq("and at 0 (0.1 s)", c.trans, 0)
	th.check_eq("left frozen and highlighted at min", [left.sprite.speed_scale, right.sprite.speed_scale, left.row, right.row], [0.0, 1.0, 2, 0])
	c._process(CameraSettings.ARROW_TIME)
	th.check_eq("zero timer still highlighted", left.row, 2)
	c._process(0.01)
	th.check_eq("highlight expired", left.row, 0)
	c.handle("menu_cancel")
	th.check_eq("B: back to the rows, no undo", [c.state, c.trans], [CameraSettings.ROWS, 0])
	c.handle("menu_down")
	c.handle("menu_ok")
	th.check_eq("A on Customize Zoom: state 3, hint 1", [c.state, c.hint_id], [CameraSettings.SLOTS, 1])
	c.handle("menu_ok")
	c.handle("menu_down")
	c.handle("menu_down")
	th.check_eq("zoom list: cursor 2 (3x), hint 6", [c.state, c.zoom_cur, c.hint_label.text], [CameraSettings.ZOOM, 2, "Display the game at 3 times native resolution."])
	c.handle("menu_ok")
	th.check_eq("3x into slot 1: slot 2's 3x becomes Off (unique)", [c.vals, c.state], [[2, -1, -1], CameraSettings.SLOTS])
	c.handle("menu_down")
	c.handle("menu_ok")
	c.handle("menu_down")
	c.handle("menu_ok")
	th.check_eq("Off into slot 2: Off is not unique", c.vals, [2, -1, -1])
	c.handle("menu_ok")
	c.handle("menu_cancel")
	th.check_eq("B in the zoom list: no change, state 3", [c.vals, c.state], [[2, -1, -1], CameraSettings.SLOTS])
	c.handle("menu_cancel")
	c.handle("menu_down")
	c.handle("menu_ok")
	th.check_eq("Defaults: Actual / 3x / Off, transition 0.3 s, stays in the rows", [c.vals, c.trans, c.state, c.row], [[0, 2, -1], 2, CameraSettings.ROWS, 2])
	th.check_eq("Defaults on default values: no change", c.changed(), false)
	var got := []
	c.closed.connect(func(ch): got.append(ch))
	await c.commit()
	th.check_eq("Done unchanged: closed(false)", got, [false])
	await process_frame
	var c2 := CameraSettings.create(sv)
	root.add_child(c2)
	await process_frame
	c2.apply_zoom(0, 1)
	c2.trans = 6
	var got2 := []
	c2.closed.connect(func(ch): got2.append(ch))
	await c2.commit()
	th.check_eq("changed: written to the save", [got2, sv.camera_slot(1), sv.camera_transition()], [[true], 1, 7])
	th.check_eq("PlayerCamera reads the commit", [PlayerCamera.slots, PlayerCamera.transition], [[3, 1, 2, -1], 7])
	sv.set_camera_slot(3, 0)
	sv.block[SaveData.O_CAMERA + 4] = 0
	PlayerCamera.load_save(sv)
	th.check_eq("load_save at stage start (bad transition keeps the default)", [PlayerCamera.slots, PlayerCamera.transition], [[3, 1, 2, 0], 3])
	await process_frame
	# entry: the Settings list row (page 0x38 -> 0x3a)
	var h := HelpOptions.create(sv, false, HelpOptions.Mode.SETTINGS)
	root.add_child(h)
	await process_frame
	var rows: Array = h.list.rows
	var ci := -1
	for i in rows.size():
		if rows[i].id == "camera":
			ci = i
	th.check_eq("Settings list: Camera Settings row enabled", [ci, h.list.is_enabled(ci)], [4, true])
	h._on_confirm(ci)
	th.check_eq("A opens Camera Settings", h.sub is CameraSettings, true)
	h.sub.commit()
	await process_frame
	await process_frame
	th.check_eq("Done returns to the list", [h.sub == null, h.list.active], [true, true])
	h.queue_free()
	await process_frame
	PlayerCamera.slots = PlayerCamera.SLOTS_DEFAULT.duplicate()
	PlayerCamera.transition = PlayerCamera.TRANSITION_DEFAULT
	th.finish()
