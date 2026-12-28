# Window Settings page 0x16 (docs/menus/window-settings.md MN-window-settings-1..7): column switch, wrap, value <-> byte, transparency = BG alpha
# only, fresh-press wrap vs held stop, edit B restores, Defaults written at once, save only when a word changed, hint per row, 50 ms edit repeat,
# the game's windows (ActionPrompt / PhraseBubble) take the colours, entry from the Settings list.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var sv := SaveData.new_game()
	SaveData.set_current(sv)
	th.check_eq("byte <-> value: 1 -> 3 -> 1, 60 -> 153 -> 60, 100 -> 255", [WindowSettings.to_byte(1), WindowSettings.to_value(3), WindowSettings.to_byte(60), WindowSettings.to_value(153), WindowSettings.to_byte(100)], [3, 1, 153, 60, 255])
	th.check_eq("selection sample window: the bottom row has the small tail (BG 40, frame 30) in the middle (0x823f6788 bytes 0x4e..0x67)", WindowSettings.preview_rows(0)[3],
		[[33, 23, 1], [38, 28, 5], [40, 30, 1], [38, 28, 5], [34, 24, 1]])
	th.check_eq("every sample row is 13 tiles wide", [0, 1].map(func(c: int) -> Array: return WindowSettings.preview_rows(c).map(func(r: Array) -> int: return r.reduce(func(a: int, x: Array) -> int: return a + x[2], 0))), [[13, 13, 13, 13], [13, 13, 13, 13]])
	var w := WindowSettings.create(sv)
	root.add_child(w)
	await process_frame
	var shown := []
	for col in 2:
		var a := []
		for l in 7:
			a.append(w.value_of(col, l))
		shown.append(a)
	th.check_eq("defaults shown (capture menus_window_01)", shown, [[100, 70, 0, 0, 20, 100, 60], [0, 40, 100, 100, 100, 100, 100]])
	th.check_eq("static widgets from the exe table: 74, title scale 1.5 (MN-window-settings-8), tracking -100, centred at (816, 202)", [w.table.count(), w.table.at(1).sx, w.table.at(1).tracking, w.table.at(1).x, w.table.at(1).y], [74, 1.5, -100.0, 816.0, 202.0])
	th.check_eq("hint row 0", w.hint_label.text, "Adjust the window frame color.")
	w.handle("menu_up")
	th.check_eq("up from row 0 wraps to Done", [w.row, w.hint_label.text], [8, "Accept these settings and exit."])
	w.handle("menu_right")
	th.check_eq("right on Done -> display Defaults", [w.row, w.hint_label.text], [16, "Restore the default settings."])
	w.handle("menu_down")
	th.check_eq("down from 16 wraps to 9", w.row, 9)
	w.handle("menu_up")
	w.handle("menu_left")
	th.check_eq("left on 16 -> 7", w.row, 7)
	w.handle("menu_up")
	th.check_eq("row 6 hint", [w.row, w.hint_label.text], [6, "Adjust window transparency."])
	w.handle("menu_up")
	w.handle("menu_up")
	w.handle("menu_up")
	th.check_eq("row 3 hint", [w.row, w.hint_label.text], [3, "Adjust the window background color."])
	# edit the selection transparency (row 6)
	w.handle("menu_down")
	w.handle("menu_down")
	w.handle("menu_down")
	w.handle("menu_ok")
	th.check_eq("A on a colour row: edit mode, 50 ms repeat", [w.editing, MenuInput.rate_ms()], [true, 50.0])
	w.handle("menu_right")
	th.check_eq("transparency edits only the BG alpha", [w.words[1], w.words[0]], [0x0033ff00 | WindowSettings.to_byte(61), 0xffb300ff])
	th.check_eq("the increase pulses the right marker", [w.markers[6][1].pulse_t > 0.0, w.markers[6][0].pulse_t > 0.0], [true, false])
	th.check_eq("options untouched while editing", sv.window_color(1), Color8(0x00, 0x33, 0xff, 0x99))
	w.handle("menu_cancel")
	th.check_eq("B in edit: page words back from the options, repeat back", [w.editing, w.words[1], MenuInput.rate_ms() != 50.0], [false, 0x0033ff99, true])
	# row 0 (selection frame R) = 100: held right stops, fresh right wraps to 0
	for i in 6:
		w.handle("menu_up")
	w.handle("menu_ok")
	w.handle("menu_right", false)
	th.check_eq("held repeat stops at 100", w.value_of(0, 0), 100)
	w.handle("menu_right", true)
	th.check_eq("fresh press wraps 100 -> 0 (left marker pulses)", [w.value_of(0, 0), w.markers[0][0].pulse_t > 0.0], [0, true])
	w.handle("menu_left", false)
	th.check_eq("held left at 0 stops", w.value_of(0, 0), 0)
	w.handle("menu_left", true)
	w.handle("menu_left", true)
	th.check_eq("fresh left wraps 0 -> 100, then 99", w.value_of(0, 0), 99)
	w.handle("menu_ok")
	th.check_eq("A in edit writes the options", [w.editing, sv._r32(SaveData.O_WINDOW_COLORS)], [false, 0xfdb300ff])
	th.check_eq("a changed word -> changed", w.changed(), true)
	# Defaults of the left column: written at once
	for i in 2:
		w.handle("menu_up")
	th.check_eq("row 7 Defaults", w.row, 7)
	w.handle("menu_ok")
	th.check_eq("Defaults restores the column in the options at once", [sv._r32(SaveData.O_WINDOW_COLORS), w.changed()], [0xffb300ff, false])
	# display column edit + preview follows the working values
	w.handle("menu_right")
	w.handle("menu_up")
	th.check_eq("display transparency row 15", w.row, 15)
	w.handle("menu_ok")
	w.handle("menu_left")
	th.check_eq("display BG alpha edited in the page", [w.words[3] & 0xff, sv.window_color(3).a8], [WindowSettings.to_byte(99), 255])
	w.handle("menu_ok")
	th.check_eq("committed to the options", sv.window_color(3).a8, WindowSettings.to_byte(99))
	var got := []
	w.closed.connect(func(ch): got.append(ch))
	await w.leave()
	th.check_eq("leave with a changed word: closed(true)", got, [true])
	await process_frame
	var w2 := WindowSettings.create(sv, true)
	root.add_child(w2)
	await process_frame
	var got2 := []
	w2.closed.connect(func(ch): got2.append(ch))
	w2.handle("menu_cancel")
	await process_frame
	th.check_eq("B without a change: closed(false)", got2, [false])
	# the game's windows use the colours
	sv._w32(SaveData.O_WINDOW_COLORS, 0x11223344)
	sv._w32(SaveData.O_WINDOW_COLORS + 4, 0x55667788)
	sv._w32(SaveData.O_WINDOW_COLORS + 8, 0x99aabbff)
	sv._w32(SaveData.O_WINDOW_COLORS + 12, 0xccddee80)
	var ap := ActionPrompt.new("Open chest")
	root.add_child(ap)
	th.check_eq("ActionPrompt: fill = selection BG, border = selection frame", [ap.window.bg, ap.window.edge], [Color8(0x55, 0x66, 0x77, 0x88), Color8(0x11, 0x22, 0x33, 0x44)])
	sv._w32(SaveData.O_WINDOW_COLORS + 4, 0x010203ff)
	ap.window.open()
	ap.window.step(0.01)
	th.check_eq("ActionPrompt re-reads on each open", ap.window.bg, Color8(1, 2, 3, 255))
	var host := Node2D.new()
	var pl := Node2D.new()
	host.add_child(pl)
	root.add_child(host)
	var pb := PhraseBubble.show_for(pl, "Hi")
	th.check_eq("PhraseBubble: fill = display BG, border = display frame", [pb.window.bg, pb.window.edge], [Color8(0xcc, 0xdd, 0xee, 0x80), Color8(0x99, 0xaa, 0xbb, 0xff)])
	host.queue_free()
	ap.queue_free()
	await process_frame
	# entry: the Settings list row (page 0x38 -> 0x16)
	var h := HelpOptions.create(sv, false, HelpOptions.Mode.SETTINGS)
	root.add_child(h)
	await process_frame
	var wi := -1
	for i in h.list.rows.size():
		if h.list.rows[i].id == "window":
			wi = i
	th.check_eq("Settings list: Window Settings row enabled", [wi, h.list.is_enabled(wi)], [2, true])
	h.list.index = wi
	h._on_confirm(wi)
	th.check_eq("A opens Window Settings", h.sub is WindowSettings, true)
	h.sub.leave()
	await process_frame
	await process_frame
	th.check_eq("Done returns to the list on row 2", [h.sub == null, h.list.active, h.list.index], [true, true, 2])
	h.queue_free()
	await process_frame
	th.finish()
