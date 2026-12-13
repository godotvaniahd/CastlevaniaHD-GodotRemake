# Headless test: godot --headless --path godot --script res://tests/ui/pause_phrases_test.gd
# Pause menu (Start), Exit Game popup, phrase wheel (Back) with bubble + voice cue, menu mode lock, solo give-up combo (M3/04).
extends SceneTree
var th := TestHarness.new(self)
var exited := 0

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var root_n := Node2D.new()
	root.add_child(root_n)
	await process_frame
	var pl := Node2D.new()
	pl.position = Vector2(100, 200)
	root_n.add_child(pl)
	var hud := Hud.new()
	var sm := StageMenu.new()
	root_n.add_child(sm)
	sm.setup(pl, hud)
	sm.exit_requested.connect(func(): exited += 1)
	th.check_eq("mode 0 at start", GameInput.menu_mode, 0)
	th.check_eq("gameplay input reads when mode 0", GameInput.axis("left", "right"), Input.get_axis("left", "right"))
	var pm := sm.open_pause()
	th.check_eq("pause opens, menu mode 1", [pm != null, GameInput.menu_mode], [true, 1])
	th.check_eq("no second menu while mode 1", [sm.open_pause(), sm.open_phrases()], [null, null])
	th.check_eq("held() blocked while in menu", GameInput.held("jump"), false)
	pm.close()
	th.check_eq("close: mode 0 at the first frame", GameInput.menu_mode, 0)
	pm.queue_free()
	await process_frame
	# Exit Game popup (pause_menu_test.gd covers the pause layout, rows and slide)
	pm = sm.open_pause()
	pm.list.confirmed.emit(5)
	th.check_eq("exit asks first", [pm.popup != null, pm.popup.message], [true, "Any unsaved data will be lost. Are you sure?"])
	th.check_eq("popup default is Yes", pm.popup.list.index, 0)
	pm.popup.list.confirmed.emit(1)
	await process_frame
	th.check_eq("No: menu stays, no exit", [exited, GameInput.menu_mode, is_instance_valid(pm)], [0, 1, true])
	pm.list.confirmed.emit(5)
	pm.popup.list.confirmed.emit(0)
	th.check_eq("Yes: exit requested", exited, 1)
	pm.close()
	pm.queue_free()
	await process_frame
	# phrase wheel (MN-pause-4): index = held direction, texts and voices in exe order
	var w := sm.open_phrases()
	th.check_eq("wheel opens, mode 1", [w != null, GameInput.menu_mode, w.index, w.saved_mode], [true, 1, 4, 0])
	th.check_eq("nine phrases in exe order", PhraseWheel.TEXTS, ["Hello", "Thanks", "Oops", "Good work", "Got it", "Sorry", "All yours", "Here", "Good-bye"])
	th.check_eq("voice table", PhraseWheel.VOICE_IDS, [0x64, 0x65, 0x67, 0x68, 0x6a, 0x66, 0x63, 0x62, 0x69])
	th.check_eq("index from the held direction", [PhraseWheel.index_for(false, false, false, false), PhraseWheel.index_for(true, false, false, false),
		PhraseWheel.index_for(true, false, false, true), PhraseWheel.index_for(false, false, true, false), PhraseWheel.index_for(false, true, false, true),
		PhraseWheel.index_for(true, true, true, true)], [4, 1, 2, 3, 8, 0])
	SePlayer.played.clear()
	w.advance(0.016, true, false, false, true)   # up-right held
	th.check_eq("up-right = index 2 Oops, voice 0x67 = CHAT_06, no move SE", [w.index, PhraseWheel.TEXTS[w.index], PhraseWheel.voice_cue(w.index), SePlayer.played], [2, "Oops", "VX_SOM_CHAT_06", []])
	w.advance(0.016)
	th.check_eq("released = index 4", w.index, 4)
	_near("open scale: 0 at 0, 0.4375 at 0.125 s, 0.75 at 0.25 s, 1 at 0.5 s", [PhraseWheel.open_scale(0.0), PhraseWheel.open_scale(0.125), PhraseWheel.open_scale(0.25), PhraseWheel.open_scale(0.5)], [0.0, 0.4375, 0.75, 1.0])
	w.t = 0.25
	th.check_eq("MN-pause-6: no ornament / pointer at t = 0.25", w.shows_ornament(), false)
	w.advance(0.6)
	th.check_eq("MN-pause-6: both drawn once the clock reaches 0.5", w.shows_ornament(), true)
	_near("card 4 top-left at s = 1", PhraseWheel.card_pos(4, 1.0), Vector2(517.33, 333.33))
	_near("card 0 / 8 top-left", [PhraseWheel.card_pos(0, 1.0), PhraseWheel.card_pos(8, 1.0)], [Vector2(261.33, 237.33), Vector2(773.33, 429.33)])
	w.advance(0.016, false, true, false, false)   # down = Here
	SePlayer.played.clear()
	w.handle("menu_ok")
	th.check_eq("A frame: mode restored, only the voice (no OK SE), flicker anims", [GameInput.menu_mode, SePlayer.played, str(w.corner_ul.animation), str(w.corner_dr.animation), w.sent], [0, ["VX_SOM_CHAT_01"], "a001", "a003", true])
	w.advance(0.2)
	th.check_eq("still there after 12 ticks", is_instance_valid(w) and not w.is_queued_for_deletion(), true)
	w.advance(0.06)
	await process_frame
	th.check_eq("gone after 15 ticks", is_instance_valid(w), false)
	var bubbles := root_n.get_children().filter(func(c): return c is PhraseBubble)
	th.check_eq("bubble shows the text", [bubbles.size(), bubbles[0].lines.map(func(l): return l.text)], [1, ["Here"]])
	th.check_eq("sent phrase voice (id 0x62)", SePlayer.played.back(), "VX_SOM_CHAT_01")
	th.check_eq("bubble life 2.2 s", PhraseBubble.LIFE, 2.2)
	# PS3-pause-3: the clock stops at a send
	w = sm.open_phrases()
	w.t = 0.2
	var s_before := w.scale_now()
	w.send()
	w.advance(0.1)
	th.check_eq("PS3-pause-3: clock frozen after a send", [w.t, w.scale_now() == s_before], [0.2, true])
	w.queue_free()
	await process_frame
	w = sm.open_phrases()
	SePlayer.played.clear()
	w.handle("menu_cancel")
	await process_frame
	th.check_eq("B closes the wheel at once without a phrase or SE", [GameInput.menu_mode, root_n.get_children().filter(func(c): return c is PhraseBubble).size(), SePlayer.played], [0, 1, []])
	# give-up combo
	th.check_eq("combo is six actions", sm.COMBO_ACTIONS.size(), 6)
	sm.step_combo(0.9, true)
	th.check_eq("0.9 s: no give-up", [sm.gave_up, hud.penalty_true], [false, 0.0])
	sm.step_combo(0.05, false)
	sm.step_combo(0.9, true)
	th.check_eq("release resets the timer", sm.gave_up, false)
	sm.step_combo(0.2, true)
	th.check_eq("1.0 s held: penalty = full limit", [sm.gave_up, hud.penalty_true], [true, Hud.TIME_LIMIT])
	th.finish()

func _near(name: String, got, want) -> void:
	var ok := true
	if got is Array:
		for i in got.size():
			ok = ok and _c(got[i], want[i])
	else:
		ok = _c(got, want)
	th.check(name, ok, "" if ok else "got %s want %s" % [got, want])

func _c(a, b) -> bool:
	if a is Vector2:
		return a.distance_to(b) <= 0.02
	return absf(a - b) <= 0.001
