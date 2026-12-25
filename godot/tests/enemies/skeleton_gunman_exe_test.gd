# Headless test: godot --headless --path godot --script res://tests/enemies/skeleton_gunman_exe_test.gd   (docs/enemies/fu_sg.md checklist 2026-11-02)
# Mates (vt+0x4c), Init states, the sight test (0x822e37b8), the shoot / reload / stand cycle timings and walks, the shot (flash at the exe point, bullet
# at flash - (0, 10), 500 px/s, box 4 x 2, not breakable, life 20 s), the reload cues, and the death (SE 0x38, sparks every 0.02 s, fade, nothing left).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var h := StageHit.new()
	h.w = 80
	h.h = 20
	h.data.resize(80 * 20 * 2)
	for x in 80:
		for y in 20:
			h.data[(y * 80 + x) * 2 + 1] = 3 if y >= 10 else 0
	var root := Node2D.new()
	get_root().add_child(root)
	var tgt := Node2D.new()
	root.add_child(tgt)
	# mates
	var en := {"name": "fu_sg", "x": 1600, "y": 1340, "flip": 1, "mode": 0, "param": 0}
	var m := EnemySkeletonGunman.mates(en)
	th.check("mates facing right: x - 48 (param 1), x - 24 (param 2), same y / flip", m.size() == 2 and m[0].x == 1552 and m[0].param == 1 and m[1].x == 1576 and m[1].param == 2 and m[0].y == 1340 and m[1].flip == 1, str(m))
	en.flip = 0
	m = EnemySkeletonGunman.mates(en)
	th.check("mates facing left: x + 48 / x + 24", m[0].x == 1648 and m[1].x == 1624, str(m))
	en.param = 1
	th.check("a mate makes none", EnemySkeletonGunman.mates(en).is_empty())
	var shots := []
	var mk := func(par: int, face: int) -> EnemySkeletonGunman:
		var s := EnemySkeletonGunman.new()
		s.position = Vector2(400, 160)   # feet on the floor; the exe point (pivot) is 16 px above
		s.hit = h
		s.facing = face
		s.param = par
		s.is_solid = h.point
		s.spawn_shot = func(b) -> void:
			root.add_child(b)
			shots.append(b)
		root.add_child(s)
		s.setup("res://assets/enemies/fu_sg", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fu_sg/enemy.json")), tgt)
		tgt.position = Vector2(5000, 144)
		s._physics_process(1.0 / 60.0)
		return s
	var dt := 1.0 / 60.0
	var s0: EnemySkeletonGunman = mk.call(0, -1)
	var s1: EnemySkeletonGunman = mk.call(1, -1)
	var s2: EnemySkeletonGunman = mk.call(2, -1)
	th.check("Init: params 0 / 1 / 2 start in watch states 3 / 4 / 5", s0.state == 3 and s1.state == 4 and s2.state == 5, "%d %d %d" % [s0.state, s1.state, s2.state])
	th.check("ranges 320 / 368 / 344", s0.range_px == 320.0 and s1.range_px == 368.0 and s2.range_px == 344.0)
	th.check("origin = the frame pivot (102, 24) 16 px above the feet", s0._pt() == Vector2(400, 144) and s0.origin_shift == Vector2(-102, -40))
	th.check("mirror about the pivot, also for the wide frames", s0._pivot_x() == 0.0)
	# sight: facing left (art direction), the player ahead within 320, y in pt.y - 48 .. pt.y + 24
	var see := func(s: EnemySkeletonGunman, dx: float, dy: float) -> bool:
		tgt.position = s._pt() + Vector2(dx, dy)
		return s._sees(true)
	th.check("sees 320 ahead (left)", see.call(s0, -320.0, 0.0))
	th.check("not 321 ahead", not see.call(s0, -321.0, 0.0))
	th.check("not behind it", not see.call(s0, 50.0, 0.0))
	th.check("y band: -48 sees, -49 not, +24 sees, +25 not", see.call(s0, -100.0, -48.0) and not see.call(s0, -100.0, -49.0) and see.call(s0, -100.0, 24.0) and not see.call(s0, -100.0, 25.0))
	th.check("mate 1 range 368", see.call(s1, -368.0, 0.0) and not see.call(s1, -369.0, 0.0))
	th.check("mate 2 range 344", see.call(s2, -344.0, 0.0) and not see.call(s2, -345.0, 0.0))
	s0.facing = 1
	th.check("facing right: sees ahead on the right only", see.call(s0, 320.0, 0.0) and not see.call(s0, -100.0, 0.0))
	s0.facing = -1
	# mode 0 cycle for the param 0 gunman, player 200 px ahead
	tgt.position = s0._pt() + Vector2(-200, 0)
	s0._physics_process(dt)
	th.check("seen: shoot mode (state 0), anim 0 playing", s0.state == 0 and s0.spr.animation == "a000" and s0.anim_on, "%d %s" % [s0.state, s0.spr.animation])
	var f := 0
	s0.spr.frame = 4   # the sprite does not advance by hand: set the anim step counter (step 4 re-arms, step 6 fires)
	s0._physics_process(dt)
	th.check("step 4: no shot yet", shots.is_empty())
	s0.spr.frame = 6
	s0._physics_process(dt)
	s0._physics_process(dt)
	th.check("step 6 fires once (the flag holds it)", shots.size() == 1, str(shots.size()))
	s0.spr.frame = 4
	s0._physics_process(dt)
	s0.spr.frame = 6
	s0._physics_process(dt)
	th.check("step 4 re-arms: a second pass fires again", shots.size() == 2, str(shots.size()))
	shots[1].queue_free()
	shots.remove_at(1)
	th.check("a shot is made", not shots.is_empty(), "frame %d step %d" % [f, s0.spr.frame])
	if not shots.is_empty():
		var b: EnemyGunmanBullet = shots[0]
		th.check("bullet at the exe point - (0, 10)", b.position == Vector2(400, 134), str(b.position))
		th.check("bullet 500 px/s along the facing (left), no vy", b.vel == Vector2(-500, 0), str(b.vel))
		th.check("box 4 x 2 around it", b.hit_rects()[0] == Rect2(398, 133, 4, 2), str(b.hit_rects()))
		th.check("rule 9: not breakable (no bit 8, no take_player_hit)", (b.flags & 8) == 0 and not b.has_method("take_player_hit"))
		th.check("ATK = enemy ATK", b.atk == s0.atk)
		b.on_player_hit()
		th.check("a hit on the player removes it", b.dead)
	# the cycle timings on a manual clock (the sprite's own frames do not advance by hand: drive step by clearing the flag)
	var s: EnemySkeletonGunman = mk.call(0, -1)
	tgt.position = s._pt() + Vector2(-200, 0)
	s._physics_process(dt)
	s.sub = 0
	s.t = 0.0
	s.fired = true   # skip the shot here
	var t := 0.0
	while s.sub == 0 and t < 5.0:
		s._physics_process(dt)
		t += dt
	th.check("shoot lasts 2.333 s, then the stand-up anim 2", absf(t - 2.3333) < 0.03 and s.spr.animation == "a002", "%.3f" % t)
	t = 0.0
	while s.sub == 1 and t < 5.0:
		s._physics_process(dt)
		t += dt
	th.check("stand up 0.5 s, then walks back: vx = -24 x set.dat facing (-1) = +24", absf(t - 0.5) < 0.03 and s.sub == 2 and s.vel.x == 24.0 and s.spr.animation == "a003", "%.3f %s" % [t, s.vel])
	t = 0.0
	while s.sub == 2 and t < 5.0:
		s._physics_process(dt)
		t += dt
	th.check("back-walk 2 s, then crouch anim 4, stopped", absf(t - 2.0) < 0.03 and s.sub == 3 and s.vel.x == 0.0 and s.spr.animation == "a004", "%.3f" % t)
	t = 0.0
	while s.state == 0 and t < 5.0:
		s._physics_process(dt)
		t += dt
	th.check("crouch 0.5 s, then reload mode (room test only): state 1, anim 1", absf(t - 0.5) < 0.03 and s.state == 1 and s.spr.animation == "a001", "%.3f %d" % [t, s.state])
	SePlayer.played.clear()
	SePlayer.enabled = true
	t = 0.0
	while s.sub == 4 and t < 6.0:
		s._physics_process(dt)
		t += dt
	SePlayer.enabled = false
	th.check("reload 3.667 s (hold)", absf(t - 3.6667) < 0.03, "%.3f" % t)
	th.check("reload cues 0x6e then 0x6f", s.cues == 3)
	t = 0.0
	while s.sub == 5 and t < 3.0:
		s._physics_process(dt)
		t += dt
	th.check("stand 0.667 s, then walks forward: vx = +24 x -1 = -24", absf(t - 0.6667) < 0.03 and s.sub == 6 and s.vel.x == -24.0, "%.3f %s" % [t, s.vel])
	t = 0.0
	while s.sub == 6 and t < 3.0:
		s._physics_process(dt)
		t += dt
	th.check("walk 1 s, then mode 2: state 2, anim paused (+0x4c = 0)", absf(t - 1.0) < 0.03 and s.state == 2 and s.vel.x == 0.0 and not s.anim_on, "%.3f %d" % [t, s.state])
	t = 0.0
	while s.sub == 7 and t < 6.0:
		s._physics_process(dt)
		t += dt
	th.check("guard 3.667 s, then forward walk 24 x -1", absf(t - 3.6667) < 0.03 and s.sub == 8 and s.vel.x == -24.0, "%.3f" % t)
	t = 0.0
	while s.sub == 8 and t < 3.0:
		s._physics_process(dt)
		t += dt
	th.check("forward 1 s, then crouch anim 4", absf(t - 1.0) < 0.03 and s.sub == 9 and s.spr.animation == "a004", "%.3f" % t)
	t = 0.0
	while s.state == 2 and t < 3.0:
		s._physics_process(dt)
		t += dt
	th.check("sit 0.667 s, then shoot mode again", absf(t - 0.6667) < 0.03 and s.state == 0, "%.3f %d" % [t, s.state])
	# the room test ends a cycle in the watch state
	s.room_at = func(p: Vector2) -> int: return 0 if p.x < 1000.0 else 1
	tgt.position = Vector2(2000, 144)
	s._enter(1, false)
	th.check("mode end with the player in another room: watch state 4, still", s.state == 4 and not s.anim_on, str(s.state))
	# facing: the sprite turns to the player, the walk direction stays
	s.room_at = Callable()
	tgt.position = s._pt() + Vector2(100, 0)
	s._enter(0, false)
	th.check("faces the player (right) on the mode entry; walk direction unchanged", s.facing == 1 and s.walk_dir == -1.0)
	# death
	var d: EnemySkeletonGunman = mk.call(0, 1)
	d.hp = 1.0
	var spark_before := 0
	d.receive_hit(9999.0)
	th.check("death: state 6, 1.5 s, anim stopped, vel 0", d.state == 6 and is_equal_approx(d.death_t, 1.5) and not d.anim_on and d.vel == Vector2.ZERO)
	th.check("boxes stay while dying (base 0x82245af8 has no dead test)", not d.hurt_boxes().is_empty())
	t = 0.0
	var c_at := -1.0
	while not d.removed and t < 3.0:
		d._physics_process(dt)
		t += dt
		if c_at < 0.0 and t > 0.5:
			c_at = d.modulate.a
	th.check("sparks: timer > 0.02 s at 60 Hz = every 2nd update (about 45 in 1.5 s)", d.debris >= 42 and d.debris <= 48, str(d.debris))
	th.check("fade: alpha 0.67 at 1.0 s left, RGB follows", c_at > 0.55 and c_at < 0.75, "%f" % c_at)
	th.check("removed after 1.5 s, hidden", d.removed and not d.visible and absf(t - 1.5) < 0.05, "%.3f" % t)
	for i in 120:
		await process_frame
	var left := root.get_children().filter(func(c): return c is FxSprite)
	th.check("every spark freed itself", left.is_empty(), str(left.size()))
	# a bullet frees itself: tile / life
	var bl := EnemyGunmanBullet.make(Vector2(10, 10), -1, 5.0)
	bl.is_solid = func(p: Vector2) -> bool: return p.x < 0.0
	root.add_child(bl)
	for i in 200:
		await physics_frame
	th.check("a bullet that meets a tile frees itself", not is_instance_valid(bl) or bl.is_queued_for_deletion())
	var b2 := EnemyGunmanBullet.make(Vector2(10, 10), 1, 5.0)
	root.add_child(b2)
	b2.t = EnemyGunmanBullet.LIFE - 0.01
	for i in 4:
		await physics_frame
	th.check("a bullet frees itself after 20 s", not is_instance_valid(b2) or b2.is_queued_for_deletion())
	# bullet end (0x82482ac0 + vt+0x6c 0x824ef830): a tile contact counts only when the forward trace passes (here: a thick room-0 block, AL-I-15) and
	# the byte lacks bits 0x20 / 0x10; a room change in open air alone does not end it
	var tile_ok := true
	for case in [[0x21, false], [0x31, false], [0xa1, false], [0x03, true], [0x81, true], [0x08, false]]:
		var thr := StageHit.new()
		thr.w = 20; thr.h = 4
		thr.data.resize(20 * 4 * 2)
		for ty in 4:
			for tx in 20:
				thr.data[(ty * 20 + tx) * 2] = 1 if tx < 10 else 0
		for tx in range(10, 20):
			thr.data[(1 * 20 + tx) * 2 + 1] = case[0]   # cells from tile (10, 1) = px 160.., y 16..31
		var bb := EnemyGunmanBullet.make(Vector2(100, 34), 1, 10.0)
		bb.hit = thr
		root.add_child(bb)
		for i in 12:
			bb._physics_process(1.0 / 60.0)
		tile_ok = tile_ok and (bb.dead == case[1])
		if not bb.dead: bb.queue_free()
	var air := StageHit.new()
	air.w = 40; air.h = 4
	air.data.resize(40 * 4 * 2)
	for ty in 4:
		for tx in 40:
			air.data[(ty * 40 + tx) * 2] = 1 if tx < 10 else 2
	var rb := EnemyGunmanBullet.make(Vector2(100, 34), 1, 10.0)
	rb.hit = air
	root.add_child(rb)
	for i in 12:
		rb._physics_process(1.0 / 60.0)
	th.check("bullet ends on tile bytes without 0x10 / 0x20 (solid, plain slope), flies through ledges / 0xa1 / water; open air into another room does not end it", tile_ok and not rb.dead, "%s %s" % [tile_ok, rb.dead])
	th.finish()
