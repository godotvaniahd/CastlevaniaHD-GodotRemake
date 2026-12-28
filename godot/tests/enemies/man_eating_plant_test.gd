# Headless test: godot --headless --path godot --script res://tests/enemies/man_eating_plant_test.gd   (docs/enemies/syoku.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var stats := StageObjects._param_stats("syoku")
	th.check("own EnemyParam row (HP 23)", int(stats.get("hp", 0)) == 23, str(stats.get("hp")))
	var target := Node2D.new()
	target.position = Vector2(700, 300)
	root.add_child(target)
	var shots := []
	var counts := {"ball": 0, "seed": 0, "ball_atk": -1.0, "seed_at": Vector2(INF, INF)}
	var p := EnemyManEatingPlant.new()
	p.position = Vector2(400, 300)
	p.facing = 1
	p.is_solid = func(q: Vector2) -> bool: return q.y >= 300.0
	p.spawn_shot = func(s) -> void:
		if s is EnemySeedBall:
			counts.ball += 1
			counts.ball_atk = s.atk
		if s is EnemyDemonseed:
			counts.seed += 1
			if counts.seed == 1: counts.seed_at = s.position - p.head_world()
		root.add_child(s)
		shots.append(s)
	root.add_child(p)
	var json = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fu_he/enemy.json"))
	json.stats = stats
	p.setup("res://assets/enemies/fu_he", json, target)
	for i in 120: await physics_frame
	th.check("player far / behind: waits", p.state == EnemyManEatingPlant.S_WAIT and not p.seen)
	var y0: float = p.head_off.y
	th.check("head sways above the root", y0 < -30.0 and y0 > -50.0, str(p.head_off))
	target.position = Vector2(550, 300)   # 150 px in front
	var balls := 0
	var seeds := 0
	for i in 900:
		await physics_frame
		balls = counts.ball
		seeds = counts.seed
		if seeds >= 6: break
	th.check("sees the player in front", p.seen)
	th.check("three seed balls", balls == 3, str(balls))
	th.check("then two Demonseed casts (3 seeds each)", seeds == 6, str(seeds))
	th.check("Demonseed at head + (dir x 10, 0)", (counts.seed_at as Vector2).distance_to(Vector2(10, 0)) < 0.01, str(counts.seed_at))
	th.check("seed ball damage = ATK", is_equal_approx(counts.ball_atk, p.atk), "%f %f" % [counts.ball_atk, p.atk])
	var q := EnemyManEatingPlant.new()
	q.position = Vector2(100, 300)
	q.facing = -1
	root.add_child(q)
	q.setup("res://assets/enemies/fu_he", json, target)
	await physics_frame
	th.check("closed body box: x - 16 dir .. x + 42 dir, y - 90 .. y (facing left mirrored)", q.hurt_boxes()[0] == Rect2(58, 210, 58, 90), str(q.hurt_boxes()))
	var sr: Rect2 = q._side_rect(EnemyManEatingPlant.SENSOR)
	th.check("sensor: 90 in front, 50 behind, y - 100 .. y + 30", sr == Rect2(10, 200, 140, 130), str(sr))
	q.receive_hit(1.0)
	await physics_frame
	th.check("a hit wakes it (player behind)", q.seen and q.state == EnemyManEatingPlant.S_BALLS, str(q.state))
	p.receive_hit(9999.0)
	th.check("death state", p.state == EnemyManEatingPlant.S_DEAD)
	var scraps := 0
	var green := 0
	for i in 200:
		await physics_frame
		for c in root.get_children():
			if c is FxSprite and c.animation in ["a053", "a054"] and not c.has_meta("counted"):
				c.set_meta("counted", true)
				scraps += 1
				if c.material is ShaderMaterial and (c.material as ShaderMaterial).get_shader_parameter("palette_offset") == 3:
					green += 1
	th.check("death scraps in palette row 3, green (0x8235e7b0..7c0)", scraps > 50 and green == scraps, "%d of %d" % [green, scraps])
	th.check("removed after 3.1 s", p.removed)
	th.check("all ten part effects (head, 8 stem parts, bulb) were spawned", p.fx_done == 10, str(p.fx_done))
	p.queue_free()
	for i in 240: await physics_frame
	var left := 0
	for c in root.get_children():
		if c is FxBurst or c is FxSprite or c is FxBlob:
			left += 1
	th.check("the part effects free themselves after the plant is gone", left == 0, str(left))
	# Init 0x8235a178: random start phase sway(frand(0, 3)); render layer 5 (in front of the players)
	var ph := []
	for i in 4:
		var z := EnemyManEatingPlant.new()
		root.add_child(z)
		z.setup("res://assets/enemies/fu_he", json, target)
		z._ensure_init()
		ph.append(z.sway)
		z.queue_free()
	th.check("start sway phase random in [0, 3)", ph.all(func(v): return v >= 0.0 and v < 3.0) and not (ph[0] == ph[1] and ph[1] == ph[2]), str(ph))
	th.check("layer 5: drawn in front of the players", q.z_index == DrawOrder.FRONT, str(q.z_index))
	# 0x8235d758 / 0x8235d820: target point (body centre), room id at +0xf37c (head + (dir 10, 0)) vs the point
	var tps := GDScript.new()
	tps.source_code = "extends Node2D\nfunc target_point() -> Vector2: return position + Vector2(0, -30)\nfunc body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))\n"
	tps.reload()
	var tn: Node2D = tps.new()
	root.add_child(tn)
	var r := EnemyManEatingPlant.new()
	r.position = Vector2(3000, 300)
	r.facing = 1
	var pts := []
	r.room_at = func(pt: Vector2) -> int:
		pts.append(pt)
		return 0
	root.add_child(r)
	r.setup("res://assets/enemies/fu_he", json, tn)
	await physics_frame
	tn.position = Vector2(3100, 300 + 60)   # feet 60 below (outside +50), body centre 30 below (inside)
	pts.clear()
	th.check("sees by the target point (feet out, centre in)", r._sees())
	th.check("room ids at the target point and at head + (dir 10, 0)", pts.size() == 2 and pts[0] == tn.position + Vector2(0, -30) and pts[1].is_equal_approx(r.head_world() + Vector2(10, 0)), str(pts))
	# 0x8235a538: sensor by the player's body box; the open plant stays open while its boxes touch the body
	tn.position = Vector2(3000 + 120, 300)   # body x 116..124: outside the sensor (x + 90)
	r.awake = false
	th.check("body outside the sensor: closed", not r._sensor())
	tn.position = Vector2(3000 + 92, 300)   # body x 88..96 touches the sensor edge (x + 90)
	th.check("body box touching the sensor opens it", r._sensor())
	# death 0x8235ca58: head shake sin(10 pi t) x pi / 4 for 1.5 s, sway at dt x 7 (then x 2)
	r.receive_hit(9999.0)
	var maxr := 0.0
	var s0: float = r.sway
	await physics_frame
	await physics_frame
	var ds := fposmod(r.sway - s0, 3.0)
	for i in 80:
		await physics_frame
		maxr = maxf(maxr, absf(r.head.rotation))
	th.check("death shake amplitude pi / 4", maxr > 0.7 and maxr <= PI / 4.0 + 0.001, str(maxr))
	th.check("death sway at 7 x dt before 1.5 s", ds > 0.15 and ds < 0.3, str(ds))
	# draw 0x8235ac58 (2026-11-02): parts about their OPD pivots, pulse, death tint / pinch
	_draw_checks(json, target)
	r.queue_free()
	th.finish()

