# Headless test: godot --headless --path godot --script res://tests/ui/main_menu_test.gd
# Main menu fix list MN-main-menu-1..5 (docs/menus/main-menu.md): layout, Help hint, start row, B popup, Exit Game confirm.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var mm := MainMenu.new()
	root.add_child(mm)
	await process_frame
	# MN-main-menu-1: layout
	var l := mm.list
	th.check_near("row 0 text x", l.position.x + l.text_x, 842.67, 0.05)
	th.check_near("row 0 bottom", l.position.y + l.row_y(0) + l.row_h * 0.5 + MainMenu.BASE_TO_CENTER, 155.33, 0.05)
	th.check_near("row 3 bottom", l.position.y + l.row_y(3) + l.row_h * 0.5 + MainMenu.BASE_TO_CENTER, 155.33 + 47.33 * 3, 0.05)
	th.check_near("pen nib x", l.position.x + l.pen_x, 829.33, 0.05)
	th.check_near("glyph scale x", l.text_scale.x, 0.9, 0.001)
	th.check_near("glyph scale y", l.text_scale.y, 1.0, 0.001)
	th.check_near("spacing -120 = -2 font px x text scale 0.9", l.tracking, -1.8, 0.001)
	th.check_near("red copy offset x", l.red_offset.x, -0.67, 0.01)
	th.check_near("red copy offset y", l.red_offset.y, -0.67, 0.01)
	th.check_near("hint baseline", mm.hint_label.position.y + mm.hint_label.pivot_offset.y, 58.0, 0.05)
	th.check_near("hint centre x", mm.hint_label.position.x + mm.hint_label.size.x * 0.5, 640.0, 0.05)
	th.check_eq("hint px 38 scaled 0.8333 x 0.9333 (31.67 x 35.47)", [mm.hint_label.get_theme_font_size("font_size"), mm.hint_label.scale], [38, MenuFrame.HINT_SCALE])
	th.check_near("legend x", mm.legend[0][2].x + 24.0, 885.33, 0.05)
	th.check_near("legend bottom 0", mm.legend[0][2].y + 10.0, 624.67, 0.05)
	th.check_near("legend bottom 1", mm.legend[1][2].y + 10.0, 656.67, 0.05)
	# MN-main-menu-2: hint
	l.handle("menu_down")
	l.handle("menu_down")
	th.check_eq("Help & Options hint", mm.hint_label.text, "Change settings or learn how to play the game.")
	# MN-main-menu-3: start row
	th.check_eq("start row lobby", MainMenu.start_row("lobby"), 0)
	th.check_eq("start row online", MainMenu.start_row("online"), 1)
	th.check_eq("start row help", MainMenu.start_row("help"), 2)
	th.check_eq("start row other", MainMenu.start_row("title"), 0)
	for c in [["lobby", 0], ["online", 1], ["help", 2], ["", 0]]:
		var m2 := MainMenu.new()
		m2.from = c[0]
		root.add_child(m2)
		await process_frame
		th.check_eq("cursor from " + c[0], m2.list.index, c[1])
		th.check_eq("hint from " + c[0], m2.hint_label.text, MainMenu.ROWS[c[1]].hint)
		m2.queue_free()
	mm.queue_free()
	await process_frame
	# MN-main-menu-4: B popup
	var m := MainMenu.new()
	root.add_child(m)
	await process_frame
	var got := []
	m.exit_game.connect(func(): got.append("exit"))
	m.to_title.connect(func(): got.append("title"))
	m.list.handle("menu_cancel")
	th.check_eq("B opens popup", m.popup != null, true)
	th.check_eq("popup text", m.popup.message, "Return to the title screen?")
	th.check_eq("lobby popup type 2 (A Yes / B No, no cursor)", m.popup.lobby_type, LobbyPopup.TYPE_YES_NO)
	m.popup.press("menu_ok")   # inside 0.3 s: ignored
	th.check_eq("A before 0.3 s does nothing", m.popup != null and not m.popup.is_queued_for_deletion(), true)
	th.check_eq("list inactive", m.list.active, false)
	m.popup.press("menu_cancel", true)   # B = No
	await process_frame
	th.check_eq("No closes", m.popup, null)
	th.check_eq("still main menu, list active", m.list.active, true)
	th.check_eq("nothing emitted", got, [])
	m.list.handle("menu_cancel")
	m.popup.press("menu_cancel", true)   # B in the popup = No
	await process_frame
	th.check_eq("B closes", m.popup, null)
	th.check_eq("nothing emitted 2", got, [])
	m.list.handle("menu_cancel")
	m.popup.press("menu_ok", true)   # Yes
	await process_frame
	th.check_eq("Yes -> title", got, ["title"])
	# PS3-main-menu-2: Yes saves first; to_title only after the SaveMessage is done (No on "Create save data now?" = nothing written)
	SaveData._booted = true
	SaveData.save_exists = false
	got.clear()
	m.list.handle("menu_cancel")
	m.popup.press("menu_cancel", true)
	await process_frame
	th.check_eq("No does not save", m.find_children("*", "SaveMessage", true, false).size(), 0)
	m.list.handle("menu_cancel")
	m.popup.press("menu_ok", true)
	await process_frame
	var sm := m.find_children("*", "SaveMessage", true, false)
	th.check_eq("Yes shows a SaveMessage", sm.size(), 1)
	th.check_eq("no title yet", got, [])
	sm[0].answered.emit(2)   # No on "Create save data now?"
	await process_frame
	th.check_eq("title after the save message", got, ["title"])
	SaveData._booted = false
	got.clear()
	got.append("title")
	# MN-main-menu-5: Exit Game confirm
	m.list.index = 3
	m.list.check_on_confirm = false
	m.list.handle("menu_ok")
	th.check_eq("exit popup", m.popup != null and m.popup.message == "Any unsaved data will be lost.\nAre you sure?", true)
	th.check_eq("not quit yet", got, ["title"])
	m.popup.list.handle("menu_down")
	m.popup.list.handle("menu_ok")
	await process_frame
	th.check_eq("No keeps playing", got, ["title"])
	m.list.handle("menu_ok")
	m.popup.list.handle("menu_ok")
	await process_frame
	th.check_eq("Yes quits", got, ["title", "exit"])
	m.queue_free()
	# scene flow: lobby B -> main menu with Single Player selected; Yes on the B popup -> title
	var f := SceneFlow.new()
	root.add_child(f)
	await process_frame
	f.go("lobby")
	f.current.to_main_menu.emit()
	th.check_eq("lobby back -> row 0", f.current.list.index, 0)
	f.go("online")
	f.current.to_main_menu.emit()
	th.check_eq("online B -> leave page", f.current_name, "network_error")
	await th.wait_until(func(): return f.current_name == "main_menu", 240, "leave page -> main menu")
	th.check_eq("online back -> Multiplayer", f.current.list.index, 1)
	f.current.list.handle("menu_cancel")
	f.current.popup.press("menu_ok", true)
	await process_frame
	th.check_eq("B popup Yes -> title", f.current_name, "title")
	th.finish()
