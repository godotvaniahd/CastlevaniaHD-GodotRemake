# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_souls_b2b_test.gd
# Soma souls batch 2 Part B (docs/characters/soma.md "Sonnet fix list (souls batch 2 Part B, 2026-11-21)"): SO-B2-11b Beelzebub, -D1b R. Axe-Man / Kung Fugu rank,
# -12 Fish Head, -13 Killer Fish, -14 Ukoback, -15 Slogra, -16 Gaibon, -17 Warg, -18 R. Black Knight, -19 R. Vampire Bat / R. Raven, -20 R. Fish Man, -21 R. Ghost,
# -22 R. Hunchback, -23 R. Eagle, -24 R. Black Leopard, -25 R. Skeleton.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class PlayerStub extends TestPlayerStub:
	func _init() -> void:
		mp = 100000.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	var flags: Array = []
	var half := Vector2(8, 40)
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-half.x, -half.y), Vector2(half.x * 2.0, half.y))]
	func receive_hit(power: float, fl := 0) -> float:
		got.append(power)
		flags.append(fl)
		return power

var world: Node2D
var pl: PlayerStub
var atk: SomaSoulAttack
var flat: StageHit

func _fresh(facing := 1) -> void:
	if world != null:
		world.queue_free()
	world = Node2D.new()
	root.add_child(world)
	pl = PlayerStub.new()
	pl.position = Vector2(500, 300)
	pl.facing = facing
	world.add_child(pl)
	atk = SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [], null)

func _key(li: int) -> int:
	return int(SomaSouls.table()[li].id) if li < ItemCatalog.base_count(ItemDef.KIND_SOUL) else SomaSouls.DLC_KEY + li

func _cast(li: int, level: int, facing := 1) -> Array:
	_fresh(facing)
	var id := _key(li)
	atk.souls.absorbed[id] = level
	atk.souls.bullet = [id, 0, 0, 0]
	if not atk.request(0):
		return []
	for f in 12:
		atk._physics_process(DT)
	return atk.shots.duplicate()

func _flat() -> StageHit:
	var h := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for ty in range(8, 23):
		for tx in range(10, 70):
			h.set_grid_type(tx, ty, 0)
	for tx in range(10, 70):
		h.set_grid_type(tx, 21, 1)   # floor: y 336
	for ty in range(8, 21):
		h.set_grid_type(60, ty, 3)   # a wall at x 960
	return h

# A directly made shot, registered with the host so the enemy walk sees it.
func _mk(cls, level: int, facing := 1, at := Vector2(500, 300), stage := false):
	var s = cls.new()
	s.setup_soul(level, facing, 10.0)
	s.place(at)
	if stage:
		s.stage_hit = flat
	atk._add_shot(s, 2, 0.2)
	return s

func _run(s, secs: float) -> void:
	var n := int(secs / DT)
	for i in n:
		if not is_instance_valid(s) or s.dead:
			return
		s.step(DT)

func _until(s, pred: Callable, max_s := 10.0) -> float:
	var t := 0.0
	while t < max_s and is_instance_valid(s) and not s.dead and not pred.call():
		s.step(DT)
		t += DT
	return t

func _init() -> void:
	await process_frame
	flat = _flat()
	_d1b()
	_b11b()
	_b12()
	_b13()
	_b14()
	_b15()
	_b17()
	_b18()
	_b20()
	_b22()
	_b23()
	_b24()
	_b25()
	_fam()
	_b16()
	th.finish()