func _draw_checks(json, target: Node2D) -> void:
	var a := EnemyManEatingPlant.new()
	a.position = Vector2(500, 300)
	a.facing = 1
	root.add_child(a)
	a.setup("res://assets/enemies/fu_he", json, target)
	a._ensure_init()
	# bulb frame 0: canvas ox / oy 0, pivot (36, 24): top-left (-36, -24) from its point (0, -28); box (13, 20, 32, 32) -> (-23, -4) + (0, -28)
	th.check("bulb part drawn about its pivot (-36, -24)", a.parts[0].origin == Vector2(-36, -24), str(a.parts[0].origin))
	th.check("stem part about its pivot (-7, -8)", a.parts[1].origin == Vector2(-7, -8), str(a.parts[1].origin))
	th.check("bulb contact box = frame box + (0, -28)", a._part_box(0) == Rect2(500 - 23, 300 - 32, 32, 32), str(a._part_box(0)))
	th.check("stem box = frame 8 box about the pivot", a._part_box(1) == Rect2(a.position + a.stem_off[0] + Vector2(-4, -5), Vector2(10, 10)), str(a._part_box(1)))
	a.facing = -1
	th.check("mirrored bulb box", a._part_box(0) == Rect2(500 + 23 - 32, 300 - 32, 32, 32), str(a._part_box(0)))
	a.facing = 1
	a.awake = true
	a.parity = 0
	th.check("open: head + parts 0, 2, 4, 6, 8 (even registration)", a.hurt_boxes().size() == 6, str(a.hurt_boxes().size()))
	a.parity = 1
	th.check("open: head + parts 1, 3, 5, 7 (odd registration)", a.hurt_boxes().size() == 5, str(a.hurt_boxes().size()))
	a.awake = false
	# bulb pulse f = 2 (1 - sin(clock x 0.2 pi))^2 + 0.5 in [0.5, 2.5]
	var lo := 9.0
	var hi := 0.0
	for i in 100:
		a.clock = 5.0 * float(i) / 100.0
		a._draw_state()
		lo = minf(lo, a.parts[0].pulse)
		hi = maxf(hi, a.parts[0].pulse)
	th.check("bulb pulse stays in [0.5, 2.5]", lo >= 0.499 and hi <= 2.501 and hi > 2.4, "%f %f" % [lo, hi])
	# death draw by time
	a.state = EnemyManEatingPlant.S_DEAD
	a.death_t = 0.75
	a._draw_state()
	th.check("death tint at 0.75 s = (255, 128 + 63, 127)", a.head.tint.is_equal_approx(Color(1.0, 191.0 / 255.0, 127.0 / 255.0)), str(a.head.tint))
	a.death_t = 1.75
	a._draw_state()
	th.check("head pinches 1.5 .. 2.0 (p = 0.5: A = 0.65, B = 0.35)", a.head.mode == PlantPart.Mode.PINCH_SIDES and absf(a.head.edge_a - 0.65) < 0.001 and absf(a.head.edge_b - 0.35) < 0.001, "%f %f" % [a.head.edge_a, a.head.edge_b])
	a.death_t = 2.25   # k = 2: part 6 pinches, parts 7 / 8 gone, parts 0..5 plain
	a._draw_state()
	th.check("stem part 8 - int((t - 2) x 10) pinches, those above are gone", a.parts[6].mode == PlantPart.Mode.PINCH_ENDS and not a.parts[7].visible and not a.parts[8].visible and a.parts[5].visible and not a.head.visible)
	a.death_t = 2.9
	a._draw_state()
	th.check("2.8 .. 3.1: only the bulb, fading", a.parts[0].mode == PlantPart.Mode.FADE_BULB and not a.parts[1].visible)
	a.queue_free()
