# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/weapon_firearm_test.gd
# Soma's firearm rows (docs/attacks/weapon-type/firearm.md FA-1..FA-4): timed push (guns 0.01668 s, RPG 0.2836 s, once per swing, nothing when cancelled), invisible bullet
# (900 px/s, box 18 x 2, swept 8 px wall test, 2 s), shell casing (gravity 600, bounce x -0.6, fade 0.8 s), rocket (400 -> 500 px/s, box 12 x 6), five bursts (30 x 30 for 0.3 s).
extends SceneTree
var th := TestHarness.new(self)


class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	GameInput.setup()
	_guns(0x42)
	_guns(0x46)
	_rpg()
	await _classes()
	th.finish()

func _mk(row: int, foes: Array = []) -> Array:
	var world := Node2D.new()
	root.add_child(world)
	var pl := TestPlayerStub.new()
	pl.position = Vector2(100, 200)
	world.add_child(pl)
	for f in foes:
		world.add_child(f)
	var a := SomaAttack.new()
	pl.add_child(a)
	a.setup(pl, "", {"o1c": 8, "o1e": 8, "o24": 0}, 5.0, foes)
	a.set_weapon(ItemDef.of(51 + row))
	return [world, pl, a]

func _frames(a: SomaAttack, n: int) -> void:
	for i in n:
		a._physics_process(1.0 / 60.0)

func _count(world: Node, cls) -> int:
	var n := 0
	for c in world.get_children():
		if is_instance_valid(c) and not c.is_queued_for_deletion() and is_instance_of(c, cls):
			n += 1
	return n

func _guns(row: int) -> void:
	var nm := "gun " + str(row)
	for stance in ["stand", "crouch", "air"]:
		var r := _mk(row)
		var world: Node2D = r[0]
		var pl: TestPlayerStub = r[1]
		var a: SomaAttack = r[2]
		if stance == "crouch":
			pl.crouching = true
		if stance == "air":
			pl.on_ground = false
		th.check(nm + " " + stance + " swing accepted", a.request() and a.attacking and not a.no_swing)
		th.check(nm + " " + stance + " nothing at the start", _count(world, WeaponGunShot) == 0)
		_frames(a, 1)
		th.check(nm + " " + stance + " no push before 0.01668 s", _count(world, WeaponGunShot) == 0)
		_frames(a, 1)
		th.check(nm + " " + stance + " pushed at the second update", _count(world, WeaponGunShot) == 1 and _count(world, WeaponShellCase) == 1, "%d %d tick %s pend %s" % [_count(world, WeaponGunShot), _count(world, WeaponShellCase), a.tick, a._shot_pending])
		_frames(a, 10)
		th.check(nm + " " + stance + " once per swing", _count(world, WeaponGunShot) <= 1 and WeaponFirearm.live(a).size() == 1)
	# bullet details
	var o := WeaponGunShot.new()
	o.setup(1, Vector2(100, 180), false)
	root.add_child(o)
	th.check(nm + " start point (dir x 18, -17)", o.position.is_equal_approx(Vector2(118, 163)), str(o.position))
	var l := WeaponGunShot.new()
	l.setup(-1, Vector2(100, 180), true)
	th.check(nm + " low start (-18, -10), facing left", l.position.is_equal_approx(Vector2(82, 170)), str(l.position))
	th.check(nm + " box 18 x 2", o.hit_rects()[0].is_equal_approx(Rect2(109, 162, 18, 2)), str(o.hit_rects()))
	o.step(1.0 / 60.0)
	th.check(nm + " 900 px/s", absf(o.position.x - 133.0) < 0.001, str(o.position))
	var wall := 400.0
	o.is_solid = func(p: Vector2) -> bool: return p.x >= wall
	var n := 0
	while not o.dead and n < 200:
		o.step(1.0 / 60.0)
		n += 1
	th.check(nm + " wall ends the bullet", o.dead and o.position.x < wall + 40.0 and o.position.x > 300.0, str(o.position))
	o.queue_free()
	var cap := WeaponGunShot.new()
	cap.setup(1, Vector2(0, 0), false)
	root.add_child(cap)
	var t := 0
	while not cap.dead and t < 400:
		cap.step(1.0 / 60.0)
		t += 1
	th.check(nm + " 2 s cap", cap.dead and t >= 120 and t <= 123, str(t))
	# contact stops it (enemy), box off after
	var foe := Dummy.new()
	foe.position = Vector2(220, 200)
	var r2 := _mk(row, [foe])
	var a2: SomaAttack = r2[2]
	a2.rehit_time = 0.25
	a2.request()
	for i in 30:
		a2._physics_process(1.0 / 60.0)
		for s2 in WeaponFirearm.live(a2):
			if is_instance_valid(s2):
				s2.step(1.0 / 60.0)
	th.check(nm + " hit the enemy once with the weapon ATK", foe.got.size() == 1, str(foe.got))
	th.check(nm + " bullet gone after the first contact", WeaponFirearm.live(a2).is_empty())

