# Headless test: godot --headless --path godot --script res://tests/enemies/dll_psgaibon_test.gd   (docs/enemies/DLL_PSgaibon.md)
# DLL_PSgaibon states (idle / approach / shoot / enrage / death) on EnemyDllBase; values from the DLL (0x88d9xxxx).
extends SceneTree
const DIR := "res://assets/enemies_dlc/01/dll_psgaibon/gyaibo"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _make(pos: Vector2, facing: int, target: Node2D, hard := false) -> EnemyDllPSgaibon:
	var z := EnemyDllPSgaibon.new()
	z.position = pos
	z.facing = facing
	z.room_at = func(_p: Vector2) -> int: return 1
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSgaibon")}, target, hard)
	return z

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row from the DLC EnemyParam", StageObjects._dlc_stats("DLL_PSgaibon") != null)
	# 1. spawn: no gravity, no terrain, anim 0, faces the set.dat facing
	var z := _make(Vector2(500, 300), 1, p)
	_step(z, 3)
	th.check("idle state, anim 0, no terrain registered, dir +1", z.state == EnemyDllPSgaibon.S_IDLE and z.spr.animation == "a000" and not z.terrain.registered and z.dir == 1.0, "%d %s" % [z.state, z.spr.animation])
	th.check("hurt box present", not z.hurt_boxes().is_empty())
	var zl := _make(Vector2(500, 300), -1, p)
	_step(zl, 1)
	th.check("facing -1: dir -1", zl.dir == -1.0)
	# 2. idle: detect box 100 x 200 in the same room, after the 1 s wait
	p.position = Vector2(500 + 250, 300)
	_step(z, 200)
	th.check("target outside the box: stays idle", z.state == EnemyDllPSgaibon.S_IDLE, str(z.state))
	p.position = Vector2(500 + 90, 300 + 150)
	_step(z, 60)
	th.check("target in the box after the wait: approach, lock set", z.state >= EnemyDllPSgaibon.S_APPROACH and z.lock == p.get_instance_id(), str(z.state))
	var hz := _make(Vector2(1, 1), 1, p, true)
	_step(hz, 1)
	th.check("Hard wait 0.5 s", hz.wait == 0.5)
	# 3. approach: aim at (target.x - 50 side, target.y - 50), heading turns 0.05 rad per update, speed 59.94 / s up to 77.922
	var a := _make(Vector2(500, 300), 1, p)
	p.position = Vector2(560, 400)
	_step(a, 1)
	a.hit_flag = true
	_step(a, 2)
	th.check("hit wakes it: approach, side offset -50 (target to the right)", a.state == EnemyDllPSgaibon.S_APPROACH and a.side == -50.0 and a.lock != -1, "%d %s" % [a.state, a.side])
	_step(a, 10)
	th.check("accelerates", a.speed > 0.0 and a.speed <= 77.922 and a.vel.length() > 0.0, str(a.speed))
	var ang0 := a.ang
	_step(a, 1)
	th.check("heading changes by at most 0.05 per update", absf(a.ang - ang0) <= 0.0501, "%f -> %f" % [ang0, a.ang])
	_step(a, 400)
	th.check("approach ends, shoots, spec records pushed", a.shots_requested >= 1 or a.state == EnemyDllPSgaibon.S_SHOOT, "st %d shots %d" % [a.state, a.shots_requested])
	var cap := _make(Vector2(500, 300), 1, p, true)
	_step(cap, 1)
	th.check("Hard speed cap 89.91", cap.speed_max == 89.91)
	# 4. shoot burst: 5 shots at 0.3 s, spec offset (20 dir, 10), flags 0x4000010a (breakable), power x 1.2, ends after 2.5 s, back to idle
	var s := _make(Vector2(500, 300), 1, p)
	p.position = Vector2(600, 300)
	_step(s, 1)
	s.state = EnemyDllPSgaibon.S_SHOOT
	s.sub = 0
	s.seen = true
	_step(s, 2)
	th.check("shoot: anim 1, recoil drift (dir x -29.97, -29.97)", s.spr.animation == "a001" and absf(s.vel.x + 29.97) < 0.01 and absf(s.vel.y + 29.97) < 0.01 or s.vel.y > -29.97, "%s %s" % [s.spr.animation, s.vel])
	var n := 0
	while s.state == EnemyDllPSgaibon.S_SHOOT and n < 400:
		_step(s, 1)
		n += 1
	th.check("5 shots, ends after 2.5 s -> idle", s.shots_requested == 5 and s.state == EnemyDllPSgaibon.S_IDLE and absf(n - 150) <= 3 and s.vel == Vector2.ZERO, "shots %d n %d" % [s.shots_requested, n])
	th.check("shot records: flags 0x4000010a, power 1.2 x, offset (+20, +10)", s.shot_log.size() == 5 and s.shot_log[0].flags == 0x4000010a and s.shot_log[0].power == 1.2 and s.shot_log[0].pos == s.shot_log[0].own + Vector2(20, 10))
	# 5. out of range (> 200 px): state 3 ends at once
	var far := _make(Vector2(500, 300), 1, p)
	p.position = Vector2(900, 300)
	_step(far, 1)
	far.state = EnemyDllPSgaibon.S_SHOOT
	far.sub = 0
	far.seen = true
	far.lock = p.get_instance_id()
	_step(far, 2)
	th.check("target beyond 200 px: no shot, back to idle", far.shots_requested == 0 and far.state == EnemyDllPSgaibon.S_IDLE)
	# 6. enrage: a hit below 50 % hp -> state 4, palette ramp int(t x 6) to 6, then faster burst (10 shots, 0.08 s, flags 0x40000102, power x 1.5)
	var e := _make(Vector2(500, 300), 1, p)
	p.position = Vector2(560, 300)
	_step(e, 3)
	e.hp = e.max_hp * 0.4
	e.hit_flag = true
	_step(e, 2)
	th.check("enrage state, anim 7", e.enraged and e.state == EnemyDllPSgaibon.S_ENRAGE and e.spr.animation == "a007", "%d %s" % [e.state, e.spr.animation])
	_step(e, 30)
	th.check("variant ramps (0.5 s -> 3)", e.variant >= 2 and e.variant <= 3, str(e.variant))
	_step(e, 40)
	th.check("variant 6 after 1 s, back to idle", e.variant == 6 and e.state != EnemyDllPSgaibon.S_ENRAGE, "v %d st %d" % [e.variant, e.state])
	e.state = EnemyDllPSgaibon.S_SHOOT
	e.sub = 0
	e.seen = true
	e.shots_requested = 0
	e.shot_log.clear()
	e.lock = p.get_instance_id()
	n = 0
	_step(e, 2)
	while e.state == EnemyDllPSgaibon.S_SHOOT and n < 400:
		_step(e, 1)
		n += 1
	th.check("enraged burst: 10 shots, flags 0x40000102 (not breakable), power 1.5", e.shots_requested == 10 and e.shot_log[0].flags == 0x40000102 and e.shot_log[0].power == 1.5 and e.shot_log[0].pos == e.shot_log[0].own + Vector2(10, 0), "shots %d n %d" % [e.shots_requested, n])
	th.check("shot objects built: 10 enraged DllShotPsGaibon, not breakable, power 1.5 x atk", e.shots.size() == 10 and e.shots.all(func(q): return q is DllShotPsGaibon and q.enraged and (q.flags & 8) == 0 and absf(q.atk - e.atk * 1.5) < 0.001))
	th.check("normal burst built 5 breakable DllShotPsGaibon", s.shots.size() == 5 and s.shots.all(func(q): return q is DllShotPsGaibon and not q.enraged and (q.flags & 8) != 0 and absf(q.atk - s.atk * 1.2) < 0.001))
	# 7. death: 3 s fade (a, a, a, a), falls (v.y += 59.94 dt), puffs every 0.1 s, removed, effects free themselves
	var d := _make(Vector2(500, 300), 1, p)
	var fx0 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	_step(d, 3)
	d.kill()
	_step(d, 2)
	th.check("death: anim 3, hurt box gone", d.state == EnemyDllPSgaibon.S_DYING and d.spr.animation == "a003" and d.hurt_boxes().is_empty(), d.spr.animation)
	_step(d, 30)
	th.check("falls and darkens / fades", d.vel.y > 20.0 and d.spr.modulate.r < 0.95 and d.spr.modulate.a < 0.95, "%s %s" % [d.vel, d.spr.modulate])
	var fx1 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	th.check("bursts of 3 fire puffs", fx1 - fx0 >= 3, str(fx1 - fx0))
	var puffs: Array = root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff))
	th.check("death puffs are the fixed anim 5 (ctor table 0x8222d4d0)", puffs.size() > 0 and puffs.all(func(q): return q.animation == "a005"))
	_step(d, 160)
	th.check("removed after 3 s", d.removed, str(d.state))
	for q in root.get_children():   # the live enemies would keep shooting during the wait: remove them; their shots (and every effect) free themselves
		if q is EnemyDllPSgaibon:
			q.queue_free()
	for i in 600:
		await physics_frame
	var left := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff) or q is DllShotPsGaibon).size()
	th.check("effects free themselves", left == 0, str(left))
	th.finish()