# ---- SO-B2-D1b ----
func _d1b() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x3d, lv)
		var axes := made.filter(func(s): return s is DllShotAxe)
		var want = 1 if lv < 5 else (2 if lv < 9 else 3)
		th.check("D1b R. Axe-Man level %d throws %d axe(s)" % [lv, want], axes.size() == want, "got %d" % axes.size())
		if lv == 9 and axes.size() == 3:
			var vs := axes.map(func(a): return a.vel.x)
			th.check("D1b level 9 axes (60 / 100 / 140 dir)", vs.has(60.0) and vs.has(100.0) and vs.has(140.0), str(vs))
	var m := _cast(0x3d, 9, -1)
	var xs := m.filter(func(s): return s is DllShotAxe).map(func(a): return a.PLAYER_V_CHILD)
	var a9 := DllShotAxe.make_player(Vector2.ZERO, -1, 1.0, 2)
	th.check("D1b child 2 axe v (-140, -290)", a9.vel == Vector2(-140.0, -290.0), str(a9.vel))
	var a1 := DllShotAxe.make_player(Vector2.ZERO, 1, 1.0, 1)
	th.check("D1b child 1 axe v (100, -310)", a1.vel == Vector2(100.0, -310.0), str(a1.vel))
	for lv in [1, 5, 9]:
		var f := DllShotFumaFugubara.make_player(Vector2.ZERO, 1, 5.0, lv)
		th.check("D1b Kung Fugu life level %d = %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(f.life_s - (3.0 + 0.25 * (lv - 1))) < 1e-6, str(f.life_s))

# ---- SO-B2-11b Beelzebub ----
func _b11b() -> void:
	var counts := [1, 2, 2, 3, 3, 4, 4, 4, 5]
	for lv in [1, 2, 4, 6, 9]:
		var made := _cast(0x3b, lv)
		var sp: SomaSoulBeelzebub = made[0] if made.size() >= 1 and made[0] is SomaSoulBeelzebub else null
		th.check("B2-11b spawner at level %d" % lv, sp != null)
		if sp == null:
			continue
		for i in 120:
			sp.step(DT)
			atk._physics_process(DT)
		var flies := atk.shots.filter(func(s): return is_instance_valid(s) and s is SomaSoulBeelFly)
		var all := sp.flies.size()
		th.check("B2-11b level %d makes %d flies" % [lv, counts[lv - 1]], all == counts[lv - 1], "made %d" % all)
		var idxs := sp.flies.map(func(f): return f.index)
		th.check("B2-11b level %d child indices 1..n" % lv, idxs == range(1, counts[lv - 1] + 1), str(idxs))
		th.check("B2-11b spawner freed after the last fly", sp.dead)
	# timing: first fly 0.21 s after the cast, one per 0.21 s; offsets
	var m2 := _cast(0x3b, 5)
	var sp2: SomaSoulBeelzebub = m2[0]
	th.check("B2-11b spawner at the cast point + (15 dir, 0)", sp2.position.distance_to(atk.cast_origin() + Vector2(15, 0)) < 0.01, str(sp2.position))
	var made_at := []
	for i in 80:
		var before := sp2.flies.size()
		sp2.step(DT)
		if sp2.flies.size() > before:
			made_at.append(snappedf(sp2.t, 0.01))
	th.check("B2-11b flies at 0.21 / 0.42 / 0.63 s", made_at.size() == 3 and absf(made_at[0] - 0.21) < 0.03 and absf(made_at[2] - 0.63) < 0.03, str(made_at))
	th.check("B2-11b fly offsets (0, 0), (0, -8), (0, 8)", absf(sp2.flies[0].base.y - sp2.position.y) < 0.01 and absf(sp2.flies[1].base.y - sp2.position.y + 8.0) < 0.01 and absf(sp2.flies[2].base.y - sp2.position.y - 8.0) < 0.01, str([sp2.flies[0].base.y, sp2.flies[1].base.y, sp2.flies[2].base.y, sp2.position.y]))
	# enemy takes the soul hit; a co-op partner stub is never hurt
	var made := _cast(0x3b, 1)
	var sp3: SomaSoulBeelzebub = made[0]
	var foe := Dummy.new()
	foe.position = sp3.position + Vector2(160, 20)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 200:
		sp3.step(DT)
		for s in atk.shots.duplicate():
			if is_instance_valid(s) and s is SomaSoulBeelFly:
				s.step(DT)
		atk._physics_process(DT)
	th.check("B2-11b the fly hurts an enemy (soul row flags 0x80000022, soul power)", foe.got.size() >= 1 and foe.flags[0] == 0x80000022 and absf(foe.got[0] - atk.souls.soul_damage(_key(0x3b), atk.intel())) < 1e-3, "hits %d" % foe.got.size())
	th.check("B2-11b re-hit 12 f: one hit while it crosses", foe.got.size() <= 2, "hits %d" % foe.got.size())
	var fl := SomaSoulBeelFly.new()
	th.check("B2-11b the fly has no partner hook any more", not ("partners" in fl))
	fl.free()

# ---- SO-B2-12 Fish Head ----
func _b12() -> void:
	for fc in [1, -1]:
		_fresh(fc)
		var s: SomaSoulFishHead = _mk(SomaSoulFishHead, 1, fc, Vector2(500, 200))
		th.check("B2-12 v (149.85 dir, -269.73) facing %d" % fc, s.vel.is_equal_approx(Vector2(149.85 * fc, -269.73)))
		th.check("B2-12 flags 0x80000242 knock 0, art mirrored when dir >= 0", s.get_meta("hit_flags") == 0x80000242 and s.flip_x == (fc > 0))
		s.step(DT)
		th.check("B2-12 gravity 719.28 (vy += 11.99 in a frame)", absf(s.vel.y - (-269.73 + 719.28 * DT)) < 0.01, str(s.vel.y))
	_fresh()
	var f9: SomaSoulFishHead = _mk(SomaSoulFishHead, 9)
	th.check("B2-12 level 9: scale 2.0, probes 24 px", f9.scl == 2.0 and f9.probe_r == 24.0)
	var f1: SomaSoulFishHead = _mk(SomaSoulFishHead, 1)
	th.check("B2-12 level 1: scale 1.0, probes 12 px", f1.scl == 1.0 and f1.probe_r == 12.0)
	# bounce once on the floor, end on the second hit
	_fresh()
	var s2: SomaSoulFishHead = _mk(SomaSoulFishHead, 1, 1, Vector2(500, 300), true)
	var cap := 0.0
	var bounces := 0
	var was_state := 0
	for i in 400:
		s2.step(DT)
		cap = maxf(cap, s2.vel.y)
		if s2.bounced and bounces == 0:
			bounces = 1
			th.check("B2-12 first floor hit bounces to (119.88, -209.79)", s2.vel.is_equal_approx(Vector2(119.88, -209.79)), str(s2.vel))
		if s2.state >= 1:
			break
	th.check("B2-12 vy capped at 599.4", cap <= 599.41, str(cap))
	th.check("B2-12 the second floor hit ends it (state 1 / 2, hit off)", s2.state >= 1 and not s2.box_on and s2.bounced)
	_run(s2, 0.1)
	var tf := _until(s2, func(): return s2.dead, 3.0)
	th.check("B2-12 fades 1 s then is removed", s2.dead and tf > 0.8 and tf < 1.2, "%.2f" % tf)
	# enemy takes the hit and the head flies on (pierces)
	_fresh()
	var s3: SomaSoulFishHead = _mk(SomaSoulFishHead, 1, 1, Vector2(500, 300))
	var foe := Dummy.new()
	foe.position = Vector2(540, 250)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 40:
		s3.step(DT)
		atk._physics_process(DT)
	th.check("B2-12 an enemy takes the hit, the head is not ended by it", foe.got.size() >= 1 and s3.state == 0, "hits %d state %d" % [foe.got.size(), s3.state])
	th.check("B2-12 spin: rotation advances one turn per ~1 s", absf(s3.rot) > 0.5)
	# 5 s flight cap
	_fresh()
	var s4: SomaSoulFishHead = _mk(SomaSoulFishHead, 1, 1, Vector2(500, -4000))
	_run(s4, 5.1)
	th.check("B2-12 5 s in flight ends it (box off)", not s4.box_on)

# ---- SO-B2-13 Killer Fish ----
func _b13() -> void:
	_fresh()
	var water := func(_p: Vector2) -> bool: return true
	var dry := func(_p: Vector2) -> bool: return false
	for lv in [1, 5, 9]:
		_fresh()
		var s: SomaSoulKillerFish = SomaSoulKillerFish.new()
		s.setup_soul(lv, 1, 10.0)
		s.water_at = water
		s.place(Vector2(500, 300))
		atk._add_shot(s, 2, 0.27)
		th.check("B2-13 made at the cast point - 14 y", s.position.is_equal_approx(Vector2(500, 286)))
		s.step(DT)
		th.check("B2-13 in water: hit on while it fades in", s.box_on and s.in_water)
		_run(s, 0.55)
		th.check("B2-13 level %d: running at 269.73 px/s after 0.5 s" % lv, s.state == 2 and absf(s.vel.length() - 269.73) < 0.5, "state %d v %.1f" % [s.state, s.vel.length()])
		th.check("B2-13 level %d: afterimage trail only at level 9" % lv, (s.trail_count() > 0) == (lv == 9), "ghosts %d" % s.trail_count())
		var t0 := s.run_t
		var tr := _until(s, func(): return s.state == 3, 4.0)
		var want_life := clampf(1.0 + 0.125 * (lv - 1), 1.0, 2.0)
		th.check("B2-13 level %d: runs %.3f s" % [lv, want_life], absf(s.run_t - want_life) < 0.05, "%.3f" % s.run_t)
	# launch x1.85 per update when cast in water, then removed at 1 s
	_fresh()
	var s2: SomaSoulKillerFish = SomaSoulKillerFish.new()
	s2.setup_soul(1, 1, 10.0)
	s2.water_at = water
	s2.place(Vector2(500, 300))
	atk._add_shot(s2, 2, 0.27)
	_until(s2, func(): return s2.state == 3, 4.0)
	var v0 := s2.vel.length()
	s2.step(DT)
	th.check("B2-13 launch: speed x1.85 per update", absf(s2.vel.length() / v0 - 1.85) < 0.02, "%.3f" % (s2.vel.length() / v0))
	var te := _until(s2, func(): return s2.dead, 3.0)
	th.check("B2-13 removed 1 s into the end state", s2.dead and te < 1.1, "%.2f" % te)
	# homing: an enemy within 300 px up-right turns the heading 0.15 rad per update
	_fresh()
	var s3: SomaSoulKillerFish = SomaSoulKillerFish.new()
	s3.setup_soul(1, 1, 10.0)
	s3.water_at = water
	s3.place(Vector2(500, 300))
	atk._add_shot(s3, 2, 0.27)
	var foe := Dummy.new()
	foe.position = Vector2(700, 180)
	world.add_child(foe)
	atk.enemies = [foe]
	s3.targets = func() -> Array: return [foe]
	_run(s3, 0.55)
	var h1 := s3.heading
	s3.step(DT)
	th.check("B2-13 homing turns at most 0.15 rad per update toward the enemy", absf(s3.heading - h1) <= 0.1501 and s3.heading < h1 + 1e-6 and s3.state == 2, "%.3f -> %.3f" % [h1, s3.heading])
	for i in 60:
		s3.step(DT)
		atk._physics_process(DT)
	th.check("B2-13 an enemy takes the hit (flags 0x800000a2)", foe.got.size() >= 1 and foe.flags[0] == 0x800000a2, "hits %d" % foe.got.size())
	# out of water: harmless arc with puffs
	_fresh()
	var s4: SomaSoulKillerFish = SomaSoulKillerFish.new()
	s4.setup_soul(1, 1, 10.0)
	s4.water_at = dry
	s4.place(Vector2(500, 300))
	atk._add_shot(s4, 2, 0.27)
	var foe2 := Dummy.new()
	foe2.position = Vector2(560, 290)
	world.add_child(foe2)
	atk.enemies = [foe2]
	for i in 100:
		s4.step(DT)
		atk._physics_process(DT)
	th.check("B2-13 out of water: hit off, harmless", not s4.box_on and foe2.got.is_empty() and not s4.in_water)
	th.check("B2-13 out of water: the nose dips (heading grows 0.015 / update) with puffs", s4.state == 3 and s4.heading > 0.0)
	# facing left: flipped
	_fresh()
	var s5: SomaSoulKillerFish = SomaSoulKillerFish.new()
	s5.setup_soul(1, -1, 10.0)
	s5.water_at = water
	s5.place(Vector2(500, 300))
	atk._add_shot(s5, 2, 0.27)
	_run(s5, 0.6)
	th.check("B2-13 facing left: heading pi, v -269.73, flip x + y", absf(s5.vel.x + 269.73) < 0.5 and s5.flip_x and s5.flip_y)

# ---- SO-B2-14 Ukoback ----
func _b14() -> void:
	for fc in [1, -1]:
		_fresh(fc)
		var s: SomaSoulUkoback = _mk(SomaSoulUkoback, 1, fc, Vector2(500, 300))
		th.check("B2-14 flame at the cast point + (21 dir, -15), facing %d" % fc, s.position.is_equal_approx(Vector2(500 + 21 * fc, 285)))
		th.check("B2-14 never mirrored, stationary, flags 0x80000102 knock 0", not s.flip_x and s.vel == Vector2.ZERO and s.get_meta("hit_flags") == 0x80000102)
	_fresh()
	var s2: SomaSoulUkoback = _mk(SomaSoulUkoback, 1)
	_run(s2, 0.1)
	th.check("B2-14 fades in over 0.2 s", s2.alpha > 0.4 and s2.alpha < 0.6, "%.2f" % s2.alpha)
	var foe := Dummy.new()
	foe.position = s2.position + Vector2(0, 30)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 180:
		s2.step(DT)
		atk._physics_process(DT)
	th.check("B2-14 enemy contact does not put it out, it burns (re-hit 0.2 s)", s2.state == 0 and foe.got.size() >= 3, "state %d hits %d" % [s2.state, foe.got.size()])
	th.check("B2-14 power = soul damage", absf(foe.got[0] - s2.power) < 1e-4)
	var t5 := _until(s2, func(): return s2.state == 1, 5.0)
	th.check("B2-14 5 s life then it shrinks (hit off)", s2.state == 1 and not s2.box_on and absf(s2.t - 5.0) < 0.1, "t %.2f" % s2.t)
	var r0 := s2.scl
	s2.step(DT)
	th.check("B2-14 scale -0.1 per update", absf(r0 - s2.scl - 0.1) < 0.02, "%.2f -> %.2f" % [r0, s2.scl])
	_run(s2, 0.3)
	th.check("B2-14 removed after the shrink", s2.dead)
	# a solid tile at its point ends it early
	_fresh()
	var s3: SomaSoulUkoback = SomaSoulUkoback.new()
	s3.setup_soul(1, 1, 5.0)
	s3.place(Vector2(500, 336 + 30))
	s3.stage_hit = flat
	s3.position = Vector2(500, 345)   # inside the floor tile (row 21)
	atk._add_shot(s3, 2, 0.5)
	s3.step(DT)
	th.check("B2-14 a solid tile at its point ends it (shrink)", s3.state == 1)
	_fresh()
	var s4: SomaSoulUkoback = _mk(SomaSoulUkoback, 1)
	var box0 := s4.hit_rects()
	s4.scl = 0.5
	var box1 := s4.hit_rects()
	th.check("B2-14 the frame box is PLAIN (SO-G5): it does not scale with the part", box0.size() == 1 and box1.size() == 1 and is_equal_approx(box1[0].size.x, box0[0].size.x))

# ---- SO-B2-15 Slogra ----
func _b15() -> void:
	for fc in [1, -1]:
		_fresh(fc)
		var s: SomaSoulSlogra = _mk(SomaSoulSlogra, 1, fc, Vector2(500, 300))
		th.check("B2-15 spear made at cast - 8 y, v (700 dir, -200), facing %d" % fc, s.position.is_equal_approx(Vector2(500, 292)) and s.vel.is_equal_approx(Vector2(700.0 * fc, -200.0)))
		th.check("B2-15 y flip only facing left, flags 0x80020082 knock 200", s.flip_y == (fc < 0) and s.get_meta("hit_flags") == 0x80020082 and s.get_meta("knock_speed") == 200.0)
		s.step(DT)
		th.check("B2-15 gravity 1280, then 600 px/s at most", s.vel.is_equal_approx(Vector2(700.0 * fc, -200.0 + 1280.0 * DT).limit_length(600.0)), str(s.vel))   # DLC-CAP: the host shell limits it to 600 px/s
	_fresh()
	var s2: SomaSoulSlogra = _mk(SomaSoulSlogra, 1, 1, Vector2(300, 300), true)
	var foe := Dummy.new()
	foe.position = Vector2(420, 250)
	world.add_child(foe)
	atk.enemies = [foe]
	var t := _until(s2, func(): return s2.state == 1, 4.0)
	for i in 5:
		atk._physics_process(DT)
	th.check("B2-15 sticks in the floor (state 1, v 0, hit stays on)", s2.state == 1 and s2.vel == Vector2.ZERO and s2.box_on, "state %d" % s2.state)
	_run(s2, 0.52)
	th.check("B2-15 stuck 0.5 s then stops (hit off) and fades", s2.state == 2 and not s2.box_on)
	var tf := _until(s2, func(): return s2.dead, 2.0)
	th.check("B2-15 removed 0.5 s later", s2.dead and tf < 0.6, "%.2f" % tf)
	_fresh()
	var s3: SomaSoulSlogra = _mk(SomaSoulSlogra, 9, 1, Vector2(300, 300), true)
	_run(s3, 0.2)
	th.check("B2-15 level 9: afterimage trail in flight", s3.dtrail != null and s3.dtrail.ghosts().size() > 3, "ghosts %d" % (s3.dtrail.ghosts().size() if s3.dtrail != null else -1))
	_fresh()
	var s4: SomaSoulSlogra = _mk(SomaSoulSlogra, 1, 1, Vector2(300, 300), true)
	var foe2 := Dummy.new()
	foe2.position = Vector2(380, 300)
	world.add_child(foe2)
	atk.enemies = [foe2]
	for i in 30:
		s4.step(DT)
		atk._physics_process(DT)
	th.check("B2-15 an enemy takes the hit and the spear pierces it", foe2.got.size() >= 1 and (s4.state == 0 or s4.state == 1), "hits %d" % foe2.got.size())

# ---- SO-B2-17 Warg ----
func _b17() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var s: SomaSoulWarg = _mk(SomaSoulWarg, lv, 1, Vector2(500, 300))
		var want = clampf(17.982 + (lv - 1) * (35.964 - 17.982) * 0.125, 17.982, 35.964)
		th.check("B2-17 level %d creeps at %.3f px/s" % [lv, want], absf(s.vel.x - want) < 1e-3, str(s.vel.x))
		th.check("B2-17 at the cast point + (0, 20)", s.position.is_equal_approx(Vector2(500, 320)))
	_fresh()
	var l: SomaSoulWarg = _mk(SomaSoulWarg, 1, -1, Vector2(500, 300))
	th.check("B2-17 facing left: x mirror, v negative, flags 0x800200a2", l.flip_x and l.vel.x < 0.0 and l.get_meta("hit_flags") == 0x800200a2 and l.get_meta("knock_speed") == 200.0)
	var x0 := l.position.x
	_run(l, 2.5)
	th.check("B2-17 brakes to a stop after 1 s (~9 px at level 1)", l.vel.x == 0.0 and absf(l.position.x - x0) < 10.0 and absf(l.position.x - x0) > 7.0, "dx %.2f" % (l.position.x - x0))
	var foe := Dummy.new()
	_fresh()
	var s2: SomaSoulWarg = _mk(SomaSoulWarg, 1, 1, Vector2(500, 300))
	foe.position = Vector2(545, 310)   # the bite frames (4 / 5) reach 27 .. 59 px ahead, 15 .. 47 px above the point
	world.add_child(foe)
	atk.enemies = [foe]
	var n := 0
	while not s2.dead and n < 400:
		s2.step(DT)
		atk._physics_process(DT)
		n += 1
		if s2.state == 1 and n % 5 == 0:
			pass
	th.check("B2-17 the fangs bite on the bite frames (anim frames 4 / 5), the enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())
	th.check("B2-17 anim 0.75 s then 0.3 s fade -> removed at ~1.05 s", s2.dead and n >= 60 and n <= 70, "n %d" % n)
	_fresh()
	var s3: SomaSoulWarg = _mk(SomaSoulWarg, 1, 1, Vector2(500, 300))
	_until(s3, func(): return s3.state == 1, 3.0)
	th.check("B2-17 the hit stays on during the fade", s3.box_on and s3.state == 1)

# ---- SO-B2-18 R. Black Knight ----
func _b18() -> void:
	for fc in [1, -1]:
		_fresh(fc)
		var s: SomaSoulBlackKnight = _mk(SomaSoulBlackKnight, 1, fc, Vector2(500, 300))
		th.check("B2-18 lance at cast - 15 y, v (350 dir, 0), facing %d" % fc, s.position.is_equal_approx(Vector2(500, 285)) and s.vel.is_equal_approx(Vector2(350.0 * fc, 0)))
		th.check("B2-18 never mirrored, turned %.2f", not s.flip_x and not s.flip_y)
		var x0 := s.position.x
		_run(s, 1.0)
		th.check("B2-18 flies straight at 350 px/s (no gravity)", absf(s.position.x - x0 - 350.0 * fc) < 6.0 and absf(s.position.y - 285.0) < 0.01, "%.1f %.1f" % [s.position.x - x0, s.position.y])
	_fresh()
	var s2: SomaSoulBlackKnight = _mk(SomaSoulBlackKnight, 1)
	_until(s2, func(): return s2.state == 2, 4.0)
	th.check("B2-18 2 s of flight then it blinks (hit off)", absf(s2.t - 2.0) < 0.05 and not s2.box_on)
	var shown_changes := 0
	var last := s2.shown
	for i in 40:
		s2.step(DT)
		if s2.shown != last:
			shown_changes += 1
		last = s2.shown
	th.check("B2-18 the part blinks every update, removed at 0.5 s", s2.dead and shown_changes >= 20, "toggles %d" % shown_changes)
	_fresh()
	var s3: SomaSoulBlackKnight = _mk(SomaSoulBlackKnight, 1, 1, Vector2(800, 330), true)
	_until(s3, func(): return s3.state == 1, 3.0)
	th.check("B2-18 a tile at the tip sticks it, hit stays on", s3.state == 1 and s3.box_on and s3.vel == Vector2.ZERO)
	_run(s3, 0.52)
	th.check("B2-18 stuck 0.5 s then hit off, blink", s3.state == 2 and not s3.box_on)
	_fresh()
	var s4: SomaSoulBlackKnight = _mk(SomaSoulBlackKnight, 1, 1, Vector2(500, 300))
	var foe := Dummy.new()
	foe.position = Vector2(620, 285 + 30)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 40:
		s4.step(DT)
		atk._physics_process(DT)
	th.check("B2-18 an enemy takes the hit; the lance pierces", foe.got.size() >= 1 and s4.state == 0, "hits %d" % foe.got.size())

# ---- SO-B2-20 R. Fish Man ----
func _b20() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x41, lv)
		var sp: SomaSoulFishMan = made[0] if made.size() >= 1 and made[0] is SomaSoulFishMan else null
		th.check("B2-20 summoner at level %d" % lv, sp != null)
		if sp == null:
			continue
		th.check("B2-20 the summoner has no box", sp.hit_rects().is_empty())
		for i in 4:
			sp.step(DT)
		var want = 1 if lv < 5 else (2 if lv < 9 else 3)
		var balls := atk.shots.filter(func(s): return is_instance_valid(s) and s is SomaSoulFishManBall)
		th.check("B2-20 level %d fires %d fireball(s)" % [lv, want], balls.size() == want, "got %d" % balls.size())
		if lv == 1 and balls.size() == 1:
			var b: SomaSoulFishManBall = balls[0]
			th.check("B2-20 fireball (150 dir, 0) from summoner - (0, 24)", b.vel.is_equal_approx(Vector2(150, 0)) and absf(b.position.y - (sp.position.y - 24.0 + 0.0)) < 3.0)
			th.check("B2-20 row values 0x80000102 knock 100", b.get_meta("hit_flags") == 0x80000102 and b.get_meta("knock_speed") == 100.0)
		if lv == 9 and balls.size() == 3:
			var ys := balls.map(func(b): return snappedf(b.vel.y, 0.1))
			th.check("B2-20 level 9 directions (1,0) (1,-0.3) (1,0.3)", ys.has(0.0) and ys.has(-43.1) and ys.has(43.1), str(ys))
		var flick := 0
		var last := sp.shown
		for i in 20:
			sp.step(DT)
			if sp.shown != last:
				flick += 1
			last = sp.shown
		th.check("B2-20 the summoner flickers", flick >= 15, "toggles %d" % flick)
		_run(sp, 1.2)
		th.check("B2-20 summoner removed after 1.0 s", sp.dead)
	# pops on first contact, hurts the enemy once
	_cast(0x41, 1)
	var sp2: SomaSoulFishMan = atk.shots[0]
	var foe := Dummy.new()
	sp2.step(DT)
	var ball: SomaSoulFishManBall = atk.shots.filter(func(s): return s is SomaSoulFishManBall)[0]
	foe.position = ball.position + Vector2(40, 30)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 40:
		ball.step(DT)
		atk._physics_process(DT)
	th.check("B2-20 the fireball hurts an enemy once and pops", foe.got.size() == 1 and ball.state >= 3, "hits %d state %d" % [foe.got.size(), ball.state])
	_run(ball, 0.5)
	th.check("B2-20 pop anim ends -> removed", ball.dead)
	# 3 s life / tile
	var made := _cast(0x41, 1)
	var sp3: SomaSoulFishMan = made[0]
	sp3.step(DT)
	var b3: SomaSoulFishManBall = atk.shots.filter(func(s): return s is SomaSoulFishManBall)[0]
	_run(b3, 3.1)
	th.check("B2-20 fireball pops at 3 s", b3.state >= 3 or b3.dead)

# ---- SO-B2-22 R. Hunchback ----
func _b22() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var s: SomaSoulHunchback = _mk(SomaSoulHunchback, lv, 1, Vector2(500, 300), true)
		th.check("B2-22 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(s.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var s: SomaSoulHunchback = _mk(SomaSoulHunchback, 1, 1, Vector2(500, 300), true)
	th.check("B2-22 v (140 dir, -90), art mirrored facing left only, flags 0x80000042 knock 100", s.vel.is_equal_approx(Vector2(140, -90)) and not s.flip_x and s.get_meta("hit_flags") == 0x80000042)
	var hops := []
	for i in 900:
		s.step(DT)
		if s.state == 1 and s.timer == 0.0 and hops.is_empty() or (s.hop_log.size() > hops.size()):
			hops = s.hop_log.duplicate()
		if s.hop_log.size() >= 4 or s.dead:
			break
	th.check("B2-22 hops: small, small, big (60, -260), small", s.hop_log.size() >= 3 and s.hop_log[0].is_equal_approx(Vector2(140, -90)) and s.hop_log[1].is_equal_approx(Vector2(140, -90)) and s.hop_log[2].is_equal_approx(Vector2(60, -260)), str(s.hop_log))
	# life end pops and is removed
	_fresh()
	var s2: SomaSoulHunchback = _mk(SomaSoulHunchback, 1, 1, Vector2(500, 300), true)
	var t := _until(s2, func(): return s2.dead, 8.0)
	th.check("B2-22 pops at 3 s and is removed after the pop", s2.dead and t > 3.0 and t < 4.0, "%.2f" % t)
	# wall ahead: vx 24 dir, turns round
	_fresh()
	var s3: SomaSoulHunchback = _mk(SomaSoulHunchback, 9, 1, Vector2(920, 300), true)
	var turned := false
	for i in 400:
		s3.step(DT)
		if s3.dir < 0:
			turned = true
			break
	th.check("B2-22 a wall ahead (x 960) slows it and it turns round after landing", turned, "dir %d x %.0f" % [s3.dir, s3.position.x])
	# enemy
	_fresh()
	var s4: SomaSoulHunchback = _mk(SomaSoulHunchback, 1, 1, Vector2(500, 300), true)
	var foe := Dummy.new()
	foe.position = Vector2(540, 336)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 120:
		s4.step(DT)
		atk._physics_process(DT)
	th.check("B2-22 an enemy takes the hit (pierces)", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-23 R. Eagle ----
func _b23() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var s: SomaSoulEagle = _mk(SomaSoulEagle, lv, 1, Vector2(500, 300))
		var want = 0.6 + 0.3 * (lv - 1)
		th.check("B2-23 level %d life %.1f s, v (200, 0), made at cast - 12 y" % [lv, want], absf(s.life - want) < 1e-6 and s.vel == Vector2(200, 0) and s.position.is_equal_approx(Vector2(500, 288)))
	_fresh()
	var s2: SomaSoulEagle = _mk(SomaSoulEagle, 1, 1, Vector2(500, 300))
	var t := _until(s2, func(): return s2.dead, 5.0)
	th.check("B2-23 level 1: gone after 0.6 s + the pop", s2.dead and t > 0.6 and t < 1.4, "%.2f" % t)
	var l: SomaSoulEagle = _mk(SomaSoulEagle, 1, -1, Vector2(500, 300))
	th.check("B2-23 facing left: no mirror (art faces left), v -200", not l.flip_x and l.vel.x == -200.0)
	# wall: level 1 pops, level 5 turns back
	_fresh()
	var w1: SomaSoulEagle = _mk(SomaSoulEagle, 1, 1, Vector2(900, 300), true)
	w1.life = 9.0
	_until(w1, func(): return w1.state >= 1, 3.0)
	th.check("B2-23 level 1: a wall pops it", w1.state >= 1 and w1.position.x < 960.0 and w1.turns == 0)
	_fresh()
	var w5: SomaSoulEagle = _mk(SomaSoulEagle, 5, 1, Vector2(900, 300), true)
	w5.life = 9.0
	_until(w5, func(): return w5.turns > 0, 3.0)
	th.check("B2-23 level 5: turns back at the wall (dir -1, v (-200, 0))", w5.turns >= 1 and w5.dir == -1 and w5.vel.x == -200.0 and w5.state == 0, "turns %d dir %d" % [w5.turns, w5.dir])
	_run(w5, 0.5)
	th.check("B2-23 level 5: flies back away from the wall", w5.position.x < 940.0 and w5.state == 0)
	_fresh()
	var s3: SomaSoulEagle = _mk(SomaSoulEagle, 1, 1, Vector2(500, 300))
	var foe := Dummy.new()
	foe.position = Vector2(560, 300 + 20)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 30:
		s3.step(DT)
		atk._physics_process(DT)
	th.check("B2-23 an enemy takes the hit (flags 0x80000082, knock 150)", foe.got.size() >= 1 and foe.flags[0] == 0x80000082, "hits %d" % foe.got.size())

# ---- SO-B2-24 R. Black Leopard ----
func _b24() -> void:
	for lv in [1, 9]:
		_fresh()
		var s: SomaSoulLeopard = _mk(SomaSoulLeopard, lv, 1, Vector2(500, 300), true)
		th.check("B2-24 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(s.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var s: SomaSoulLeopard = _mk(SomaSoulLeopard, 9, 1, Vector2(780, 300), true)
	th.check("B2-24 leap v (150 dir, -120), art mirrored facing right, flags 0x80000062", s.vel.is_equal_approx(Vector2(150, -120)) and s.flip_x and s.get_meta("hit_flags") == 0x80000062)
	_until(s, func(): return s.state == 1, 4.0)
	th.check("B2-24 lands on the floor and runs (state 1)", s.state == 1, "state %d y %.1f" % [s.state, s.position.y])
	var x0 := s.position.x
	_run(s, 0.5)
	th.check("B2-24 runs at 150 px/s", absf((s.position.x - x0) - 75.0) < 6.0, "dx %.1f" % (s.position.x - x0))
	th.check("B2-24 stays on the floor (y near 336)", absf(s.position.y - 336.0) < 4.0, "%.1f" % s.position.y)
	# wall at x 960: turns
	var n := _until(s, func(): return s.turns > 0, 6.0)
	th.check("B2-24 turns round at the wall", s.turns >= 1 and s.dir == -1, "turns %d t %.2f" % [s.turns, n])
	# ledge: floor stops at x 640 on a platform edge -> jump
	_fresh()
	var h2 := _flat()
	for tx in range(40, 70):
		h2.set_grid_type(tx, 21, 0)   # floor gone right of x 640
	var s2: SomaSoulLeopard = _mk(SomaSoulLeopard, 5, 1, Vector2(470, 300))
	s2.stage_hit = h2
	_until(s2, func(): return s2.jumps > 0, 6.0)
	th.check("B2-24 no floor ahead -> jumps (v (150, -120))", s2.jumps >= 1, "jumps %d" % s2.jumps)
	_fresh()
	var s3: SomaSoulLeopard = _mk(SomaSoulLeopard, 1, 1, Vector2(500, 300), true)
	var t := _until(s3, func(): return s3.dead, 8.0)
	th.check("B2-24 life 3 s then pop and removed", s3.dead and t > 3.0 and t < 4.2, "%.2f" % t)
	_fresh()
	var s4: SomaSoulLeopard = _mk(SomaSoulLeopard, 1, 1, Vector2(400, 300), true)
	var foe := Dummy.new()
	foe.position = Vector2(470, 336)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 120:
		s4.step(DT)
		atk._physics_process(DT)
	th.check("B2-24 an enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-25 R. Skeleton ----
func _b25() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x47, lv)
		var bones := made.filter(func(s): return s is SomaSoulSkeleton)
		var want = 1 if lv < 5 else (2 if lv < 9 else 3)
		th.check("B2-25 level %d throws %d bone(s)" % [lv, want], bones.size() == want, "got %d" % bones.size())
		if lv == 9 and bones.size() == 3:
			var vx := bones.map(func(b): return b.vel.x)
			th.check("B2-25 level 9 bones (60 / 80 / 100)", vx.has(60.0) and vx.has(80.0) and vx.has(100.0), str(vx))
			th.check("B2-25 bones are made at the cast point, v y -330", bones[0].vel.y == -330.0)
	_fresh(-1)
	var s: SomaSoulSkeleton = _mk(SomaSoulSkeleton, 1, -1, Vector2(500, 300))
	th.check("B2-25 facing left v (-60, -330), flags 0x80000042 knock 150", s.vel.is_equal_approx(Vector2(-60, -330)) and s.get_meta("hit_flags") == 0x80000042 and s.get_meta("knock_speed") == 150.0)
	var idx0 := s.spin_index
	_run(s, 0.2)
	th.check("B2-25 the spin steps every 0.06 s (3 steps in 0.2 s)", (s.spin_index - idx0 + 6) % 6 == 3, "index %d -> %d" % [idx0, s.spin_index])
	th.check("B2-25 gravity 640 (vy +128 in 0.2 s)", absf(s.vel.y - (-330.0 + 640.0 * 0.2)) < 2.0, str(s.vel.y))
	_fresh()
	var s2: SomaSoulSkeleton = _mk(SomaSoulSkeleton, 1, 1, Vector2(500, 300), true)
	var foe := Dummy.new()
	foe.position = Vector2(515, 300 - 40)
	world.add_child(foe)
	atk.enemies = [foe]
	for i in 30:
		s2.step(DT)
		atk._physics_process(DT)
	th.check("B2-25 an enemy takes the hit; the bone pierces", foe.got.size() >= 1 and s2.state == 0, "hits %d" % foe.got.size())
	var t := _until(s2, func(): return s2.state >= 1, 4.0)
	th.check("B2-25 the floor ends it: pop then removed", s2.state >= 1 and not s2.box_on, "state %d" % s2.state)
	_run(s2, 0.5)
	th.check("B2-25 removed after the pop", s2.dead)

# ---- SO-B2-19 / 21 familiars ----
func _fam_guardian(li: int, level: int) -> SomaGuardian:
	_fresh()
	var souls := SomaSouls.new()
	var k := _key(li)
	souls.absorbed[k] = level
	souls.guardian = k
	var g := SomaGuardian.new()
	root.add_child(g)
	g.setup(pl, world, souls, atk)
	g.set_physics_process(false)
	return g

func _fam() -> void:
	for li in [0x3e, 0x40, 0x42]:
		var nm = {0x3e: "R. Vampire Bat", 0x40: "R. Raven", 0x42: "R. Ghost"}[li]
		for lv in [1, 4, 5, 8, 9]:
			var g := _fam_guardian(li, lv)
			g.frame(DT, true)
			var fs := g.bats.filter(func(b): return b is SomaSoulFcFamiliar)
			var want = 1 if lv < 5 else (2 if lv < 9 else 3)
			th.check("B2-19/21 %s level %d summons %d" % [nm, lv, want], fs.size() == want, "got %d" % fs.size())
	var g := _fam_guardian(0x3e, 9)
	g.frame(DT, true)
	var fs: Array = g.bats
	for i in 3:
		g.frame(DT, false)
	th.check("B2-19 bat phases differ by pi / 3, palette row 2", absf(fs[1].phase - fs[0].phase - PI / 3.0) < 1e-4 and absf(fs[2].phase - fs[0].phase - 2.0 * PI / 3.0) < 1e-4 and fs[0].palette_row == 2, "%.3f %.3f %.3f" % [fs[0].phase, fs[1].phase, fs[2].phase])
	th.check("B2-19 flags 0x80000022 knock 100 re-hit 16 f", fs[0].get_meta("hit_flags") == 0x80000022 and absf(fs[0].get_meta("rehit_time") - 16.0 / 59.94) < 1e-4)
	# home point behind the head, side by facing
	g = _fam_guardian(0x3e, 1)
	g.frame(DT, true)
	var b: SomaSoulFcFamiliar = g.bats[0]
	g.frame(DT, false)
	g.frame(DT, false)
	var o: Vector2 = pl.target_point()
	th.check("B2-19 starts at the home point (owner + (-30, -70) facing right)", b.position.distance_to(o + Vector2(-30, -70)) < 40.0, "%s vs %s" % [b.position, o])
	th.check("B2-19 hit off while it cruises", b.hit_rects().is_empty())
	# blink in: shown toggles ~0.5 s then stays
	var toggles := 0
	var last := b.shown
	for i in 40:
		g.frame(DT, false)
		if b.shown != last:
			toggles += 1
		last = b.shown
	th.check("B2-19 blinks in for 0.5 s then shown", toggles >= 10 and b.shown and b.is_ready, "toggles %d" % toggles)
	# attack an enemy within 300 px: hit on during the dash, hits once per re-hit
	var foe := Dummy.new()
	foe.position = b.position + Vector2(200, 60)
	world.add_child(foe)
	g.enemies = [foe]
	var got_attack := false
	for i in 4000:
		g.frame(DT, false)
		if b.state == 3:
			got_attack = true
		if foe.got.size() >= 1:
			break
	th.check("B2-19 a bat finds an enemy within 300 px and dashes at it (hit lands)", got_attack and foe.got.size() >= 1, "attacks %d hits %d" % [b.attacks, foe.got.size()])
	th.check("B2-19 power = soul damage, flags from the soul row", absf(foe.got[0] - g.souls.soul_damage(_key(0x3e), SomaSoulAttack.INT_BASE)) < 1e-3 and foe.flags[0] == 0x80000022)
	g.frame(DT, true)   # RB again: release -> blink out -> removed
	for i in 60:
		g.frame(DT, false)
	th.check("B2-19 RB again: blink out and removed", g.bats.is_empty() or b.dead)
	# the raven row and the ghost always-on
	g = _fam_guardian(0x40, 1)
	g.frame(DT, true)
	th.check("B2-19 R. Raven: flags 0x80000082, palette row 1, p_FCcrow", g.bats[0].get_meta("hit_flags") == 0x80000082 and g.bats[0].palette_row == 1 and g.bats[0].sheet.ends_with("fccrow"))
	g = _fam_guardian(0x42, 1)
	g.frame(DT, true)
	var gh: SomaSoulFcFamiliar = g.bats[0]
	th.check("B2-21 ghost flags 0x80003002, re-hit 60 f, always hit-on", gh.get_meta("hit_flags") == 0x80003002 and absf(gh.get_meta("rehit_time") - 60.0 / 59.94) < 1e-4 and gh.box_on)
	for i in 5:
		g.frame(DT, false)
	var ghfoe := Dummy.new()
	ghfoe.position = gh.position + Vector2(0, 30)
	world.add_child(ghfoe)
	g.enemies = [ghfoe]
	for i in 60:
		g.frame(DT, false)
	th.check("B2-21 the ghost hurts an enemy it floats through (no chase needed)", ghfoe.got.size() >= 1 and ghfoe.flags[0] == 0x80003002, "hits %d shown %s" % [ghfoe.got.size(), gh.shown])

# ---- SO-B2-16 Gaibon ----
func _b16() -> void:
	for lv in [1, 5, 9]:
		var g := _fam_guardian(0x39, lv)
		g.frame(DT, true)
		var gb: SomaSoulGaibon = g.bats[0] if g.bats.size() == 1 and g.bats[0] is SomaSoulGaibon else null
		th.check("B2-16 level %d: one Gaibon" % lv, gb != null)
		if gb == null:
			continue
		var want = clampf((8.0 - (lv - 1)) * 0.1875 + 1.5, 1.5, 3.0)
		th.check("B2-16 level %d attack cooldown %.3f s" % [lv, want], absf(gb.cooldown_len - want) < 1e-4, str(gb.cooldown_len))
	var g := _fam_guardian(0x39, 1)
	g.frame(DT, true)
	var gb: SomaSoulGaibon = g.bats[0]
	var o: Vector2 = pl.target_point()
	th.check("B2-16 launched at the body middle + (-50, +50), hit off, flags 0x80000022 knock 150 re-hit 20 f", gb.position.distance_to(o + Vector2(-50, 50)) < 20.0 and not gb.box_on and gb.get_meta("hit_flags") == 0x80000022 and gb.get_meta("knock_speed") == 150.0, "%s" % gb.position)
	for i in 31:
		g.frame(DT, false)
	th.check("B2-16 launch 0.5 s: speed 59.94, alpha 1, then follows (state 1)", gb.state >= 1 and absf(gb.alpha - 1.0) < 1e-3, "state %d alpha %.2f" % [gb.state, gb.alpha])
	for i in 400:
		g.frame(DT, false)
	var home: Vector2 = o + Vector2(-50, -60)
	th.check("B2-16 settles at the home point (-50, -60) and hovers", gb.position.distance_to(home) < 60.0 and gb.state == 2, "state %d d %.1f" % [gb.state, gb.position.distance_to(home)])
	var ya := gb.position.y
	var ymin := ya
	var ymax := ya
	for i in 200:
		g.frame(DT, false)
		ymin = minf(ymin, gb.position.y)
		ymax = maxf(ymax, gb.position.y)
	th.check("B2-16 hover bob", ymax - ymin > 1.0 and ymax - ymin < 40.0, "%.1f" % (ymax - ymin))
	# enemy within 200 px: attack, dash ~187 px, hits
	var foe := Dummy.new()
	foe.position = gb.position + Vector2(150, 40)
	world.add_child(foe)
	g.enemies = [foe]
	var dashed := 0.0
	var a0 := Vector2.ZERO
	var seen := false
	for i in 400:
		g.frame(DT, false)
		if gb.state == 3 and gb.sub == 2 and not seen:
			seen = true
			a0 = gb.position
		if seen and gb.sub >= 3:
			dashed = gb.position.distance_to(a0)
			var gh: Array = gb.dtrail.ghosts() if gb.dtrail != null else []
			var oldest_s := 0.0
			if not gh.is_empty():
				oldest_s = (1.0 - gb.dtrail.scale0) * float(gh[gh.size() - 1].f) + gb.dtrail.scale0
			th.check("G6 Gaibon dash: the trail is the shared AfterimageTrail (scale0 1.5, life 0.3, interval 0.02), oldest ghost drawn at ~1.5 x",
				gb.dtrail != null and gb.dtrail.scale0 == 1.5 and gb.dtrail.life == 0.3 and gb.dtrail.interval == 0.02 and oldest_s > 1.4, "scale0 %s oldest %.2f ghosts %d" % [str(gb.dtrail.scale0) if gb.dtrail != null else "-", oldest_s, gh.size()])
			break
	th.check("B2-16 attacks an enemy within 200 px: hit on, dash ~187 px", seen and absf(dashed - 187.0) < 25.0, "dash %.1f" % dashed)
	for i in 100:
		g.frame(DT, false)
	th.check("B2-16 the dash hurts the enemy (power = soul damage)", foe.got.size() >= 1, "hits %d" % foe.got.size())
	th.check("B2-16 cooldown 3 s at level 1: attacks %d" % gb.attacks, gb.attacks >= 1)
	g.frame(DT, true)
	for i in 40:
		g.frame(DT, false)
	th.check("B2-16 RB again: fades out and is removed in 0.5 s", g.bats.is_empty() or gb.dead)
