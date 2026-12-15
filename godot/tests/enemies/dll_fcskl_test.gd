# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fcskl_test.gd   (docs/enemies/DLL_FCskl.md, docs/DLC_ENEMIES.md)
# FCskl states (wait / idle / walk / throw / jump / death) on EnemyDllBase + the thrown bone shot (DllShotBone: gravity 640, spin, 10 s pop, breakable).
extends SceneTree
const DIR := "res://assets/enemies_dlc/02/dll_fcskl/fcskl"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var shots: Array = []

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _skl(hit: StageHit, pos: Vector2, facing: int, target: Node2D, hard := false, param := 0) -> EnemyDllFcSkl:
	var z := EnemyDllFcSkl.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.param = param
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	z.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FCskl")}, target, hard)
	return z

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for tx in range(190, 216):   # floor row y 640 over x 3040..3455
		hit.set_type(tx, 40, 3)
	for ty in range(30, 40):     # wall columns at x 3408 (right) and x 3040 (left)
		hit.set_type(213, ty, 3)
		hit.set_type(190, ty, 3)
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row: HP / ATK from EnemyParam04", StageObjects._dlc_stats("DLL_FCskl") != null)

	# 1. drop, hidden state 0 waiting (visible: unlike the zombie, part 0 is shown)
	var latch: EnemyDllFcSkl = _skl(hit, Vector2(3250, 640), 1, p)
	latch._ensure_init()
	latch._first_drop()
	var snapped: float = latch.position.y
	latch._spawn_drop()
	th.check("first registered drop starts airborne", latch.airborne and latch.position.y == snapped + 8.0)
	latch.terrain.in_air = false
	latch._spawn_drop()
	th.check("grounded event masks final increment", latch.drop_done and latch.position.y == snapped + 8.0)
	latch.free()
	var z := _skl(hit, Vector2(3250, 620), 1, p)
	_step(z, 3)
	th.check("first frames: on the floor row (y 640), not airborne, state 0", absf(z.position.y - 640.0) <= 1.0 and not z.airborne and z.state == EnemyDllFcSkl.S_WAIT, "y %.2f s %d" % [z.position.y, z.state])
	th.check("gravity on, body registered", z.terrain.gravity_on and z.terrain.registered and z.terrain.n_feet == 3)
	th.check("visible with a hurt box while waiting", z.spr.visible and not z.hurt_boxes().is_empty())

	# 2. awareness: |dx| < 176, |dy| < 96, same room
	p.position = Vector2(3250 + 176, 640)
	_step(z, 2)
	th.check("dx 176: stays in wait", z.state == EnemyDllFcSkl.S_WAIT)
	p.position = Vector2(3250 + 175, 640 - 95)
	_step(z, 1)
	th.check("dx 175, dy 95: wakes to idle", z.state == EnemyDllFcSkl.S_IDLE, str(z.state))
	th.check("idle turns to the player (facing right, dir 1)", z.dir == 1.0 and z.facing == 1)

	# 3. idle 0.1 s then walk (the throw needs |dx| < 96)
	_step(z, 5)
	th.check("idle holds 0.1 s", z.state == EnemyDllFcSkl.S_IDLE)
	_step(z, 3)
	th.check("far player: idle -> walk", z.state == EnemyDllFcSkl.S_WALK, str(z.state))
	th.check("walk toward a far player (dx 175 > 64): +100 px/s", z.walk_dir == 1.0 and absf(z.vel.x - 100.0) < 0.5, str(z.vel))
	var x0 := z.position.x
	_step(z, 11)
	th.check("walks 0.2 s = ~20 px", absf((z.position.x - x0) - 20.0) < 4.0, "dx %.2f" % (z.position.x - x0))
	_step(z, 3)
	th.check("0.2 s later: idle again", z.state == EnemyDllFcSkl.S_IDLE, str(z.state))

	# 4. close player (dx 30 in front): walks away from it (dx within 64)
	var zc := _skl(hit, Vector2(3250, 620), -1, p)
	p.position = Vector2(3250 + 30, 640)
	_step(zc, 3)
	var g := 0
	while zc.state != EnemyDllFcSkl.S_WALK and zc.state != EnemyDllFcSkl.S_THROW and g < 60:
		_step(zc, 1)
		g += 1
	_step(zc, 1)   # the walk entry runs in the first update of the state
	if zc.state == EnemyDllFcSkl.S_THROW:
		th.check("close: throws (60 % walk / 40 % throw roll)", true)
	else:
		th.check("close player (dx 30): walks away (dir -1)", zc.state == EnemyDllFcSkl.S_WALK and zc.walk_dir == -1.0, "state %d dir %.0f first %.0f x %.1f g %d" % [zc.state, zc.walk_dir, zc.first_dir, zc.position.x, g])

	# 5. throw: force the state, count 1..2, a bone every 0.2 s from (x, y - 16), flies to rand(48, 80) away
	shots.clear()
	var zt := _skl(hit, Vector2(3250, 620), 1, p)
	p.position = Vector2(3250 + 40, 640)
	_step(zt, 3)
	zt.cool = 1.0
	zt.rng.seed = 1
	zt._enter(EnemyDllFcSkl.S_THROW)
	_step(zt, 1)
	th.check("throw: first bone at once (timer starts at 0.2)", shots.size() == 1, str(shots.size()))
	var b: DllShotBone = shots[0]
	th.check("bone spawns at (x, y - 16) with the spec flags", absf(b.position.y - (zt.position.y - 16.0)) < 6.0 and b.flags == 0x4000004a and not b.left)
	var v0 := b.vel
	th.check("bone velocity: apex height 64..96 px (vy = -sqrt(-1280 b))", v0.y < -285.0 and v0.y > -351.0, str(v0))
	var pos0 := b.position
	var apex_y := pos0.y
	var landed := false
	var t := 0.0
	for i in 400:
		b._physics_process(DT)
		t += DT
		apex_y = minf(apex_y, b.position.y)
		if b.dead or b.state >= 3:   # tile contact -> vt+0x38: pop
			landed = true
			break
	th.check("bone: gravity arc, apex 64..96 px above the throw point", (pos0.y - apex_y) > 62.0 and (pos0.y - apex_y) < 98.0, "apex %.1f" % (pos0.y - apex_y))
	th.check("bone: lands (tile contact -> vt+0x38 pops it), 48..80 px away + the 16 px drop", landed, "t %.2f" % t)
	th.check("bone: player contact does nothing (vt+0x44 = blr): no on_player_hit", not b.has_method("on_player_hit"))
	_step(zt, 30)
	th.check("throw state runs on (count bones), then idle", shots.size() >= 1)

	# 6. the bone alone: spin steps, timeout pop at 10 s, breakable
	var nb := DllShotBone.make(Vector2(3200, 300), Vector2.ZERO, false, 10.0, RandomNumberGenerator.new())
	root.add_child(nb)
	th.check("bone: flip 2 at launch (facing right), anim 6", nb.flip == 2 and nb.anim == 6)
	var seen := {}
	for i in 60:
		nb.vel = Vector2.ZERO
		nb._physics_process(DT)
		seen["%d_%d" % [nb.anim, nb.flip]] = true
	th.check("bone: spin cycles the 6 steps (anims 6 / 7, flips 1..3)", seen.size() >= 4, str(seen.keys()))
	th.check("bone: hit box 7 x 7 (flag 0x4a: breakable)", nb.hit_rects().size() == 1 and nb.hurt_rect().size == Vector2(7, 7) and (nb.flags & 8) != 0)
	# DLC shot frame order (souls pass 7): the first update moves by the launch velocity, THEN gravity changes v
	var fb := DllShotBone.make(Vector2(3200, 300), Vector2(120, 0), false, 10.0, RandomNumberGenerator.new())
	root.add_child(fb)
	fb._physics_process(DT)
	th.check("bone: moves first (y unchanged after update 1, v.y = g dt), then gravity", absf(fb.position.y - 300.0) < 0.001 and fb.vel.y > 0.0 and absf(fb.position.x - 3202.0) < 0.01, str(fb.position, fb.vel))
	fb.queue_free()
	var ob := DllShotBone.make(Vector2(3200, 300), Vector2.ZERO, true, 10.0, RandomNumberGenerator.new())
	root.add_child(ob)
	ob.life = 9.99
	ob.vel = Vector2.ZERO
	ob._physics_process(DT)
	ob._physics_process(DT)
	th.check("bone: 10 s timeout pops (hit box off, flame part 1)", ob.state >= 3 and not ob.harmful and ob.fx != null and ob.hit_rects().is_empty())
	await create_timer(0.8).timeout
	if is_instance_valid(ob):
		ob._physics_process(DT)
	th.check("bone: pop flame ends, shot freed", not is_instance_valid(ob) or ob.dead or ob.is_queued_for_deletion())
	nb.take_player_hit(5.0, 0, Vector2.ZERO)
	th.check("bone: a player attack pops it", nb.state >= 3 and not nb.harmful)

	# 7. wall turn: walking right into the wall column at x 3408 turns around
	var zw := _skl(hit, Vector2(3380, 620), 1, p)
	p.position = Vector2(3500, 640)
	_step(zw, 3)
	var turned := false
	for i in 300:
		_step(zw, 1)
		if zw.state == EnemyDllFcSkl.S_WALK and zw.walk_dir < 0.0:
			turned = true
			break
	th.check("wall ahead: turns around in the walk", turned, str(zw.walk_dir))

	# 8. ledge: walking toward a gap jumps (state 4, vy -220, vx 70) and lands; param bit 0 turns instead
	var hit2 := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for tx in range(200, 206):   # a short ledge at y 640 and a lower floor at y 720
		hit2.set_type(tx, 40, 3)
	for tx in range(206, 222):
		hit2.set_type(tx, 45, 3)
	p.position = Vector2(3440, 640)
	var zj := _skl(hit2, Vector2(3280, 620), 1, p)
	_step(zj, 3)
	var jumped := false
	var landed2 := false
	var vy_min := 0.0
	for i in 900:
		_step(zj, 1)
		if zj.state == EnemyDllFcSkl.S_JUMP:
			jumped = true
			vy_min = minf(vy_min, zj.vel.y)
		if jumped and zj.state != EnemyDllFcSkl.S_JUMP:
			landed2 = true
			break
	th.check("ledge: jumps (state 4, vy starts -220) and comes back to idle", jumped and landed2 and vy_min <= -219.0, "vy_min %.0f y %.1f" % [vy_min, zj.position.y])
	var zturn := _skl(hit2, Vector2(3280, 620), 1, p, false, 1)
	_step(zturn, 3)
	var jumped2 := false
	var turned2 := false
	for i in 600:
		_step(zturn, 1)
		if zturn.state == EnemyDllFcSkl.S_JUMP:
			jumped2 = true
		if zturn.state == EnemyDllFcSkl.S_WALK and zturn.walk_dir < 0.0:
			turned2 = true
	th.check("param bit 0: turns at the ledge instead of jumping", turned2 and not jumped2, "jump %s turn %s" % [jumped2, turned2])

	# 9. unaware 5 s -> wait
	var zs := _skl(hit, Vector2(3250, 620), 1, p)
	p.position = Vector2(3260, 640)
	_step(zs, 3)
	th.check("awake near the player", zs.state != EnemyDllFcSkl.S_WAIT)
	p.position = Vector2(9000, 9000)
	_step(zs, 60 * 6)
	th.check("unaware > 5 s: back to wait", zs.state == EnemyDllFcSkl.S_WAIT, str(zs.state))

	# 10. hit wakes a waiting skeleton; death: state 5, gravity off, flame, removed
	var zd := _skl(hit, Vector2(3250, 620), 1, p)
	_step(zd, 3)
	zd.receive_hit(1.0)
	_step(zd, 2)
	th.check("damaged in wait: -> idle", zd.state != EnemyDllFcSkl.S_WAIT)
	zd.receive_hit(9999.0)
	_step(zd, 2)
	th.check("death: state 5, part 0 hidden, gravity off, probes off", zd.state == EnemyDllFcSkl.S_DYING and not zd.spr.visible and not zd.terrain.gravity_on and not zd.p_wall_r)
	th.check("death: flame (common anim 3, offset (0, -16)) on part 1", zd.fx != null and zd.fx.animation == "a003" and zd.fx_off == Vector2(0, -16))
	await create_timer(0.6).timeout
	_step(zd, 2)
	th.check("death flame ends: removed", zd.removed and zd.fx_done)

	# 11. reset
	zd.spawn_pos = Vector2(3250, 620)
	zd.reset()
	_step(zd, 3)
	th.check("reset: state 0, visible, alive, gravity on", zd.state == EnemyDllFcSkl.S_WAIT and zd.spr.visible and zd.hp > 0.0 and zd.terrain.gravity_on and not zd.removed)
	for c in root.get_children():
		if c != p: c.queue_free()
	await process_frame
	await process_frame
	th.check("no node left behind", root.get_children().size() == 1, str(root.get_child_count()))
	th.finish()
