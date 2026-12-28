# Headless test: godot --headless --path godot --script res://tests/ui/select_character_test.gd
# Select Character fix list MN-select-character-1..5, -8 (docs/menus/select-character.md): layout, scroll / LT / RT / fresh-press wrap, SEs,
# select voice + popup sprites, biography page.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SaveData.debug_open_all = false
	await th.setup()
	MenuInput.setup()
	SaveData.sel_chapter = 1
	SaveData.sel_hard = false
	SaveData.sel_char = SaveData.SOMA
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var l := lob.list
	# MN-select-character-1: layout
	th.check_near("name x", l.position.x + l.text_x, 362.67, 0.05)
	for k in 3:
		th.check_near("name %d bottom" % k, l.position.y + l.row_y(k) + l.row_h * 0.5 + SoloLobby.BASE_TO_CENTER, 260.67 + 120.0 * k, 0.05)
	th.check_near("pitch", l.row_h, 120.0, 0.05)
	th.check_near("glyph scale 30.4 px x", l.text_scale.x, 0.8, 0.001)
	th.check_near("glyph scale 30.4 px y", l.text_scale.y, 0.8, 0.001)
	th.check_near("spacing -100 = -1 font px x text scale 1.2 x 2/3", l.tracking, -0.8, 0.001)
	th.check_eq("red copy", l.red_offset, Vector2(-0.67, -0.67))
	th.check_near("nib x", l.position.x + l.pen_x, 356.67, 0.05)
	th.check_near("nib y = name bottom - 10", l.position.y + l.row_h * 0.5 + l.pen_dy, 260.67 - 10.0, 0.05)
	th.check_near("scrollbar x", l.position.x + l.size.x - 18.0, 718.0, 0.05)
	th.check_near("scrollbar y", l.position.y + l.bone_y, 213.33, 0.05)
	th.check_near("scrollbar length", l.bone_len, 384.0, 0.05)
	th.check_near("hint baseline", lob.hint_label.position.y + lob.hint_label.pivot_offset.y, 58.0, 0.05)
	th.check_near("legend OK text x", lob.legend[0][2].x + 24.0, 436.0, 0.05)
	th.check_near("legend Back text x", lob.legend[1][2].x + 24.0, 596.0, 0.05)
	th.check_near("legend bottom", lob.legend[0][2].y + 10.0, 658.67, 0.05)
	th.check_eq("legend px", lob.legend_size, 25)
	# MN-select-character-8: run-time x of the title and Next, the Y cell
	var ct := SoloLobby.tb(SoloLobby.T_CHARS)
	th.check_near("title centre x", ct.pos(1).x, 544.0, 0.05)
	th.check_near("Next text x", lob.legend[2][2].x + 24.0, 978.67, 0.05)
	var cell: Vector2 = lob.legend[2][2] + Vector2(-12, -14.67)   # MenuFrame legend cell, 32 px
	th.check_near("Y cell x", cell.x, 942.67, 0.05)
	th.check_near("Y cell y", cell.y, 634.0, 0.05)
	# MN-select-character-2: input
	th.check_eq("start top = clamp(cursor - 1)", [l.index, l.top], [0, 0])
	SaveData.sel_char = 5   # Richter, list index 6
	lob._enter(SoloLobby.Mode.CHARS)
	th.check_eq("start top for index 6", [l.index, l.top], [6, 5])
	SaveData.sel_char = SaveData.SOMA
	lob._enter(SoloLobby.Mode.CHARS)
	for i in 4:
		l.handle("menu_down")
	th.check_eq("down x4: cursor 4 on the middle row", [l.index, l.top], [4, 3])
	l.handle("menu_up")
	th.check_eq("up keeps the middle row", [l.index, l.top], [3, 2])
	lob._enter(SoloLobby.Mode.CHARS)
	lob._on_button("menu_rt")
	th.check_eq("RT from 0", [l.index, l.top], [2, 2])
	lob._on_button("menu_lt")
	th.check_eq("LT back", [l.index, l.top], [0, 0])
	lob._on_button("menu_lt")
	th.check_eq("LT clamps", [l.index, l.top], [0, 0])
	var n := l.rows.size()
	for i in 6:
		lob._on_button("menu_rt")
	th.check_eq("RT clamps at the end", [l.index, l.top], [n - 1, n - 3])
	l.handle("menu_down", false)
	th.check_eq("held down at the end does not wrap", [l.index, l.top], [n - 1, n - 3])
	l.handle("menu_down", true)
	th.check_eq("fresh press wraps", [l.index, l.top], [0, 0])
	l.handle("menu_up", false)
	th.check_eq("held up at row 0 does not wrap", [l.index, l.top], [0, 0])
	l.handle("menu_up", true)
	th.check_eq("fresh up wraps to the end", [l.index, l.top], [n - 1, n - 3])
	# MN-select-character-3: sounds
	lob._enter(SoloLobby.Mode.CHARS)
	SePlayer.played.clear()
	l.handle("menu_ok")
	th.check_eq("A on a row = kind 4 only", SePlayer.played, ["SE_SYS_CURSOL2", "SE_SYS_OK2"])
	l._process(1.0)
	th.check_eq("popup open, no page / popup SE", [lob.popup_open, SePlayer.played.size()], [true, 2])
	SePlayer.played.clear()
	lob.color_input("menu_right")
	th.check_eq("colour move = kind 2", SePlayer.played, ["SE_SYS_CURSOL"])
	lob.color_input("menu_left")
	lob.color_input("menu_left", false)
	th.check_eq("wrap not on a held repeat", lob.popup_sel, 0)
	lob.color_input("menu_left", true)
	th.check_eq("wrap on a fresh press", lob.popup_sel, 7)
	th.check_eq("popup: legend hidden", lob.legend, [])
	# MN-select-character-4: voice + sprites
	th.check_eq("Soma voice", SoloLobby.select_voice(1, false), "VX_SOM_SELECT")
	th.check_eq("Soma voice, RT held", SoloLobby.select_voice(1, true), "VXJ_SOM_SELECT")
	th.check_eq("Maria voice", SoloLobby.select_voice(9, false), "VX_MAR_SELECT")
	th.check_eq("Simon has no voice", SoloLobby.select_voice(10, false), "")
	th.check_near("Soma feet y", SoloLobby.swatch_feet_y(1), 414.67, 0.05)
	th.check_near("Alucard feet y", SoloLobby.swatch_feet_y(2), 381.33, 0.05)
	th.check_eq("8 swatches at scale 1.333", [lob.swatches.size(), lob.swatches[0].scale.x > 1.33 and lob.swatches[0].scale.x < 1.34], [8, true])
	var cells: Array = lob.popup_glyph_cells()   # PS3-select-character-1: ranktex A / B cells at 32 px, popup origin + (198.67 / 424.67, 186.67)
	th.check_eq("popup A / B cells", [cells[0].action, cells[1].action], [&"menu_ok", &"menu_cancel"])
	th.check_near("popup A cell x", cells[0].rect.position.x, 622.0, 0.01)
	th.check_near("popup A cell y", cells[0].rect.position.y, 462.0, 0.01)
	th.check_near("popup B cell x", cells[1].rect.position.x, 848.0, 0.01)
	th.check_eq("popup cells 32 px", [cells[0].rect.size, cells[1].rect.size], [Vector2(32, 32), Vector2(32, 32)])
	var old_glyph := false
	for ch in lob.root.get_children():
		if ch is AnimatedSprite2D and (ch.position.is_equal_approx(cells[0].rect.position) or ch.position.is_equal_approx(cells[1].rect.position)):
			old_glyph = true
	th.check_eq("no a000 / a001 glyph node", old_glyph, false)
	th.check_near("swatch 3 x", lob.swatches[3].position.x, 502.0 + 240.0, 0.05)
	th.check_near("swatch y", lob.swatches[0].position.y, 414.67, 0.05)
	th.check_eq("frame and arrows at 2/3 of their own size", [lob.waku.scale.is_equal_approx(Vector2.ONE * 2.0 / 3.0), lob.arrows[0].scale.is_equal_approx(Vector2.ONE * 2.0 / 3.0)], [true, true])
	th.check_eq("frame + arrows exist", [lob.waku != null, lob.arrows[0] != null, lob.arrows[1] != null], [true, true, true])
	th.check_eq("frame on swatch 7", lob.waku.position, Vector2(502.0 + 560.0, 426.0))
	th.check_eq("arrows at the end: left only", [lob.arrows[0].visible, lob.arrows[1].visible], [true, false])
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	lob.color_input("menu_left")
	th.check_eq("arrows at 0: right only", [lob.arrows[0].visible, lob.arrows[1].visible], [false, true])
	lob.rt_test = 1
	SePlayer.played.clear()
	lob.color_input("menu_ok")
	th.check_eq("colour A: kind 8 + Japanese voice with RT", SePlayer.played, ["SE_SYS_OK2", "VXJ_SOM_SELECT"])
	th.check_eq("chosen sprite set", lob.sel_sprite == lob.swatches[0], true)
	lob.rt_test = 0
	var settings: SoundSettings = SoundSettings.create(SaveData.current())
	root.add_child(settings)
	settings.list.index = 2
	settings.step(-1)
	settings._process(0.55)
	th.check_eq("voice preview keeps Japanese after RT release", settings.voice_played, ["VXJ_SOM_SELECT"])
	SePlayer.played.clear()
	lob._process(1.1)
	th.check_eq("kind 6 after the 1.0 s wait", SePlayer.played.has("SE_SYS_PAGE"), true)
	th.check_eq("back in the lobby", lob.mode, SoloLobby.Mode.LOBBY)
	lob._enter(SoloLobby.Mode.CHARS)
	l.handle("menu_ok")
	l._process(1.0)
	SePlayer.played.clear()
	lob.rt_test = 0
	lob.color_input("menu_ok")
	th.check_eq("colour A: English voice without RT", SePlayer.played, ["SE_SYS_OK2", "VX_SOM_SELECT"])
	settings.step(1)
	settings._process(0.55)
	th.check_eq("confirming without RT restores English", settings.voice_played, ["VXJ_SOM_SELECT", "VX_SOM_SELECT"])
	settings.queue_free()
	lob.popup_wait = -1.0
	SePlayer.played.clear()
	lob.color_input("menu_cancel")
	th.check_eq("B in the popup = kind 0", SePlayer.played, ["SE_SYS_CANSEL"])
	th.check_eq("back on the list: legend again", lob.legend.map(func(e): return e[1]), ["OK", "Back", "Next"])
	for cid: int in [2, 5, 9]:
		lob.color_char = cid
		lob._make_swatches()
		var preview: AnimatedSprite2D = lob.swatches[0]
		var defn: CharacterDef = lob.char_def(cid)
		var frames: SpriteFrames = OpdLoader.load_object(defn.sprite_dir, true)
		var anchor: Vector2 = frames.get_meta("offsets")[preview.animation][0]
		th.check_eq("picker uses the pivot once for %d" % cid, preview.offset, anchor)
	lob._free_swatches()
	lob.color_char = 1
	# MN-select-character-5: biography
	lob._enter(SoloLobby.Mode.CHARS)
	l.index = 1
	l.top = 0
	SePlayer.played.clear()
	lob._on_button("menu_y")
	th.check_eq("Y: bio page, kind 4 then 6", [lob.mode, SePlayer.played], [SoloLobby.Mode.BIO, ["SE_SYS_CURSOL2", "SE_SYS_OK2", "SE_SYS_PAGE"]])
	th.check_eq("bio of Alucard", lob.bio_char, 2)
	var bf: Font = lob.arrab
	th.check_eq("the text block is centred on y 393.33 (nine lines from about 283 to 523) and there is no hint", [absf((SoloLobby.bio_line_y(bf, 9, 0) + SoloLobby.bio_line_y(bf, 9, 8)) * 0.5 - SoloLobby.centre_to_base(bf, 32) - 393.33) < 0.01,
		SoloLobby.bio_line_y(bf, 9, 0) < 290.0, lob.hint_label.text], [true, true, ""])
	th.check_eq("the biography keeps the scroll, the corners and the character's art (capture menus_changechar_02_y)", lob.art.map(func(t: TextureRect) -> String: return t.texture.resource_path.get_file()), ["ui_charaF_L0.png", "ui_charaF_R0.png", "chara_SEL01.png"])
	th.check_eq("name", SoloLobby.char_name(lob.bio_char), "Alucard")
	th.check_eq("bio text", lob.bio_text(2).begins_with("The dhampir son of Dracula"), true)
	th.check_eq("Soma bio text", lob.bio_text(1).begins_with("The reincarnation of Dracula."), true)
	th.check_eq("Fuma's and Simon's texts come with their packs (package text category 7)", [lob.bio_text(11).begins_with("Youngest of three brothers in"), lob.bio_text(10).begins_with("The most famous Belmont, a")], [true, true])
	th.check_eq("legend B Back", lob.legend[0][1], "Back")
	th.check_near("legend B x", lob.legend[0][2].x + 24.0, 522.67, 0.05)
	th.check_near("legend B bottom", lob.legend[0][2].y + 10.0, 658.67, 0.05)
	SePlayer.played.clear()
	lob.bio_input("menu_cancel")
	th.check_eq("B: back to the list on the same row, kind 0 + 6", [lob.mode, l.index, SePlayer.played], [SoloLobby.Mode.CHARS, 1, ["SE_SYS_CANSEL", "SE_SYS_PAGE"]])
	l.handle("menu_down")
	th.check_eq("after the biography the list answers again (it stayed off: the lobby was locked)", [l.active, l.index], [true, 2])
	lob._enter(SoloLobby.Mode.CHARS)
	th.check_eq("MN-select-character-7: markers MenuMarker at (523.33, 195.33) / (523.33, 595.33)", [lob.smk_up.position, lob.smk_down.position, lob.smk_up.kind, lob.smk_down.kind], [Vector2(523.33, 195.33), Vector2(523.33, 595.33), MenuMarker.UP, MenuMarker.DOWN])
	lob.smk_up.pulse_t = 0.0; lob.smk_down.pulse_t = 0.0
	lob._on_button("menu_lt")
	th.check_eq("LT pulses the up marker", [lob.smk_up.pulse_t > 0.0, lob.smk_down.pulse_t > 0.0], [true, false])
	# Let the deferred book transition enter the tree before the test quits.
	lob.queue_free()
	await process_frame
	th.finish()
