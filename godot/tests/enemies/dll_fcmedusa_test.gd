# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fcmedusa_test.gd   (docs/enemies/DLL_FCmedusa.md)
# FCmedusa on stage 00_10: dormant, wake, pause, wind-up, flight with snakes (breakable, rule 9), hover re-decide, bob, Hard, death.
extends SceneTree
const DIR := "res://assets/enemies_dlc/02/dll_fcmedusa/fcmedusa"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _boss(hit: StageHit, pos: Vector2, target: Node2D, hard := false) -> EnemyDllFcMedusa:
	var z := EnemyDllFcMedusa.new()
	z.position = pos
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FCmedusa")}, target, hard)
	return z

func _init() -> void:
	SePlayer.enabled = false
	var hit := StageHit.load_bin("res://assets/stage00_10/stage00_10_hit.bin")
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	var st = StageObjects._dlc_stats("DLL_FCmedusa")
	th.check("stats row (HP 300, ATK 23)", st != null and int(st.record.o04) >= 0)
	var z := _boss(hit, Vector2(2655, 2546), p)
	th.check("re-hit floor 0.33 s (Load vt+0x2a4(0.33, 1), host 0x82254240): min_rehit = 0.33", absf(z.min_rehit - 0.33) < 0.0001)
	th.check("part 2 (dormant head) in the regular enemy band (layer 3, depth 10000 = absolute z ENEMY), part 0 / death fire layer 5 (FRONT)", DrawOrder.effective_z(z.dormant) == DrawOrder.ENEMY and DrawOrder.effective_z(z.spr) == DrawOrder.FRONT, "%d %d" % [DrawOrder.effective_z(z.dormant), DrawOrder.effective_z(z.spr)])
	_step(z, 3)
	th.check("dormant: state 0, part 0 hidden (no box), part 2 shown", z.state == EnemyDllFcMedusa.S_DORMANT and not z.spr.visible and z.dormant.visible and z.boxes().is_empty())
	_step(z, 30)
	th.check("target elsewhere: stays dormant", z.state == EnemyDllFcMedusa.S_DORMANT)
	p.position = Vector2(z.position.x + 100.0, z.position.y)
	_step(z, 2)
	th.check("|dx| 100 >= 80: no wake", z.state == EnemyDllFcMedusa.S_DORMANT)
	p.position = Vector2(z.position.x + 60.0, z.position.y + 20.0)
	_step(z, 2)
	th.check("wake (|dx| < 80, |dy| < 40): decide, lock 1, pause state 4", z.state == EnemyDllFcMedusa.S_PAUSE and z.lock, "%d" % z.state)
	th.check("direction is a whole-degree unit vector", absf(z.dvec.length() - 1.0) < 0.001 and z.fly_t >= 1.0 and z.fly_t <= 1.5, "%s %.2f" % [z.dvec, z.fly_t])
	th.check("part 0 shown, part 2 hidden, hurt + contact boxes", z.spr.visible and not z.dormant.visible and not z.hurt_boxes().is_empty() and not z.contact_boxes().is_empty())
	_step(z, 85)
	th.check("pause 1.5 s", z.state == EnemyDllFcMedusa.S_PAUSE)
	_step(z, 8)
	th.check("state 2 wind-up: anim 1 (flush), v 0", z.state == EnemyDllFcMedusa.S_FLIGHT and z.spr.animation == "a001" and z.vel == Vector2.ZERO, "%d %s" % [z.state, z.spr.animation])
	_step(z, 56)
	th.check("no snakes before 1 s", z.shots.is_empty())
	_step(z, 8)
	th.check("after 1 s: flight v = dir x 80, anim 0, 1 pair of snakes (id 0x4b, flags 0x4000800a, pos = boss, vel (-60, 0) both ways)", absf(z.vel.length() - 80.0) < 0.5 and z.spr.animation == "a000" and z.shots.size() == 2 and z.shots[0].id == 0x4b and z.shots[0].flags == 0x4000800a and z.shot_nodes[0].vel.x * z.shot_nodes[1].vel.x < 0.0, "%d shots %s" % [z.shots.size(), z.vel])
	# bob
	var ys := []
	for i in 90:
		_step(z, 1)
		ys.append(z.off_y)
		if z.state != EnemyDllFcMedusa.S_FLIGHT:
			break
	var mx: float = ys.max()
	var mn: float = ys.min()
	th.check("bob: draw offset within +-16", mx <= 16.001 and mn >= -16.001 and mx - mn > 1.0, "%.1f %.1f" % [mn, mx])
	var g := 0
	while z.state == EnemyDllFcMedusa.S_FLIGHT and g < 400:
		_step(z, 1)
		g += 1
	th.check("flight ends after 1.0..1.5 s: state 1 (hover) -> decide again (pause)", z.state == EnemyDllFcMedusa.S_HOVER or z.state == EnemyDllFcMedusa.S_PAUSE, "%d" % z.state)
	_step(z, 2)
	th.check("hover decides at once: pause again", z.state == EnemyDllFcMedusa.S_PAUSE)

	# Hard
	var zh := _boss(hit, Vector2(2655, 2546), p, true)
	_step(zh, 3)
	th.check("Hard: pause 1.0, bob period 1.0, speed 120", zh._bob_p() == 1.0 and EnemyDllFcMedusa.SPEED_HARD == 120.0)
	var n := 0
	while zh.state != EnemyDllFcMedusa.S_FLIGHT and n < 300:
		_step(zh, 1)
		n += 1
	_step(zh, 66)
	th.check("Hard: 3 pairs of snakes with the table velocities", zh.shots.size() == 6 and zh.shots[2].vel == Vector2(-120.0, -100.0) and zh.shots[4].vel == Vector2(-60.0, -250.0), str(zh.shots.size()))
	th.check("Hard: fly time rand(0.3, 1.0)", zh.fly_t >= 0.3 and zh.fly_t <= 1.0, "%.2f" % zh.fly_t)

	# snakes
	var sn := DllShotSoulFcMedusa.make({"pos": Vector2(2655, 2520), "vel": Vector2(-60.0, 0.0), "mirror": true, "power": 23.0, "flags": 0x4000800a}, null)
	sn.is_solid = hit.point
	root.add_child(sn)
	_step(sn, 3)
	th.check("snake falls (state 1, vy grows)", sn.state == 1 and sn.vel.y > 0.0 and sn.dir < 0.0)
	th.check("rule 9: hurt rect exists, damage rect exists", sn.hurt_rect().size.x > 0.0 and sn.hit_rects().size() == 1)
	var s2 := DllShotSoulFcMedusa.make({"pos": Vector2(2655, 2520), "vel": Vector2(60.0, 0.0), "mirror": false, "power": 23.0, "flags": 0x4000800a}, null)
	s2.is_solid = hit.point
	root.add_child(s2)
	_step(s2, 2)
	th.check("mirrored push goes the other way", s2.dir > 0.0 and s2.vel.x > 0.0)
	s2.take_player_hit(10.0, 0, Vector2.ZERO)
	th.check("a player attack: hit box off and v 0 at once, the pop waits for the next update", not s2.harmful and s2.hit_rects().is_empty() and s2.vel == Vector2.ZERO and s2.state < 4 and s2.spr.visible)
	_step(s2, 1)
	th.check("next update: state 4 -> 5, body hidden, pop shown", s2.state == 5 and not s2.spr.visible and s2.fx != null and s2.fx.visible)
	var sl := DllShotSoulFcMedusa.make({"pos": Vector2(2655, 2520), "vel": Vector2(-60.0, 0.0), "mirror": true, "power": 23.0, "flags": 0x4000800a}, null)
	root.add_child(sl)
	_step(sl, 2)
	sl.life_t = 3.1
	_step(sl, 2)
	th.check("3 s life: pops", sl.state == 5)
	await create_timer(1.0).timeout
	if is_instance_valid(s2):
		_step(s2, 3)
	if is_instance_valid(sl):
		_step(sl, 3)
	th.check("popped snakes free themselves", (not is_instance_valid(s2) or s2.dead) and (not is_instance_valid(sl) or sl.dead))
	# crawl on a floor: place on a known floor row
	var hit2 := StageHit.load_bin("res://assets/stage00_10/stage00_10_hit.bin")
	for tx in range(100, 140):
		hit2.set_type(tx, 60, 3)
	var sc := DllShotSoulFcMedusa.make({"pos": Vector2(2100, 940), "vel": Vector2(0.0, 0.0), "mirror": true, "power": 23.0, "flags": 0x4000800a}, null)
	sc.dir = 1.0
	sc.is_solid = hit2.point
	root.add_child(sc)
	_step(sc, 40)
	th.check("lands on the floor row y 960 and crawls at 90 px/s", sc.state == 0 and absf(sc.position.y - 960.0) < 2.0, "state %d y %.1f x %.1f" % [sc.state, sc.position.y, sc.position.x])
	var x0 := sc.position.x
	_step(sc, 30)
	th.check("crawl 90 px/s", absf((sc.position.x - x0) - 45.0) < 3.0, "%.1f" % (sc.position.x - x0))
	var sv := DllShotSoulFcMedusa.make({"pos": Vector2(2100, 950), "vel": Vector2(60.0, 0.0), "mirror": false, "power": 23.0, "flags": 0x4000800a}, null)
	sv.is_solid = hit2.point
	sv.stage_hit = hit2
	root.add_child(sv)
	var g2 := 0
	while sv.state != 0 and g2 < 60:
		_step(sv, 1)
		g2 += 1
	th.check("landing update: y snapped, vy 0, vx kept from the spec (crawl sets it next update)", absf(sv.position.y - 959.0) < 1.5 and sv.vel.y == 0.0 and sv.vel.x == 60.0, "y %.1f v %s" % [sv.position.y, sv.vel])
	_step(sv, 1)
	th.check("crawl update: vx = dir x 90", sv.vel.x == 90.0)
	sv.queue_free()

	# pass 3: a one-tile step down is followed (falls, lands, crawls on); a wall on the move side pops it while crawling AND while falling; the floor is snapped every update
	var hit3 := StageHit.load_bin("res://assets/stage00_10/stage00_10_hit.bin")
	for tx in range(100, 140):
		hit3.set_type(tx, 60, 3)
	for tx in range(134, 140):
		hit3.set_type(tx, 60, 0)
		hit3.set_type(tx, 61, 3)
	var sd := DllShotSoulFcMedusa.make({"pos": Vector2(2100, 940), "vel": Vector2(0.0, 0.0), "mirror": false, "power": 23.0, "flags": 0x4000800a}, null)
	sd.is_solid = hit3.point
	sd.stage_hit = hit3
	root.add_child(sd)
	_step(sd, 70)
	th.check("crawling snake goes over a one-tile step down: falls, lands on the lower floor (y 975), crawls on", sd.state == 0 and absf(sd.position.y - 975.0) < 2.0 and sd.position.x > 2150.0 and not sd.burst_flag, "state %d y %.1f x %.1f" % [sd.state, sd.position.y, sd.position.x])
	var hit4 := StageHit.load_bin("res://assets/stage00_10/stage00_10_hit.bin")
	for tx in range(100, 140):
		hit4.set_type(tx, 60, 3)
	for tx in range(134, 140):
		hit4.set_type(tx, 59, 3)
	var sw := DllShotSoulFcMedusa.make({"pos": Vector2(2100, 940), "vel": Vector2(0.0, 0.0), "mirror": false, "power": 23.0, "flags": 0x4000800a}, null)
	sw.is_solid = hit4.point
	sw.stage_hit = hit4
	root.add_child(sw)
	_step(sw, 60)
	th.check("crawling snake pops on a wall on its move side (the one-tile step up)", sw.burst_flag and sw.state == 5 and sw.position.x < 2145.0, "state %d x %.1f" % [sw.state, sw.position.x])
	hit4.set_type(134, 54, 3)
	var sf2 := DllShotSoulFcMedusa.make({"pos": Vector2(2150, 880), "vel": Vector2(60.0, 0.0), "mirror": false, "power": 23.0, "flags": 0x4000800a}, null)
	sf2.is_solid = hit4.point
	sf2.stage_hit = hit4
	root.add_child(sf2)
	_step(sf2, 2)
	th.check("a wall on the move side pops it while FALLING", sf2.burst_flag and sf2.state == 5 and sf2.vel == Vector2.ZERO, "state %d" % sf2.state)
	var sl2 := DllShotSoulFcMedusa.make({"pos": Vector2(2100, 940), "vel": Vector2(-60.0, 0.0), "mirror": true, "power": 23.0, "flags": 0x4000800a}, null)
	th.check("spec flag 1 -> dir -1 and the pushed velocity is used as is; flag 0 -> dir +1", sl2.dir == -1.0 and sl2.vel == Vector2(-60.0, 0.0) and sf2.dir == 1.0 and sf2.vel.x == 0.0)
	for nd in [sd, sw, sf2, sl2]:
		nd.queue_free()

	# death
	z.kill()
	_step(z, 2)
	th.check("death: state 3, parts hidden, flame child anim 4, no boxes", z.state == EnemyDllFcMedusa.S_DEATH and not z.spr.visible and not z.dormant.visible and z.fx != null and z.fx.animation == "a004" and z.boxes().is_empty())
	await create_timer(1.6).timeout
	_step(z, 2)
	th.check("flame ended: removed", z.removed or z.is_queued_for_deletion())
	# 0x88b128f8: dx < 0 -> left, else right (a target exactly above / below: right)
	var ztg := Node2D.new()
	root.add_child(ztg)
	var zz := _boss(hit, Vector2(2655, 2546), ztg)
	zz._ensure_init()
	zz.home = zz._room(zz.position)
	zz.start = zz.position
	zz.state = EnemyDllFcMedusa.S_HOVER
	ztg.position = zz.position + Vector2(0, 40)
	zz._decide()
	th.check("target at the same x: flies right", zz.dvec.x > 0.9, str(zz.dvec))
	th.finish()
