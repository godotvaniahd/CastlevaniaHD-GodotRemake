# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/ui/ending_test.gd
# Staff roll (docs/menus/ending.md, MN-ending-1..5): credits.json records, CreditList sort / merge / pictures, the per-entry duration, the 0x3e start states (BGM_007 only after
# the 2.0 s minimum), the entry pages, Start skip, and the 0x3e end (title on the first clear, solo lobby later).
extends SceneTree
var th := TestHarness.new(self)

func _rec(key: int, names: String, role := "R", id := 99, sub := 0.0, pkg := 0) -> Dictionary:
	return {"pkg": pkg, "id": id, "key": key, "sub": sub, "role": role, "names": names}

func _lines(n: int, tag: String) -> String:
	var l: PackedStringArray = []
	for i in n:
		l.append("%s%d" % [tag, i])
	return "\n".join(l)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	_list_tests()
	await _roll_tests()
	th.finish()

func _list_tests() -> void:
	var ascent := MenuWidgetTable.font_of(0).get_ascent(CreditPage.PX)
	th.check_near("one-line role centres its 43 px height", CreditPage.first_baseline(224.0, 1, 1.0, ascent), 236.5, 0.001)
	th.check_near("two lines span 96 px including one gap", CreditPage.first_baseline(224.0, 2, 1.0, ascent), 210.0, 0.001)
	th.check_near("six names scale the whole block", CreditPage.first_baseline(0.0, 6, CreditPage.NAMES_SCALE, ascent), -104.0, 0.001)
	var recs: Array = CreditList.load_records()
	th.check_eq("credits.json: 35 base records + the DLC 06 record", recs.size(), 36)
	var base := recs.filter(func(r): return int(r.pkg) == 0)
	var l := CreditList.build(base)
	th.check_eq("base list = 35 entries, key order", [l.size(), l.map(func(e): return int(e.key)) == range(1000, 36000, 1000)], [35, true])
	th.check_eq("entry 0: title_m_e, no role, 'Staff'", [l[0].left, l[0].role, l[0].names], ["title_m_e", "", "Staff"])
	th.check_eq("Japanese build uses title_m_j", CreditList.build(base, true)[0].left, "title_m_j")
	th.check_eq("last entry: credits35 left / right", [l[34].left, l[34].right, l[34].names], ["credits35_l0", "credits35_r0", ""])
	th.check("pictures exist for every entry's left file", l.all(func(e): return ResourceLoader.exists(MenuFrame.PAGE_PIC_FILE % e.left)))
	var all := CreditList.build(recs)
	var e23: Dictionary = all[23]
	th.check_eq("with DLC 06: count stays 35, entry 23 has 6 lines incl. Tetsu Inada", [all.size(), e23.names.split("\n").size(), "Tetsu Inada" in e23.names], [35, 6, true])
	var run := CreditList.build([_rec(5000, _lines(10, "a"), "X", 1), _rec(5000, _lines(10, "b"), "Y", 2), _rec(5000, _lines(5, "c"), "Z", 3), _rec(6000, "tail", "T", 4)])
	th.check_eq("a 25-line run gives 3 pages of 9 / 8 / 8 (+ the next key)", run.map(func(e): return e.names.split("\n").size()), [9, 8, 8, 1])
	th.check_eq("each merged page keeps its own role", run.map(func(e): return e.role), ["X", "Y", "Z", "T"])
	var pair := [_rec(1, _lines(12, "a"), "X", 1), _rec(1, _lines(11, "b"), "Y", 2)]
	var spill := CreditList.build(pair + [_rec(2, "tail", "T", 3)])
	th.check_eq("23 lines span the next entry", spill.map(func(e: Dictionary) -> int: return CreditList.line_count(e.names)), [8, 8, 7])
	th.check_eq("spill changes names only", [spill[2].key, spill[2].role, spill[2].left, spill[2].names], [2, "T", "credits03_l0", "b4\nb5\nb6\nb7\nb8\nb9\nb10"])
	var bounded := CreditList.build(pair)
	th.check_eq("missing final page does not redistribute names", [bounded.size(), bounded[1].names], [2, spill[1].names])
	th.check_eq("single record remains intact", CreditList.build([pair[0]])[0].names, _lines(12, "a"))
	var dummy := CreditList.build([_rec(1, "a", "", -1), _rec(2, "b", "", -1), _rec(3, "c", "", -1), _rec(4, "d", "", -1), _rec(5, "e", "", -1)])
	th.check_eq("id -1 entries cycle credits_dummy_l00..03", dummy.map(func(e): return e.left), ["credits_dummy_l00", "credits_dummy_l01", "credits_dummy_l02", "credits_dummy_l03", "credits_dummy_l00"])
	th.check_near("duration 239 / 35 = 6.829 s", CreditList.duration(35, 0), 6.8286, 0.001)
	th.check_near("last entry + 2.0 s = 8.829 s", CreditList.duration(35, 34), 8.8286, 0.001)
	th.check_eq("sort: key, then sub key, then package", CreditList.build([_rec(1, "p", "", 3, 0.0, 2), _rec(1, "s", "", 4, 5.0, 0), _rec(0, "k", "", 5)]).map(func(e): return e.names.split("\n")[0]), ["k", "p"])

