# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/martial_arts_page_test.gd
# Martial Arts page 0x14 (docs/menus/martial-arts.md, MN-martial-arts-1..5): exe widget positions, the command strings of the exe step table (button map),
# the 5-art cap, "MP 0" shown, wrap + sounds, B = kind 0 then 6, the row stays greyed for Soma.
extends SceneTree
var th := TestHarness.new(self)

func _eq(name: String, got, want) -> void:
	th.check_eq(name, _q(got), _q(want))

func _q(v):
	if v is float:
		return snappedf(v, 0.05)
	if v is Vector2:
		return Vector2(snappedf(v.x, 0.05), snappedf(v.y, 0.05))
	if v is Array:
		return v.map(_q)
	return v

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var s := SaveData.new_game()
	for idx in [0, 4, 5, 8, 10]:
		s.acquire(Grimoire.MARTIAL_FIRST + idx, 1)
	var g := Grimoire.create(s, false, Callable(), 3)
	root.add_child(g)
	await process_frame
	_eq("Jonathan: Martial Arts row enabled", g.list.rows[2].enabled, true)
	g.list.index = 2
	g.list.confirm()
	for i in 40:
		await process_frame
	var p = g.compendium
	_eq("A on the row opens the page", p is MartialArtsPage, true)
	var names := []
	for r in p.list.rows:
		names.append(r.text)
	_eq("five arts in order", names, ["Uppercut", "Danger Knee", "Sonic Strike", "Forward Roll", "Guard"])
	# MN-martial-arts-2: command strings from the exe step table
	_eq("Uppercut = '37Y' (down, up, Y)", MartialArtsPage.command_string(0, s), "37Y")
	_eq("Tackle = '7135Y'", MartialArtsPage.command_string(1, s), "7135Y")
	_eq("Spin Kick / Guard = RB", [MartialArtsPage.command_string(2, s), MartialArtsPage.command_string(10, s)], ["`", "`"])
	_eq("Somersault = 'A!_' (A, dot, LB)", MartialArtsPage.command_string(6, s), "A!_")
	_eq("Omnia Vanitas = 5135Y; Forward Roll = 5315Y; Sliding Kick = 3A!A", [MartialArtsPage.command_string(7, s), MartialArtsPage.command_string(8, s), MartialArtsPage.command_string(9, s)], ["5135Y", "5315Y", "3A!A"])
	_eq("Danger Knee = 135Y (left, down, right, Y)", MartialArtsPage.command_string(4, s), "135Y")
	s.block[SaveData.O_BUTTONS + 1] = 2   # Y slot (action byte 1) remapped to X
	_eq("a remapped slot changes the button character (Uppercut -> '37X')", MartialArtsPage.command_string(0, s), "37X")
	s.block[SaveData.O_BUTTONS + 1] = 3
	# MN-martial-arts-1: layout
	var t: Dictionary = p.widget("title")
	_eq("title (353.33, 169.33) mlscv 38 px", [t.x, t.y, t.px, t.scale * 38.0], [353.33, 169.33, 38, 38.0 * 1.5 * 2.0 / 3.0])
	var e: Dictionary = p.widget("equipment")
	_eq("'Your Equipment' (824.67, 162.67) 30.4 px", [e.x, e.y, e.scale * 38.0], [824.67, 162.67, 30.4])
	var c0: Dictionary = p.widget("cmd0")
	var c4: Dictionary = p.widget("cmd4")
	_eq("commands convsym x 458.67, bottoms 240 + 64 k, 33.6 px, spacing +100 = +2 font px x text scale 1.2", [c0.x, c0.y, c4.y, c0.scale * 28.0, c0.track, c0.font], [458.67, 240.0, 496.0, 33.6, 2.4, 6])
	_eq("cursor row command has the red copy only", [c0.get("red", false), p.widget("cmd1").get("red", false)], [true, false])
	_eq("MP at (537.33, 620); description at x 352", [p.widget("mp").x, p.widget("mp").y, p.widget("desc").x], [537.33, 620.0, 352.0])
	_eq("right names x 885.33, bottoms 215.33 + 32 k", [p.widget("eq0").x, p.widget("eq0").y, p.widget("eq14").y], [885.33, 215.33, 663.33])
	_eq("list: names x 352, first bottom 213.33, pitch 64, red copy (-0.67, -0.67)", [p.list.position.x + p.list.text_x, p.list.position.y + p.list.row_h * 0.5 + p.list.font_size * 0.35, p.list.row_h, p.list.red_offset], [352.0, 213.33, 64.0, Vector2(-0.67, -0.67)])
	_eq("pen (338.67, bottom - 8.67)", [p.list.position.x + p.list.pen_x, p.list.position.y + p.list.row_h * 0.5 + p.list.pen_dy], [338.67, 204.66])
	_eq("right icons at (832, 192 + 32 k), 42.67 x 32", [p.slot_icons[0].position, p.slot_icons[14].position, p.slot_icons[0].size], [Vector2(832, 192), Vector2(832, 640), Vector2(42.67, 32)])
	_eq("7 defensive icons not code-drawn (in marshall_R0), 8 offensive shown", [p.slot_icons.slice(8).any(func(ic): return ic.visible), p.slot_icons.slice(0, 8).filter(func(ic): return ic.visible).size()], [false, 7])
	_eq("Enchant icon hidden for Jonathan, its name empty", [p.slot_icons[3].visible, p.equipped_name(3)], [false, ""])
	_eq("character art at (778.67, 96), own size x 2/3, white", [p.art.position, p.art.scale, p.art.modulate], [Vector2(778.67, 96), Vector2(2.0 / 3.0, 2.0 / 3.0), Color.WHITE])
	_eq("B glyph cell (466.67, 648.67) 32 px, 'Back' (502.67, 673.33); no generic legend", [MartialArtsPage.GLYPH_B_AT, MartialArtsPage.GLYPH_PX, p.widget("back").x, p.widget("back").y, p.legend], [Vector2(466.67, 648.67), 32.0, 502.67, 673.33, []])
	_eq("hint 0x100217 in the frame hint bar", p.hint_label.text, "View a list of Martial Arts you can use.")
	_eq("Uppercut selected: description and MP 5 from the data", [ItemDef.of(p.current_id()).desc, p.mp_text()], ["Perform a soaring uppercut.", "MP 5"])
	# PS3-martial-arts-1: description y = table y, own lines only, pitch 28
	_eq("desc widget y 554.67", snappedf(p.widget("desc").y, 0.01), 554.67)
	_eq("Uppercut: 1 line", MartialArtsPage.desc_lines(ItemDef.of(p.current_id()).desc).size(), 1)
	var longest := 0
	var tackle_lines := 0
	for k in range(Grimoire.MARTIAL_FIRST, Grimoire.MARTIAL_FIRST + 11):
		var dd := ItemDef.of(k)
		if dd != null:
			longest = maxi(longest, MartialArtsPage.desc_lines(dd.desc).size())
			if dd.item_name == "Tackle":
				tackle_lines = MartialArtsPage.desc_lines(dd.desc).size()
	_eq("Tackle 2 lines, pitch 28, none has more than its own lines", [tackle_lines, MartialArtsPage.DESC_PITCH, longest <= 3], [2, 28.0, true])
	# MN-martial-arts-3 / 4: data, input
	_eq("Guard (MP 0) shows 'MP 0'", ItemDef.of(Grimoire.MARTIAL_FIRST + 10).mp_cost(), 0)
	p.list.index = 4
	p.list.top = 0
	p._on_moved(4)
	_eq("Guard row: 'MP 0'", p.mp_text(), "MP 0")
	MenuList.record = true
	MenuList.recorded.clear()
	p.list.handle("menu_down")
	_eq("Down on the last row wraps to row 0, SE kind 1", [p.list.index, MenuList.recorded], [0, [1]])
	MenuList.recorded.clear()
	p.list.handle("menu_up")
	_eq("Up on row 0 -> row 4", p.list.index, 4)
	MenuList.recorded.clear()
	p.list.confirm()
	_eq("A is silent and does nothing", MenuList.recorded, [])
	p.list.index = 0
	p._on_moved(0)
	p.list.handle("menu_down")
	_eq("down selects Danger Knee, command 1 gets the red copy", [p.list.current().text, p.widget("cmd1").get("red", false), p.widget("cmd0").get("red", false)], ["Danger Knee", true, false])
	_eq("right page words = the Grimoire equip words", p.model.word(0), g.model.word(0))
	MenuList.recorded.clear()
	p.list.handle("menu_cancel")
	await process_frame
	_eq("B: SE kind 0 then 6, the page closes, the Grimoire list is active again", [MenuList.recorded, g.compendium == null, g.list.active], [[0, 6], true, true])
	MenuList.record = false
	# the 5-art cap
	var s6 := SaveData.new_game()
	for idx in range(0, 6):
		s6.acquire(Grimoire.MARTIAL_FIRST + idx, 1)
	_eq("the list cap is 5 (no character owns more than 5 usable arts in the data; Jonathan / Richter own exactly 5)", [MartialArtsPage.ROWS_MAX, MartialArtsPage.create(s6, 3).ids.size()], [5, 3])
	var gs := Grimoire.create(s, false, Callable(), 1)
	root.add_child(gs)
	await process_frame
	_eq("Soma: Martial Arts row greyed", [gs.list.rows[2].enabled, gs.list.is_enabled(2)], [false, false])
	th.finish()
