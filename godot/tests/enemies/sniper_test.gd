# Headless test: godot --headless --path godot --script res://tests/enemies/sniper_test.gd   (docs/roadmap/M1/19)
extends SceneTree
var th := TestHarness.new(self)
var arrows: Array = []
var sounds: Array = []

func _make(param: int, target: Node2D) -> EnemySniper:
	var e := EnemySniper.new()
	e.param = param
	e.position = Vector2(200, 200)
	e.spawn_shot = func(a) -> void:
		root.add_child(a); arrows.append(a)
	e.on_sound = func(id: int, _p: Vector2) -> void: sounds.append(id)
	root.add_child(e)
	e.setup("res://assets/enemies/amala", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/amala/enemy.json")), target)
	return e

func _wait(s: float) -> void:
	await create_timer(s, true, true).timeout

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(2000, 200)
	root.add_child(target)
	var far := _make(0, target)
	far.position = Vector2(1200, 1200)
	target.position = far.position + Vector2(350, 260)
	for tick in 240:
		await physics_frame
		if far.state == EnemySniper.S_APPROACH: break
	var start := far.position
	var look := far.facing
	await physics_frame
	await physics_frame
	th.check("approach outside turn box tracks player and descends",
		far.state == EnemySniper.S_APPROACH and far.goal.is_equal_approx(target.position + Vector2(-100 * look, -80))
		and far.position.x > start.x and far.position.y > start.y, "start=%s pos=%s goal=%s" % [start, far.position, far.goal])
	far.queue_free()
	target.position = Vector2(2000, 200)
	var e := _make(0, target)
	th.check("EnemyParam HP 12 ATK 10", e.max_hp == 12.0 and e.atk == 10.0, "%s %s" % [e.max_hp, e.atk])
	await _wait(0.3)
	th.check("waits out of 400 box, no boxes", e.state == EnemySniper.S_WAIT and e.boxes().is_empty(), "state=%d" % e.state)
	target.position = Vector2(450, 300)
	var hidden_ok := true
	var ymin := 1e9
	var ymax := -1e9
	var nf := 0
	var body_moved := false
	while e.state != EnemySniper.S_MATERIALISE and nf < 200:
		await physics_frame; nf += 1
		if e.state == EnemySniper.S_ENTRANCE and e.sub == 1:
			if e.spr.self_modulate.a > 0.0: hidden_ok = false
			if e.position != Vector2(200, 200): body_moved = true
			ymin = minf(ymin, e.anchor.y); ymax = maxf(ymax, e.anchor.y)
	th.check("entrance: the arrow part drops from ~50 px above (N2)", ymin < 200.0 - 40.0 and ymin >= 200.0 - 50.0, "ymin=%.1f" % ymin)
	th.check("entrance: arrow overshoots below and comes back (8 - 0.3n)", ymax > 240.0 and nf > 30 and nf < 80, "ymax=%.1f frames=%d" % [ymax, nf])
	th.check("body invisible and in place, arrow only during entrance (exe 0x82271ed0 moves wing part 0)", hidden_ok and not body_moved, "")
	var my0 := e.position.y
	await physics_frame
	await physics_frame
	var rise := my0 - e.position.y
	th.check("materialise rises ~2 px/frame (0x822ee94c: (0, -1) x speed)", rise > 3.0 and rise < 4.5, "%.2f px / 2 f" % rise)
	th.check("appear sound 0x59", sounds.has(0x59))
	th.check("materialising", e.state == EnemySniper.S_MATERIALISE, "state=%d" % e.state)
	var t0 := 0.0
	while e.state == EnemySniper.S_MATERIALISE and t0 < 5.0:
		await _wait(0.05); t0 += 0.05
	th.check("param 0 -> approach after materialise", e.state == EnemySniper.S_APPROACH or e.state == EnemySniper.S_SHOOT, "state=%d" % e.state)
	th.check("opaque, arrow gone", e.spr.self_modulate.a >= 0.99 and not e.arrow_spr.visible, str(e.spr.self_modulate.a))
	# approach speed 0.6 px/frame = 36 px/s far from the goal
	e.rng.seed = 1
	e.shoot_after = 99.0
	e.state = EnemySniper.S_APPROACH
	target.position = e.position + Vector2(-250, 280)
	var p0 := e.position
	await physics_frame
	await physics_frame
	var step := e.position.distance_to(p0)
	th.check("approach 0.6 px/frame", step > 0.55 and step < 1.25, "%.3f px over 2 frames" % step)
	th.check("goal = player +100,-80", e.goal.is_equal_approx(target.position + Vector2(100, -80)), str(e.goal - target.position))
	# shot timer +0xf7f0 runs only when parked within 1 px of the goal (0x822ef910): no shot while flying in (V playtest)
	await _wait(1.5)
	th.check("no shot while still flying to the goal", e.state == EnemySniper.S_APPROACH and e.park_t == 0.0, "state=%d park=%.2f" % [e.state, e.park_t])
	e.rng.seed = 7   # star burst (rand(0,60)==0 per anim loop) can pre-empt the shot; fixed seed keeps the check deterministic
	e.position = e.goal + Vector2(0.5, 0)
	e.facing = -1   # the exe turns on a finished pass (state 6) before it parks; the player is to its left here
	var tpk := 0.0
	while e.state == EnemySniper.S_APPROACH and tpk < 2.5:
		await physics_frame; tpk += 1.0 / 60.0
	th.check("parked at the goal -> shoots after 0.5..2 s", e.state == EnemySniper.S_SHOOT and tpk >= 0.5, "state=%d after %.2f s" % [e.state, tpk])
	# reposition = sideways dash (0x822eff50): 3.5 px/frame toward part.x +- 100, no vertical move, speed *0.9 per frame once it stops
	e.play(0, true)
	var y0 := e.position.y
	var x0 := e.position.x
	e._go(EnemySniper.S_REPOSITION)
	await physics_frame
	await physics_frame
	th.check("dash: 3.5 px/frame x dx / length, horizontal", absf(e.speed - 3.5) < 0.001 and absf(e.vel.y) < 0.001 and e.vel.x > 150.0 and e.vel.x < 175.0, "speed %.3f vel %s" % [e.speed, e.vel])
	var guard := 0
	while e.state == EnemySniper.S_REPOSITION and e.sub < 2 and guard < 200:
		await physics_frame
		guard += 1
	th.check("dash covers about 100 px sideways, y unchanged", absf(absf(e.position.x - x0) - 100.0) < 15.0 and absf(e.position.y - y0) < 0.5, "dx %.1f dy %.2f" % [e.position.x - x0, e.position.y - y0])
	await physics_frame
	await physics_frame
	th.check("speed decays *0.9 after the dash", e.speed < 3.5 and e.speed > 2.0, "%.3f" % e.speed)
	guard = 0
	while e.state == EnemySniper.S_REPOSITION and guard < 600:
		await physics_frame
		guard += 1
	th.check("reposition ends in approach on the next hover pass", e.state == EnemySniper.S_APPROACH, "state=%d" % e.state)
	# star burst (state 9): 16 arrows at 22.5 deg steps, held, released together, fly along their angle
	e._go(EnemySniper.S_SPIN)
	var ps := e.position
	await _wait(0.5)
	th.check("burst stays in place", e.position.distance_to(ps) < 0.01 and e.state == EnemySniper.S_SPIN, "d=%.3f" % e.position.distance_to(ps))
	var held: Array = arrows.duplicate()
	th.check("burst spawns 16 held arrows", held.size() == 16 and held.all(func(x): return x.held and x.hit_rects().is_empty()), "%d" % held.size())
	var angs_ok := true
	for i in held.size():
		var want := Vector2(-sin(i * deg_to_rad(22.5)), -cos(i * deg_to_rad(22.5)))
		if not held[i].dir.is_equal_approx(want): angs_ok = false
	th.check("burst dir (-sin, -cos)(i*22.5 deg), arrow 0 up", angs_ok and held[0].dir.is_equal_approx(Vector2.UP))
	while e.state == EnemySniper.S_SPIN and e.sub == 2:
		await physics_frame
	th.check("burst arrows released", held.all(func(x): return not x.held and x.visible), "")
	var ring_ok := true
	for x in held:
		if absf(x.position.distance_to(ps) - 55.0) > 1.5: ring_ok = false
	th.check("burst ring radius 55 px (r = 0..10 summed)", ring_ok, "%.1f" % held[4].position.distance_to(ps))
	th.check("arrow has a 16x16 target box (breakable)", held[4].hurt_rect().size == Vector2(16, 16))
	var p_before: Array = held.map(func(x): return x.position)
	await _wait(0.5)
	var dir_ok := true
	for i in held.size():
		var mv: Vector2 = held[i].position - p_before[i]
		if mv.length() < 250.0 or mv.normalized().dot(held[i].dir) < 0.99: dir_ok = false
	th.check("burst arrows fly along their angle ~600 px/s", dir_ok)
	var hr0: Rect2 = held[4].hit_rects()[0]
	th.check("burst arrow hit box 16x16 at the tip", hr0.size == Vector2(16, 16) and hr0.get_center().is_equal_approx(held[4].position + held[4].dir * 10.0), str(hr0))
	while e.state == EnemySniper.S_SPIN:
		await physics_frame
	th.check("burst ends in approach", e.state == EnemySniper.S_APPROACH, "state=%d" % e.state)
	var kp: Vector2 = held[4].position
	var kvx: float = held[4].dir.x
	held[4].take_player_hit(5.0, 0, Vector2.ZERO)
	th.check("a player hit knocks the arrow away (state 4): harmless, no box", held[4].knocked and not held[4].harmful and held[4].hit_rects().is_empty())
	th.check("knock-away velocity (-+120, -160)", held[4].vel.is_equal_approx(Vector2(120.0 if kvx < 0.0 else -120.0, -160.0)), str(held[4].vel))
	await _wait(0.3)
	th.check("knocked arrow rises then falls back, fades (255 - 425 t)", is_instance_valid(held[4]) and held[4].modulate.a < 0.55 and held[4].modulate.a > 0.35 and held[4].position.y < kp.y, "a=%.2f" % (held[4].modulate.a if is_instance_valid(held[4]) else -1.0))
	await _wait(0.4)
	th.check("knocked arrow removed after 0.6 s", not is_instance_valid(held[4]) or held[4].dead)
	for x in held:
		if is_instance_valid(x): x.queue_free()
	arrows.clear()
	# shoot: player left and nearly level, off the 45 deg line -> the arrow still flies 45 deg down (code, V-OBSERVED Xenia)
	sounds.clear()
	target.position = e.position + Vector2(-200, 20)
	e.facing = -1
	e._go(EnemySniper.S_SHOOT)
	e.bow_played = false; e.shot_fired = false
	e.play(2, true)
	var w := 0.0
	while arrows.is_empty() and w < 3.0:
		await physics_frame; w += 1.0 / 60.0
	th.check("bow sound then arrow", sounds.has(0x5a) and arrows.size() == 1, "%s %d" % [sounds, arrows.size()])
	var a: EnemyArrow = arrows[0]
	th.check("arrow damage = ATK 10", a.atk == 10.0)
	var hr: Rect2 = a.hit_rects()[0]
	th.check("arrow box 16x16 at tip (OPD frame 57)", hr.size == Vector2(16, 16) and hr.get_center().is_equal_approx(a.position + a.dir.normalized() * 10.0), str(hr))
	th.check("arrow spawn +-30,8", a.position.is_equal_approx(e.position + Vector2(30 * e.facing, 8)), str(a.position - e.position))
	# spawn inside the bow-draw art (frame 15, ox -6 oy 5, 104x113), lower half (V playtest: it left from above the wings)
	var art := Rect2(e.position + e.origin_shift + Vector2(-6, 5), Vector2(104, 113))
	if e.facing != e.art_dir: art.position.x = 2.0 * (e.position.x + e._pivot_x()) - art.end.x
	th.check("arrow leaves from the bow (lower half of the art)", art.grow(-2).has_point(a.position) and a.position.y > art.get_center().y - 8.0, "%s in %s" % [a.position, art])
	var ax := a.position
	await physics_frame
	th.check("arrow first frame stationary", a.position == ax and sounds.has(0x57), str(a.position - ax))
	th.check("arrow fixed 45 deg down-forward, dir (facing, 1), not aimed", e.facing == -1 and a.dir.is_equal_approx(Vector2(-1, 1)), str(a.dir))
	var p1 := a.position
	await _wait(0.5)
	var mv := a.position - p1
	var v := mv.length() / 0.5
	th.check("arrow (-600, +600) px/s = ~849 px/s", v > 820.0 and v < 880.0 and mv.normalized().dot(a.dir.normalized()) > 0.999, "%.1f px/s" % v)
	# approach goal (player +-100, -80) puts the player on the arrow line from the spawn point
	e._retarget()
	var spawn := e.goal + Vector2(30 * (1 if e.goal.x < target.position.x else -1), 8)
	var ang := rad_to_deg(absf((target.position - spawn).angle_to(Vector2(signf(target.position.x - spawn.x), 1))))
	th.check("approach goal puts the player on the 45 deg line (< 3 deg)", ang < 3.0, "%.1f deg" % ang)
	while e.state == EnemySniper.S_SHOOT:
		await physics_frame
	th.check("after shot -> approach", e.state == EnemySniper.S_APPROACH, "state=%d" % e.state)
	# death
	e.kill()
	await _wait(0.2)
	th.check("death spins/burns", e.state == EnemySniper.S_DEATH and sounds.has(0xab), "state=%d" % e.state)
	await _wait(2.2)
	th.check("gone after fade", e.removed and not e.visible, "state=%d" % e.state)
	# param 1: appears at once, drifts until player near
	var target2 := Node2D.new()
	target2.position = Vector2(5000, 200)
	root.add_child(target2)
	var d := _make(1, target2)
	await _wait(2.0)
	th.check("param 1 -> drift state 4", d.state == EnemySniper.S_DRIFT, "state=%d" % d.state)
	var tw := 0.0
	var dmax := 0.0
	while tw < 6.0:
		await physics_frame; tw += 1.0 / 60.0
		dmax = maxf(dmax, d.position.distance_to(d.spawn_pos))
	th.check("drift stays within ~150 px of spawn (N4)", d.state == EnemySniper.S_DRIFT and dmax < 160.0, "dmax=%.1f" % dmax)
	th.check("drift moves at 25 px/s (direction x speed)", absf(d.vel.length() - 25.0) < 1.0, str(d.vel))
	th.check("param 1 still drift", d.state == EnemySniper.S_DRIFT, "state=%d" % d.state)
	d.receive_hit(1.0)
	th.check("hit in drift -> approach", d.state == EnemySniper.S_APPROACH, "state=%d" % d.state)
	await _wait(11.0)
	th.check("arrow removed after 10 s", not is_instance_valid(a) or a.dead)
	# exe +0x60 = player body-box centre (0x82448730): 20.5 px above the feet standing; the approach goal uses it
	var pl := Player.new()
	pl.position = Vector2(400, 300)
	th.check("player target point = body centre (feet - 20.5)", pl.target_point().is_equal_approx(Vector2(400, 279.5)), str(pl.target_point()))
	e.target = pl
	e.position = pl.position + Vector2(-150, -150)
	e.facing = 1
	e._retarget()
	th.check("sniper goal from the body centre", e.goal.is_equal_approx(pl.target_point() + Vector2(-100, -80)), str(e.goal - pl.position))
	# vt+0xb0 = 0x82358150: box AND same room id (0x823c3150) at part 0 and at the player point
	var sh := StageHit.new()
	sh.w = 100; sh.h = 50
	sh.data = PackedByteArray(); sh.data.resize(sh.w * sh.h * 2)
	for ty in sh.h:
		for tx in sh.w:
			sh.data[(ty * sh.w + tx) * 2] = 1 if tx < 50 else 2
	e.hit = sh
	e.position = Vector2(780, 300)
	pl.position = Vector2(780 + 50, 320)
	var in_same := e._in_box(300, 300, 300, 300)
	pl.position = Vector2(780 - 50, 320)
	th.check("box test needs the same room (0x823c3150)", not in_same and e._in_box(300, 300, 300, 300))
	e.hit = null
	e.target = null
	pl.free()
	# OnDeath 0x822f2490 during a burst: held arrows -> arrow state 3 (no box, spin +-0.25 rad/frame, vy += 600 dt, fade 480 / s)
	arrows.clear()
	var target3 := Node2D.new()
	target3.position = Vector2(5000, 200)
	root.add_child(target3)
	var k := _make(1, target3)
	await _wait(2.0)
	k._go(EnemySniper.S_SPIN)
	await _wait(0.4)
	var kh: Array = arrows.filter(func(x): return x.held)
	k.kill()
	th.check("death in burst: held arrows spun off, harmless", kh.size() == 16 and kh.all(func(x): return x.spun and not x.held and x.hit_rects().is_empty() and absf(x.spin) <= 0.25), "%d" % kh.size())
	var ky: float = kh[0].position.y
	await _wait(0.3)
	th.check("spun-off arrow falls (600 px/s^2) and fades", kh[0].position.y > ky + 20.0 and kh[0].modulate.a < 0.6, "dy=%.1f a=%.2f" % [kh[0].position.y - ky, kh[0].modulate.a])
	await _wait(0.4)
	th.check("spun-off arrows removed at alpha 0 (~0.53 s)", kh.all(func(x): return not is_instance_valid(x) or x.dead))
	th.finish()
