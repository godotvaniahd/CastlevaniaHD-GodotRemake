# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fcnomi_test.gd   (docs/enemies/DLL_FCnomi.md, docs/DLC_ENEMIES.md)
# FCnomi: param modes, walker wait / crouch / low and high hops (wall clamp, the next-hop flags), lost timer, rider on a linked eagle (drop when the
# target is below), rider without an eagle (drops), franc mode waiting for its link, death flame frees itself.
extends SceneTree
const DIR := "res://assets/enemies_dlc/02/dll_fcnomi/fcnomi"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var eagles: Array = []

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _find(name: String, pt: Vector2, _self: Node) -> Node2D:   # stand-in for host 0x8225aba0: first enemy of that class within 1 px of the point
	for e in eagles:
		if e.get_meta("set_name", "") == name and absf(e.position.x - pt.x) <= 1.0 and absf(e.position.y - pt.y) <= 1.0:
			return e
	return null

func _nomi(hit: StageHit, pos: Vector2, facing: int, target: Node2D, param := 0, hard := false) -> EnemyDllFcNomi:
	var z := EnemyDllFcNomi.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.param = param
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	z.find_enemy = _find
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FCnomi")}, target, hard)
	return z

func _until(z: EnemyDllFcNomi, s: int, cap := 300) -> int:
	var n := 0
	while z.state != s and n < cap:
		_step(z, 1)
		n += 1
	return n

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for tx in range(190, 216):   # floor row y 640 over x 3040..3455
		hit.set_type(tx, 40, 3)
	for ty in range(30, 40):     # wall column at x 3408
		hit.set_type(213, ty, 3)
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row in EnemyParam04", StageObjects._dlc_stats("DLL_FCnomi") != null)

	# 1. walker (param 0): spawn drop, state 0, wake within 128 x 128, crouch 0.1 s
	var z := _nomi(hit, Vector2(3200, 600), 1, p)
	th.check("HP 10 / ATK 17", int(z.max_hp) == 10 and int(z.atk) == 17, "%s %s" % [z.max_hp, z.atk])
	_step(z, 8)
	th.check("param 0: walker on the floor (y 640), state 0, gravity on", absf(z.position.y - 640.0) <= 1.0 and z.state == EnemyDllFcNomi.S_WAIT and z.terrain.gravity_on and not z.rider and not z.franc_mode, "y %.2f" % z.position.y)
	th.check("probes: floor (0, 1), ceiling (0, -21), walls (-+10, -12)", z.p_floor and z.p_ceil_ofs == Vector2(0, -21) and z.p_wall_l_ofs == Vector2(-10, -12) and z.p_wall_r_ofs == Vector2(10, -12))
	p.position = Vector2(3200 - 128, 640)
	_step(z, 2)
	th.check("dx 128: stays asleep", z.state == EnemyDllFcNomi.S_WAIT)
	p.position = Vector2(3200 - 127, 640 - 127)
	_step(z, 1)
	th.check("dx 127, dy 127: crouch (state 1) at once", z.state == EnemyDllFcNomi.S_CROUCH, str(z.state))
	_step(z, 1)
	th.check("crouch: anim 1, still", z.spr.animation == "a001" and z.vel.x == 0.0)
	var n := _until(z, EnemyDllFcNomi.S_HOP_LOW, 30)
	th.check("crouch 0.1 s then the low hop (target not within 32)", z.state == EnemyDllFcNomi.S_HOP_LOW and n <= 7, "n %d s %d" % [n, z.state])
	_step(z, 1)
	th.check("first hop keeps the set.dat facing (+0x44fc from Init): vx +140, vy -90 + gravity", z.dir == 1.0 and absf(z.vel.x - 140.0) < 0.5 and z.vel.y < -80.0, str(z.vel))
	th.check("hop anim 2", z.spr.animation == "a002")
	n = _until(z, EnemyDllFcNomi.S_CROUCH, 120)
	th.check("lands -> crouch", z.state == EnemyDllFcNomi.S_CROUCH and absf(z.position.y - 640.0) <= 1.0, "n %d y %.1f" % [n, z.position.y])

	# 2. high hop when the target is within 32 x 32
	var zh := _nomi(hit, Vector2(3150, 600), -1, p)
	p.position = Vector2(3150 + 20, 640)
	_step(zh, 8)
	_until(zh, EnemyDllFcNomi.S_HOP_HIGH, 30)
	_step(zh, 1)
	th.check("near target: high hop vx 60 x dir, vy -250", zh.state == EnemyDllFcNomi.S_HOP_HIGH and absf(absf(zh.vel.x) - 60.0) < 0.5 and zh.vel.y < -240.0, "s %d v %s" % [zh.state, zh.vel])

	# 3. wall: low hop into the wall at x 3408 -> vx clamped to 16, landing sets keep_dir + high_next; the next hop is high
	var zw := _nomi(hit, Vector2(3380, 600), 1, p)
	p.position = Vector2(3300, 640)
	_step(zw, 8)
	_until(zw, EnemyDllFcNomi.S_HOP_LOW, 30)
	var clamped := false
	for i in 60:
		_step(zw, 1)
		if zw.state == EnemyDllFcNomi.S_HOP_LOW and absf(zw.vel.x - 16.0) < 0.5:
			clamped = true
			break
	th.check("wall probe (10, -12) hits: vx clamped to 16 x dir", clamped, str(zw.vel))
	_until(zw, EnemyDllFcNomi.S_CROUCH, 120)
	th.check("landed against the wall: next hop high, same direction", zw.high_next and zw.keep_dir, "%s %s" % [zw.high_next, zw.keep_dir])
	_until(zw, EnemyDllFcNomi.S_HOP_HIGH, 30)
	_step(zw, 1)
	th.check("then the high hop, still toward the wall", zw.state == EnemyDllFcNomi.S_HOP_HIGH and zw.dir == 1.0, "s %d d %.0f" % [zw.state, zw.dir])
	_until(zw, EnemyDllFcNomi.S_CROUCH, 200)
	th.check("high hop against the wall: the next hop reverses", zw.turn_next)
	_until(zw, EnemyDllFcNomi.S_HOP_LOW, 30)
	_step(zw, 1)
	th.check("reversed hop (dir -1)", zw.dir == -1.0 and zw.vel.x < 0.0, "d %.0f v %s" % [zw.dir, zw.vel])

	# 4. lost: target in another room -> after 5 s (counted in crouch + hops) back to state 0
	var zl := _nomi(hit, Vector2(3250, 600), 1, p)
	p.position = Vector2(3250 + 50, 640)
	_step(zl, 8)
	_until(zl, EnemyDllFcNomi.S_CROUCH, 10)
	p.position = Vector2(200, 200)   # another room
	n = _until(zl, EnemyDllFcNomi.S_WAIT, 600)
	th.check("target in another room: back to state 0 after ~5 s", zl.state == EnemyDllFcNomi.S_WAIT and n * DT > 4.9 and n * DT < 7.0, "%.2f s" % (n * DT))

	# 5. hit wakes it from state 0
	zl._on_hit_alive()
	_step(zl, 1)
	th.check("hit in state 0: crouch", zl.state == EnemyDllFcNomi.S_CROUCH)

	# 6. rider (param 1) on a linked eagle: y + 26 once, follows the eagle point + (0, 26), faces its motion; drops when the target is below
	var eagle := Node2D.new()
	eagle.set_meta("set_name", "DLL_FCaltair")
	eagle.position = Vector2(3200, 500)
	root.add_child(eagle)
	eagles.append(eagle)
	p.position = Vector2(9000, 9000)
	var zr := _nomi(hit, Vector2(3200, 500), 1, p, 1)
	th.check("param 1: rider, state 4, no gravity", zr.rider and zr.state == EnemyDllFcNomi.S_RIDE and not zr.terrain.gravity_on)
	_step(zr, 2)
	th.check("rider: linked to the eagle, hangs 26 px below it", zr.eagle == eagle and zr.position.distance_to(eagle.position + Vector2(0, 26)) < 0.5, str(zr.position))
	eagle.position.x -= 30.0
	_step(zr, 1)
	th.check("rider follows the eagle and faces its motion (left)", absf(zr.position.x - eagle.position.x) < 0.5 and zr.dir == -1.0)
	p.position = Vector2(eagle.position.x + 30, 640)   # below within 256, |dx| < 64
	_step(zr, 1)
	th.check("target below (0 < dy < 256, |dx| < 64): drop (state 5)", zr.state == EnemyDllFcNomi.S_DROP, str(zr.state))
	n = _until(zr, EnemyDllFcNomi.S_CROUCH, 200)
	th.check("drop: gravity on, falls, lands -> crouch", zr.state == EnemyDllFcNomi.S_CROUCH and zr.terrain.gravity_on and absf(zr.position.y - 640.0) <= 1.0, "y %.1f n %d" % [zr.position.y, n])

	# 7. rider without an eagle: drops at once (probes clear)
	var zn := _nomi(hit, Vector2(3100, 450), 1, p, 1)
	_step(zn, 2)
	th.check("no eagle found: rider flag off, state 5 (drop)", not zn.rider and zn.state == EnemyDllFcNomi.S_DROP, str(zn.state))

	# 8. franc mode (param 16): HP 999999, no gravity, state 7 waiting for DLL_FCfranc (none here: stays)
	var zf := _nomi(hit, Vector2(3300, 600), -1, p, 16)
	_step(zf, 30)
	th.check("param 16: franc mode, HP 999999, state 7 still, anim 1", zf.franc_mode and zf.max_hp == 999999.0 and zf.state == EnemyDllFcNomi.S_FRANC and zf.spr.animation == "a001" and not zf.terrain.gravity_on)

	# 8b. franc states 8..12 (0x888933d0 / 0x888930b8 / 0x88892df0 / 0x88893a80, read 2026-11-15) against a stand-in franc block {dead, power}
	var fs := GDScript.new()
	fs.source_code = "extends Node2D
