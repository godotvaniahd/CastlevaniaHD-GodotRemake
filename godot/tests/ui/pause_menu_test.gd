# Headless test: godot --headless --path godot --script res://tests/ui/pause_menu_test.gd
# Pause menu layout (exe 1080p x 2/3), open / close slide at 12 / s, Start / B / Resume close, pen anims, row sounds and popups
# (docs/menus/pause.md, MN-pause-1..3).
extends SceneTree
var th := TestHarness.new(self)
var exited := 0

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var root_n := Node2D.new()
	root.add_child(root_n)
	await process_frame
	var sm := StageMenu.new()
	root_n.add_child(sm)
	sm.setup(Node2D.new(), Hud.new())
	var pm := sm.open_pause()
	th.check_eq("opens: p 0, opening, mode 1", [pm.p, pm.state, GameInput.menu_mode], [0.0, PauseMenu.State.OPENING, 1])
	th.check_eq("only the cursor while opening", [pm.list.active, pm.list.cursor_only], [true, true])
	# PS3-pause-1: from the first frame the cursor moves (SE kind 1); a confirm in the same frame does nothing
	SePlayer.played.clear()
	th.check_eq("PS3-pause-1: menu_down while opening moves the index", [pm.list.handle("menu_down"), pm.list.index], [true, 1])
	th.check_eq("PS3-pause-1: SE kind 1", SePlayer.played, ["SE_SYS_CURSOL2"])
	SePlayer.played.clear()
	th.check_eq("PS3-pause-1: confirm / cancel while opening do nothing", [pm.list.handle("menu_ok"), pm.list.handle("menu_cancel"), pm.state, SePlayer.played], [false, false, PauseMenu.State.OPENING, []])
	pm.list.handle("menu_up")
	SePlayer.played.clear()
	for i in 4:
		pm.advance(1.0 / 60.0)
	th.check_eq("4 frames: not open yet", [pm.is_open(), pm.p < 1.0], [false, true])
	pm.advance(1.0 / 60.0)
	th.check_eq("5 frames at 60 fps: fully open (1/12 s)", [pm.is_open(), pm.p, pm.list.active], [true, 1.0, true])
	# layout at p = 1 (720p)
	_near("panel rect", [pm.panel.position, pm.panel.size], [Vector2(384, 210.67), Vector2(512, 298.66)], 0.02)
	th.check_eq("panel colour black alpha 192", pm.panel.color, Color(0, 0, 0, 192.0 / 255.0))
	_near("corners", [pm.corner_ul.position, pm.corner_dr.position], [Vector2(384, 210.67), Vector2(896, 509.33)], 0.02)
	th.check_eq("corner anims", [str(pm.corner_ul.animation), str(pm.corner_dr.animation)], ["a000", "a002"])
	_near("row 0 / 5 text bottoms", [PauseMenu.row_baseline(0, 1.0), PauseMenu.row_baseline(5, 1.0)], [274.67, 434.67], 0.01)
	th.check_eq("row x", PauseMenu.ROW_X, 426.67)
	_near("row px 30.4 (38 x 0.8, as wide as in the capture)", PauseMenu.ROW_PX, 30.4, 0.01)
	_near("pen y row 0 / 5", [PauseMenu.pen_y(0, 1.0), PauseMenu.pen_y(5, 1.0)], [264.0, 424.0], 0.01)
	_near("pen position", pm.pen.position, Vector2(426.67, 264.0), 0.01)
	_near("legend baseline / glyph centre", [PauseMenu.legend_baseline(1.0), PauseMenu.glyph_center_y(1.0)], [477.33, 469.33], 0.01)
	_near("MN-pause-7: legend garricob scale 0.8 of its native 26 px = 20.8 px", PauseMenu.legend_scale() * 26.0, Vector2(20.8, 20.8), 0.01)
	_near("legend x",[PauseMenu.GLYPH_A.x, PauseMenu.GLYPH_B.x, PauseMenu.LEGEND_X[0], PauseMenu.LEGEND_X[1]], [506.67, 677.33, 522.67, 693.33], 0.001)
	th.check_eq("six rows", pm.list.rows.map(func(r): return r.text), ["Resume Game", "Help & Options", "Achievements", "Leaderboards", "Download Content", "Exit Game"])
	# p scales the offsets from the screen centre
	_near("half height / row 0 at p 0.5", [PauseMenu.half_h(0.5), PauseMenu.row_baseline(0, 0.5)], [74.665, 360.0 - 42.665], 0.01)
	th.check_eq("pen hides while the half height <= 21.33", [PauseMenu.half_h(0.14) > PauseMenu.PEN_HIDE, PauseMenu.half_h(0.15) > PauseMenu.PEN_HIDE], [false, true])
	# pen anim per row
	th.check_eq("pen anim row 0", str(pm.pen.animation), "a004")
	pm.list.move(1)
	th.check_eq("row 1 still pen1", str(pm.pen.animation), "a004")
	pm.list.move(1)
	th.check_eq("row 2 pen2", str(pm.pen.animation), "a005")
	pm.list.move(-1)
	th.check_eq("row 1 pen1 again", str(pm.pen.animation), "a004")
	pm.list.move(-1)
	pm.list.move(-1)   # wraps to row 5
	th.check_eq("wrap to row 5", [pm.list.index, str(pm.pen.animation)], [5, "a005"])
	pm.list.index = 0
	# rows: sounds + popups
	SePlayer.played.clear()
	pm.list.index = 2
	pm.list.confirm()
	th.check_eq("Achievements: SE kind 3 only, pen -> anim 6", [SePlayer.played, str(pm.pen.animation), sm.pen_broken], [["SE_SYS_NG"], "a006", true])
	th.check_eq("still open", [is_instance_valid(pm), GameInput.menu_mode], [true, 1])
	SePlayer.played.clear()
	pm.list.index = 3
	pm.list.confirm()
	th.check_eq("Leaderboards: sign-in box, no row SE", [pm.popup != null, pm.popup.message, pm.popup.ok_only, SePlayer.played], [true, "You must sign in to Xbox LIVE\nto choose this mode.", true, ["SE_SYS_POPUP"]])
	pm.popup.list.confirmed.emit(0)
	await process_frame
	th.check_eq("after the box the list is active again", [pm.popup, pm.list.active], [null, true])
	SePlayer.played.clear()
	pm.list.index = 4
	pm.list.confirm()
	th.check_eq("Download Content: box + SE kind 3", [pm.popup != null, pm.popup.message, SePlayer.played], [true, "You must sign in to Xbox LIVE\nto choose this mode.", ["SE_SYS_NG", "SE_SYS_POPUP"]])
	pm.popup.list.cancelled.emit()
	await process_frame
	SePlayer.played.clear()
	pm.list.index = 1
	pm.list.confirm()
	th.check_eq("Help & Options: SE kind 4, the panel makes way (24 / s), no input", [SePlayer.played, pm.state, pm.list.cursor_only], [["SE_SYS_CURSOL2", "SE_SYS_OK2"], PauseMenu.State.BOOK_OUT, true])
	th.check_eq("PS3-pause-1: BOOK_OUT: cursor moves, confirm does nothing", [pm.list.handle("menu_down"), pm.list.handle("menu_ok")], [true, false])
	pm.list.handle("menu_up")
	pm.advance(1.0 / 60.0)
	_near("p after 1 frame at 24 / s", pm.p, 0.6, 0.001)
	pm.advance(1.0 / 60.0)
	pm.advance(1.0 / 60.0)
	th.check_eq("p 0: the in-stage book on page 0x34", [pm.state, pm.book != null, pm.book.in_stage if pm.book else false], [PauseMenu.State.BOOK, true, true])
	await process_frame
	th.check_eq("book rows", pm.book.list.rows.map(func(r): return r.text), ["How to Play", "Controls", "Settings", "Monster Compendium", "Item Compendium"])
	pm.book._on_back()   # B in the book: it closes, the panel grows back
	th.check_eq("book gone, panel coming back", [pm.book, pm.state], [null, PauseMenu.State.BOOK_IN])
	for i in 3:
		pm.advance(1.0 / 60.0)
	th.check_eq("panel open again with input", [pm.state, pm.p, pm.list.active], [PauseMenu.State.OPEN, 1.0, true])
	# Resume: SE kind 0, menu mode 0 on the close frame, then the 1/12 s slide
	SePlayer.played.clear()
	pm.list.index = 0
	pm.list.confirm()
	th.check_eq("Resume: SE kind 0, mode 0 at once, closing", [SePlayer.played, GameInput.menu_mode, pm.state], [["SE_SYS_CANSEL"], 0, PauseMenu.State.CLOSING])
	pm.advance(1.0 / 60.0)
	_near("closing p after 1 frame", pm.p, 0.8, 0.001)
	th.check_eq("while closing: the cursor moves (kind 1), confirm does nothing", [pm.list.handle("menu_down"), pm.list.handle("menu_ok"), pm.list.handle("menu_cancel")], [true, false, false])
	for i in 5:
		pm.advance(1.0 / 60.0)
	await process_frame
	th.check_eq("gone after 5 frames", is_instance_valid(pm), false)
	# Start closes from any row; the pen stays on anim 6 in the next pause of the same stage
	pm = sm.open_pause()
	th.check_eq("pen_broken is carried over", str(pm.pen.animation), "a006")
	for i in 5:
		pm.advance(1.0 / 60.0)
	pm.list.index = 3
	SePlayer.played.clear()
	var ev := InputEventAction.new()
	ev.action = "pause"
	ev.pressed = true
	pm._unhandled_input(ev)
	th.check_eq("Start closes: SE kind 0, mode 0", [SePlayer.played, GameInput.menu_mode, pm.state], [["SE_SYS_CANSEL"], 0, PauseMenu.State.CLOSING])
	pm.queue_free()
	await process_frame
	# B closes
	pm = sm.open_pause()
	for i in 5:
		pm.advance(1.0 / 60.0)
	SePlayer.played.clear()
	pm.list.handle("menu_cancel")
	th.check_eq("B closes: SE kind 0, mode 0", [SePlayer.played, GameInput.menu_mode, pm.state], [["SE_SYS_CANSEL"], 0, PauseMenu.State.CLOSING])
	pm.queue_free()
	await process_frame
	# the stage result closes the pause by itself
	pm = sm.open_pause()
	for i in 5:
		pm.advance(1.0 / 60.0)
	sm.stage_ended()
	th.check_eq("stage end closes the pause", [pm.state, GameInput.menu_mode], [PauseMenu.State.CLOSING, 0])
	pm.queue_free()
	await process_frame
	# opened after the stage end (0x825ab338 state 2 has no gate): it slides open and the first update of the open state closes it (0x825ab6a8: stage flag bit 0x40 is clear)
	pm = sm.open_pause()
	th.check("after the stage end Start still opens it", pm != null)
	for i in 8:
		pm.advance(1.0 / 60.0)
	th.check_eq("and it closes itself at once", [pm.state, GameInput.menu_mode], [PauseMenu.State.CLOSING, 0])
	pm.queue_free()
	await process_frame
	sm.ended = false   # the next checks play in a running stage
	# Exit Game: popup, No stays, Yes exits
	sm.exit_requested.connect(func(): exited += 1)
	pm = sm.open_pause()
	for i in 5:
		pm.advance(1.0 / 60.0)
	pm.list.index = 5
	pm.list.confirm()
	th.check_eq("exit asks first", [pm.popup != null, pm.popup.message], [true, "Any unsaved data will be lost. Are you sure?"])
	pm.popup.list.confirmed.emit(1)
	await process_frame
	th.check_eq("No: stays open, no exit", [exited, pm.state, GameInput.menu_mode], [0, PauseMenu.State.OPEN, 1])
	pm.list.confirm()
	pm.popup.list.confirmed.emit(0)
	th.check_eq("Yes: exit requested", exited, 1)
	pm.queue_free()
	await process_frame
	GameInput.menu_mode = 0   # Simulate entering a new stage after Exit Game.
	sm.pen_broken = false
	sm.setup(sm.player, sm.hud, 2)
	pm = sm.open_pause()
	pm.advance(0.1)
	for i in 3:
		pm.list.handle("menu_down")
	th.check_eq("multiplayer row 3 keeps the first pen", [pm.list.index, str(pm.pen.animation)], [3, "a004"])
	pm.list.handle("menu_up")
	pm.list.confirm()
	th.check_eq("selecting a late row keeps the multiplayer pen", [sm.pen_broken, str(pm.pen.animation)], [true, "a004"])
	sm.stage_ended()
	pm.queue_free()
	await process_frame
	pm = sm.open_pause()
	th.check_eq("multiplayer pen survives reopening", str(pm.pen.animation), "a004")
	sm.stage_ended()
	sm.player.free()
	sm.hud.free()
	th.finish()

func _near(name: String, got, want, tol: float) -> void:
	var ok := true
	if got is Array:
		for i in got.size():
			ok = ok and _close(got[i], want[i], tol)
	else:
		ok = _close(got, want, tol)
	th.check(name, ok, "" if ok else "got %s want %s" % [got, want])

func _close(a, b, tol: float) -> bool:
	if a is Vector2:
		return a.distance_to(b) <= tol
	return absf(a - b) <= tol
