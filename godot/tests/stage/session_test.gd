# Headless test: godot --headless --path godot --script res://tests/stage/session_test.gd   (docs/roadmap/M1/30, 31)
extends SceneTree
var th := TestHarness.new(self)

func _make() -> Array:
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
	root.add_child(s)
	s.setup(p, so, hud)
	return [p, so, hud, s]

func _init() -> void:
	await th.setup()
	var a := _make()
	var p: Player = a[0]
	var so: StageObjects = a[1]
	var s: StageSession = a[3]
	th.check("item categories from BASE", StageSession.item_category(2374) == 13 and StageSession.item_value(2374) == 0 and StageSession.item_value(600) == 100 and StageSession.item_value(7400) == 5000)
	# REW-1 / 2: Item Score of gained items, through the real pick-up path
	var rp := Player.new()
	rp.save = SaveData.new_game()
	var rs := StageSession.new()
	root.add_child(rs)
	var hook := Pickup.on_collect
	Pickup.on_collect = rs._on_pickup
	Pickup.apply(rp, 600)
	th.check_eq("a dropped armour: Item Score 100", rs.item, 100)
	Pickup.apply(rp, 7321)
	th.check_eq("a hidden treasure: +5000", rs.item, 5100)
	Pickup.apply(rp, 0x2a)
	Pickup.apply(rp, 2374)
	th.check_eq("a heart and food: nothing", rs.item, 5100)
	Pickup.apply(rp, 1)
	th.check("money: gold score only", rs.item == 5100 and rs.gold > 0, "%d %d" % [rs.item, rs.gold])
	th.check_eq("money or a heart in a chest adds nothing to the chest's own score", [StageSession.item_value(1), StageSession.item_value(0x2a)], [0, 0])
	Pickup.on_collect = hook
	rs.souls = SomaSouls.new()
	rs.souls.save = rp.save
	var sp := Node2D.new()
	root.add_child(sp)
	rs._on_soul_absorbed(38, sp)
	th.check_eq("an absorbed soul: +100", rs.item, 5200)
	rs.free()
	rp.free()
	sp.free()
	var flea: EnemyBase = so.static_enemies.filter(func(e): return e is EnemyFleaman)[0]
	flea.kill()
	th.check("kill score = EnemyParam EXP (Fleaman 100)", s.kill == 100, str(s.kill))
	Pickup.apply(p, 3)    # 50 gold
	Pickup.apply(p, 4)    # 100 gold; 2x id 1 below: 50+100+1+10+1 = 162 (V's run, launch rule); TU: 5 x 10 = 50
	Pickup.apply(p, 2)
	Pickup.apply(p, 1)
	Pickup.apply(p, 1)
	th.check("gold score TU default = 5 x max(10, v/10) = 50", s.gold == 50, str(s.gold))
	th.check("gold score launch = raw gold (V run 162)", [50, 100, 10, 1, 1].reduce(func(a, v): return a + StageSession.gold_score(v, false), 0) == 162)
	th.check("gold score TU = max(10, gold/10)", StageSession.gold_score(50, true) == 10 and StageSession.gold_score(1000, true) == 100)
	p.damage.died.emit()
	th.check("solo death -> result -2, timer stops", s.result == -2 and not s.hud.running)
	th.check("Failed splash starts on the result frame (row 1)", s.splash != null and s.splash.row == 1)
	var waited := 0.0
	while s.results == null and waited < 30.0:   # splash 5.5 s + jingle + 0.5 s fade + 1.0 s
		await create_timer(0.25).timeout
		waited += 0.25
	th.check("then the Results screen; clear time --:--.--", s.results != null and s.results.text_of("Clear Time") == "--:--.--")
	if s.results:
		th.check("total = 100 + 50 = 150", s.results.text_of("Total Score") == "150", s.results.text_of("Total Score"))

	var b := _make()
	var s2: StageSession = b[3]
	var hud2: Hud = b[2]
	hud2.elapsed = 900.0   # half the 30:00 limit used
	s2.end(1)
	th.check("clear: no-damage 10000, time bonus = 0.5 * 30000", s2.no_damage_bonus == 10000 and s2.time_bonus == 15000, "%d %d" % [s2.no_damage_bonus, s2.time_bonus])
	var c := _make()
	var s3: StageSession = c[3]
	c[0].damage.hurt.emit(5.0)
	s3.end(1)
	th.check("hit once -> no no-damage bonus", s3.no_damage_bonus == 0)
	th.check("clear time formatted", ResultsScreen.format_time(754.256) == "12:34.25", ResultsScreen.format_time(754.256))
	th.finish()
