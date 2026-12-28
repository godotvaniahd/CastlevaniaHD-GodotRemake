# Headless test: godot --headless --path godot --script res://tests/ui/select_chapter_test.gd
# Select a Chapter fix list MN-select-chapter-1..3, -5, -6 (docs/menus/select-chapter.md): layout, formats, scroll / LT / RT / LB / RB rules.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SaveData.debug_open_all = false
	await th.setup()
	MenuInput.setup()
	SaveData.sel_chapter = 1
	SaveData.sel_hard = false
	var cur := SaveData.current()
	for c in range(1, 7):
		cur.set_cleared(c, false)   # chapters 1..6 open, Hard unlocked
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHAPTERS)
	var l := lob.list
	# MN-select-chapter-1: layout
	th.check_near("name x", l.position.x + l.text_x, 373.33, 0.05)
	for k in 2:
		th.check_near("name %d bottom" % k, l.position.y + l.row_y(k) + l.row_h * 0.5 + l.text_dy + SoloLobby.BASE_TO_CENTER, 334.67 + 170.67 * k, 0.05)
	th.check_near("pitch", l.row_h, 170.67, 0.05)
	th.check_near("glyph scale 35.47 px x", l.text_scale.x, 0.9333, 0.001)
	th.check_near("glyph scale 35.47 px y", l.text_scale.y, 0.9333, 0.001)
	th.check_near("spacing -100 = -1 font px x text scale 1.4 x 2/3", l.tracking, -1.4 * 2.0 / 3.0, 0.001)
	th.check_eq("red copy", l.red_offset, Vector2(-0.67, -0.67))
	th.check_near("nib x", l.position.x + l.pen_x, 360.0, 0.05)
	th.check_near("nib y = name bottom - 12.67", l.position.y + l.row_h * 0.5 + l.text_dy + l.pen_dy, 334.67 - 12.67, 0.05)
	th.check_near("scrollbar x", l.position.x + l.size.x - 18.0, 695.33, 0.05)
	th.check_near("scrollbar y", l.position.y + l.bone_y, 288.0, 0.05)
	th.check_near("scrollbar length", l.bone_len, 320.0, 0.05)
	th.check_near("hint baseline", lob.hint_label.position.y + lob.hint_label.pivot_offset.y, 58.0, 0.05)
	th.check_eq("legend: OK / Back only", [lob.legend.size(), lob.legend[0][1], lob.legend[1][1]], [2, "OK", "Back"])
	th.check_near("legend OK text x", lob.legend[0][2].x + 24.0, 436.0, 0.05)
	th.check_near("legend Back text x", lob.legend[1][2].x + 24.0, 596.0, 0.05)
	th.check_near("legend bottom", lob.legend[0][2].y + 10.0, 675.33, 0.05)
	th.check_near("map x", lob.map.position.x, 842.67, 0.05)
	th.check_near("map y", lob.map.position.y, 266.67, 0.05)
	th.check_near("boss bat scale", lob.boss_icon.scale.x if lob.boss_icon != null else 2.0 / 3.0, 2.0 / 3.0, 0.05)
	# MN-select-chapter-5: LB / RB cells while Hard is unlocked
	var cells := lob.difficulty_cells()
	th.check_eq("LB / RB cells", cells.map(func(k): return k.action), [&"menu_lb", &"menu_rb"])
	th.check_eq("cell rects", cells.map(func(k): return k.rect), [Rect2(352, 230, 53.33, 21.33), Rect2(661.33, 230, 53.33, 21.33)])
	# MN-select-chapter-6: right-page title
	var one := SoloLobby.chapter_title_lines("One")
	th.check_near("title centre x", one[0].at.x, 1013.33, 0.05)
	th.check_near("one line: bottom", one[0].at.y, 213.33, 0.05)
	var two := SoloLobby.chapter_title_lines("One\nTwo")
	th.check_near("two lines: bottom", two[1].at.y, 233.33, 0.05)
	th.check_near("two lines: first line one pitch above", two[0].at.y, 233.33 - 38.67, 0.05)
	# MN-select-chapter-2: formats
	th.check_eq("unset score = 8 dashes", SoloLobby.format_score(-1), "--------")
	th.check_eq("score", SoloLobby.format_score(1234), "1234")
	th.check_eq("best time space-padded", SoloLobby.format_best_chapter(30321), " 5:03.21")
	th.check_eq("best time two-digit minutes", SoloLobby.format_best_chapter(61234), "10:12.34")
	th.check_eq("best time unset", SoloLobby.format_best_chapter(600000), "--:--.--")
	th.check_eq("row label", l.rows[0].text, "Chapter 1")
	# MN-select-chapter-3: input
	var n := l.rows.size()
	th.check_eq("start: cursor on the saved chapter, top = cursor", [l.index, l.top], [0, 0])
	l.handle("menu_down")
	th.check_eq("down 1: cursor on the bottom row", [l.index, l.top], [1, 0])
	l.handle("menu_down")
	th.check_eq("down 2: scrolls, cursor stays on the bottom row", [l.index, l.top], [2, 1])
	l.handle("menu_up")
	th.check_eq("up keeps the bottom row until the top row", [l.index, l.top], [1, 1])
	l.handle("menu_up")
	th.check_eq("up at the top row scrolls", [l.index, l.top], [0, 0])
	lob._on_button("menu_rt")
	th.check_eq("RT = cursor + 1, top + 1", [l.index, l.top], [1, 1])
	lob._on_button("menu_lt")
	lob._on_button("menu_lt")
	th.check_eq("LT back, clamps", [l.index, l.top], [0, 0])
	for i in n + 2:
		lob._on_button("menu_rt")
	th.check_eq("RT clamps at the end", [l.index, l.top], [n - 1, n - 2])
	l.handle("menu_down", false)
	th.check_eq("held down at the end does not wrap", [l.index, l.top], [n - 1, n - 2])
	l.handle("menu_down", true)
	th.check_eq("fresh press wraps", [l.index, l.top], [0, 0])
	l.handle("menu_up", false)
	th.check_eq("held up at row 0 does not wrap", [l.index, l.top], [0, 0])
	l.index = 3
	SePlayer.played.clear()
	l.handle("menu_rb")
	th.check_eq("RB toggles Hard: SE kind 2 only, cursor 0 / top 0", [SaveData.sel_hard, SePlayer.played, l.index, l.top], [true, ["SE_SYS_CURSOL"], 0, 0])
	SePlayer.played.clear()
	l.handle("menu_lb")
	th.check_eq("LB toggles back, kind 2", [SaveData.sel_hard, SePlayer.played], [false, ["SE_SYS_CURSOL"]])
	cur.set_cleared(6, false, false)
	th.check_eq("Hard locked: no LB / RB cells", lob.difficulty_cells(), [])
	SePlayer.played.clear()
	l.handle("menu_rb")
	th.check_eq("Hard locked: no toggle, no sound", [SaveData.sel_hard, SePlayer.played], [false, []])
	th.check_eq("MN-select-character-7: chapter markers MenuMarker at (512.67, 272) / (512.67, 605.33)", [lob.cmk_up.position, lob.cmk_down.position, lob.cmk_up.kind, lob.cmk_down.kind], [Vector2(512.67, 272), Vector2(512.67, 605.33), MenuMarker.UP, MenuMarker.DOWN])
	lob.cmk_up.pulse_t = 0.0; lob.cmk_down.pulse_t = 0.0
	lob._on_button("menu_rt")
	th.check_eq("RT pulses the down chapter marker", [lob.cmk_down.pulse_t > 0.0, lob.cmk_up.pulse_t > 0.0], [true, false])
	th.finish()
