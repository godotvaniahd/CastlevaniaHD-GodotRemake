# Headless test: godot --headless --path godot --script res://tests/enemies/harpy_test.gd   (docs/enemies/harpy.md, roadmap M4/04)
extends SceneTree
var th := TestHarness.new(self)

func _make(target: Node2D) -> EnemyHarpy:
	var m := EnemyHarpy.new()
	m.position = Vector2(400, 300)
	m.facing = -1
	root.add_child(m)
	m.spawn_shot = func(s) -> void: root.add_child(s)
	m.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), target)
	return m

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(1200, 300)
	root.add_child(p)
	var m := _make(p)
	var lo := 9999.0
	var hi := -9999.0
	var fast := 0.0
	for i in 600:
		await physics_frame
		lo = minf(lo, m.position.x)
		hi = maxf(hi, m.position.x)
		fast = maxf(fast, absf(m.vel.x))
	th.check("patrol stays in the spawn band (+-80 + 20 jitter)", m.state == EnemyHarpy.S_PATROL and lo > 400 - 140 and hi < 400 + 140, "%s..%s" % [lo, hi])
	th.check("patrol vx is 70", absf(fast - 70.0) < 0.5, str(fast))
	p.position = m.position + Vector2(100, 60)
	await physics_frame
	await physics_frame
	th.check("player in the 150 x 100 box: hover", m.state == EnemyHarpy.S_HOVER)
	# knife: approach, tilt, full turn, throw once
	m.state = EnemyHarpy.S_KNIFE
	m.sub = 0
	for i in 600:
		await physics_frame
		if m.state == EnemyHarpy.S_HOVER: break
	th.check("knife thrown once, knife gone", m.knives == 1 and not m.has_knife)
	m.state = EnemyHarpy.S_KNIFE
	m.sub = 0
	for i in 30:
		await physics_frame
		if m.state != EnemyHarpy.S_KNIFE or m.sub > 1: break
	# a harpy without a knife never picks state 4 by itself (the forced call above still runs the state)
	m.state = EnemyHarpy.S_HOVER
	m.sub = 0
	var kinds := {}
	for i in 1200:
		await physics_frame
		kinds[m.state] = true
		if m.state != EnemyHarpy.S_HOVER and m.state != EnemyHarpy.S_KICK and m.state != EnemyHarpy.S_FEATHER:
			break
	th.check("no knife: no state 4 picked", not kinds.has(EnemyHarpy.S_KNIFE), str(kinds.keys()))
	# feathers
	m.state = EnemyHarpy.S_FEATHER
	m.sub = 0
	var f0 := m.feathers
	var old := root.get_children().filter(func(c): return c is EnemyFeatherblade).map(func(c): return c.get_instance_id())   # an earlier own attack may still be out
	for i in 400:
		await physics_frame
		if m.feathers > f0: break
	var blades := root.get_children().filter(func(c): return c is EnemyFeatherblade and not old.has(c.get_instance_id()))
	th.check("3 Featherblades", m.feathers == f0 + 1 and blades.size() == 3, str(blades.size()))
	# kick: dive speed rises then turns (vy += 9 - 15 t per frame)
	m.state = EnemyHarpy.S_KICK
	m.sub = 0
	var top := 0.0
	for i in 600:
		await physics_frame
		if m.sub == 3: top = maxf(top, m.vel.y)
		if m.state == EnemyHarpy.S_HOVER and top > 0.0: break
	th.check("kick dives (vy up to ~158 px/s) and returns to hover", top > 140.0 and top < 175.0 and m.state == EnemyHarpy.S_HOVER, str(top))
	m.receive_hit(9999.0)
	for i in 3: await physics_frame
	th.check("death pops up", m.state == EnemyHarpy.S_DEAD and m.vel.y < 0.0)
	for i in 140: await physics_frame
	th.check("gone after the 2 s fade", m.removed and not m.visible)
	# knife object alone: 600 px/s along its heading
	var k := EnemyHarpyKnife.make(Vector2(0, 0), Vector2(1, 1), 10.0)
	root.add_child(k)
	for i in 30: await physics_frame
	th.check("knife flies 600 px/s", absf(k.position.length() - 300.0) < 20.0, str(k.position.length()))
	# a player hit bounces the knife (state 3, harmless, x velocity reversed); rule 9: neither shot is breakable by the player's attacks (no |8 flag)
	var k2 := EnemyHarpyKnife.make(Vector2(0, 200), Vector2(1, 1), 10.0)
	root.add_child(k2)
	await physics_frame
	k2.on_player_hit()
	th.check("knife hit: bounce state 3, harmless, carries forward (PS3-harpy-2)", k2.state == 3 and not k2.harmful and k2.vel.x > 0.0 and k2.vel.y == -160.0, str(k2.vel))
	th.check("knife not breakable by the player (no hurt_rect / take_player_hit)", not k2.has_method("take_player_hit") and not k2.has_method("hurt_rect"))
	var fb := EnemyFeatherblade.make(Vector2(0, 0), 0.2618, 1, 3, 1.0, 10.0)
	th.check("featherblade not breakable by the player", not fb.has_method("take_player_hit") and not fb.has_method("hurt_rect"))
	fb.on_player_hit()
	th.check("featherblade hit: fades", fb.fading)
	# lanes from the fixed decompile: start direction (cos a, sin a), a = pi / (k % 55 + 1), k = int((x + y) * 0.1); kick side; feathers lean forward
	var h2 := EnemyHarpy.new()
	h2.position = Vector2(400, 300)
	h2.facing = -1
	root.add_child(h2)
	h2.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), p)
	h2.spawn_shot = func(sh) -> void: root.add_child(sh)
	await physics_frame
	var a2 := PI / 16.0   # k = int(700 * 0.1) = 70, 70 % 55 + 1 = 16
	th.check("start direction (cos a, sin a), facing-free", h2.start_dir.distance_to(Vector2(cos(a2), sin(a2))) < 0.001, str(h2.start_dir))
	h2.facing = 1
	p.position = h2.position + Vector2(100, 0)
	th.check("kick side: player right of the harpy -> -1", h2._side() == -1.0)
	p.position = h2.position - Vector2(100, 0)
	th.check("kick side: player left -> +1", h2._side() == 1.0)
	# hover decision only at an anim loop end, and rand(0, 5) / rand(0, 3) exclude the top: over many loops every pick but 'none' appears
	h2.state = EnemyHarpy.S_HOVER
	h2.sub = 1
	h2.has_knife = false
	p.position = h2.position + Vector2(50, 40)
	var picks := {}
	var loops := 0
	var last := h2.spr.frame
	for i in 2400:
		await physics_frame
		if h2.spr.frame < last and h2.state == EnemyHarpy.S_HOVER:
			loops += 1
		last = h2.spr.frame
		if h2.state != EnemyHarpy.S_HOVER:
			picks[h2.state] = true
			h2.state = EnemyHarpy.S_HOVER
			h2.sub = 1
			h2.has_knife = false
			p.position = h2.position + Vector2(50, 40)
	th.check("hover picks kick or feathers at loop ends, never the knife without one", (picks.has(EnemyHarpy.S_KICK) or picks.has(EnemyHarpy.S_FEATHER)) and not picks.has(EnemyHarpy.S_KNIFE) and loops > 10, str(picks.keys()))
	# vt+0x84 shared 0x82300138: a hit while patrolling -> hover (sub kept); the exe position (set.dat) = frame pivot (58, 52) = body box centre
	var far := Node2D.new()
	far.position = Vector2(90000, 300)
	root.add_child(far)
	var h3 := _make(far)
	await physics_frame
	await physics_frame
	th.check("anchor: the body box centre is the position (frame pivot)", h3._body().distance_to(h3.position) < 0.6, str(h3._body() - h3.position))
	th.check("patrolling before the hit", h3.state == EnemyHarpy.S_PATROL)
	h3.receive_hit(1.0)
	th.check("a hit while patrolling switches to the hover", h3.state == EnemyHarpy.S_HOVER and h3.sub == 1, "state=%d sub=%d" % [h3.state, h3.sub])
	th.finish()
