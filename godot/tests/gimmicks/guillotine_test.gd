# Headless test: godot --headless --path godot --script res://tests/gimmicks/guillotine_test.gd   (docs/gimmicks/guillotine.md fix list 1-4; shapes / draw are stand-ins)
extends SceneTree
var th := TestHarness.new(self)


func _run(g: GimmickGuillotine, secs: float) -> void:
	for i in int(secs * 600.0 + 0.5):
		g.step(1.0 / 600.0)

func _init() -> void:
	await th.setup()
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	var want := {"00_04": [4, 4], "00_07": [8, 8], "00_09": [7, 12]}
	for stage in want:
		var hit := StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [stage, stage])
		p.hit = hit
		for hard in [false, true]:
			var so := StageObjects.new()
			so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
			root.add_child(so)
			so.setup(hit, stage, [p], hard)
			so.process_mode = Node.PROCESS_MODE_DISABLED
			var gs := []
			for c in so.get_children():
				if c is GimmickGuillotine:
					gs.append(c)
			var n: int = want[stage][1 if hard else 0]
			th.check("%s %s: %d guillotines" % [stage, "Hard" if hard else "Normal", n], gs.size() == n, str(gs.size()))
			if stage == "00_04":
				var g0: GimmickGuillotine = gs[0]
				var g1: GimmickGuillotine = gs[1]
				var per0 := TAU / g0.speed
				th.check("%s: period %.2f s, length %d, amplitude 40 deg (set.dat 0x42200000; the doc said 42), start at the right extreme" % ["Hard" if hard else "Normal", per0, g0.length], absf(per0 - (2.5 if hard else 3.0)) < 0.001 and g0.length == 24.0 and absf(rad_to_deg(g0.amp) - 40.0) < 0.01 and absf(g0.angle - g0.amp) < 1e-5, "len=%s amp=%s ang=%s" % [g0.length, rad_to_deg(g0.amp), g0.angle])
				th.check("negative p3 / p4: left extreme, swings the other way", g1.angle < 0.0 and g1.speed < 0.0)
				th.check("p0 = 0: pivot snapped to the ceiling (x unchanged, y <= placed)", g0.pivot.x == 2848.0 and g0.pivot.y <= 2768.0, str(g0.pivot))
	# ---- behaviour: synthetic pendulum ----
	var g := GimmickGuillotine.new()
	g.pivot = Vector2(500, 100)
	g.position = g.pivot
	g.length = 96.0
	g.amp = deg_to_rad(42.0)
	g.speed = TAU / 3.0
	g.state = 2   # built without add_to: past the stage-start wait (state 1)
	root.add_child(g)
	g.set_physics_process(false)
	th.check("not breakable (rule 9)", not g.has_method("hurt_rect") and not g.has_method("take_player_hit"))
	_run(g, 3.0)
	th.check("two SE 0x103 per period", g.se_count == 2, str(g.se_count))
	_run(g, 6.0)
	th.check("four more in two periods", g.se_count == 6, str(g.se_count))
	# phase 0: blade straight down; three axis-aligned boxes (pass 2)
	g.phase = 0.0
	g.angle = 0.0
	var c := g.blade_centre()
	th.check("at the bottom the blade's lower edge centre B is below the pivot by length + 36", absf(c.y - (100.0 + 96.0 + 36.0)) < 0.01 and absf(c.x - 500.0) < 0.01)
	var bx := g.boxes()
	th.check("three boxes at a = 0: A (482, 228) +-5, B (500, 232) +-10, C (518, 228) +-5", bx.size() == 3 and bx[0] == Rect2(477, 223, 10, 10) and bx[1] == Rect2(490, 222, 20, 20) and bx[2] == Rect2(513, 223, 10, 10), str(bx))
	var r := Rect2(c - Vector2(4, 8), Vector2(8, 16))
	th.check("blade overlaps a player rect", g.hits_rect(r))
	th.check("a rect only beside the two corners and above the box top is not hit", not g.hits_rect(Rect2(Vector2(470, 200), Vector2(5, 5))) and not g.hits_rect(Rect2(Vector2(490, 200), Vector2(8, 10))))
	g.angle = g.amp
	var a_r := g.amp
	var bx2 := g.boxes()
	var wantB := Vector2(500, 100) + Vector2(132.0 * sin(a_r), 132.0 * cos(a_r))
	th.check("a > 0: the blade is to the RIGHT; B follows the frame formula; the boxes stay axis-aligned", bx2[1].get_center().x > 500.0 and bx2[1].get_center().is_equal_approx(wantB) and bx2[1].size == Vector2(20, 20), str(bx2[1]))
	g.angle = 0.0
	th.check("percent attack, power 10, flags 0x30021 = 10 % of max HP", g.atk == 10.0 and g.flags == 0x30021 and CvDamage.enemy_hits_player(g.atk, g.flags, 0.0, 0.0, 300.0, []) == 30.0)
	th.check("re-hit 0.5 s, kept in the list of the player it hit (PlayerDamage)", g.player_rehit == 0.5)
	_run(g, 0.51)
	g.phase = 0.0
	g.angle = 0.0
	th.check("hits again after 0.5 s", g.hits_rect(r))
	th.check("far rect not hit", not g.hits_rect(Rect2(c + Vector2(100, 0), Vector2(8, 16))))
	# ctor default length 64 (p1 == 0)
	var so0 := StageObjects.new()
	so0.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so0)
	var gd := GimmickGuillotine.add_to(so0, {"x": 100, "y": 100, "index": 3, "params": [1, 0, 1109393408, 0, 1077936128]})
	th.check("p1 == 0: default length 64 (ctor 0x823a0840)", gd.length == 64.0)
	th.check("draw textures loaded (rope 5 x 16, blade 48 x 48), layer 2 band", gd.tex_rope != null and gd.tex_rope.get_size() == Vector2(5, 16) and gd.tex_blade.get_size() == Vector2(48, 48) and gd.z_index == DrawOrder.BG_OBJECT)
	# outside [-1, 1]: phase 0
	var o := {"x": 400, "y": 300, "params": [1, 50, 1109393408, 1073741824, 1077936128]}
	var so2 := StageObjects.new()
	so2.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so2)
	var g2 := GimmickGuillotine.add_to(so2, o)
	th.check("p3 = 2.0 (outside [-1, 1]): phase stays 0; p0 != 0 keeps y", g2.phase == 0.0 and g2.pivot == Vector2(400, 300))
	th.finish()
