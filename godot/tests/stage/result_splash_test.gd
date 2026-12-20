# Headless test: godot --headless --path godot --script res://tests/stage/result_splash_test.gd   (docs/menus/game-over.md MN-game-over-5)
extends SceneTree
var th := TestHarness.new(self)

func _splash(code: int) -> ResultSplash:
	var s := ResultSplash.create(code)
	root.add_child(s)
	s.set_process(false)   # the test drives the clock
	return s

func _run(s: ResultSplash, secs: float) -> void:
	var left := secs
	while left > 0.0:
		var d := minf(0.01, left)
		s.advance(d)
		left -= d

func _make() -> StageSession:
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
	s.stage_id = "00_00"
	root.add_child(s)
	s.setup(p, so, hud)
	s.set_process(false)
	return s

func _init() -> void:
	await th.setup()
	var rows: Array[int] = [-1, 0, -1, 1, 1, -1, 0, 2, 4, 3, -1]
	for code: int in range(-5, 6):
		th.check_eq("banner for result %d" % code, ResultSplash.row_for(code), rows[code + 5])
	th.check("no splash for Exit Game (-3)", ResultSplash.create(-3) == null)

	var a := _splash(1)
	await process_frame
	th.check("Success starts in state 0 (wait)", a.state == 0)
	_run(a, 1.79); th.check("state 0 lasts 1.8 s", a.state == 0)
	_run(a, 0.02); th.check("state 1 after 1.8 s", a.state == 1)
	_run(a, 0.70); th.check("state 2 after 0.7 s", a.state == 2)
	_run(a, 2.00); th.check("state 3 after 2.0 s", a.state == 3)
	_run(a, 0.19); th.check("not done at 4.69 s", not a.finished)
	_run(a, 0.02); th.check("done at 4.7 s", a.finished and a.state == 4)
	var g := ResultSplash.ghost(9, 0.45)
	th.check("ghost 9 at t = 0.45: scale 3.8, alpha 34.4", absf(g.scale - 3.8) < 0.001 and absf(g.alpha - 34.425) < 0.01, str(g))
	th.check("ghost 0 is invisible", ResultSplash.ghost(0, 0.7).alpha == 0.0 and absf(ResultSplash.ghost(9, 0.7).alpha - 114.75) < 0.01)

	for code in [2, 3]:
		var w := _splash(code)
		await process_frame
		th.check("code %d starts in state 1 (no 1.8 s wait)" % code, w.state == 1)
		_run(w, 2.88); var early := w.finished
		_run(w, 0.02)
		th.check("code %d done at 2.9 s" % code, not early and w.finished)

	var f := _splash(-1)
	await process_frame
	th.check("Failed: 70 columns of random numbers in range", f.r0.size() == 70 and f.r0.all(func(v): return v >= 10.0 * 2.0 / 3.0 and v <= 100.0) and f.r1.all(func(v): return v >= 100.0 * 2.0 / 3.0 and v <= 300.0))
	_run(f, 0.75)
	th.check("fade-in alpha at 0.75 s = 0.5 x 255", absf(f.column(5)[0][3] - 127.5) < 0.5, str(f.column(5)[0][3]))
	_run(f, 0.74); th.check("state 1 lasts 1.5 s", f.state == 1)
	_run(f, 0.02); th.check("state 2 (hold)", f.state == 2 and f.column(5)[0][3] == 255.0)
	_run(f, 2.00); th.check("state 3 (melt) after 2.0 s", f.state == 3)
	f.t = 1.0   # exactly mid-melt
	var c: Array = f.column(7)
	var r0: float = f.r0[7]
	th.check("melt t = 1.0 s: row 1 y = r0 x 0.5 + 128 x 0.5 - 64, alpha 127.5", absf(c[1][1] - (r0 * 0.5)) < 0.01 and absf(c[1][3] - 127.5) < 0.01, str(c[1]))
	th.check("melt t = 1.0 s: row 0 y = r0 x 0.5 - 64, row 2 alpha 0", absf(c[0][1] - (r0 * 0.5 - 64.0)) < 0.01 and c[2][3] == 0.0)
	var f2 := _splash(-2)
	await process_frame
	_run(f2, 5.49); th.check("Failed not done at 5.49 s", not f2.finished)
	_run(f2, 0.02); th.check("Failed done at 5.5 s", f2.finished)
	var lose := _splash(4)
	await process_frame
	_run(lose, 5.49)
	th.check("You Lose (row 3) uses the strip: 5.5 s", lose.row == 3 and not lose.finished)
	lose.advance(0.02)
	th.check("You Lose done at 5.5 s", lose.finished)
	var paused := _splash(1)
	paused.advance(0.0); paused.advance(-1.0)
	th.check("the clock does not run for dt <= 0", paused.t == 0.0)

	# jingles
	th.check("jingle: Success BGM_005, word 5 == 1 -> BGM_006", StageSession.jingle_cue_for(1) == "BGM_005" and StageSession.jingle_cue_for(1, 0, 1) == "BGM_006")
	th.check("jingle: Failed BGM_008 + word 4 (1..4), else BGM_008", StageSession.jingle_cue_for(-1) == "BGM_008" and StageSession.jingle_cue_for(-2, 2) == "BGM_010" and StageSession.jingle_cue_for(-1, 4) == "BGM_012" and StageSession.jingle_cue_for(-1, 7) == "BGM_008")
	th.check("no jingle for Exit Game", StageSession.jingle_cue_for(-3) == "")
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	th.check("no jingle in Survival", StageSession.jingle_cue_for(2) == "" and StageSession.jingle_cue_for(-1) == "")
	StageSession.play_mode = StageSession.MODE_SOLO

	# flow: Success -> splash starts on the result frame, the Results wait for splash + jingle
	var s := _make()
	s.end(1)
	th.check("splash on the result frame (row 0), no delay", s.splash != null and s.splash.row == 0 and s._phase == 1)
	th.check("result 1 starts BGM_005", s.jingle_cue == "BGM_005")
	var jl := s._jingle_len
	print("INFO BGM_005 length ", jl)
	if s.jingle != null:
		var long_jingle := jl > 4.7
		s.set_process(true)
		s.set_process(false)
		var t := 0.0
		while t < 4.8:
			s._process(0.05)
			s.splash.advance(0.05)
			t += 0.05
		th.check("splash done at ~4.7 s", s.splash.finished)
		th.check("Results wait for the jingle when it is longer than the splash", (not long_jingle) or s._phase == 1)
		while t < jl + 0.2:
			s._process(0.05)
			t += 0.05
		th.check("then the fade starts", s._phase >= 2)
	var replay := _make()
	replay.end(-4)
	th.check("replay error shows Success", replay.splash != null and replay.splash.row == 0)
	th.check_eq("replay error starts success music", replay.jingle_cue, "BGM_005")
	th.check_eq("replay error respects the alternate cue", StageSession.jingle_cue_for(-4, 0, 1), "BGM_006")
	th.check_eq("replay error awards no clear bonuses", [replay.result, replay.time_bonus, replay.no_damage_bonus], [-4, 0, 0])
	replay._process(0.1)
	th.check_eq("wait for the replay error banner", replay._phase, 1)
	var e := _make()
	e.end(-3)
	th.check("Exit Game: no splash, no jingle", e.splash == null and e.jingle_cue == "")
	e._process(0.1)
	th.check("Exit Game goes on to the fade at once", e._phase == 2)
	var bgm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/stage_bgm.json"))   # MN-game-over-6: DLC records carry words 4 / 5
	if bgm.has("00_04"):   # DLC present
		th.check_eq("stage_bgm.json 00_04: fail_jingle 4, success_alt 1", [int(bgm["00_04"].get("fail_jingle", -1)), int(bgm["00_04"].get("success_alt", -1))], [4, 1])
	th.finish()
