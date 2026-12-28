# Headless test: godot --headless --path godot --script res://tests/ui/results_page_test.gd   (docs/menus/results.md MN-results-1..6)
extends SceneTree
var th := TestHarness.new(self)

func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01

func _page(online := false, values := [1234, 560, 300, 4500, 1000, 7594], ct := 75.239) -> ResultsScreen:
	var r := ResultsScreen.new()
	r.values = values
	r.clear_time = ct
	if online:
		r.online = true
		r.members = [{"name": "Soma", "total": 300}, {"name": "Alucard", "total": 500}, {"name": "Jonathan", "total": 500}]
	root.add_child(r)
	r.set_process(false)
	return r

func _session(stage_id := "00_00") -> StageSession:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var pd := PlayerDamage.new()
	p.add_child(pd)
	pd.setup(p, so)
	pd.set_physics_process(false)
	p.damage = pd
	var hud := Hud.create([p])
	root.add_child(hud)
	var s := StageSession.new()
	s.stage_id = stage_id
	root.add_child(s)
	s.setup(p, so, hud)
	s.set_process(false)
	return s

func _press(r: ResultsScreen, btn: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = btn
	e.pressed = true
	r._unhandled_input(e)

func _init() -> void:
	await th.setup()
	var r := _page()
	await process_frame
	th.check("is a MenuFrame page (MN-results-1)", r is MenuFrame and not r.list.visible)
	var k := 2.0 / 3.0
	var w: Dictionary = r.widget("Results")
	th.check("Results title centre (544, 182), scale 1.8 x 2/3, mlscv", _near(w.x, 544.0) and _near(w.y, 182.0) and w.align == 1 and _near(w.sx, 1.8 * k) and w.style == 0)
	w = r.widget("Kill Score_label")
	th.check("row 0 label (368, 284), scale 1.0 x 1.2, tracking -1 px at 1080p", _near(w.x, 368.0) and _near(w.y, 284.0) and _near(w.sx, k) and _near(w.sy, 1.2 * k) and _near(w.track, -2.0 / 3.0), str(w))
	w = r.widget("Kill Score")
	th.check("row 0 number right edge 713.33, bottom 317.33, garricob, 2.7 x 2.5, spacing -1 font px x that scale", _near(w.x, 713.33) and _near(w.y, 317.33) and w.align == 2 and w.style == 2 and _near(w.sx, 2.7 * k) and _near(w.sy, 2.5 * k) and _near(w.track, -2.7 * k), str(w))
	th.check("MN-results-9: garricob drawn at its native 26 px (26 x 2.5 x 2/3 = 43.33), mlscv at 38", _near(ResultsScreen.native_px(w.style) * w.sy, 26.0 * 2.5 * k) and ResultsScreen.native_px(0) == 38)
	w = r.widget("Total Score_label")
	th.check("row 5 label (368, 614.67)", _near(w.x, 368.0) and _near(w.y, 614.67))
	w = r.widget("Total Score")
	th.check("row 5 number bottom 643.33", _near(w.y, 643.33) and r.text_of("Total Score") == "7594")
	w = r.widget("Clear Time_label")
	th.check("Clear Time label (903.33, 198.67) 1.2", _near(w.x, 903.33) and _near(w.y, 198.67) and _near(w.sx, 1.2 * k))
	w = r.widget("Clear Time")
	th.check("clear time value (1000, 238), 2.0 x 2.1, left", _near(w.x, 1000.0) and _near(w.y, 238.0) and w.align == 0 and _near(w.sy, 2.1 * k))
	w = r.widget("Next")
	th.check("Next label (1008, 632.67), A glyph cell 32 at (972, 608)", _near(w.x, 1008.0) and _near(w.y, 632.67) and ResultsScreen.GLYPH_AT == Vector2(972.0, 608.0) and ResultsScreen.GLYPH_PX == 32.0)
	th.check("no '(A) Next' text, no Players list", r.text_of("Next") == "Next" and r.widget("Players").is_empty())
	th.check("solo: no Team Ranking", r.widget("Team Ranking").is_empty())
	th.check("MN-results-8: riffle period 0.1 s, no SE before it ends", _near(r.riffle.period(), 0.1) and r.sounds.is_empty())
	r.advance(0.11)
	th.check("MN-results-8: SE kind 6 at the first period end, first leaf started", r.sounds == [6] and r.riffle.started == 1, str(r.sounds))
	r.advance(0.19)
	r.advance(0.3)   # fresh open: the left leaf starts at t 0.99 and turns 1.25 / s: t = 0.615 is inside 0.2..0.8
	var hidden := not r.text_visible()
	r.advance(0.55)
	th.check("text hidden while the turning leaf is between 0.2 and 0.8, visible after it", hidden and r.text_visible())

	th.check("MN-results-8: solo right page = s_result_r0, online result_r0", _page(false)._pages_tex[1] == load("res://assets/ui/menu/s_result_r0.png") and _page(true)._pages_tex[1] == load("res://assets/ui/menu/result_r0.png"))
	r.char_id = 3
	var ar := r.art_rect()
	th.check("solo art chara_SEL02 rect (774, 222.67, 469.33, 597.33)", _near(ar.position.x, 774.0) and _near(ar.position.y, 222.67) and _near(ar.size.x, 469.33) and _near(ar.size.y, 597.33), str(ar))
	th.check("solo art texture kept referenced for the draw callback (audit 2026-11-28: a texture loaded inside _draw is freed after it)", r._art_tex != null and r._art_tex.resource_path == "res://assets/ui/menu/chara_SEL02.png")
	var onl := _page(true)
	onl.char_id = 3
	th.check("online: no character art", onl.art_rect().size == Vector2.ZERO)

	# PS3-results-4: art, glyph and team names ignore the flip gate; only widget text hides
	var gsolo := _page(false)
	gsolo.char_id = 3
	for dt in [0.11, 0.19, 0.3]:   # as above: leaf mid-turn
		gsolo.advance(dt)
	gsolo.set_process(false)
	var gs_hidden := not gsolo.text_visible()
	gsolo.canvas.queue_redraw()
	await process_frame
	await process_frame
	th.check_eq("PS3-results-4: solo hidden: art + glyph drawn, no widget text", [gs_hidden, gsolo.draw_stats.art, gsolo.draw_stats.glyph, gsolo.draw_stats.widgets], [true, true, true, 0])
	var gonl := _page(true)
	for dt in [0.11, 0.19, 0.3]:
		gonl.advance(dt)
	gonl.set_process(false)
	gonl.canvas.queue_redraw()
	await process_frame
	await process_frame
	th.check_eq("PS3-results-4: online hidden: team names drawn, widgets not", [not gonl.text_visible(), gonl.draw_stats.names, gonl.draw_stats.widgets], [true, 3, 0])

	# PS3-results-2: stable tie order
	var tie := _page(true)
	tie.members = [{"name": "A", "total": 500}, {"name": "B", "total": 500}, {"name": "C", "total": 500}, {"name": "D", "total": 300}]
	th.check_eq("PS3-results-2: equal scores keep the input order", tie.team_entries().map(func(e): return e.name), ["A", "B", "C", "D"])
	tie.members = [{"name": "A", "total": 300}, {"name": "B", "total": 500}, {"name": "C", "total": 500}, {"name": "D", "total": 700}]
	th.check_eq("PS3-results-2: high to low, ties by index", tie.team_entries().map(func(e): return e.name), ["D", "B", "C", "A"])

	# values
	th.check("clamp 100000 -> 99999, -5 -> 0", ResultsScreen.clamp_score(100000) == 99999 and ResultsScreen.clamp_score(-5) == 0 and ResultsScreen.clamp_score(500) == 500)
	var big := _page(false, [100000, -5, 0, 99999, 7, 123456], 1.0)
	th.check("numbers clamped, Total clamped after the sum", big.text_of("Kill Score") == "99999" and big.text_of("Gold Score") == "0" and big.text_of("Total Score") == "99999")
	th.check("clear time 75.239 s -> ' 1:15.23'", ResultsScreen.format_time(75.239) == " 1:15.23", ResultsScreen.format_time(75.239))
	th.check("clear time truncates (59.999 -> ' 0:59.99'), not cleared -> --:--.--", ResultsScreen.format_time(59.999) == " 0:59.99" and ResultsScreen.format_time(-1.0) == "--:--.--" and ResultsScreen.format_time(754.256) == "12:34.25")
	var nc := _page(false, [0, 0, 0, 0, 0, 0], -1.0)
	th.check("not cleared shows --:--.--", nc.text_of("Clear Time") == "--:--.--")

	# the session path: limit, chapter 6
	var s := _session()
	s.clear_time = 2000.0
	s.hud.time_limit = 1800.0
	s.result = 1
	var cr := ResultsScreen.create(s)
	th.check("clear time = min(elapsed, limit)", _near(cr.clear_time, 1800.0) and ResultsScreen.format_time(cr.clear_time) == "30:00.00")
	th.check("00_00 cleared: no ending branch", not cr.cleared_last_chapter)
	var s6 := _session("00_08")
	s6.result = 1
	var c6 := ResultsScreen.create(s6)
	th.check("00_08 cleared: ending branch (chapter 6)", c6.cleared_last_chapter)

	# input + flow
	var got := []
	var a := _page()
	a.next.connect(func(): got.append("next"))
	a.ending.connect(func(): got.append("ending"))
	await process_frame
	_press(a, JOY_BUTTON_B)
	_press(a, JOY_BUTTON_X)
	th.check("B and X do nothing", got.is_empty() and not a.leaving)
	_press(a, JOY_BUTTON_A)
	th.check("A: next, SE kind 8 then kind 6 (riffle SEs come at period ends)", got == ["next"] and a.sounds == [8, 6], str(a.sounds))
	_press(a, JOY_BUTTON_A)
	th.check("A once only", got == ["next"])
	var ch := _page()
	ch.cleared_last_chapter = true
	var g2 := []
	ch.next.connect(func(): g2.append("next"))
	ch.ending.connect(func(): g2.append("ending"))
	_press(ch, JOY_BUTTON_A)
	th.check("chapter 6: ending instead of next", g2 == ["ending"])
	var ch2 := _page()
	ch2.cleared_last_chapter = true
	var g3 := []
	ch2.next.connect(func(): g3.append("next"))
	_press(ch2, JOY_BUTTON_A)
	th.check("chapter 6 without an ending listener: next (lobby)", g3 == ["next"])
	var solo := _page()
	var gs := []
	solo.next.connect(func(): gs.append(1))
	solo.advance(40.0)
	th.check("solo: no 30 s advance", gs.is_empty())
	var on := _page(true)
	var go := []
	on.next.connect(func(): go.append(1))
	on.advance(29.9)
	th.check("online: not before 30 s", go.is_empty())
	on.advance(0.2)
	th.check("online: 30 s without A leaves by itself (once)", go.size() == 1 and on.sounds.has(8))
	on.advance(5.0)
	th.check("only once", go.size() == 1)

	# team ranking
	th.check("ranks [500, 500, 300] -> 1, 1, 3", ResultsScreen.ranks([500, 500, 300]) == [1, 1, 3] and ResultsScreen.ranks([9, 5, 5, 1]) == [1, 2, 2, 4])
	th.check("online: Team Ranking label at (840, 325.33)", _near(on.widget("Team Ranking").x, 840.0) and _near(on.widget("Team Ranking").y, 325.33))
	th.check("online: rank numbers 1, 1, 3 at x 840, bottoms 366.67 + 42.67 k", [on.text_of("rank0"), on.text_of("rank1"), on.text_of("rank2")] == ["1", "1", "3"] and _near(on.widget("rank2").y, 366.67 + 85.34) and _near(on.widget("rank1").x, 840.0))
	th.check("online: name origins and row pitch", _near(on.widget("name0").x, 896.0) and _near(on.widget("name1").y, 581.0 * k))
	th.check("local player included", ["Soma", "Alucard", "Jonathan"].all(func(n): return [on.text_of("name0"), on.text_of("name1"), on.text_of("name2")].has(n)))
	th.check_eq("team names use glyph advances without widget tracking", on.widget("name0").get("track", 0.0), 0.0)
	th.check_eq("results use the third glyph set", ResultsScreen.tag_region(0), Rect2(1, 211, 12.5, 19.5))
	th.check_eq("first digit is on the last row", ResultsScreen.tag_region(52).position, Vector2(1, 295))
	th.check_eq("Irt advances 37 pixels", ResultsScreen.tag_advance("I") + ResultsScreen.tag_advance("r") + ResultsScreen.tag_advance("t"), 37)
	th.check_eq("narrow cells and space", [ResultsScreen.tag_advance("i"), ResultsScreen.tag_advance("j"), ResultsScreen.tag_advance("l"), ResultsScreen.tag_advance("1"), ResultsScreen.tag_advance(" ")], [7, 10, 8, 11, 7])
	th.check("online: sorted high to low (300 last)", on.text_of("name2") == "Soma")
	th.finish()
