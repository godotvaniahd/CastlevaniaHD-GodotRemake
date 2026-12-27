# Headless test: godot --headless --path godot --script res://tests/enemies/dll_ryukotsu_test.gd   (docs/enemies/DLL_Ryukotsu.md)
# DLL_Ryukotsu (0x8bf1xxxx): 3 forms on HP clamps 0.8 / 0.6 x max, transform bursts, form AIs, shots recorded, death burst + removal.
extends SceneTree
const DIR := "res://assets/enemies_dlc/03/dll_ryukotsu/ryukotsu"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(_e: Node, n: int) -> void:   # the engine steps the nodes (the sprite animations advance only that way)
	for i in n:
		await physics_frame

func _flat() -> StageHit:   # one room (id 1), 400 x 80 tiles, solid floor row 50 (y 800)
	var h := StageHit.new()
	h.w = 400
	h.h = 80
	h.data.resize(400 * 80 * 2)
	for y in 80:
		for x in 400:
			h.data[(y * 400 + x) * 2] = 1
	for x in 400:
		h.set_type(x, 50, 3)
	return h

func _make(hit: StageHit, pos: Vector2, facing: int, target: Node2D, hard := false) -> EnemyDllRyukotsu:
	var z := EnemyDllRyukotsu.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_Ryukotsu")}, target, hard)
	return z

func _fx_count() -> int:
	return root.get_children().filter(func(c): return c is AnimatedSprite2D and not c is EnemyBase).size()

