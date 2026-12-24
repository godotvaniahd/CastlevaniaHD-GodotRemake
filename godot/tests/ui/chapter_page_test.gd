# Headless test: godot --headless --path godot/godot --script res://tests/ui/chapter_page_test.gd
# Chapter page 0x24 (docs/menus/online-results-extras.md, MN-online-results-extras-1 / -2): widget table, 2.0 s then `finished`, the member-left notice for 1.5 s each; stage end page 0x25
# (MN-online-results-extras-3): the riffle page between the stage and Results.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	SaveData.set_current(SaveData.new())
	var t := MenuWidgetTable.load_page("chapter_page")
	th.check_eq("table: 3 widgets at (826, 492) / (826, 542) / (826, 645)", [t.count(), t.at(0).x, t.at(0).y, t.at(1).y, t.at(2).y], [3, 826.0, 492.0, 542.0, 645.0])
	var p := ChapterPage.new()
	p.chapter = 1
	p.hard = true
	root.add_child(p)
	await process_frame
	p.set_process(false)   # stepped by hand
	p.elapsed = 0.0
	var fin := []
	p.finished.connect(func(): fin.append(p.elapsed))
	th.check_eq("pictures map2_l / map2_r on the page", [p.pic_l != null, p.pic_r != null], [true, true])
	th.check_near("map at (1264, 400) x 2/3", p.map.position.x, 1264.0 * MenuWidgetTable.K)
	th.check_eq("boss marker of chapter 1 present (data + asset)", p.marker != null or SoloLobby.boss_marker(1) == Vector2.INF, true)
	# two-line title: last line on y + 20 = 665 (1080p), step 60.2 upward (chapters 1, 2, 5, 6, 7 and 8 have two)
	var def := LevelRegistry.get_def(1)
	var real_title := def.title
	def.title = "Upper\nLower"
	var two := p.title_lines()
	def.title = real_title
	th.check_eq("two-line title texts", [two[0].text, two[1].text], ["Upper", "Lower"])
	th.check_near("two-line title: last line", two[1].y, 665.0 * MenuWidgetTable.K, 0.05)
	th.check_near("two-line title: step 40.13 upward", two[1].y - two[0].y, 40.13, 0.05)
	def.title = "The End of Chaos"
	th.check_near("one-line title on y", p.title_lines()[0].y, 645.0 * MenuWidgetTable.K, 0.05)
	def.title = real_title
	p.advance(1.9)
	th.check_eq("not yet at 1.9 s", fin, [])
	p.advance(0.1)
	th.check_eq("finished at 2.0 s, once", fin.size(), 1)
	p.advance(1.0)
	th.check_eq("... and only once", fin.size(), 1)
	p.member_left("Alice")
	p.member_left("Bob")
	p.advance(0.1)
	th.check_eq("member left: the notice text 16/372", p.notice, "Alice has left the team.")
	p.advance(1.5)
	th.check_eq("the notice closes after 1.5 s", p.notice, "")
	p.advance(0.1)
	th.check_eq("then the next one", p.notice, "Bob has left the team.")
	p.advance(1.5)
	th.check_eq("... then none", p.notice, "")
	p.queue_free()
	await process_frame
	# stage end page 0x25: the Results come after the riffle (>= 0.75 s), not at once
	var s := StageSession.new()
	root.add_child(s)
	await process_frame
	s._open_stage_end_page()
	th.check_eq("0x25: the riffle page first, no Results yet", [s.results == null, s.get_children().any(func(c): return c is RifflePage)], [true, true])
	await th.wait_until(func() -> bool: return s.results != null, 900, "Results after the riffle")
	th.check_eq("0x25 -> 0x26 Results", s.results != null, true)
	th.finish()
