# Headless test: godot --headless --path godot --script res://tests/enemies/creature_test.gd   (docs/enemies/frank.md, roadmap M4/03)
extends SceneTree
var th := TestHarness.new(self)
var shots: Array = []
const FLOOR := 304.0   # a StageHit floor row (the leap lands through the base collision, BT-2f)

func _make(target: Node2D, at: Vector2) -> EnemyCreature:
	var m := EnemyCreature.new()
	m.position = at
	m.facing = -1
	m.hit = TestHarness.flat_floor(int(FLOOR), 200)
	m.is_solid = m.hit.point
	m.on_se = func(_id: int, _p: Vector2) -> void: pass
	m.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(m)
	m.setup("res://assets/enemies/frank", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/frank/enemy.json")), target)
	return m

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _live(cls) -> Array:
	return shots.filter(func(s): return is_instance_valid(s) and is_instance_of(s, cls))

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(1000, FLOOR)
	root.add_child(p)
	var m := _make(p, Vector2(400, FLOOR))
	for i in 5: await physics_frame
	th.check("idle, player far: not noticed", m.state == EnemyCreature.S_IDLE and not m.noticed)
	th.check("body box stands on the floor", not m.hurt_boxes().is_empty() and absf(m.hurt_boxes()[0].end.y - FLOOR) < 2.0, str(m.hurt_boxes()))
	# walk forward: two 40 px/s steps, 1.18 s
	p.position = Vector2(200, FLOOR)
	m.noticed = true
	m.next_state = EnemyCreature.S_FWD
	m._go(EnemyCreature.S_FWD)
	var x0 := m.position.x
	await _until(func(): return m.state == EnemyCreature.S_IDLE or m.state == EnemyCreature.S_NEXT, 120)
	var walked := x0 - m.position.x
	th.check("walk forward: 2 steps of 40 px/s (0.25 + 0.22 s) = ~19 px", walked > 15.0 and walked < 23.0, str(walked))
	# turn
	p.position = Vector2(m.position.x + 100, FLOOR)
	m._go(EnemyCreature.S_TURN)
	await _until(func(): return m.state != EnemyCreature.S_TURN, 60)
	th.check("turn after 0.35 s: facing flips", m.facing == 1)
	m.facing = -1
	# decide: player behind -> turn
	p.position = Vector2(m.position.x + 100, FLOOR)
	m._go(EnemyCreature.S_IDLE)
	await _until(func(): return m.state == EnemyCreature.S_NEXT, 5)
	th.check("player behind: pick turn, 1 s wait", m.next_state == EnemyCreature.S_TURN)
	# bolt
	p.position = Vector2(m.position.x - 120, FLOOR)
	shots.clear()
	m._go(EnemyCreature.S_BOLT)
	await physics_frame
	await physics_frame
	var bl := _live(EnemyCreatureBolt)
	th.check("bolt made at the hand, held (no hit box)", bl.size() == 1 and bl[0].hit_rects().is_empty())
	th.check("bolt hand = body point (feet - 45, frame pivot; Init part offset (0, -45)) + (37 facing, -34) (0x82315320 lanes)", bl.size() == 1 and absf(bl[0].position.y - (m.position.y - 79.0)) < 0.01 and absf(bl[0].position.x - (m.position.x - 37.0)) < 0.01, str(bl[0].position) + " vs " + str(m.position))
	th.check("bolt is not breakable by player attacks (rule 9: no bit 8 flag)", not bl[0].has_method("take_player_hit"))
	var ran := await _until(func(): return m.state == EnemyCreature.S_BOLT_RUN, 200)
	await _until(func(): return bl[0].launched and bl[0].head.x < -20.0, 90)
	th.check("2.48 s: bolt launched, runs along the floor (from rest, 30 px/s^2)", ran and bl[0].launched and not bl[0].hit_rects().is_empty() and absf(bl[0].position.y + bl[0].head.y - FLOOR) < 2.0, str(bl[0].head))
	await _until(func(): return m.state == EnemyCreature.S_IDLE or m.state == EnemyCreature.S_NEXT, 400)
	th.check("bolt pose 4.5 s, end anim, idle", m.state == EnemyCreature.S_IDLE or m.state == EnemyCreature.S_NEXT)
	# cannon
	shots.clear()
	p.position = Vector2(m.position.x - 150, FLOOR - 60)
	m._go(EnemyCreature.S_CANNON)
	var aimed := await _until(func(): return m.state == EnemyCreature.S_AIM, 80)
	await _until(func(): return _live(EnemyCreatureBall).size() > 0, 200)
	th.check("cannon: 0.48 + 0.18 s, aims 2 s, fires a ball", aimed and _live(EnemyCreatureBall).size() == 1)
	var b: EnemyCreatureBall = _live(EnemyCreatureBall)[0]
	th.check("ball heads at the player (left, up)", b.heading.x < 0.0 and b.heading.y < 0.0, str(b.heading))
	var mx := m.position.x
	for i in 10: await physics_frame
	th.check("recoil pushes the body back (right)", m.position.x > mx + 3.0, str(m.position.x - mx))
	await _until(func(): return m.state == EnemyCreature.S_IDLE or m.state == EnemyCreature.S_NEXT, 300)
	th.check("cannon ends: aim unwound, arm hidden", absf(m.aim) < 0.01 and not m.arm.visible)
	# grab: player in reach
	p.position = Vector2(m.position.x - 54, FLOOR)
	m._go(EnemyCreature.S_GRAB)
	await _until(func(): return m.state != EnemyCreature.S_GRAB, 200)
	th.check("grab without a player body: no hold, back to idle after 2.1 s", m.state == EnemyCreature.S_IDLE or m.state == EnemyCreature.S_NEXT)
	# leap onto the player's floor
	p.position = Vector2(m.position.x - 150, FLOOR)
	th.check("landing spot found on the player's floor", m.landing_spot() and absf(m.land_at.y - FLOOR) < 1.0, str(m.land_at))
	m._go(EnemyCreature.S_JUMP)
	var air := await _until(func(): return m.state == EnemyCreature.S_AIR, 60)
	var top := FLOOR
	for i in 120:
		await physics_frame
		top = minf(top, m.position.y)
		if m.state == EnemyCreature.S_LAND: break
	th.check("leap: rises, then lands near the spot", air and m.state == EnemyCreature.S_LAND and top < FLOOR - 40.0 and absf(m.position.x - m.land_at.x) < 30.0 and absf(m.position.y - FLOOR) < 3.0, "top %.0f x %.0f spot %.0f" % [FLOOR - top, m.position.x, m.land_at.x])
	# death
	# grab room 0x8231ab28: nine cells around the body point + (50, -23), no floor needed, a one-way cell counts too
	var gk := _make(p, Vector2(1200, FLOOR))
	gk.set_physics_process(false)
	gk.facing = 1
	var c := gk.position + EnemyCreature.BODY_POINT + Vector2(50.0, -23.0)
	var tc := Vector2i(int(c.x) >> 4, int(c.y) >> 4)
	th.check("grab: free air ahead is enough", gk.grab_ok())
	for tx in range(tc.x - 2, tc.x + 3):
		gk.hit.set_grid_type(tx, int(FLOOR) >> 4, 0)   # a pit under the spot
	th.check("grab: a pit ahead does not matter", gk.grab_ok())
	gk.hit.set_grid_type(tc.x, int(c.y - 24.0) >> 4, 1)
	th.check("grab: a floor cell in the way does", not gk.grab_ok())
	gk.hit.set_grid_type(tc.x, int(c.y - 24.0) >> 4, 0)
	gk.facing = -1
	th.check("grab: judged by the facing", gk.grab_ok())
	th.check("path: solid floor 64 px behind is walkable, the pit ahead is not", gk.path_ok(1.0) and not gk.path_ok(-1.0))
	gk.hit.set_grid_type(int(gk.position.x - 64.0) >> 4, int(FLOOR) >> 4, 1)
	th.check("path: a one-way floor does not count", not gk.path_ok(1.0))
	gk.queue_free()
	m.kill()
	th.check("death state", m.state == EnemyCreature.S_DEATH)
	var gone := await _until(func(): return m.removed, 900)
	th.check("1.85 s, fade 0.3 s, chunk 1.0 s, scatter, removed on the head piece's 2nd terrain contact", gone and EnemyCreature.SE_SCATTER in m.sounds)
	th.finish()