func _rpg() -> void:
	var r := _mk(0x44)
	var world: Node2D = r[0]
	var a: SomaAttack = r[2]
	th.check("RPG swing accepted", a.request() and a.attacking)
	_frames(a, 17)
	th.check("RPG no push before 0.2836 s (17 updates)", WeaponFirearm.live(a).is_empty())
	_frames(a, 1)
	th.check("RPG pushed at 0.2836 s", WeaponFirearm.live(a).size() == 1 and _count(world, WeaponRocket) == 1)
	_frames(a, 5)
	th.check("RPG once per swing", _count(world, WeaponRocket) == 1)
	# cancelled swing: nothing
	var r0 := _mk(0x44)
	var a0: SomaAttack = r0[2]
	a0.request()
	_frames(a0, 5)
	a0._end()
	_frames(a0, 40)
	th.check("RPG cancelled before 0.2836 s fires nothing", _count(r0[0], WeaponRocket) == 0)
	# rocket flight
	var rk := WeaponRocket.new()
	rk.setup(1, Vector2(100, 180), false)
	root.add_child(rk)
	th.check("rocket start (dir x 30, -16)", rk.position.is_equal_approx(Vector2(130, 164)), str(rk.position))
	th.check("rocket box 12 x 6", rk.hit_rects()[0].is_equal_approx(Rect2(124, 161, 12, 6)))
	rk.step(0.5)
	th.check("accel 400 px/s^2", absf(rk.vx - 200.0) < 0.001, str(rk.vx))
	rk.step(1.0)
	th.check("speed capped at 500", absf(rk.vx - 500.0) < 0.001, str(rk.vx))
	var rl := WeaponRocket.new()
	rl.setup(-1, Vector2(100, 180), true)
	th.check("rocket low start facing left (-30, -9)", rl.position.is_equal_approx(Vector2(70, 171)), str(rl.position))
	# end -> five bursts
	var reg: Array = []
	rk.spawner = func(o: Node2D) -> void: reg.append(o)
	rk.struck()
	th.check("contact: box off, explosion pending", rk.hit_rects().is_empty() and rk.state == 1)
	rk.step(1.0 / 60.0)
	th.check("explosion builds five bursts, rocket removed", reg.size() == 5 and rk.dead)
	var main: WeaponRocketBurst = reg[0]
	th.check("main burst delay 0 at the rocket point", main.delay == 0.0 and main.position.is_equal_approx(rk.position))
	var ok := true
	for i in range(1, 5):
		var b: WeaponRocketBurst = reg[i]
		ok = ok and b.delay >= 0.0 and b.delay <= 0.3 and absf(b.position.x - rk.position.x) <= 16.0 and absf(b.position.y - rk.position.y) <= 16.0
	th.check("four more within +-16 px and 0..0.3 s", ok)
	main.step(1.0 / 60.0)
	th.check("burst box 30 x 30 while state 1", main.hit_rects().size() == 1 and main.hit_rects()[0].size == Vector2(30, 30))
	for i in 18:
		main.step(1.0 / 60.0)
	th.check("box ends at 0.3 s", main.hit_rects().is_empty())
	for i in 10:
		main.step(1.0 / 60.0)
	th.check("burst removed after 0.45 s", main.dead)
	# 60 s cap
	var cap := WeaponRocket.new()
	root.add_child(cap)
	cap.is_solid = Callable()
	var t := 0.0
	while not cap.dead and t < 70.0:
		cap.step(0.25)
		t += 0.25
	th.check("60 s cap removes the rocket", cap.dead and t >= 60.0 and t <= 61.0, str(t))

