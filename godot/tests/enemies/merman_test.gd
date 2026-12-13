# Headless test: godot --headless --path godot --script res://tests/enemies/merman_test.gd   (docs/roadmap/M1/39)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0
const WATER_X := 600.0   # x >= 600: water from y 215 down (no floor)

func _make(pos: Vector2, target: Node2D) -> EnemyMerman:
	var e := EnemyMerman.new()
	e.position = pos
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR and p.x < WATER_X or p.x < 0.0
	e.is_water = func(p: Vector2) -> bool: return p.x >= WATER_X and p.y >= 215.0
	root.add_child(e)
	e.setup("res://assets/enemies/fm68", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fm68/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(5000, FLOOR)
	root.add_child(target)
	var e := _make(Vector2(300, 280), target)
	th.check("EnemyParam HP 13 ATK 10", e.max_hp == 13.0 and e.atk == 10.0, "%s %s" % [e.max_hp, e.atk])
	await physics_frame
	await physics_frame
	th.check("on land: dropped to floor, walking 40 px/s", e.state == EnemyMerman.A_WALK and e.position.y == FLOOR and absf(e.vel.x) == 40.0, "s=%d y=%.1f vx=%.1f" % [e.state, e.position.y, e.vel.x])
	target.position = e.position + Vector2(100, 0)
	var shots: Array = []
	var ses: Array = []
	e.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	e.on_se = func(id: int, _p: Vector2) -> void: ses.append(id)
	var spat := false
	var t_spit := 0.0
	while e.state != EnemyMerman.A_SPIT and t_spit < 6.0:
		await create_timer(0.05).timeout
		t_spit += 0.05
	spat = e.state == EnemyMerman.A_SPIT
	await create_timer(1.2).timeout
	th.check("sees player -> approach -> wind-up -> spit", spat and e.shots >= 1, "shots=%d" % e.shots)
	th.check("spit fires 6..7 shots (every 0.12 s for 0.8 s, type 8 holder multiplier 1.0)", shots.size() >= 6 and shots.size() <= 7, "n=%d" % shots.size())
	th.check("each shot plays SE 0x9b", ses.size() == shots.size() and ses.all(func(x): return x == 0x9b), str(ses))
	if shots.size() > 0:
		var s0: EnemyMermanShot = shots[0]
		th.check("shot damage = merman ATK 10", s0.atk == 10.0, str(s0.atk))
		th.check("shot flies along facing, vy 0", signf(s0.vx) == float(s0.facing) and s0.position.y == s0.start.y, "vx=%.1f" % s0.vx)
		th.check("shot speeds up to 500 px/s", absf(s0.vx) == 500.0, "vx=%.1f" % s0.vx)
		th.check("start y = pivot - 5 (27 px above the feet - 5) +-5 jitter", absf(s0.start.y - (e.position.y - EnemyMerman.FEET_BELOW + EnemyMerman.MOUTH.y)) <= 5.0, "")
		var t := EnemyMermanShot.new()
		t.launch(Vector2.ZERO, -1, 10, RandomNumberGenerator.new())
		th.check("start vx -300 for left", t.vx == -300.0, "")
		t.step(0.5)
		th.check("vx after 0.5 s = -400", is_equal_approx(t.vx, -400.0), "vx=%.1f" % t.vx)
		t.scale_f = 10.0
		var r: Rect2 = t.hit_rects()[0]
		th.check("shot box: x +-1.8*scale, y +-1 (0x824f73a8)", is_equal_approx(r.size.x, 36.0) and is_equal_approx(r.size.y, 2.0), str(r))
		# PS3-fm68-1: no cull in the exe, so a needle still flies (and stays harmful) well past the old 1280 px stand-in
		t.position = Vector2.ZERO
		t.start = Vector2.ZERO
		for i in 24: t.step(0.5)   # 12 s at 500 px/s, short of the 8000 px leak guard
		th.check("PS3-fm68-1: needle alive and harmful beyond 1280 px", not t.dead and t.harmful and absf(t.position.x) > 1280.0, str(t.position))
		t.free()
	var h := _make(Vector2(300, 280), target)
	await physics_frame
	var hn: Array = []
	var hs: Array = []
	h.spawn_shot = func(s) -> void: hn.append(s); hs.append([s.start, s.facing]); s.free()
	h.holder = {"t": 0.0, "age": 0.0}
	h.set_physics_process(false)
	for i in 1300: h._holder_step(1.0 / 60.0)
	th.check("unreleased holder removed after 20 s", h.holder.is_empty() and hn.size() >= 140 and hn.size() <= 170, "n=%d" % hn.size())
	var d: Vector2 = hs[0][0] - h.position
	th.check("shot starts at pivot + (30 forward, -5) + jitter (0..5 forward, +-5)", d.x * hs[0][1] >= 30.0 and d.x * hs[0][1] <= 35.0 and absf(d.y + EnemyMerman.FEET_BELOW + 5.0) <= 5.0, str(d))
	h.queue_free()
	th.check("back to walk after release", e.state in [EnemyMerman.A_WALK, EnemyMerman.A_APPROACH, EnemyMerman.A_WINDUP, EnemyMerman.A_SPIT, EnemyMerman.A_RELEASE], "s=%d" % e.state)

	var w := _make(Vector2(800, 300), Node2D.new())
	w.target.position = Vector2(5000, 0)
	await physics_frame
	await physics_frame
	th.check("in water: swims", w.state == EnemyMerman.A_SWIM, "s=%d" % w.state)
	var vmin := 0.0
	var vmax := 0.0
	for i in 300:
		await physics_frame
		vmin = minf(vmin, w.vel.y)
		vmax = maxf(vmax, w.vel.y)
	th.check("swim vy = 15*sin (velocity, |vy| <= 15)", vmax <= 15.0 and vmin >= -15.0 and vmax - vmin > 10.0, "%.1f..%.1f" % [vmin, vmax])
	w.target.position = Vector2(810, 200)
	var leapt := false
	var top := 999.0
	for i in 1500:
		await physics_frame
		if w.state == EnemyMerman.A_LEAP:
			leapt = true
		top = minf(top, w.position.y)
		if top < 300.0 - 100.0:   # a leap that cancels at once (below the surface line, 0x822e0970) tries again 2 s later
			w.target.position = Vector2(5000, 0)
		if leapt and w.target.position.x > 4000.0 and w.state == EnemyMerman.A_SWIM:
			break
	th.check("player above -> leap", leapt, "")
	th.check("leap: no gravity while the head is in water, then ~133 px above where the head leaves it (0x822e0970)", top > 255.0 - 150.0 and top < 255.0 - 110.0, str(top))
	th.check("falls back into water -> swim", w.state == EnemyMerman.A_SWIM, "s=%d" % w.state)
	var wse: Array = []
	w.on_se = func(id: int, _p: Vector2) -> void: wse.append(id)
	w.kill()
	await physics_frame
	th.check("death: frame 13 shown (frame part +0xf8[0])", w.spr.visible and w.spr.animation == "f013", str(w.spr.animation))
	for i in 15: await physics_frame
	th.check("death: frame fades (alpha ~0.5 at 0.25 s)", w.spr.modulate.a > 0.3 and w.spr.modulate.a < 0.7, "%.2f" % w.spr.modulate.a)
	for i in 24: await physics_frame
	th.check("death: removed after 0.5 s", w.removed and not w.visible, "s=%d" % w.state)
	th.check("death SE 0x38 every 0.06 s (0x822e0ce8)", wse.size() >= 6 and wse.size() <= 8 and wse.all(func(x): return x == 0x38), str(wse))

	# death fling side = sign of +0x1b4 (hit side): a hit from the right (region vector pointing left) throws it left even when the target stands left
	var hfling_l := _make(Vector2(300, 280), target)
	await physics_frame
	await physics_frame
	hfling_l.target.position = hfling_l.position + Vector2(-100, 0)
	hfling_l.hit_from = hfling_l.position + Vector2(30, -20)
	hfling_l.hit_vec = Vector2(-1, 0)
	hfling_l.receive_hit(9999.0)
	await physics_frame
	th.check("death fling uses the hit vector (-1 -> vx -100), not the target side", hfling_l.vel.x == -100.0, str(hfling_l.vel))
	var hfling_r := _make(Vector2(300, 280), target)
	await physics_frame
	await physics_frame
	hfling_r.target.position = hfling_r.position + Vector2(100, 0)
	hfling_r.hit_from = hfling_r.position + Vector2(-30, -20)
	hfling_r.receive_hit(9999.0)
	await physics_frame
	th.check("death fling from the attacker centre: attacker left -> vx +100", hfling_r.vel.x == 100.0, str(hfling_r.vel))
	hfling_l.queue_free()
	hfling_r.queue_free()

	# Approach (0x822e0190): wind-up at 30..60 px, back to walk under 30.
	var a := _make(Vector2(300, 280), target)
	await physics_frame
	await physics_frame
	a.target.position = a._pt() + Vector2(45, 0)
	a._set_action(EnemyMerman.A_APPROACH)
	await physics_frame
	th.check("approach: 45 px away -> wind-up", a.state == EnemyMerman.A_WINDUP, "s=%d" % a.state)
	a.target.position = a._pt() + Vector2(20, 0)
	a._set_action(EnemyMerman.A_APPROACH)
	await physics_frame
	th.check("approach: 20 px away -> walk", a.state == EnemyMerman.A_WALK, "s=%d" % a.state)
	# Walk (0x822e0018): turns by itself every 4 s.
	a.target.position = Vector2(-5000, 0)
	a.position.x = 300.0
	var vx0: float = a.vel.x
	var turned_at := -1.0
	for i in 300:
		await physics_frame
		a.position.x = 300.0   # keep it off walls / edges
		if turned_at < 0.0 and signf(a.vel.x) != signf(vx0): turned_at = i / 60.0
	th.check("walk turns every 4 s", turned_at > 3.8 and turned_at < 4.2, "%.2f" % turned_at)
	a.queue_free()
	th.finish()