var removed := false
var hp := 10.0
func link_object() -> Dictionary:
	return {\"dead\": hp <= 0.0 or removed, \"power\": 40.0}
"
	fs.reload()
	var fr: Node2D = fs.new()
	fr.set_meta("set_name", "DLL_FCfranc")
	root.add_child(fr)
	eagles.append(fr)
	for hard_mode in [false, true]:
		var tp := Node2D.new()
		root.add_child(tp)
		tp.position = Vector2(9000, 9000)   # another room
		var zk := _nomi(hit, Vector2(3300, 616), -1, tp, 16, hard_mode)
		fr.position = zk.position + Vector2(0, 24)
		var tag := "Hard " if hard_mode else ""
		_step(zk, 3)
		th.check(tag + "linked: state 8, ATK = the franc power (vt+0x230)", zk.state == EnemyDllFcNomi.S_F_WAIT and zk.atk == 40.0, "%d %s" % [zk.state, zk.atk])
		_step(zk, 30)
		th.check(tag + "target in another room: waits in 8", zk.state == EnemyDllFcNomi.S_F_WAIT)
		tp.position = Vector2(3200, 630)
		_step(zk, 2)
		th.check(tag + "target in its room: hold (12) before the jump-off", zk.state == EnemyDllFcNomi.S_F_HOLD and zk.next_state == EnemyDllFcNomi.S_F_JUMP)
		var nh := _until(zk, EnemyDllFcNomi.S_F_JUMP)
		var want_hold := 60 if hard_mode else 90
		th.check(tag + "hold %.1f s (+0x4544)" % (want_hold / 60.0), absi(nh - want_hold) <= 2, str(nh))
		_step(zk, 1)
		th.check(tag + "jump-off: vx 120 x dir, gravity on, anim 2", zk.terrain.gravity_on and zk.spr.animation == "a002" and absf(zk.vel.x + 120.0) < 0.01, "v %s" % zk.vel)
		var shots_before := zk.shots.size()
		var k := 0
		while zk.state == EnemyDllFcNomi.S_F_JUMP and k < 300:
			_step(zk, 1)
			k += 1
		var per := 3 if hard_mode else 1
		th.check(tag + "landed -> state 9 / hold", zk.state == EnemyDllFcNomi.S_F_PICK or zk.state == EnemyDllFcNomi.S_F_HOLD, "state %d after %d" % [zk.state, k])
		th.check(tag + "fireballs every 0.7 s of the jump (%d per volley)" % per, zk.shots.size() - shots_before == per * int(k / 42.0) or zk.shots.size() - shots_before == per * (int(k / 42.0) + 1), "%d shots in %d frames" % [zk.shots.size() - shots_before, k])
		if not zk.shots.is_empty():
			var s0: DllShotFireball = zk.shots[0]
			th.check(tag + "fireball aimed at the target, 150 px/s, flags 0x4000010a", absf(s0.vel.length() - 150.0) < 0.5 and s0.vel.x < 0.0, "v %s" % s0.vel)
		zk.hp = zk.max_hp - 5.0
		var m := 0
		while zk.state != EnemyDllFcNomi.S_F_REFILL and m < 400:
			_step(zk, 1)
			m += 1
		th.check(tag + "damaged -> blink, next pick -> refill (11)", zk.state == EnemyDllFcNomi.S_F_REFILL and zk.hit_blink, "state %d" % zk.state)
		nh = _until(zk, EnemyDllFcNomi.S_F_PICK)
		th.check(tag + "refill after 2 s: HP max, blink off, state 9", zk.hp == zk.max_hp and not zk.hit_blink and absi(nh - 121) <= 3, str(nh))
		for sh in zk.shots:
			if is_instance_valid(sh):
				sh.queue_free()
		zk.queue_free()
		tp.queue_free()
	# 8c. death follows the franc's dead byte: HP 0 (franc not removed yet), and removal alone
	eagles.erase(fr)   # the earlier stand-in sits at the same point
	for by_removal in [false, true]:
		var fd: Node2D = fs.new()
		fd.set_meta("set_name", "DLL_FCfranc")
		root.add_child(fd)
		eagles.append(fd)
		var tq := Node2D.new()
		root.add_child(tq)
		tq.position = Vector2(9000, 9000)
		var zd := _nomi(hit, Vector2(3300, 616), -1, tq, 16)
		fd.position = zd.position + Vector2(0, 24)
		_step(zd, 3)
		th.check("death link: linked (state 8)", zd.state == EnemyDllFcNomi.S_F_WAIT, str(zd.state))
		if by_removal:
			fd.removed = true
		else:
			fd.hp = 0.0
		_step(zd, 2)
		th.check("franc %s: nomi dies at once" % ["removed" if by_removal else "HP 0 (not removed)"], zd.death_flag or zd.state == EnemyDllFcNomi.S_DYING or zd.removed, "state %d" % zd.state)
		eagles.erase(fd)
		fd.queue_free()
		zd.queue_free()
		tq.queue_free()
	eagles.erase(fr)
	fr.queue_free()

	# 9. death: flame on part 1 (offset (0, -8)), gravity / probes off, removed at the end; effects freed with the owner
	z._on_death()
	_step(z, 1)
	th.check("death: state 6, part 0 hidden, flame, probes off", z.state == EnemyDllFcNomi.S_DYING and not z.spr.visible and z.fx != null and not z.p_wall_l and not z.terrain.gravity_on)
	await create_timer(1.0).timeout
	_step(z, 1)
	th.check("death: done and removed after the flame", z.done and z.removed)
	var fx_ref := z.fx
	z.queue_free()
	await process_frame
	th.check("effects free themselves with the owner", not is_instance_valid(fx_ref))

	th.finish()
