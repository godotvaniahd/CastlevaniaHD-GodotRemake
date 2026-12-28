# Headless test: godot --headless --path godot --script res://tests/ui/solo_lobby_layout_test.gd
# Solo lobby fix list MN-solo-lobby-1..4, -6 (docs/menus/solo-lobby.md): layout, Select a Chapter hint, start row, Start the Game SE.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	SaveData.sel_chapter = 1
	SaveData.sel_hard = false
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	var l := lob.list
	# MN-solo-lobby-1: layout
	th.check_near("row text x", l.position.x + l.text_x, 842.67, 0.05)
	var want := [297.33, 344.67, 392.0, 439.33, 534.0]
	for k in 5:
		th.check_near("row %d bottom" % k, l.position.y + l.row_y(k) + l.row_h * 0.5 + SoloLobby.BASE_TO_CENTER, want[k], 0.05)
	th.check_near("glyph scale x", l.text_scale.x, 0.9, 0.001)
	th.check_near("glyph scale y", l.text_scale.y, 1.0, 0.001)
	th.check_near("spacing -100 = -1 font px x text scale 1.35 x 2/3", l.tracking, -0.9, 0.001)
	th.check_eq("red copy", l.red_offset, Vector2(-0.67, -0.67))
	th.check_near("pen nib x", l.position.x + l.pen_x, 829.33, 0.05)
	th.check_near("pen nib y = bottom - 11.33", l.position.y + l.row_h * 0.5 + l.pen_dy, want[0] - 11.33, 0.05)
	th.check_near("hint baseline", lob.hint_label.position.y + lob.hint_label.pivot_offset.y, 58.0, 0.05)
	var it: Array = lob.lobby_left_items()
	th.check_near("Single Player centre bottom", it[0].y, 162.67, 0.05)
	th.check_near("Single Player px", it[0].scale.x * 38.0, 50.67, 0.05)
	th.check_near("difficulty bottom", it[1].y, 328.0, 0.05)
	th.check_near("difficulty px", it[1].scale.x * 38.0, 30.4, 0.05)
	th.check_near("chapter label bottom", it[2].y, 361.33, 0.05)
	th.check_near("title bottom", it[4].y, 443.33, 0.05)   # chapter 1: two lines, last line on y + 20 (1080p)
	th.check_near("title px y", it[3].scale.y * 38.0, 35.47, 0.05)
	# PS3-solo-lobby-1: a two-line title grows upward, last line on y + 20 (1080p), step 60.2 (made-up lines)
	var def := LevelRegistry.get_def(1)
	var real_title := def.title
	def.title = "Upper\nLower"
	var two: Array = lob.lobby_left_items()
	def.title = real_title
	th.check_eq("two-line title texts", [two[3].text, two[4].text], ["Upper", "Lower"])
	th.check_near("two-line title: last line", two[4].y, 443.33, 0.05)
	th.check_near("two-line title: first line above", two[3].y, 443.33 - 40.13, 0.05)
	th.check_near("left centre", SoloLobby.cx(), 550.67, 0.05)
	th.check_near("legend OK text x", lob.legend[0][2].x + 24.0, 902.67, 0.05)
	th.check_near("legend Back text x", lob.legend[1][2].x + 24.0, 1062.67, 0.05)
	th.check_near("legend bottom", lob.legend[0][2].y + 10.0, 656.67, 0.05)
	th.check_eq("legend px", lob.legend_size, 25)
	th.check_eq("from main menu: row 0", [lob.mode, l.index], [SoloLobby.Mode.LOBBY, 0])
	# MN-solo-lobby-2: hint
	l.handle("menu_down")
	th.check_eq("Select a Chapter hint", lob.hint_label.text, "Select a chapter to play.")
	# MN-solo-lobby-6: the four page pictures at own size x 2/3
	var rects: Array = lob.art.map(func(t): return Rect2(t.position, t.texture.get_size() * t.scale))
	var pic_sizes: Array = SoloLobby.LOBBY_PICS.map(func(f): return (load(SoloLobby.ART_DIR + f + ".png") as Texture2D).get_size() * (2.0 / 3.0))
	th.check_eq("picture positions", rects.map(func(r): return r.position), [Vector2(309.33, 245.33), Vector2(309.33, 533.33), Vector2(778.67, 138.67), Vector2(778.67, 458.67)])
	th.check_eq("picture sizes", rects.map(func(r): return r.size.snapped(Vector2(0.1, 0.1))), pic_sizes.map(func(v): return v.snapped(Vector2(0.1, 0.1))))
	# MN-solo-lobby-3: start row
	lob._enter(SoloLobby.Mode.CHAPTERS)
	lob._on_back()
	th.check_eq("back from Select a Chapter: row 1", l.index, 1)
	lob._enter(SoloLobby.Mode.CHAPTERS)
	lob._on_confirm(0)
	th.check_eq("chapter picked: row 1", [lob.mode, l.index], [SoloLobby.Mode.LOBBY, 1])
	lob._enter(SoloLobby.Mode.CHARS)
	lob._on_back()
	th.check_eq("back from Change Characters: row 0", l.index, 0)
	l.index = 2
	lob._open_grimoire()
	lob.grimoire.closed.emit(false)
	th.check_eq("Grimoire overlay keeps row 2", l.index, 2)
	l.index = 3
	lob._open_shop()
	lob.shop.closed.emit(false)
	th.check_eq("Shop overlay keeps row 3", l.index, 3)
	# MN-solo-lobby-4: Start the Game SE kind 5 = SE_SYS_OK1 only; the other rows keep kind 4
	l.index = 4
	SePlayer.played.clear()
	l.handle("menu_ok")
	th.check_eq("Start the Game SE", SePlayer.played, ["SE_SYS_OK1"])
	th.finish()