func _roll_tests() -> void:
	var music := MenuMusic.new()
	root.add_child(music)
	var er := EndingRoll.new()
	er.records = CreditList.load_records()
	var outs: Array = []
	er.to_title.connect(func(): outs.append("title"))
	er.to_lobby.connect(func(): outs.append("lobby"))
	root.add_child(er)
	await process_frame
	th.check_eq("0x3e start: a riffle page first (SE kind 6 per period)", [er.page is RifflePage, (er.page as RifflePage).se_on], [true, true])
	await th.wait_seconds(1.0)
	th.check_eq("before 2.0 s: list built, not ready, BGM_007 not started", [er.entries.size(), er.start_ready(), music.playing_cue()], [35, false, ""])
	await th.wait_until(func(): return er.start_ready(), 240, "start ready")
	th.check_eq("after the 2.0 s minimum: BGM_007 started (menu group 3)", [music.playing_cue(), music.group], ["BGM_007", 3])
	await th.wait_until(func(): return er.page is CreditPage, 240, "entry 0 page")
	var cp: CreditPage = er.page
	th.check_eq("entry 0 shows 'Staff' and is not leaving", [cp.entry.names, cp.index, cp.count, cp.leaving], ["Staff", 0, 35, false])
	th.check_near("entry duration 6.829 s", cp.duration(), 6.8286, 0.001)
	cp.advance(6.0)
	th.check("still on entry 0 at 6.0 s", er.page == cp and not cp.leaving)
	cp.advance(1.0)
	await th.wait_until(func(): return er.index == 1 and er.page is CreditPage and er.page != cp, 60, "entry 1")
	th.check_near("line pitch (43 + 10) x 1.5 x 2/3 = 53 px (MN-ending-7)", (CreditPage.LINE_METRIC + CreditPage.LINE_GAP) * 1.5 * CreditPage.K, 53.0, 0.001)
	th.check_eq("after the duration: the next entry page", (er.page as CreditPage).entry.role, "Producer")
	# Start skips to the end page
	var ev := InputEventAction.new()
	ev.action = &"pause"
	ev.pressed = true
	(er.page as CreditPage)._input(ev)
	th.check_eq("Start: the end phase, silent riffle, music stop", [er.phase == EndingRoll.Phase.END, (er.page as RifflePage).se_on, music.playing_cue()], [true, false, ""])
	await th.wait_seconds(3.3)
	th.check_eq("not first clear: after 3.0 s the solo lobby, no fade", [outs, er.fade.color.a], [["lobby"], 0.0])
	# first clear: fade to black and the title
	er.queue_free()
	var f2 := EndingRoll.new()
	f2.records = CreditList.load_records()
	f2.first_clear = true
	f2.to_title.connect(func(): outs.append("title"))
	root.add_child(f2)
	await process_frame
	f2.entries = CreditList.build(f2.records)
	f2._to_end()
	await th.wait_seconds(1.5)
	th.check("first clear: fading to black over 3.0 s (alpha about 0.5 at 1.5 s)", f2.fade.color.a > 0.35 and f2.fade.color.a < 0.7, str(f2.fade.color.a))
	await th.wait_seconds(1.9)
	th.check_eq("first clear: black, then the title", [outs, f2.fade.color.a], [["lobby", "title"], 1.0])
	f2.queue_free()
	music.queue_free()
