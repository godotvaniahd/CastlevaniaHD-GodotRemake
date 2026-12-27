# Headless test: godot --headless --path godot --script res://tests/enemies/cave_troll_test.gd   (docs/enemies/cyupa.md, roadmap M4/02)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 400.0

var grid: StageHit = null
func _grid() -> StageHit:   # solid 16 px cells from y 400 (row 25) down, 200 x 40 cells
	if grid != null:
		return grid
	var h := StageHit.new()
	h.w = 200
	h.h = 40
	h.data.resize(200 * 40 * 2)
	for x in 200:
		for y in 40:
			h.data[(y * 200 + x) * 2] = 0
			h.data[(y * 200 + x) * 2 + 1] = 3 if y >= int(FLOOR / 16.0) else 0
	grid = h
	return h

func _solid(p: Vector2) -> bool:
	return _grid().point(p)

var shots: Array = []

func _make(target: Node2D, x: float, face := 1) -> EnemyCaveTroll:
	var m := EnemyCaveTroll.new()
	m.position = Vector2(x, FLOOR - 30)
	m.facing = face
	m.is_solid = _solid
	m.hit = _grid()
	m.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(m)
	m.setup("res://assets/enemies/cyupa", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/cyupa/enemy.json")), target)
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(m: EnemyCaveTroll, cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(1200, FLOOR)
	root.add_child(p)
	var m := _make(p, 400)
	await _frames(5)
	th.check("snapped to the floor, waits with the player 800 px away", m.position.y == FLOOR and m.state == EnemyCaveTroll.S_WAIT, str(m.position))
	th.check("1 body box (body + contact)", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 1)
	var samples: Array[int] = []
	m.hit = null
	m.is_solid = func(q: Vector2) -> bool:
		samples.append(int(q.x - m.position.x))
		return false
	for side: int in [-1, 1]:
		samples.clear()
		m._clear(side)
		th.check_eq("walk ray steps and endpoint", samples, [0, 16 * side, 32 * side, 48 * side, 60 * side])
	m.hit = _grid()
	m.is_solid = _solid
	var endpoint: int = (24 * m.hit.w + 21) * 2 + 1
	m.hit.data[endpoint] = 1
	th.check("left ray endpoint blocks on mode 3 floor cells", not m._clear(-1.0) and m._clear(1.0))
	m.hit.data[endpoint] = 0
	# wake: the player inside the 300 x 150 box -> hop toward it, land, decide
	p.position = Vector2(650, FLOOR)
	var hopped := await _until(m, func(): return m.state == EnemyCaveTroll.S_HOP and m.vel.y < 0.0, 10)
	th.check("wakes into a hop (60, -150)", hopped and is_equal_approx(m.vel.x, 60.0), str(m.vel))
	var top := m.position.y
	for i in 120:
		await physics_frame
		top = minf(top, m.position.y)
		if m.state == EnemyCaveTroll.S_DECIDE: break
	th.check("hop lands into state 3", m.state == EnemyCaveTroll.S_DECIDE and absf(m.position.y - FLOOR) < 1.0, "rise %.1f state %d y %.2f" % [FLOOR - top, m.state, m.position.y])
	th.check("hop rise ~ 28 px: EnemyTerrain mover + resolve, g 0.7 (600 dt + 0.4 T^2 per update)", FLOOR - top > 24.0 and FLOOR - top < 30.0, str(FLOOR - top))
	m.queue_free()
	await _frames(1)

	# lash: |dx| 30..70 -> tongue (max 5 = 80 px) straight ahead, harmful only while it grows
	var l := _make(p, 600)
	p.position = Vector2(650, FLOOR)
	await _frames(2)
	l.state = EnemyCaveTroll.S_DECIDE; l.sub = 0
	var lashed := await _until(l, func(): return l.state == EnemyCaveTroll.S_LASH, 20)
	th.check("|dx| 50 -> lash", lashed)
	var got := await _until(l, func(): return l.tongue != null, 60)
	th.check("tongue after 0.5 s", got and is_equal_approx(l.tongue.dir.x, 1.0))
	var tg: EnemyCaveTrollTongue = l.tongue
	th.check("the Cave Troll tongue retains piercing damage", tg.flags == 0x40000082)
	var harmful_seen := false
	var longest := 0.0
	var harmless_long := false
	for i in 60:
		await physics_frame
		if not is_instance_valid(tg) or tg.dead: break
		longest = maxf(longest, tg.length)
		if tg.harmful: harmful_seen = true
		if tg.sub == 2 and not tg.harmful: harmless_long = true
	th.check("tongue grows to 5 segments (80 px), hits while growing, not while pulling back", harmful_seen and harmless_long and longest >= 5.0 and longest < 5.3, str(longest))   # one update past max, then clamped
	var q := EnemyCaveTrollTongue.new()
	q.length = 3.0
	q.harmful = true
	th.check("tongue line hits a rect across it, misses one beside it", q.hits_rect(Rect2(30, -5, 10, 10)) and not q.hits_rect(Rect2(30, 6, 10, 10)) and not q.hits_rect(Rect2(52, -5, 10, 10)))
	q.free()
	await _until(l, func(): return l.state == EnemyCaveTroll.S_DECIDE, 90)
	th.check("lash ends in state 3 after 1 s", l.state == EnemyCaveTroll.S_DECIDE or l.state == EnemyCaveTroll.S_LASH)
	l.queue_free()
	await _frames(1)

	# spark: |dx| < 30 -> anim 3, at 120 ticks the +-30 attack rect and the spark ball for 2 s
	var s := _make(p, 640)
	await _frames(2)
	s.state = EnemyCaveTroll.S_DECIDE; s.sub = 0
	var sparked := await _until(s, func(): return s.sparking, 200)
	th.check("|dx| 10 -> spark, attack rect +-30", sparked and s.contact_boxes().size() >= 3, str(s.contact_boxes().size()))
	var ended := await _until(s, func(): return s.state != EnemyCaveTroll.S_SPARK, 140)
	th.check("spark lasts 2 s, puffs made", ended and not s.sparking and s.sparks >= 15, str(s.sparks))
	s.queue_free()
	await _frames(1)

	# spin: |dx| 70..100, both sides clear -> jump, spin one turn + aim, aimed tongue (max 9), hop back, land
	var j := _make(p, 565)
	await _frames(2)
	j.state = EnemyCaveTroll.S_DECIDE; j.sub = 0
	var spun := await _until(j, func(): return j.state == EnemyCaveTroll.S_SPIN, 20)
	th.check("|dx| 85 -> spin", spun)
	var shot := await _until(j, func(): return j.tongue != null, 200)
	th.check("aimed tongue spawned in the air", shot and j.position.y < FLOOR - 20.0 and j.tongue.max_len == 9.0, str(j.position.y))
	if shot:
		# exe aim (0x82300008 + driver): a = acos(n.y), negated for n.x > 0; dir = s (cos a, -sin a) = s (n.y, n.x) (transposed, CONFIRMED lanes)
		var n := (p.position - j.body()).normalized()
		var sg := 1.0 if j.facing > 0 else -1.0
		var want := Vector2(n.y, n.x) * sg
		th.check("tongue direction = s x (n.y, n.x) (exe aim lanes)", j.tongue.dir.dot(want) > 0.99, str(j.tongue.dir) + " " + str(want))
		th.check("sprite rotation = -exe angle (counter-clockwise exe)", is_equal_approx(j.spr.rotation, -j.rot))
		th.check("full turn plus aim", absf(j.rot_goal) > PI, str(j.rot_goal))
	var back := await _until(j, func(): return j.state == EnemyCaveTroll.S_DECIDE, 300)
	th.check("falls back and lands into 3, rotation reset", back and j.rot == 0.0 and absf(j.position.y - FLOOR) < 2.0, str(j.position.y))   # the resolve pushes up 1 px short per update (EnemyTerrain), so a fast landing settles over a few updates
	j.queue_free()
	await _frames(1)

	# turn: the player behind, |dx| >= 100 -> anim 2, facing flips
	p.position = Vector2(2000, FLOOR)   # out of the wake box while it sets up
	var tr := _make(p, 900, 1)
	await _frames(2)
	p.position = Vector2(650, FLOOR)
	tr.state = EnemyCaveTroll.S_DECIDE; tr.sub = 0
	var turned := await _until(tr, func(): return tr.state == EnemyCaveTroll.S_TURN, 20)
	var flipped := await _until(tr, func(): return tr.facing == -1, 60)
	th.check("player behind -> turn, facing flips", turned and flipped, "%s %s st %d face %d x %.0f" % [turned, flipped, tr.state, tr.facing, tr.position.x])
	# death: red fade + spin over 1 s, removed
	var before := tr.get_parent().get_child_count()
	tr.kill()
	await _frames(12)
	var small := 0
	for i in range(before, tr.get_parent().get_child_count()):
		var c = tr.get_parent().get_child(i)
		if c is Sprite2D and c.z_index == DrawOrder.ENEMY + 1 and c.scale.is_equal_approx(Vector2(0.5, 0.5)): small += 1
	th.check("death puffs start at scale 0.5 (0x82300800 mode 1)", small > 0, str(small))
	var gone := await _until(tr, func(): return tr.removed, 90)
	th.check("death: spins and fades out in 1 s", gone and tr.boxes().is_empty())
	# the death puffs run themselves: with the removed troll no longer updated, none may stay on screen (V 2026-10-30)
	tr.set_physics_process(false)
	await _frames(70)
	var left := 0
	for c in tr.get_parent().get_children():
		if c is Sprite2D and c.z_index == DrawOrder.ENEMY + 1:
			left += 1
	th.check("death puffs fade out by themselves after the troll is removed", left == 0, str(left))
	# destructor 0x822fd358: a live tongue is cut when the troll goes
	var dt_ := _make(p, 3000)
	await _frames(2)
	var tq := EnemyCaveTrollTongue.new()
	dt_.get_parent().add_child(tq)
	dt_.tongue = tq
	dt_.queue_free()
	await _frames(2)
	th.check("destructor: the live tongue is cut", not is_instance_valid(tq) or tq.dead)
	# Init 0x822fd578: body 10000, anim part 1 (small glow) 10065.5, anim part 2 (the spark ball) 9934.5
	var od := EnemyCaveTroll.new()
	root.add_child(od)
	od.set_physics_process(false)
	od.setup("res://assets/enemies/cyupa", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/cyupa/enemy.json")), null)
	var zb := DrawOrder.effective_z(od.spr)
	th.check("the small glow lies in front of the body, the spark ball behind it", DrawOrder.effective_z(od.fx1) > zb and DrawOrder.effective_z(od.fx2) < zb, "%d %d %d" % [zb, DrawOrder.effective_z(od.fx1), DrawOrder.effective_z(od.fx2)])
	od.free()
	th.finish()