func _classes() -> void:
	# SO-P8-1 puffs: back-blast scale 0.7 -> 1.0, grey tint, alpha 0xdd; default smoke keeps rgb 1
	var cont := Node2D.new()
	root.add_child(cont)
	var rk0 := WeaponRocket.new()
	rk0.setup(1, Vector2(100, 100), false)
	cont.add_child(rk0)
	rk0.set_physics_process(false)
	await process_frame
	var puffs: Array = []
	for c in cont.get_children():
		if c is FxSprite and c.position.x < 100.0:   # back-blast only (the trail spawns behind the rocket, ahead of the cast)
			puffs.append(c)
	th.check("rocket back-blast: 5 puffs", puffs.size() == 5, str(puffs.size()) + " " + str(puffs.map(func(p): return p.position)))
	if puffs.size() > 0:
		var p0: FxSprite = puffs[0]
		th.check("back-blast start scale 0.7", absf((p0.scale.x - p0.grow * p0._age) - 0.7) < 0.001, str(p0.scale))
		th.check("back-blast grey tint 0.502 + alpha 0xdd", absf(p0.modulate.r - 0.502) < 0.002 and absf(p0.alpha - 221.0 / 255.0) < 0.002, str(p0.modulate))
		p0._age = 0.0
		p0.scale = Vector2.ONE * 0.7
		for i in 90:
			p0._physics_process(1.0 / 60.0)
		th.check("back-blast reaches 1.0 at 1.5 s", absf(p0.scale.x - 1.0) < 0.02, str(p0.scale))
	rk0.step(0.06)
	var trail: FxSprite = null
	for c in cont.get_children():
		if c is FxSprite and not puffs.has(c):
			trail = c
	th.check("trail puff grey tint", trail != null and absf(trail.modulate.r - 0.502) < 0.002 and absf(trail.modulate.a - 221.0 / 255.0) < 0.002)
	var bu := WeaponRocketBurst.new()
	bu.setup(1, Vector2(100, 100), 0.0)
	cont.add_child(bu)
	bu.step(0.0)
	await process_frame
	var bp: FxSprite = null
	for c in cont.get_children():
		if c is FxSprite and not puffs.has(c) and c != trail:
			bp = c
	th.check("burst puff grey tint", bp != null and absf(bp.modulate.r - 0.502) < 0.002, str(bp.modulate if bp else null))
	var dflt := FxSprite.smoke(root, Vector2.ZERO, 1.0, 1.0, 1.0, 0.0)
	th.check("smoke without rgb keeps modulate.r = 1", dflt != null and dflt.modulate.r == 1.0)
	# SO-P8-2 casing spin in radians, bounce keeps vx
	var s1 := WeaponShellCase.new()
	s1.setup(1, Vector2(100, 100))
	root.add_child(s1)
	s1.step(1.0 / 60.0)
	th.check("casing dir +1 spin 3.8496", absf(fposmod(s1.rotation, TAU) - fposmod(-15.0, TAU)) < 0.001 and absf(fposmod(s1.rotation, TAU) - 3.8496) < 0.001, str(s1.rotation))
	var s2 := WeaponShellCase.new()
	s2.setup(-1, Vector2(100, 100))
	root.add_child(s2)
	s2.step(1.0 / 60.0)
	th.check("casing dir -1 spin 2.4336", absf(fposmod(s2.rotation, TAU) - 2.4336) < 0.001, str(s2.rotation))
	var s3 := WeaponShellCase.new()
	s3.setup(1, Vector2(100, 100))
	root.add_child(s3)
	s3.vel = Vector2(-30.0, 200.0)
	s3.is_solid = func(_p: Vector2) -> bool: return true
	s3.step(1.0 / 60.0)
	th.check("casing bounce keeps vx, vy x -0.6", s3.vel.x == -30.0 and s3.vel.y < 0.0 and absf(s3.vel.y - (-0.6 * (200.0 + 600.0 / 60.0))) < 0.01, str(s3.vel))
	var sc := WeaponShellCase.new()
	sc.setup(1, Vector2(100, 100))
	root.add_child(sc)
	th.check("shell flies back and up", sc.vel.x <= -27.0 and sc.vel.x >= -37.0 and sc.vel.y <= -104.0 and sc.vel.y >= -152.0, str(sc.vel))
	sc.is_solid = func(p: Vector2) -> bool: return p.y >= 140.0
	sc.step(1.0 / 60.0)
	th.check("shell gravity 600 (vy +10 per frame)", sc.vel.y > -142.1 and sc.vel.y < -93.9)
	var t := 0
	while sc.bounces == 0 and t < 300:
		sc.step(1.0 / 60.0)
		t += 1
	th.check("floor contact: one bounce with vy x -0.6 and the fade starts", sc.bounces == 1 and sc.fading and sc.vel.y < 0.0)
	var f := 0
	while not sc.dead and f < 200:
		sc.step(1.0 / 60.0)
		f += 1
	th.check("fade 0.8 s then removed", sc.dead and f >= 46 and f <= 50, str(f))
	var sc2 := WeaponShellCase.new()
	sc2.setup(-1, Vector2(100, 100))
	root.add_child(sc2)
	var ft := 0.0
	while not sc2.dead and ft < 12.0:
		sc2.step(0.1)
		ft += 0.1
	th.check("no floor: removed after 10 s", sc2.dead and ft >= 10.0 and ft <= 10.3, str(ft))
	# shots outlive nothing: everything frees itself without an owner
	var rk := WeaponRocket.new()
	root.add_child(rk)
	rk.struck()
	rk.step(0.1)
	await process_frame
	for i in 100:
		for c in root.get_children():
			if c is WeaponRocketBurst:
				c.step(0.1)
	await process_frame
	var left := 0
	for c in root.get_children():
		if c is WeaponRocketBurst and not c.is_queued_for_deletion():
			left += 1
	th.check("all five bursts freed with the owner gone", left == 0, str(left))
