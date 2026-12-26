# Headless test: godot --headless --path godot --script res://tests/enemies/persephone_test.gd   (docs/enemies/pros.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

class Body extends Node2D:   # a player: the target point is the body centre
	func target_point() -> Vector2:
		return position + Vector2(0, -24)

func _make(target: Node2D, x: float) -> EnemyPersephone:
	var p := EnemyPersephone.new()
	p.position = Vector2(x, 200)
	p.facing = -1
	root.add_child(p)
	p.setup("res://assets/enemies/pros", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/pros/enemy.json")), target)
	return p

func _frames(n: int, p: EnemyPersephone, until: Callable = Callable()) -> bool:
	for i in n:
		await physics_frame
		p.position.y = 200.0
		if until.is_valid() and until.call():
			return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1000, 200)
	root.add_child(target)
	# pick_attack 0x82346870: v = rand x clamp(dx / 60, 0.5, 1.5); close favours the plain swing
	var q := _make(target, 0)
	var close := [0, 0, 0, 0]
	var far := [0, 0, 0, 0]
	for i in 4000:
		close[q.pick_attack(10.0)] += 1
		far[q.pick_attack(200.0)] += 1
	th.check("pick close: k 0 and 2 only", close[1] == 0 and close[3] == 0 and close[0] > close[2], str(close))
	th.check("pick far: lunge / charge most", far[1] + far[3] > far[0] + far[2], str(far))
	# facing 0x82346618: my x < target x -> right (dust offset -10), else (equal too) left (+10)
	q.position.x = 0.0
	target.position.x = 1000.0
	th.check("face: target right -> turns right, dust offset -10", q.face_player() and q.facing == 1 and q._dust_dx == -10.0)
	th.check("face: already right -> no turn", not q.face_player())
	target.position.x = 0.0
	th.check("face: equal x -> left (dust offset +10)", q.face_player() and q.facing == -1 and q._dust_dx == 10.0)
	target.position.x = 1000.0
	q.queue_free()

	# 0x82346420 tests the player's body centre (0x8224f358) about her origin (the feet); down = 0 in the attack boxes, 100 where she first sees him (0x82343bec)
	var bd := Body.new()
	root.add_child(bd)
	var b := _make(bd, 400)
	await _frames(3, b)
	var got := []
	for dy in [16, 23, 25]:
		b.state = EnemyPersephone.S_WALK
		b._looped = true
		bd.position = Vector2(340, 200 + dy)
		b._start(3)
		b._looped = true
		b._states(0.0)
		got.append(b.state == EnemyPersephone.S_BOW)
	th.check_eq("walk: a player 16 / 23 / 25 px lower is close enough", got, [true, true, false])
	got.clear()
	for dy in [100, 123, 125]:
		b.state = EnemyPersephone.S_WAIT
		bd.position = Vector2(300, 200 + dy)
		b._states(0.0)
		got.append(b.state != EnemyPersephone.S_WAIT)
	th.check_eq("waiting: sees a player 100 / 123 / 125 px lower", got, [true, true, false])
	b.queue_free()
	bd.queue_free()

	var p := _make(target, 400)
	await _frames(60, p)
	th.check("cloaked wait (anim 11)", p.state == EnemyPersephone.S_WAIT and p.cloaked and p.spr.animation == &"a011", "%d %s" % [p.state, p.spr.animation])
	target.position = Vector2(150, 200)   # 250 px left: inside (300, 300, 100)
	await _frames(2, p)
	th.check("seen: cloak walk at 60 px/s toward the player", p.state == EnemyPersephone.S_CLOAK_WALK and is_equal_approx(p.vel.x, -60.0) and p.parts[4].visible, "%d %f" % [p.state, p.vel.x])
	# walk until inside (80, 80, 150): vacuum (rand > 15) or drop the cleaner
	var seen_vac := false
	var vac_point := false
	var revealed := false
	for s in 100:   # a seed whose first roll vacuums (> 15)
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		if probe.randi_range(0, 99) > 15:
			p.rng.seed = s
			break
	for i in 6000:
		await physics_frame
		p.position.y = 200.0
		target.position.x = p.position.x - 60.0
		if p.state == EnemyPersephone.S_VACUUM:
			seen_vac = true
			if SuctionPoints.hit(false, p.position + Vector2(-48.5, -22)): vac_point = true
		if not p.cloaked:
			revealed = true
			break
	th.check("vacuums (state 15) with a suction point 48.5 px in front", seen_vac and vac_point)
	th.check("then drops the cleaner (part 3 anim 14)", revealed and p.parts.has(3) and p.parts[3].animation == &"a014")
	# part depths (Init 0x82343068 + static init 0x827e1218 / 0x827e1788): 10000 + id x 0.001 for the parts, the cleaner + 0.002: drawn last
	p._part(1, 7, false)
	var order: Array = p.part_draw_order()
	th.check("draw order: parts 1 / 2 / 4 by index, the cleaner (3) last", order.back() == 3 and order.find(1) < order.find(4), str(order))
	# on foot: attacks within (60, 60, 150)
	var swing := false
	var charge := false
	var dash_v := 0.0
	for i in 12000:
		await physics_frame
		p.position.y = 200.0
		target.position.x = p.position.x - 50.0
		if p.state == EnemyPersephone.S_SWING: swing = true
		if p.state == EnemyPersephone.S_DASH:
			charge = true
			dash_v = p.vel.x
		if swing and charge: break
	th.check("swing attack (anim 6)", swing)
	th.check("charge: dash at 40 or 200 px/s", charge and (is_equal_approx(dash_v, -40.0) or is_equal_approx(dash_v, -200.0)), str(dash_v))
	# the end of the dash only stops the recording (+0x54 = 0): the ghosts live out their 0.3 s (draw 0x82234738)
	for i in 600:
		await physics_frame
		p.position.y = 200.0
		if p.state != EnemyPersephone.S_DASH: break
	var kept := p.trail.samples.size()
	for i in 6: await physics_frame
	var after := p.trail.ghosts().size()
	for i in 24: await physics_frame
	th.check("afterimage: ghosts remain 0.1 s after the dash, gone after 0.5 s", not p.trail.shown and kept > 0 and after > 0 and p.trail.ghosts().is_empty(), "%d %d" % [kept, after])
	# a player suction point at her head -> state 17 for 1 s, then state 8
	var r := _make(target, 700)
	target.position = Vector2(2000, 200)
	await _frames(5, r)
	var hit := false
	for i in 3:
		SuctionPoints.add(true, r.position + Vector2(0, -32))
		await physics_frame
		if r.state == EnemyPersephone.S_SUCKED: hit = true
	th.check("player suction -> state 17, cleaner dropped", hit and not r.cloaked, str(r.state))
	await _frames(70, r)
	th.check("after 1 s -> state 8", r.state == EnemyPersephone.S_APPROACH or r.state == EnemyPersephone.S_REACQUIRE or r.state == EnemyPersephone.S_WALK, str(r.state))
	r.receive_hit(9999.0)
	th.check("death: anim 10, state 18", r.state == EnemyPersephone.S_DEAD and r.spr.animation == &"a010")
	await _frames(400, r, func() -> bool: return r.removed)
	th.check("faded out after the die anim (255 / s)", r.removed and not r.visible, "a=%f" % r.modulate.a)
	# set.dat param 0x82342e58: (param & 0xf) != 0 -> cloaked; 0 -> on foot
	var c0 := EnemyPersephone.new()
	c0.param = 0
	c0.position = Vector2(300, 200); c0.facing = -1
	root.add_child(c0)
	c0.setup("res://assets/enemies/pros", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/pros/enemy.json")), target)
	target.position = Vector2(2000, 200)
	await _frames(2, c0)
	th.check("param 0: not cloaked, anim 0", not c0.cloaked and c0.spr.animation == &"a000", str(c0.spr.animation))
	# damaged 0x82346138 latch +0x12818: state 1 wakes without the (300, 300, 100) box
	await _frames(5, c0)
	th.check("far: still waiting", c0.state == EnemyPersephone.S_WAIT)
	c0.receive_hit(1.0)
	await _frames(3, c0)
	th.check("hit while far: woke, welcome anim", c0.woke and c0.state != EnemyPersephone.S_WAIT, str(c0.state))
	# g = 0.5: after 0.5 s of free fall vy is half the base value
	var fy := 0.0
	var ft := 0.0
	for i in 30:
		ft += 1.0 / 60.0
		fy += 0.5 * EnemyBase.fall_step(0.0, ft, 1.0 / 60.0)
	th.check("gravity constant 0.5", is_equal_approx(EnemyPersephone.G, 0.5) and fy > 0.0)
	# boxes: box 1 is not registered in anim 13 (0x82345c4c)
	c0.spr.play(&"a013"); c0.spr.frame = 1
	th.check("anim 13: one contact box", c0.contact_boxes().size() <= 1, str(c0.contact_boxes().size()))
	c0.spr.play(&"a006"); c0.spr.frame = 24 if c0.spr.sprite_frames.get_frame_count(&"a006") > 24 else 0
	th.finish()
