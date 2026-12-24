# Help & Options page 0x34 from the exe (docs/menus/help-options.md): widget layout, hints, legend, wrap, B, in-stage flag.
extends SceneTree
var th := TestHarness.new(self)

func _near(name: String, got, want, tol := 0.01) -> void:
	var ok := false
	if got is Vector2:
		ok = got.distance_to(want) <= tol
	else:
		ok = absf(float(got) - float(want)) <= tol
	th.check(name, ok, "" if ok else "got %s want %s" % [got, want])

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	SaveData.set_current(SaveData.new_game())
	var h := HelpOptions.create(SaveData.current())
	root.add_child(h)
	await process_frame
	th.check_eq("rows (16/434, 237, 236, 52, 7)", h.list.rows.map(func(r): return r.text), ["How to Play", "Controls", "Settings", "Monster Compendium", "Item Compendium"])
	th.check_eq("hints (16/537, 193, 538, 573, 574)", h.list.rows.map(func(r): return r.hint), ["View instructions on how to play.", "View the game's controls.", "Change various game options.", "View a list of monsters you have encountered in the game.", "View a list of items you have obtained."])
	th.check_eq("cursor starts on row 0 (How to Play)", [h.list.index, h.hint_label.text], [0, "View instructions on how to play."])
	# How to Play (pages 0x35 / 0x36)
	h._open_how_to_play(false)
	await process_frame
	var tl: HowToPlay = h.htp
	th.check_eq("topic list: 13 topics, hint", [tl.list.rows.size(), tl.list.rows[0].text, tl.list.rows[12].text, tl.hint_label.text], [13, "The Grimoire", "Dual Crush", "Select an item to see more info."])
	_near("row 0 text bottom (340 x 2/3)", tl.list.position.y + tl.list.row_y(0) + tl.list.row_h * 0.5 + 0.35 * 32, 226.67)
	_near("pen nib (540, 326) x 2/3 on row 0", Vector2(tl.list.position.x + tl.list.pen_x, tl.list.position.y + tl.list.row_y(0) + tl.list.row_h * 0.5 + tl.list.pen_dy), Vector2(360, 217.33), 0.02)
	tl.list.index = 12
	tl.list.handle("menu_down", false)
	th.check_eq("held down at the last topic: no wrap", tl.list.index, 12)
	tl.list.handle("menu_down", true)
	th.check_eq("fresh down at the last topic: wraps to 0", tl.list.index, 0)
	h._open_topic(1, false)
	await process_frame
	var tp: HowToPlayTopic = h.htp
	th.check_eq("topic page: Double Jump, play15_L0, LB + RB shown", [tp.topic, tp.pic_l != null, tp.lb.visible, tp.rb.visible], [1, true, true, true])
	th.check_eq("body 16/326", HowToPlay.body_text(1).begins_with("This allows you to jump"), true)
	var flips := []
	tp.flip.connect(func(to): flips.append(to))
	var ev := InputEventAction.new()
	ev.action = "menu_rb"
	ev.pressed = true
	tp._unhandled_input(ev)
	th.check_eq("RB before 0.15 s: nothing", flips, [])
	tp.age = 0.2
	tp._unhandled_input(ev)
	await process_frame
	th.check_eq("RB after 0.15 s: next topic (Treasure Chests), remembered", [flips, (h.htp as HowToPlayTopic).topic, HowToPlay.last_topic], [[2], 2, 2])
	(h.htp as HowToPlayTopic).closed.emit()
	await process_frame
	th.check_eq("B on a topic: back to the list on that topic", [h.htp is HowToPlay, (h.htp as HowToPlay).list.index], [true, 2])
	(h.htp as HowToPlay).closed.emit()
	await process_frame
	th.check_eq("B on the list: back to Help & Options", [h.htp, h.list.active], [null, true])
	h.list.index = 1
	_near("row 0 text x (1300 x 2/3)", h.list.position.x + h.list.text_x, 866.67)
	_near("row 0 text bottom (470 x 2/3)", h.list.position.y + h.list.row_y(0) + h.list.row_h * 0.5 + 13.3, 313.33)
	_near("row 4 text bottom (726 x 2/3)", h.list.position.y + h.list.row_y(4) + h.list.row_h * 0.5 + 13.3, 484.0)
	_near("glyph scale 1.2 x 1.4 (x 2/3)", h.list.text_scale, Vector2(0.8, 0.9333), 0.001)
	_near("pen nib x (1280 x 2/3)", h.list.position.x + h.list.pen_x, 853.33)
	_near("red copy (-1, -1) x 2/3", h.list.red_offset, Vector2(-0.6667, -0.6667), 0.001)
	_near("legend OK glyph cell (1300, 803) x 2/3", h.legend[0][2] + Vector2(-12, -14.67), Vector2(866.67, 535.33), 0.02)
	_near("legend Back glyph cell (1540, 803) x 2/3", h.legend[1][2] + Vector2(-12, -14.67), Vector2(1026.67, 535.33), 0.02)
	th.check_eq("page pictures play_L0 / play_R0", [h.pic_l != null, h.pic_r != null], [true, true])
	_near("title from the exe table: scale 1.5, tracking -100 -> -1 px at 1080p, centre (544, 383.33)", Vector2(h.table.scale_of(1).x, h.table.tracking(1)), Vector2(1.0, -2.0 / 3.0), 0.001)
	_near("title position (816, 575) x 2/3 (static init 0x82811db0)", h.table.pos(1), Vector2(544, 383.33), 0.01)
	th.check_eq("not in a stage by default", h.in_stage, false)
	# wrap: up from row 0 lands on row 4 (the greyed rows are skipped by the cursor rule of MenuList only if disabled-skipping is on)
	h.list.index = 2
	h.list.handle("menu_down")
	h.list.handle("menu_down")
	h.list.handle("menu_down")
	th.check_eq("down from row 4 wraps to row 0", h.list.index, 0)
	# Controls overlay (0x825a8570, docs/menus/controls.md)
	h.list.index = 1
	h.list.confirm()
	th.check_eq("Controls: overlay at once, list waits", [h.controls != null, h.list.active], [true, false])
	var o: ControlsOverlay = h.controls
	th.check_eq("default labels: X Attack 1, Y Attack 2, B Hunter Skills, A Jump, RB Personal Skill, RT Confirm action, LT Use item, LB Back-dash, Back Phrases",
		[o.label_text(4), o.label_text(5), o.label_text(3), o.label_text(10), o.label_text(12), o.label_text(13), o.label_text(8), o.label_text(9), o.label_text(6)],
		["Attack 1", "Attack 2", "Hunter Skills", "Jump", "Personal Skill", "Confirm action", "Use item", "Back-dash", "Phrases"])
	_near("title anchor (459, 54) x 1.5 + (448, 118), x 2/3", ControlsOverlay.label_at(11), Vector2(757.67, 132.67), 0.02)
	_near("Back anchor", ControlsOverlay.label_at(14), Vector2(973.67, 668.67), 0.02)
	_near("B glyph source begins at the final sixth", ControlsOverlay.B_SOURCE.position, Vector2(48, 373.3333), 0.001)
	_near("B glyph source ends at the card bottom", ControlsOverlay.B_SOURCE.end, Vector2(96, 448), 0.001)
	_near("B glyph quad origin", ControlsOverlay.B_DEST.position, Vector2(940.3333, 638), 0.001)
	_near("B glyph quad size", ControlsOverlay.B_DEST.size, Vector2(32, 48), 0.001)
	_near("alternate glyph center", ControlsOverlay.BUTTON_RECT.get_center(), Vector2(956.3333, 670.5714), 0.001)
	_near("alternate glyph bottom right", ControlsOverlay.BUTTON_RECT.end, Vector2(972.3333, 686), 0.001)
	Controls.assign_pad(SaveData.current(), 0, 0)   # Attack 1 -> A (Jump takes X)
	th.check_eq("remap moves the texts: A says Attack 1, X says Jump", [o.label_text(10), o.label_text(4)], ["Attack 1", "Jump"])
	Controls.assign_pad(SaveData.current(), 0, 2)
	o.advance(0.1)
	_near("fade in: alpha after 0.1 s (1328.125 / s)", o.alpha, 1328.125 * 0.1 / 255.0, 0.001)
	o.advance(0.1)
	th.check_eq("shown after 0.19 s", o.st, ControlsOverlay.St.SHOWN)
	o.close()
	o.advance(0.25)
	th.check_eq("B: fades out, then gone, the list takes input again", [h.controls, h.list.active], [null, true])
	var closed := []
	h.closed.connect(func(): closed.append(1))
	h._on_back()
	th.check_eq("B on the top list: closed", closed, [1])
	# SceneFlow keeps the silent menu manager alive throughout a stage.
	var music := MenuMusic.new()
	root.add_child(music)
	var stage := BgmPlayer.create("00_00")
	root.add_child(stage)
	stage.play_stage()
	var hs := HelpOptions.create(SaveData.current(), true)
	root.add_child(hs)
	await process_frame
	if stage.playing:
		th.check("stage music plays alone", music.silent())
	th.check_eq("pause options leave menu music stopped", music.cue, "")
	th.check_eq("in-stage flag", hs.in_stage, true)
	for _i in 40: await process_frame
	hs.list.index = 2
	hs.list.handle("menu_ok")
	for _i in 80: await process_frame
	var nested := hs.sub as HelpOptions
	th.check("pause settings inherit the stage flag", nested != null and nested.in_stage)
	th.check("pause settings keep menu music stopped", music.silent() and music.cue.is_empty())
	hs.free()
	stage.free()
	h.queue_free()
	await process_frame
	# Settings sub-page (page 0x38) opens as an OVERLAY on the live Help & Options frame: it must draw ABOVE the parent
	# (higher CanvasLayer) and open its book with its OWN page leaves, not steal the parent's -- sharing them blanked both
	# pages in the real menu flow (V 2026-12-08, menu_frame._open_book).
	var ho := HelpOptions.create(SaveData.current())
	root.add_child(ho)
	for _i in 40: await process_frame   # let the parent book settle
	ho.list.index = 2   # Settings
	ho.list.handle("menu_ok")
	for _i in 80: await process_frame   # let the overlay open and settle
	var so: HelpOptions = ho.sub
	th.check_eq("menu options and nested settings restore the options cue", music.cue, MenuMusic.CUES[2])
	var shared := so != null and so.book.leaves_unique().any(func(lf): return ho.book.leaves_unique().has(lf))
	th.check_eq("Settings overlay opens above the parent and shares none of its book leaves", [so != null, so.layer > ho.layer if so else false, shared], [true, true, false])
	th.check_eq("the parent's book is intact (not mid-flip, its own content shows)", ho.book.content_hidden(), false)
	ho.queue_free()
	music.free()
	await process_frame
	th.finish()