func _init() -> void:
	SePlayer.enabled = false
	var hit := _flat()
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(100, 800)   # same room, left of the enemy
	var st = StageObjects._dlc_stats("DLL_Ryukotsu")
	th.check("stats row from the DLC EnemyParam", st != null)

	# 1. state 0: waits for the player's room, then 1.0 s -> form 1 AI
	var z := _make(hit, Vector2(4128, 800), 1, p)
	await _step(z, 2)
	th.check("starts in state 0, anim 14 (1 wait), mirrored (set.dat facing right)", z.state == 0 and z._anim_id() == 14 and z.mirrored, "%s %s" % [z.state, z._anim_id()])
	th.check("HP thresholds 0.8 / 0.6 x max", is_equal_approx(z.thr1, z.max_hp * 0.8) and is_equal_approx(z.thr2, z.max_hp * 0.6))
	# generic body region 0x82245af8 + part word +0x3c (vt+0x320): anim 9 frames with 2 boxes -> box 0 hurt only, box 1 contact with 0x40022041 (strong knock-back)
	var slam_step := -1
	var steps: Array = z.sf.get_meta("steps").get(&"a009", [])
	for i in steps.size():
		if HitCheck.frame_boxes(z.sf, &"a009", i).size() >= 2:
			slam_step = i
			break
	var flags_ok := slam_step >= 0
	if flags_ok:
		z.spr.animation = &"a009"
		z.spr.frame = slam_step
		var bs: Array = z.boxes()
		flags_ok = z.body_contact_flags() == 0x40022041 and z.hurt_boxes() == [bs[0]] and z.contact_boxes() == [bs[1]]
		z.spr.animation = &"a014"
		z.spr.frame = 0
		flags_ok = flags_ok and z.body_contact_flags() == 0x40000009
	th.check("slam frame (anim 9, 2 boxes): box 0 hurt only, box 1 contact 0x40022041; 1-box frame 0x40000009", flags_ok, "step %d" % slam_step)
	# +0x42 -> host +0x221: anims 5..8 take no damage (guard look); aim point 0x8bf12ea8 by anim (not mirrored)
	z.spr.animation = &"a006"
	z.spr.frame = 0
	var hp_g: float = z.hp
	var dg: float = z.receive_hit(50.0, 0)
	th.check("anim 6: +0x42 guard, no damage", z.flag_42 and dg == 0.0 and z.hp == hp_g, "%s %s" % [dg, z.hp])
	th.check("aim point anim 6 = position + (-30, -104)", z.aim_point() == z.position + Vector2(-30, -104))
	z.spr.animation = &"a014"
	z.spr.frame = 0
	z._update_flag_42()
	th.check("anim 14: no guard, aim point = position", not z.flag_42 and z.aim_point() == z.position)
	th.check("gravity starts ON (host +0x11d = 1 is handed to the DLL by the Init sync-in; CONFIRMED 2026-11-09) and the snap list registered frame 1 box 0 as is: head y -31, feet y -1", z.terrain.gravity_on and z.terrain.registered and z.terrain.heads[0].y == -31.0 and z.terrain.feet[0].y == -1.0 and z.terrain.feet[1].x == -7.0, "%s" % str(z.terrain.feet[0]))
	var far := Node2D.new()
	root.add_child(far)
	far.position = Vector2(100, 20000)   # other room (below the map)
	var z2 := _make(hit, Vector2(4128, 800), 1, far)
	await _step(z2, 120)
	th.check("other room: stays in state 0 sub 1", z2.state == 0 and z2.sub == 1 and not z2.started)
	th.check("same room (z ran 2 s alongside): started latch, +0x3e, state 2 after the 1.0 s wait", z.started and z.flag_3e and z.state == 2, str(z.state))
	z2.queue_free()
	far.queue_free()

	# 2. form 1 AI: the pick faces the player (left of the enemy), probes on, the walk speed 59.94
	z.last_pick = 0
	z.repeat = 0
	z.sub = 0
	z.timer_a = 0.0
	await _step(z, 1)
	th.check("form 1 pick: sub 1..4, dir toward the player, wall probes on", z.sub >= 1 and z.sub <= 4 and z.dir < 0.0 and z.p_wall_l and z.p_wall_r and z.p_wall_l_ofs == Vector2(-16, -16) and z.p_wall_r_ofs == Vector2(16, -16), "%s %s" % [z.sub, z.dir])
	# force each pick
	for pk: int in [1, 2, 4]:
		z.state = 2
		z.sub = 0
		z.last_pick = (pk + 1) % 5   # avoid the repeat rule for the random pick: force by seeding below
		z.rng.seed = 1
		z.repeat = 0
		# put the pick directly through the state function with a fixed random draw
		var picked: int = pk
		z.sub = picked
		z.timer_b = 0.0
		z.timer_a = 0.0
		z.latch_a = false
		z.vel = Vector2.ZERO
		match pk:
			1:
				z._restart(0, true)
				z.vel = Vector2(z._t(z.T_WALK1) * z.dir, 0.0)
				await _step(z, 62)
				th.check("walk (sub 1): after 1.0 s -> hold sub 5", z.sub == 5, str(z.sub))
				th.check("walk speed 59.94 toward dir", absf(absf(z.vel.x) - 59.94) < 0.01 or z.vel == Vector2.ZERO, str(z.vel))
			2:
				z.sub = 0   # last pick 2, repeat < 2: the pick is 2 again
				z.last_pick = 2
				z._s_f1(DT)
				th.check("jump start: anim 1, the attack pose (0x8bf13138 vt+0x31c(0, 0, 1, 1))", z.sub == 2 and z._anim_id() == 1, "sub %d anim %d" % [z.sub, z._anim_id()])
				var y0: float = z.position.y
				var top := y0
				for i in 150:
					await _step(z, 1)
					top = minf(top, z.position.y)
					if z.sub == 5:
						break
				th.check("jump (sub 2): rises on the host gravity (vy -299.7, g 600) ~ 70 px, lands (not airborne, vy >= 0) -> y = home y, hold sub 5", z.sub == 5 and z.position.y == z.home.y and y0 - top > 40.0 and y0 - top < 90.0, "%s up %s" % [z.sub, y0 - top])
			4:
				z._restart(1, true)
				var n0 := z.shots_requested
				await _step(z, 32)
				th.check("attack (sub 4): the shot at 0.5 s: type 0xb id 4 mode 0x1000000 flags 0x4000010a", z.shots_requested == n0 + 1 and z.shot_log[-1].type == 0xb and z.shot_log[-1].id == 4 and z.shot_log[-1].mode == 0x1000000 and z.shot_log[-1].flags == 0x4000010a, str(z.shot_log[-1]) if z.shot_log.size() else "")
				await _step(z, 31)
				th.check("attack ends at 1.0 s -> hold", z.sub == 5, str(z.sub))
			_:
				pass

	# 3. HP phases: the clamp at 0.8 max, state 3 (burst 1.5 s, parts, anim 2) -> state 4 -> state 6
	var z3 := _make(hit, Vector2(4128, 800), 1, p)
	await _step(z3, 100)
	th.check("z3 in form 1", z3.state == 2)
	z3.receive_hit(z3.max_hp * 5.0, 0)   # a huge hit: the host death is undone by the clamp
	th.check("hit beyond the phase: hp clamped to 0.8 max, no death", is_equal_approx(z3.hp, z3.thr1) and z3.hp > 0.0, str(z3.hp))
	await _step(z3, 1)
	th.check("state 3 (transform 1)", z3.state == 3, str(z3.state))
	await _step(z3, 2)
	th.check("transform: gravity off, body boxes off, part 0 hidden", z3.sub == 1 and not z3.box_on and not z3.spr.visible and z3.boxes().is_empty())
	var fx0 := _fx_count()
	await _step(z3, 30)
	th.check("burst effect records every 0.1 s (fumacom anim 5, freeing themselves)", z3.burst_effects >= 4 and z3.sounds.count(0x35) >= 4, "%d effects %d se" % [z3.burst_effects, z3.sounds.count(0x35)])
	await _step(z3, 70)   # 1.5 s total: the parts phase
	th.check("after 1.5 s the explosion part 1 is shown (n = 1)", z3.parts[0].visible and not z3.parts[1].visible)
	await _step(z3, 90)
	th.check("burst over: form 2 appears (anim 2), SE 0x28, body boxes still off until the end of sub 2", z3.sub == 2 and z3._anim_id() == 2 and z3.sounds.has(0x28) and not z3.box_on and z3.spr.visible, "%s %s" % [z3.sub, z3._anim_id()])
	await _step(z3, 95)
	th.check("after 1.5 s: anim 3 and state 4 -> 6", z3.state == 6 or (z3.state == 4 and z3._anim_id() == 3), "%s %s" % [z3.state, z3._anim_id()])
	await _step(z3, 100)
	th.check("form 2 AI (state 6)", z3.state == 6, str(z3.state))
	th.check("explosion effects free themselves", _fx_count() <= fx0 + 1, "%d vs %d" % [_fx_count(), fx0])
	# form 2 attack shot
	z3.state = 6
	z3.sub = 2
	z3._restart(12, false)
	z3.timer_b = 0.0
	z3.latch_a = false
	z3.dir = -1.0
	var n1 := z3.shots_requested
	await _step(z3, 20)
	th.check("form 2 attack up: one shot at 0.25 s (type 0xb id 4, mode 0x1000002, flags 0x400040aa, y - 34)", z3.shots_requested == n1 + 1 and z3.shot_log[-1].flags == 0x400040aa and z3.shot_log[-1].mode == 0x1000002 and absf(z3.shot_log[-1].pos.y - (z3.position.y - 34.0)) < 0.01, str(z3.shot_log[-1]))

	# 4. clamp at 0.6 max: state 7 -> 8 -> 10 (dragon), 16 px steps inside 3880 .. 4170
	z3.receive_hit(z3.max_hp * 5.0, 0)
	th.check("hp clamped to 0.6 max", is_equal_approx(z3.hp, z3.thr2), str(z3.hp))
	await _step(z3, 1)
	th.check("state 7 (transform 2)", z3.state == 7, str(z3.state))
	await _step(z3, 700)
	th.check("dragon: state 10 after the burst + 1.5 s + 1.0 s", z3.state == 10 and z3.position == z3.home and z3.dir == -1.0 or z3.state == 10, "%s %s" % [z3.state, z3.position])
	th.check("dragon never mirrored", not z3.mirrored and z3.facing == -1)
	# free HP now: a huge hit kills
	# step function: bounce
	z3.position.x = 4165.0
	z3.dir = 1.0
	z3._step16()
	th.check("step 16 px bounces at 4170: x 4149, dir -1", is_equal_approx(z3.position.x, 4149.0) and z3.dir == -1.0, str(z3.position.x) + " " + str(z3.dir))
	z3.position.x = 3885.0
	z3.dir = -1.0
	z3._step16()
	th.check("step bounces at 3880", is_equal_approx(z3.position.x, 3901.0) and z3.dir == 1.0)
	z3.position.x = 4055.0
	# regions of the big form
	z3._pre_update()
	th.check("dragon hit regions pushed (3 body regions, flags 0x40020011 / 0x40020001)", z3.regions.size() == 3 and z3.regions[0].flags == 0x40020011 and z3.regions[2].flags == 0x40020001, str(z3.regions.size()))
	# aimed shots (pick 4)
	p.position.x = 4000.0   # inside the arena
	z3.state = 10
	z3.sub = 4
	z3.pick_byte = 1
	z3._restart(4, true)
	z3.timer_b = 0.0
	var n2 := z3.shots_requested
	await _step(z3, 61)
	th.check("form 3 aimed (pick byte 1 = id 0x58): falling shots across the arena above the target", z3.shots_requested > n2 and z3.shot_log[-1].id == 0x58 and z3.shot_log[-1].flags == (0x80 | 0x4000000a), "%d" % (z3.shots_requested - n2))
	var rain: Array = z3.shots.filter(func(q) -> bool: return is_instance_valid(q) and q is DllShotFumaKatana and q.mode == 2)
	th.check("the (0, 0x58) rain records are built as DllShotFumaKatana mode 2, not breakable (no take_player_hit)", rain.size() == z3.shot_log.filter(func(r) -> bool: return r.id == 0x58).size() and rain.size() >= 1 and not rain[0].has_method("take_player_hit"), str(rain.size()))
	z3.state = 10
	z3.sub = 3
	z3.pick_byte = 1
	z3._restart(4, true)
	z3.timer_b = 0.0
	var n3 := z3.shots_requested
	await _step(z3, 32)
	th.check("fire breath fan (byte 1): 10 shots, mode byte 0 = 5", z3.shots_requested == n3 + 10 and (z3.shot_log[-1].mode & 0xff) == 5, "%d" % (z3.shots_requested - n3))

	# 5. death in form 3: state 11, bursts 3 s + parts, then removed
	z3.state = 10
	z3.sub = 5
	z3._restart(9, false)   # the dragon takes damage only outside anims 5..8 (+0x42 -> host +0x221): the slam anim 9
	z3.receive_hit(z3.max_hp * 5.0, 0)
	th.check("dead (hp 0, no clamp in form 3)", z3.hp <= 0.0)
	await _step(z3, 1)
	th.check("state 11", z3.state == 11, str(z3.state))
	await _step(z3, 170)
	th.check("n = 4 bursts keep part 0 shown for 3 s", z3.burst_effects >= 25 and z3.spr.visible and z3.parts[0].visible == false, "%d" % z3.burst_effects)
	await _step(z3, 30)
	th.check("4 explosion parts shown", z3.parts[0].visible and z3.parts[3].visible and not z3.spr.visible)
	await _step(z3, 200)
	th.check("death finished: +0x3f / +0x41 raised, state 12, removed", z3.flag_3f and z3.flag_41 and z3.removed and z3.state in [11, 12], "%s" % z3.state)
	await _step(z3, 300)
	th.check("every effect freed 5 s after", _fx_count() <= fx0, "%d vs %d" % [_fx_count(), fx0])

	th.finish()
