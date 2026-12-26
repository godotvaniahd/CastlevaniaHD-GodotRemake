# Headless test: godot --headless --path godot --script res://tests/enemies/yorick_test.gd   (docs/enemies/succ.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(2000, 300)
	root.add_child(target)
	var y := EnemyYorick.new()
	y.position = Vector2(400, 304)
	y.facing = 1
	var solid := func(q: Vector2) -> bool: return q.y >= 304.0
	y.is_solid = solid
	y.hit = TestHarness.flat_floor(304)   # the base terrain step (BT-2) stands and hops on this floor row
	y.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(y)
	y.setup("res://assets/enemies/succ", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/succ/enemy.json")), target)
	await physics_frame
	await physics_frame
	th.check("skull made at the spawn", y.skull != null and is_instance_valid(y.skull))
	var initial_state: int = y.state
	y.state = EnemyYorick.S_WALK
	var spawn: Vector2 = y.skull.position
	var pickup: Vector2 = y.position + EnemyYorick.PART0 + EnemyYorick.PICKUP
	for offset: Vector2 in [Vector2(0, -13), Vector2(0, 12), Vector2(9, 8)]:
		y.skull.position = pickup + offset
		y._think(0.0)
		th.check_eq("skull outside strict radius " + str(offset), [y.state, absf(y.vel.x)], [EnemyYorick.S_WALK, EnemyYorick.WALK])
	y.state = initial_state
	y.vel.x = 0.0
	y.skull.position = spawn
	y.facing = 1
	var tossed := false
	var max_x := 0.0
	var walked := false
	for i in 600:
		await physics_frame
		if y.state == EnemyYorick.S_TOSS or (y.skull.moving() and not tossed): tossed = true
		if absf(y.vel.x) == EnemyYorick.WALK: walked = true
		max_x = maxf(max_x, absf(y.skull.position.x - spawn.x))
	th.check("player far: tosses the skull ahead", tossed and max_x > 10.0, str(max_x))
	th.check("walks after it at 35 px/s", walked)
	target.position = y.position + Vector2(100, 0)
	y.rng.seed = 1
	var kicked := false
	var kick_v := Vector2.ZERO
	for i in 3000:
		target.position = y.position + Vector2(100 * y.facing, 0)
		await physics_frame
		if y.state == EnemyYorick.S_KICK and y.kicked and not kicked:
			kicked = true
			kick_v = y.skull.vel
		if kicked: break
	th.check("player near: kicks the skull (dir x 200, -120)", kicked and absf(kick_v.x) > 150.0 and kick_v.y < -100.0, str(kick_v))
	th.check("a kicked skull hurts (mode 1)", y.skull.harmful and y.skull.hit_rects().size() == 1)
	# state 4 (vt+0x6c 0x82355e58): SE 0xaa + dust + mode 2 launch (dir x 250, -170), the common attack (4 of 5)
	var hard := false
	var hard_v := Vector2.ZERO
	var hard_mode := 0
	for i in 6000:
		target.position = y.position + Vector2(100 * y.facing, 0)
		await physics_frame
		if y.state == EnemyYorick.S_TURN and y.kicked and not hard:
			hard = true
			hard_v = y.skull.vel
			hard_mode = y.skull.mode
		if hard: break
	th.check("state 4 hard kick (dir x 250, -170, mode 2)", hard and absf(hard_v.x) > 200.0 and hard_v.y < -150.0 and hard_mode == 2, str(hard_v) + " mode " + str(hard_mode))
	# skull broken by player hits -> headless state 6 for good: 3 more hops after the first, then a blind walk at 70 px/s that turns at walls
	var sk := y.skull
	while not sk.dead:
		sk.take_player_hit(5.0, 0, sk.position + Vector2(-20, 0))
	var max_hops := 0
	var walk_v := 0.0
	var turned := false
	var wall_x := 0.0
	for i in 900:
		await physics_frame
		if y.state == EnemyYorick.S_HEADLESS:
			max_hops = maxi(max_hops, y.hops)
			if y.sub == 2:
				if walk_v == 0.0:
					walk_v = y.vel.x
					wall_x = y.position.x + signf(walk_v) * 25.0   # a wall 25 px ahead (the test floor ends at x 1600)
					var fl := y.is_solid
					y.is_solid = func(q: Vector2) -> bool: return fl.call(q) or (q.x >= wall_x if walk_v > 0.0 else q.x <= wall_x)
				elif signf(y.vel.x) != signf(walk_v):
					turned = true
					break
	th.check("skull gone -> headless state 6, 3 extra hops", y.state == EnemyYorick.S_HEADLESS and max_hops == EnemyYorick.HOPS, str(max_hops))
	th.check("blind walk at 70 px/s, turns at a wall", absf(walk_v) == 70.0 and turned, "%s %s at %s wall %s facing %s sub %s" % [walk_v, turned, y.position, wall_x, y.facing, y.sub])
	y.receive_hit(9999.0)
	th.check("death", y.state == EnemyYorick.S_DEAD)
	for i in 150: await physics_frame
	th.check("faded out", y.removed)
	th.finish()
