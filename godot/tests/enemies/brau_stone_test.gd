# Headless test: godot --headless --path godot --script res://tests/enemies/brau_stone_test.gd   (docs/enemies/brau.md "Stage F", 2026-11-14)
# Petrify shot 0x824a8740 (no box, two turns then lands, puffs + children), petrify child 0x824a90f8 (BraunerStone: bob, life, knock-back, HP 20, break, flags 0x4000800a),
# aux pair roll 0x82269cc0, poison flags 0x40004002, the poison spoke boxes vs the drawn spokes, player shots hitting breakable shots (CharacterSpells.hit_bones).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	call_deferred("_run")

func _step(n: Node, frames: int) -> void:
	for i in frames:
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			return
		n._physics_process(DT)

func _run() -> void:
	SePlayer.enabled = false
	seed(1234)
	# ---- aux pair roll
	var pr := BraunerStone.roll_pairs(1, false)
	var ok := pr.size() == 7
	for p in pr:
		var v: Vector2 = p[0]
		var ay: float = p[1]
		ok = ok and v.x >= 40.0 and v.x < 80.0 and absf(v.y) >= 50.0 and absf(v.y) <= 450.0 and absf(ay) >= 2.0 and absf(ay) <= 6.0 and signf(ay) == -signf(v.y)
	th.check("aux roll: 7 pairs, vx 60 s + [-20, 20), vy +-(250 +- 200), accel opposite to vy, |accel| 2..6", ok, str(pr[0]))
	var prl := BraunerStone.roll_pairs(-1, true)
	ok = true
	for p in prl:
		var v: Vector2 = p[0]
		ok = ok and v.x <= -60.0 and v.x > -120.0 and absf(v.y) >= 75.0 and absf(v.y) <= 675.0
	th.check("aux roll Hard: velocities x 1.5, side -1 flies left", ok, str(prl[0]))

	# ---- the stone shot
	var s := BraunerShot.new()
	s.kind = 2
	s.position = Vector2(3500, 530)
	s.facing_dir = 1
	s.pairs = BraunerStone.roll_pairs(1, false)
	s.boss_def = 5.0
	root.add_child(s)
	var boxes_seen := false
	var max_sub := 0
	var land_ang := 0.0
	var blob_flight := false
	var frames := 0
	while is_instance_valid(s) and not s.dead and frames < 900:
		var prev := s.sub
		s._physics_process(DT)
		frames += 1
		boxes_seen = boxes_seen or not s.hit_rects().is_empty()
		if s.sub == 3 and s._blob.visible and not s._spr.visible:
			blob_flight = true
		if prev == 4 and s.sub == 5:
			land_ang = s._ang
		max_sub = maxi(max_sub, s.sub)
	th.check("stone flies as the brau00 frame 0x8b part (anim part hidden)", blob_flight)
	th.check("stone lands after two full turns (angle past -4 pi: right-facing spins -0.25 per frame)", land_ang <= -4.0 * PI and land_ang > -4.0 * PI - 0.3, str(land_ang))
	th.check("the stone shot never registers a box (brau00 frames 132..145 have none)", not boxes_seen)
	th.check("stone shot flags 0x40000002 (no petrify bit on the shot)", s.flags == 0x40000002 if is_instance_valid(s) else BraunerShot.FLAGS[2] == 0x40000002)
	var kids: Array = []
	for c in root.get_children():
		if c is BraunerStone:
			kids.append(c)
	th.check("children: one per puff, at most 6", kids.size() >= 5 and kids.size() <= 6, str(kids.size()))
	th.check("stone shot removed after its fade", not is_instance_valid(s) or s.dead, "frames=%d" % frames)
	for c in kids:
		c.queue_free()

	# ---- one child
	var c := BraunerStone.new()
	c.position = Vector2(3500, 500)
	c.vel_t = Vector2(60.0, -300.0)
	c.accel = 4.0
	c.side = true
	root.add_child(c)
	th.check("child flags 0x4000800a (enemy attack + petrify + bit 3 breakable)", c.flags == 0x4000800a and (c.flags & 0x8000) != 0 and (c.flags & 8) != 0)
	_step(c, 1)
	th.check("state 0 -> 1, scale grows from 0", c.state == 1 and c.scale_v == 0.0)
	var n1 := 0
	while c.state == 1 and n1 < 200:
		c._physics_process(DT)
		n1 += 1
	th.check("state 1: vy x 0.85 per frame until |vy| <= 8 -> state 2 (vy 0, life 7 s)", c.state == 2 and c.vel_t.y == 0.0 and c.t2 == 7.0 and n1 == ceili(log(8.0 / 300.0) / log(0.85)), "n=%d" % n1)
	var r: Array = c.hit_rects()
	th.check("box: 20 x 20 square around the point at scale 1", r.size() == 1 and r[0].size == Vector2(20, 20) and r[0].get_center().is_equal_approx(c.position), str(r))
	var vmax := 0.0
	var vmin := 0.0
	var x0 := c.position.x
	for i in 120:
		c._physics_process(DT)
		vmax = maxf(vmax, c.vel.y)
		vmin = minf(vmin, c.vel.y)
	th.check("state 2: vertical bob clamped to +-120 px/s, accel flips at the cap", is_equal_approx(vmax, 120.0) and is_equal_approx(vmin, -120.0), "%.1f %.1f" % [vmin, vmax])
	th.check("state 2: vx constant 60", absf((c.position.x - x0) - 60.0 * 2.0) < 0.5, str(c.position.x - x0))
	# knock-back
	var dmg := c.take_player_hit(10.0, 1, c.position - Vector2(20, 0))
	th.check("hit: state 3, knocked away at 300 px/s, damage off HP 20", c.state == 3 and is_equal_approx(c.vel.length(), 300.0) and c.vel.x > 0.0 and c.hp == 20.0 - dmg and dmg >= 1.0, "dmg=%s v=%s" % [dmg, c.vel])
	var n3 := 0
	while c.state == 3 and n3 < 200:
		c._physics_process(DT)
		n3 += 1
	th.check("knocked: v x 0.95 per frame until |v| <= 5, back to state 2", c.state == 2 and n3 == ceili(log(5.0 / 300.0) / log(0.95)), "n=%d" % n3)
	# power 0 against the player = the 1-damage floor
	th.check("child power 0 -> 1 damage to a player (0x82227b70 floor)", CvDamage.enemy_hits_player(c.atk, c.flags, 10.0, 0.0, 300.0, []) >= 1.0)
	# break
	c.take_player_hit(500.0, 1, c.position - Vector2(0, 20))
	th.check("HP <= 0: broken, boxes off at once (state 3 by the knock, then the break -> 4)", c.broken and c.state == 4 and c.hit_rects().is_empty())
	var n4 := 0
	while is_instance_valid(c) and not c.dead and n4 < 200:
		c._physics_process(DT)
		n4 += 1
	th.check("broken: fades 200 / s and frees itself (about 1.28 s)", (not is_instance_valid(c) or c.dead) and absf(n4 - 77) <= 2, "n=%d" % n4)

	# life: a child left alone fades after 7 s
	var d := BraunerStone.new()
	d.position = Vector2(3500, 500)
	d.vel_t = Vector2(-60.0, 100.0)
	d.accel = -4.0
	root.add_child(d)
	var nd := 0
	while is_instance_valid(d) and not d.dead and nd < 900:
		d._physics_process(DT)
		nd += 1
	th.check("an unbroken child fades 600 / s after its 7 s life and frees itself", (not is_instance_valid(d) or d.dead) and nd > 7 * 60 and nd < 8 * 60, "n=%d" % nd)
	# Hard cap
	var h := BraunerStone.new()
	h.position = Vector2(3500, 500)
	h.vel_t = Vector2(60.0, 8.0)
	h.accel = 6.0
	h.hard = true
	root.add_child(h)
	var hmax := 0.0
	for i in 200:
		h._physics_process(DT)
		hmax = maxf(hmax, absf(h.vel.y))
	th.check("Hard: bob cap 150", is_equal_approx(hmax, 150.0), str(hmax))
	h.queue_free()

	# ---- poison flags and the spoke boxes vs the drawn spokes
	th.check("poison flags 0x40004002 (base 0x40000002 | ctor 0x4000)", BraunerShot.FLAGS[1] == 0x40004002)
	var p := BraunerShot.new()
	p.kind = 1
	p.position = Vector2(3500, 450)
	root.add_child(p)
	var nn := 0
	while p.sub < 5 and nn < 400:
		p._physics_process(DT)
		nn += 1
	for i in 120:
		p._physics_process(DT)
	var worst := 0.0
	for i in 10:
		var ang: float = 0.3 - p._seg_a[i]
		var bd := Vector2(cos(ang), sin(ang))
		var best := 9.0
		for j in 10:
			if j / 5 != i / 5:
				continue
			var sp: Node2D = p._segs[j]
			var dd := Vector2(0, 1).rotated(sp.rotation)   # doku frame 6: the spoke art runs along +y from the origin
			best = minf(best, absf(bd.angle_to(dd)))
		worst = maxf(worst, best)
	th.check("every spoke box chain lies along a drawn spoke of its end (0.3 - a vs the next spoke at a + 2 pi / 5: 0.8 deg apart)", worst < 0.02, "worst=%.4f rad" % worst)
	p.queue_free()

	# ---- player shots hit breakable shots (CharacterSpells.hit_bones)
	var st := StageObjects.new()
	var cs := CharacterSpells.new()
	cs.stage = st
	root.add_child(cs)
	var k := BraunerStone.new()
	k.position = Vector2(100, 100)
	k.vel_t = Vector2(0, 0)
	root.add_child(k)
	k._physics_process(DT)
	k._physics_process(DT)
	k._physics_process(DT)
	st.bones.append(k)
	var shot := Node2D.new()
	shot.set_script(load("res://tests/enemies/brau_stone_fake_shot.gd"))
	shot.position = Vector2(100, 100)
	root.add_child(shot)
	var hp0 := k.hp
	cs.hit_bones(shot, shot.hit_rects(), 2)
	th.check("a player shot box over a breakable shot runs its hit (knock-back, damage)", k.state == 3 and k.hp < hp0, "hp=%s state=%d" % [k.hp, k.state])
	var hp1 := k.hp
	cs.hit_bones(shot, shot.hit_rects(), 2)
	th.check("the same shot kind does not hit it again inside the re-hit time", k.hp == hp1)

	th.finish()
