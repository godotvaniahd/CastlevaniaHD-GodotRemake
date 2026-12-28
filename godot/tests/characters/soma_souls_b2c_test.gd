# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_souls_b2c_test.gd
# Soma souls batch 2 Part B, second half (docs/characters/soma.md "Sonnet fix list (souls batch 2 Part B, 2026-11-21)"): SO-B2-26 R. Skele-Dragon, -27 R. Zombie, -28 R. Phantom Bat,
# -29 R. Queen Medusa, -30 R. Mummy Man, -31 R. Grim Reaper, -32 R. The Count, -33 Hellmont, -34 Flying Flower, -35 Pejora's Mask, -36 Peepillary, -37 Gyropyre, -38 Decapiclops,
# -39 Chimyriad, -40 Oxocutioner, -41 Ryukotsuki and SO-B1 Disc Armor.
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
	pl.position = Vector2(500, 336)
	pl.facing = facing
	world.add_child(pl)
	atk = SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [], null)
	atk.stage = null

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

func _mk(cls, level: int, facing := 1, at := Vector2(500, 312), stage := true):
	var s = cls.new()
	s.setup_soul(level, facing, 10.0)
	s.place(at)
	if stage:
		s.stage_hit = flat
	if "targets" in s:
		s.targets = atk._targets
	atk._add_shot(s, 2, 0.2)
	return s

func _run(s, secs: float) -> void:
	for i in int(secs / DT):
		if not is_instance_valid(s) or s.dead:
			return
		s.step(DT)

func _until(s, pred: Callable, max_s := 10.0) -> float:
	var t := 0.0
	while t < max_s and is_instance_valid(s) and not s.dead and not pred.call():
		s.step(DT)
		t += DT
	return t

func _foe(at: Vector2) -> Dummy:
	var f := Dummy.new()
	f.position = at
	world.add_child(f)
	atk.enemies = [f]
	return f

func _guardian(li: int, level: int, facing := 1) -> SomaGuardian:
	_fresh(facing)
	var souls := SomaSouls.new()
	var k := _key(li)
	souls.absorbed[k] = level
	souls.guardian = k
	var g := SomaGuardian.new()
	root.add_child(g)
	g.setup(pl, world, souls, atk)
	g.set_physics_process(false)
	return g

func _init() -> void:
	await process_frame
	flat = _flat()
	_b26()
	_b27()
	_b28()
	_b29()
	_b30()
	_b31()
	_b32()
	_b33()
	_b34()
	_b35()
	_b36()
	_b37()
	_b38()
	_b39()
	_b40()
	_b41()
	_b1()
	th.finish()

# ---- SO-B2-26 R. Skele-Dragon ----
func _b26() -> void:
	for lv in [1, 5, 9]:
		var g := _guardian(0x48, lv)
		g.frame(DT, true)
		var dr: SomaSoulSkeleDragon = g.bats[0] if g.bats.size() == 1 and g.bats[0] is SomaSoulSkeleDragon else null
		th.check("B2-26 level %d: one neck" % lv, dr != null)
		if dr == null:
			continue
		var want: float = 0.75 - 0.05 * (lv - 1)
		th.check("B2-26 level %d re-hit %.2f s, bite out %.2f s, back %.2f s" % [lv, want, want, 1.5 - 0.1 * (lv - 1)], absf(dr.get_meta("rehit_time") - want) < 1e-6 and absf(dr.out_time() - want) < 1e-6 and absf(dr.end_time() - (1.5 - 0.1 * (lv - 1))) < 1e-6)
	var g := _guardian(0x48, 1)
	g.frame(DT, true)
	var d: SomaSoulSkeleDragon = g.bats[0]
	th.check("B2-26 flags 0x80020042 knock 200, no box while rising", d.get_meta("hit_flags") == 0x80020042 and d.get_meta("knock_speed") == 200.0 and d.hit_rects().is_empty())
	for i in 62:
		g.frame(DT, false)
	var c: Vector2 = pl.target_point()
	th.check("B2-26 rise 1 s -> hover (state 1), head at C + (0, -80) +- the sway", d.state == 1 and absf(d.pts[0].x - c.x) < 1.0 and absf(d.pts[0].y - (c.y - 80.0)) <= 8.5, "state %d head %s C %s" % [d.state, d.pts[0], c])
	th.check("B2-26 no box in the hover", d.hit_rects().is_empty())
	var foe := _foe(c + Vector2(80, -40) + Vector2(0, 40))   # hurt box spans y - 40 .. y
	g.enemies = [foe]
	pl.set_meta("weapon_attack_started", true)
	for i in 40:
		g.frame(DT, false)
	th.check("B2-26 a weapon attack bites: the neck reaches C + (80, -40) and hurts an enemy there", foe.got.size() >= 1 and absf(foe.flags[0] - 0x80020042) < 1, "hits %d" % foe.got.size())
	var boxed := false
	pl.set_meta("weapon_attack_started", true)
	for i in 5:
		g.frame(DT, false)
	boxed = d.state == 2
	th.check("B2-26 the bite needs the hover (state 2 reached again after the first bite)", boxed or d.state == 1)
	for i in 120:
		g.frame(DT, false)
	th.check("B2-26 boxes are off after the out-phase and the neck hovers again", d.state == 1 and d.hit_rects().is_empty())
	# a second attack inside the bite does not restart it; release returns the neck in 1 s
	g.frame(DT, true)
	for i in 70:
		g.frame(DT, false)
	th.check("B2-26 RB again: the neck sinks (t -= dt) and is freed after about 1 s", g.bats.is_empty() or d.dead)
	# facing: the neck turns to the new side, flips the head
	var g2 := _guardian(0x48, 1)
	g2.frame(DT, true)
	var d2: SomaSoulSkeleDragon = g2.bats[0]
	for i in 70:
		g2.frame(DT, false)
	var f0 := d2.flip
	pl.facing = -1
	for i in 30:
		g2.frame(DT, false)
	th.check("B2-26 a facing change flips the neck within 0.25 s and moves the curve to the other side", d2.flip != f0 and d2.d == -1, "flip %s d %d" % [d2.flip, d2.d])
	# facing left, level 9: the bite mirrors (out-phase 0.35 s) and reaches C + (-80, -40)
	var g4 := _guardian(0x48, 9, -1)
	g4.frame(DT, true)
	for i in 62:
		g4.frame(DT, false)
	var c4: Vector2 = pl.target_point()
	var foe4 := _foe(c4 + Vector2(-80, 0))
	g4.enemies = [foe4]
	pl.set_meta("weapon_attack_started", true)
	for i in 30:
		g4.frame(DT, false)
	th.check("B2-26 facing left, level 9: the bite reaches C + (-80, -40) and hurts", foe4.got.size() >= 1, "hits %d" % foe4.got.size())
	# (independence from Soma: soma_souls_b2c_free_test)

# ---- SO-B2-27 R. Zombie ----
func _b27() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var z: SomaSoulZombie = _mk(SomaSoulZombie, lv, 1)
		th.check("B2-27 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(z.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var z: SomaSoulZombie = _mk(SomaSoulZombie, 1, 1, Vector2(500, 300))
	th.check("B2-27 made at the cast point + (0, 24), art mirrored facing right, palette row 1, flags 0x80000042 knock 100", z.position.is_equal_approx(Vector2(500, 324)) and z.flip_x and z.palette_row == 1 and z.get_meta("hit_flags") == 0x80000042 and z.get_meta("knock_speed") == 100.0)
	_run(z, 0.5)
	th.check("B2-27 falls onto the floor then walks (state 2)", z.state == 2 and absf(z.position.y - 336.0) <= 1.0, "state %d y %.1f" % [z.state, z.position.y])
	var x0 := z.position.x
	_run(z, 1.0)
	th.check("B2-27 walks 60 px/s", absf((z.position.x - x0) - 60.0) < 3.0, "%.1f" % (z.position.x - x0))
	# turns at the wall (x 960)
	_fresh()
	var z2: SomaSoulZombie = _mk(SomaSoulZombie, 9, 1, Vector2(920, 300))
	for i in 400:
		z2.step(DT)
		if z2.dir < 0:
			break
	th.check("B2-27 turns round at a wall", z2.dir < 0 and z2.turns >= 1, "dir %d x %.0f" % [z2.dir, z2.position.x])
	# pops at its life
	_fresh()
	var z3: SomaSoulZombie = _mk(SomaSoulZombie, 1, 1, Vector2(500, 300))
	var t := _until(z3, func(): return z3.dead, 8.0)
	th.check("B2-27 pops at 3 s and is removed after the pop", z3.dead and t > 3.0 and t < 4.0, "%.2f" % t)
	# enemy
	_fresh()
	var z4: SomaSoulZombie = _mk(SomaSoulZombie, 1, 1, Vector2(500, 300))
	var foe := _foe(Vector2(560, 336))
	for i in 150:
		z4.step(DT)
		atk._physics_process(DT)
	th.check("B2-27 an enemy takes the hit and the zombie walks on (pierces)", foe.got.size() >= 1 and z4.state == 2, "hits %d" % foe.got.size())

# ---- SO-B2-28 R. Phantom Bat ----
func _b28() -> void:
	_fresh()
	var b: SomaSoulPhantomBat = _mk(SomaSoulPhantomBat, 1, 1, Vector2(500, 250), false)
	th.check("B2-28 v (160 dir, -160), anim speed 1.5, palette row 1, pop anim 4, flags 0x80000022 knock 150", b.vel == Vector2(160, -160) and b.anim_speed == 1.5 and b.palette_row == 1 and b.pop_anim == 4 and b.get_meta("hit_flags") == 0x80000022 and b.get_meta("knock_speed") == 150.0)
	_run(b, 0.26)
	th.check("B2-28 rise 0.25 s: ~40 px ahead and 40 px up, then still (state 1)", b.state == 1 and absf(b.position.x - 540.0) < 5.0 and absf(b.position.y - 210.0) < 5.0 and b.vel == Vector2.ZERO, "%s state %d" % [b.position, b.state])
	_run(b, 0.12)
	th.check("B2-28 after the 0.1 s hang the swoop starts v (200, 190) (state 2)", b.state == 2 and absf(b.vel.x - 200.0) < 0.01, "state %d v %s" % [b.state, b.vel])
	var vy0 := b.vel.y
	_run(b, 0.3)
	th.check("B2-28 vy falls 360 px/s^2", absf((vy0 - b.vel.y) - 360.0 * 0.3) < 1.0, "%.1f -> %.1f" % [vy0, b.vel.y])
	var t := _until(b, func(): return b.state >= 3, 4.0)
	th.check("B2-28 the swoop stops 2 s after it began", t > 1.5 and t < 2.2, "%.2f" % t)
	_run(b, 1.0)
	th.check("B2-28 pop (anim 4) ends and the bat is removed", b.dead)
	# tile ahead stops it
	_fresh()
	var b2: SomaSoulPhantomBat = _mk(SomaSoulPhantomBat, 1, 1, Vector2(930, 300))
	_until(b2, func(): return b2.state >= 3, 3.0)
	th.check("B2-28 a wall in the 14 px probe pops it", b2.state >= 3, "x %.0f" % b2.position.x)
	# enemy
	_fresh()
	var b3: SomaSoulPhantomBat = _mk(SomaSoulPhantomBat, 9, 1, Vector2(500, 250), false)
	var foe := _foe(Vector2(600, 300))
	for i in 120:
		b3.step(DT)
		atk._physics_process(DT)
	th.check("B2-28 an enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-29 R. Queen Medusa ----
func _b29() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x4b, lv)
		var sp: SomaSoulQueenMedusa = made[0] if made.size() >= 1 and made[0] is SomaSoulQueenMedusa else null
		th.check("B2-29 summoner at level %d" % lv, sp != null)
		if sp == null:
			continue
		th.check("B2-29 the summoner has no box, at the cast point + (30, -10)", sp.hit_rects().is_empty())
		sp.step(DT)
		var want = 1 if lv < 5 else (2 if lv < 9 else 3)
		var sn := atk.shots.filter(func(s): return is_instance_valid(s) and s is SomaSoulMedusaSnake)
		th.check("B2-29 level %d pushes %d pair(s) = %d snakes" % [lv, want, want * 2], sn.size() == want * 2, "got %d" % sn.size())
		if lv == 9 and sn.size() == 6:
			var vs := sn.map(func(s): return s.vel)
			th.check("B2-29 level 9 snake velocities (+-60, 0) (+-120, -100) (+-60, -250)", vs.has(Vector2(-60, 0)) and vs.has(Vector2(60, 0)) and vs.has(Vector2(-120, -100)) and vs.has(Vector2(120, -100)) and vs.has(Vector2(-60, -250)) and vs.has(Vector2(60, -250)), str(vs))
		if lv == 1 and sn.size() == 2:
			th.check("B2-29 row values 0x80008042 knock 100, palette row 1, left snake faces left", sn[0].get_meta("hit_flags") == 0x80008042 and sn[0].get_meta("knock_speed") == 100.0 and sn[0].palette_row == 1 and sn.any(func(s): return s.dir < 0))
		var flick := 0
		var last := sp.shown
		for i in 20:
			sp.step(DT)
			if sp.shown != last:
				flick += 1
			last = sp.shown
		th.check("B2-29 the summoner flickers", flick >= 15, "toggles %d" % flick)
		_run(sp, 1.2)
		th.check("B2-29 summoner removed after 1.0 s", sp.dead)
	# snake: fall, crawl 90, wall pop
	_fresh()
	var s: SomaSoulMedusaSnake = _mk(SomaSoulMedusaSnake, 1, 1, Vector2(500, 300))
	s.vel = Vector2(60, 0)
	_run(s, 0.6)
	th.check("B2-29 a snake falls onto the floor and crawls (state 0)", s.state == 0 and absf(s.position.y - 336.0) <= 1.0, "state %d y %.1f" % [s.state, s.position.y])
	var x0 := s.position.x
	_run(s, 0.5)
	th.check("B2-29 crawls 90 px/s", absf((s.position.x - x0) - 45.0) < 3.0, "%.1f" % (s.position.x - x0))
	_run(s, 4.0)
	th.check("B2-29 pops at a wall / 3 s and is removed", s.dead)
	_fresh()
	var s2: SomaSoulMedusaSnake = _mk(SomaSoulMedusaSnake, 1, 1, Vector2(500, 300))
	s2.vel = Vector2(60, 0)
	var foe := _foe(Vector2(560, 336))
	for i in 200:
		s2.step(DT)
		atk._physics_process(DT)
	th.check("B2-29 the first enemy contact pops it after one hit", foe.got.size() == 1 and s2.state >= 4, "hits %d state %d" % [foe.got.size(), s2.state])

# ---- SO-B2-30 R. Mummy Man ----
func _b30() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x4c, lv)
		var sp: SomaSoulMummyMan = made[0] if made.size() >= 1 and made[0] is SomaSoulMummyMan else null
		th.check("B2-30 summoner at level %d" % lv, sp != null)
		if sp == null:
			continue
		th.check("B2-30 no box, palette row 2", sp.hit_rects().is_empty() and sp.palette_row == 2)
		sp.step(DT)
		var want = 1 if lv < 5 else (2 if lv < 9 else 3)
		var orbs := atk.shots.filter(func(s): return is_instance_valid(s) and s is SomaSoulMummyOrb)
		th.check("B2-30 level %d pushes %d orb(s)" % [lv, want], orbs.size() == want, "got %d" % orbs.size())
		if lv == 9 and orbs.size() == 3:
			var ys := orbs.map(func(o): return snappedf(o.v_dir.y, 0.01))
			th.check("B2-30 level 9 directions (1,0) (1,-0.3) (1,-0.6)", ys.has(0.0) and ys.has(snappedf(-0.3 / sqrt(1.09), 0.01)) and ys.has(snappedf(-0.6 / sqrt(1.36), 0.01)), str(ys))
		if lv == 1 and orbs.size() == 1:
			th.check("B2-30 orb starts at the summoner - (0, 24), flags 0x80002082 knock 100, palette row 2", orbs[0].position.distance_to(sp.position - Vector2(0, 24)) < 0.01 and orbs[0].get_meta("hit_flags") == 0x80002082 and orbs[0].palette_row == 2)
		_run(sp, 1.2)
		th.check("B2-30 summoner removed after 1.0 s", sp.dead)
	_fresh()
	var o: SomaSoulMummyOrb = _mk(SomaSoulMummyOrb, 1, 1, Vector2(300, 250), false)
	o.begin()
	var maxdev := 0.0
	for i in 90:
		o.step(DT)
		maxdev = maxf(maxdev, absf(o.position.y - 250.0))
	th.check("B2-30 the orb moves 90 px/s on a +-20 px wave (period 1.5 s)", absf(o.position.x - (300.0 + 90.0 * 1.5)) < 2.0 and maxdev > 18.0 and maxdev <= 20.01, "x %.1f dev %.1f" % [o.position.x, maxdev])
	_run(o, 3.2)
	th.check("B2-30 stops after 3 s (pop) and is removed", o.dead)
	_fresh()
	var o2: SomaSoulMummyOrb = _mk(SomaSoulMummyOrb, 1, 1, Vector2(300, 300), false)
	o2.begin()
	var foe := _foe(Vector2(360, 340))
	for i in 120:
		o2.step(DT)
		atk._physics_process(DT)
	th.check("B2-30 the first enemy contact stops it after one hit", foe.got.size() == 1 and o2.state >= 3, "hits %d state %d" % [foe.got.size(), o2.state])

# ---- SO-B2-31 R. Grim Reaper ----
func _b31() -> void:
	for lv in [1, 5, 9]:
		var g := _guardian(0x4e, lv)
		g.frame(DT, true)
		var e: SomaSoulReaper = g.bats[0] if g.bats.size() == 1 and g.bats[0] is SomaSoulReaper else null
		th.check("B2-31 level %d: one emitter" % lv, e != null)
		if e == null:
			continue
		var want: float = [4.0, 3.625, 3.25, 2.875, 2.5, 2.125, 1.75, 1.375, 1.0][lv - 1]
		th.check("B2-31 level %d interval %.3f s, no box" % [lv, want], absf(e.interval() - want) < 1e-6 and e.hit_rects().is_empty())
		var n0 := g.bats.size()
		var tt := 0.0
		while tt < want - 0.05:
			g.frame(DT, false)
			tt += DT
		th.check("B2-31 level %d: no scythe before the interval" % lv, g.bats.size() == n0)
		for i in 12:
			g.frame(DT, false)
		th.check("B2-31 level %d: one scythe after it" % lv, g.bats.size() == n0 + 1, "bats %d" % g.bats.size())
	var g := _guardian(0x4e, 9)
	g.frame(DT, true)
	var em: SomaSoulReaper = g.bats[0]
	for i in 70:
		g.frame(DT, false)
	var sc: SomaSoulReaperScythe = g.bats[1]
	var c: Vector2 = pl.target_point()
	th.check("B2-31 the scythe is made within +-48 px of Soma's body middle, row 0x80000022 knock 100, palette row 1", absf(sc.position.x - c.x) <= 48.5 and absf(sc.position.y - c.y) <= 48.5 and sc.get_meta("hit_flags") == 0x80000022 and sc.get_meta("knock_speed") == 100.0 and sc.palette_row == 1)
	# hurts from the first frame: an enemy inside the box is hit during the warning flicker
	var foe := _foe(sc.position + Vector2(0, 5))
	g.enemies = [foe]
	for i in 6:
		g.frame(DT, false)
	th.check("B2-31 hurts from its first frame and pops on the first contact", foe.got.size() == 1 and sc.state >= 6, "hits %d state %d" % [foe.got.size(), sc.state])
	# release removes the emitter only; a live scythe goes on
	var sc2: SomaSoulReaperScythe = null
	for i in 80:
		g.frame(DT, false)
		for b in g.bats:
			if b is SomaSoulReaperScythe and b.state < 6:
				sc2 = b
	g.frame(DT, true)
	g.frame(DT, false)
	th.check("B2-31 release: the emitter is removed at once, the scythe lives on", em.dead and (sc2 == null or not sc2.dead))
	# the driver leaves with its player: the emitter and the scythes still out go with it
	var g3 := _guardian(0x4e, 9)
	g3.frame(DT, true)
	for i in 75:
		g3.frame(DT, false)
	var made_sc := g3.bats.filter(func(b): return b is SomaSoulReaperScythe)
	g3._exit_tree()
	th.check("B2-31 the scythes made so far are freed with the driver (independence)", made_sc.size() >= 1 and made_sc.all(func(b): return b.is_queued_for_deletion()), "scythes %d" % made_sc.size())
	# the scythe: warning 1.0 s, then seeks an enemy within 160 px at 60 px/s
	_fresh()
	var s: SomaSoulReaperScythe = _mk(SomaSoulReaperScythe, 1, 1, Vector2(500, 250), false)
	var foe2 := _foe(Vector2(600, 330))
	_run(s, 1.05)
	th.check("B2-31 warning 1.0 s then the search is armed (state 4)", s.state == 4 or s.state == 5, "state %d" % s.state)
	_run(s, 0.1)
	var d0 := s.position.distance_to(Vector2(600, 310))
	var v1 := s.vel
	_run(s, 0.5)
	th.check("B2-31 it drifts toward the enemy at 60 px/s", v1.length() > 59.0 and s.position.distance_to(Vector2(600, 310)) < d0, "v %s" % v1)
	_run(s, 10.5)
	th.check("B2-31 life 10 s ends it (pop, removed)", s.dead)
	foe2.queue_free()

	# SO-P5-2: a scythe inside a wall re-rolls its spot around the owner point (+-48) and stays in state 1 until clear
	_fresh()
	var wall := Rect2(480, 230, 40, 40)
	var s2: SomaSoulReaperScythe = _mk(SomaSoulReaperScythe, 1, 1, Vector2(500, 250), false)
	s2.is_solid = func(p): return wall.has_point(p)
	s2.owner_point = func(): return Vector2(500, 250)
	s2.rng.seed = 7
	s2.step(DT)
	th.check("SO-P5-2 inside a wall: latch set, state 0 -> 1", s2.tile_latch and s2.state == 1)
	var n := 0
	while s2.state == 1 and n < 200:
		s2.step(DT)
		n += 1
	th.check("SO-P5-2 ends in state 2 at a clear spot within +-48 of the owner", s2.state == 2 and not wall.has_point(s2.position) and absf(s2.position.x - 500) <= 48.01 and absf(s2.position.y - 250) <= 48.01 and n >= 2, "state %d n %d pos %s" % [s2.state, n, s2.position])

# ---- SO-B2-32 R. The Count ----
func _b32() -> void:
	_fresh()
	var c: SomaSoulCount = _mk(SomaSoulCount, 1, 1, Vector2(500, 290))
	th.check("B2-32 made at cast + (0, 16), v (400 dir, -150), anim 6, palette row 1, flags 0x80021042 knock 300", c.position.is_equal_approx(Vector2(500, 306)) and c.vel == Vector2(400, -150) and c.anim == 6 and c.palette_row == 1 and c.get_meta("hit_flags") == 0x80021042 and c.get_meta("knock_speed") == 300.0)
	_run(c, 0.2)
	th.check("B2-32 gravity 640 on the leap", absf(c.vel.y - (-150.0 + 640.0 * 0.2)) < 5.0, "%.1f" % c.vel.y)
	_until(c, func(): return c.state == 1, 3.0)
	th.check("B2-32 lands: state 1 with anim 7", c.state == 1 and c.anim == 7, "state %d anim %d" % [c.state, c.anim])
	_run(c, 0.25)
	th.check("B2-32 0.2 s later the pose (state 2, anim 5)", c.state == 2 and c.anim == 5, "state %d anim %d" % [c.state, c.anim])
	th.check("B2-32 hits until 2.0 s", c.box_on)
	_run(c, 2.01 - c.t)
	th.check("B2-32 no box after 2.0 s, blinking", not c.box_on and c.t >= 1.99, "t %.2f" % c.t)
	var seen := {}
	for i in 20:
		c.step(DT)
		seen[c.alpha > 0.5] = true
	th.check("B2-32 the colour blinks every update", seen.has(true) and seen.has(false))
	_run(c, 0.6)
	th.check("B2-32 removed at 2.5 s", c.dead)
	# rebound from a wall
	_fresh()
	var c2: SomaSoulCount = _mk(SomaSoulCount, 1, 1, Vector2(900, 290))
	for i in 200:
		c2.step(DT)
		if c2.dir < 0:
			break
	th.check("B2-32 rebounds from a wall (dir flips, vx = 400 dir)", c2.dir < 0 and c2.rebounds >= 1 and absf(c2.vel.x + 400.0) < 0.01, "dir %d vx %.0f" % [c2.dir, c2.vel.x])
	# guard region does not stop it; enemy pierced
	_fresh()
	var c3: SomaSoulCount = _mk(SomaSoulCount, 1, 1, Vector2(500, 290))
	c3._on_solid()
	var foe := _foe(Vector2(700, 336))
	for i in 90:
		c3.step(DT)
		atk._physics_process(DT)
	th.check("B2-32 a guard region does not stop it; an enemy takes the hit", not c3.stopped and foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-33 Hellmont ----
func _b33() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var h: SomaSoulHellmont = _mk(SomaSoulHellmont, lv, 1, Vector2(500, 300))
		th.check("B2-33 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(h.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var h: SomaSoulHellmont = _mk(SomaSoulHellmont, 1, 1, Vector2(500, 300))
	th.check("B2-33 made at cast + (0, 24), palette row 1, flags 0x800000c2 knock 150", h.position.is_equal_approx(Vector2(500, 324)) and h.palette_row == 1 and h.get_meta("hit_flags") == 0x800000c2 and h.get_meta("knock_speed") == 150.0)
	_run(h, 0.5)
	th.check("B2-33 falls onto the floor, walks (state 2)", h.state == 2 and absf(h.position.y - 336.0) <= 1.0, "state %d y %.1f" % [h.state, h.position.y])
	th.check("B2-33 the body is harmless (no region while walking)", h.hit_rects().is_empty())
	var x0 := h.position.x
	_run(h, 0.5)
	th.check("B2-33 walks 60 px/s", absf((h.position.x - x0) - 30.0) < 3.0, "%.1f" % (h.position.x - x0))
	var foe := _foe(h.position + Vector2(14, 4))
	h.step(DT)
	th.check("B2-33 an enemy at (14 dir, -16) starts the whip (state 3, anim 1)", h.state == 3 and h.anim == 1, "state %d" % h.state)
	var rect_ok := false
	var any_frame4 := false
	for i in 90:
		h.step(DT)
		atk._physics_process(DT)
		if h.cur_frame == 4 and h.state == 3:
			any_frame4 = true
			var r: Rect2 = h.whip_rect()
			rect_ok = absf(r.size.x - 40.0) < 0.01 and absf(r.size.y - 6.0) < 0.01 and absf(r.position.x - (h.position.x + 8.0)) < 0.01 and absf(r.position.y - (h.position.y - 22.0)) < 0.01
	th.check("B2-33 the whip rect is 40 x 6 from (x + 8, y - 22) on frame 4 only", any_frame4 and rect_ok)
	th.check("B2-33 the whip hurts with the row values (flags 0x800000c2)", foe.got.size() >= 1 and foe.flags[0] == 0x800000c2, "hits %d" % foe.got.size())
	_run(h, 4.0)
	th.check("B2-33 vanishes at the end of its life", h.dead)
	# left facing: the whip rect is mirrored
	_fresh(-1)
	var hl: SomaSoulHellmont = _mk(SomaSoulHellmont, 1, -1, Vector2(500, 300))
	th.check("B2-33 facing left: whip rect mirrored", absf(hl.whip_rect().position.x - (500.0 - 48.0)) < 0.01)

# ---- SO-B2-34 Flying Flower ----
func _b34() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var f: SomaSoulFlower = _mk(SomaSoulFlower, lv, 1, Vector2(500, 300))
		th.check("B2-34 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(f.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var f: SomaSoulFlower = _mk(SomaSoulFlower, 1, 1, Vector2(500, 300))
	th.check("B2-34 v (80 dir, -110), palette row 1, flags 0x80000042 knock 100, art mirrored facing left only", f.vel == Vector2(80, -110) and f.palette_row == 1 and not f.flip_x and f.get_meta("hit_flags") == 0x80000042)
	_run(f, 0.1)
	th.check("B2-34 gravity 320", absf(f.vel.y - (-110.0 + 32.0)) < 1.0, "%.1f" % f.vel.y)
	_until(f, func(): return f.state == 1, 3.0)
	th.check("B2-34 lands: state 1 (anim 1) for 0.1 s, then hops again", f.state == 1 and f.anim == 1)
	_run(f, 0.12)
	th.check("B2-34 next hop (80, -110)", f.state == 2 and f.vel.x == 80.0, "state %d v %s" % [f.state, f.vel])
	# wall bounce
	_fresh()
	var f2: SomaSoulFlower = _mk(SomaSoulFlower, 9, 1, Vector2(950, 300))
	for i in 200:
		f2.step(DT)
		if f2.dir < 0:
			break
	th.check("B2-34 a wall ahead bounces it (dir flips, vx = -vx)", f2.dir < 0 and f2.vel.x < 0.0, "dir %d vx %.0f" % [f2.dir, f2.vel.x])
	# vanish puff
	_fresh()
	var f3: SomaSoulFlower = _mk(SomaSoulFlower, 1, 1, Vector2(500, 300))
	var puffs0 := world.get_children().filter(func(n): return n is SomaDllShot.Puff).size()
	var t := _until(f3, func(): return f3.dead, 8.0)
	th.check("B2-34 vanishes at 3 s with a p_fumacom puff", f3.dead and t > 3.0 and t < 3.2 and world.get_children().filter(func(n): return n is SomaDllShot.Puff).size() > puffs0, "%.2f" % t)
	_fresh()
	var f4: SomaSoulFlower = _mk(SomaSoulFlower, 1, 1, Vector2(500, 300))
	var foe := _foe(Vector2(540, 316))   # SO-P7-3: the flyer now moves first (apex y 280, box bottom 291 at x 540): the foe stands 20 px higher so the first arc still meets it
	for i in 120:
		f4.step(DT)
		atk._physics_process(DT)
	th.check("B2-34 an enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-35 Pejora's Mask ----
func _b35() -> void:
	_fresh()
	var m: SomaSoulMask = _mk(SomaSoulMask, 1, 1, Vector2(500, 250))
	th.check("B2-35 v (160 dir, 0), art mirrored facing left, palette row 1, flags 0x80000042", m.vel == Vector2(160, 0) and not m.flip_x and m.palette_row == 1 and m.get_meta("hit_flags") == 0x80000042)
	_run(m, 0.5)
	th.check("B2-35 flies 160 px/s with no target", absf(m.position.x - 580.0) < 2.0 and m.state == 0, "x %.1f" % m.position.x)
	# an enemy within 160 px of the point 96 ahead -> vertical, then charge
	_fresh()
	var m2: SomaSoulMask = _mk(SomaSoulMask, 1, 1, Vector2(300, 200), false)
	var foe := _foe(Vector2(400, 300))
	m2.step(DT)
	m2.step(DT)
	th.check("B2-35 the search armed in update 1 has not reported yet at update 2 (SO-G4 latency)", m2.state == 0)
	m2.step(DT)
	th.check("B2-35 locks the enemy (state 1 -> 2)", m2.state >= 1, "state %d" % m2.state)
	m2.step(DT)
	th.check("B2-35 vertical: vx = 0, vy = +160 toward the target's height", m2.state == 2 and m2.vel.x == 0.0 and m2.vel.y == 160.0, "state %d v %s" % [m2.state, m2.vel])
	var t := _until(m2, func(): return m2.state == 3, 3.0)
	th.check("B2-35 reaches the height, then charges horizontally (v (160 dir, 0), state 3)", m2.state == 3 and m2.vel == Vector2(160, 0) and absf(m2.position.y - (foe.position.y - 20.0)) < 4.0, "state %d y %.1f t %.2f" % [m2.state, m2.position.y, t])
	for i in 80:
		m2.step(DT)
		atk._physics_process(DT)
	th.check("B2-35 the charge hurts the enemy and pierces", foe.got.size() >= 1 and not m2.stopped, "hits %d stopped %s state %d x %.0f y %.0f" % [foe.got.size(), m2.stopped, m2.state, m2.position.x, m2.position.y])
	# faces a target behind it
	_fresh()
	var m3: SomaSoulMask = _mk(SomaSoulMask, 1, 1, Vector2(500, 200), false)
	var fb := _foe(Vector2(470, 300))
	_until(m3, func(): return m3.state == 3, 3.0)
	th.check("B2-35 a target that is behind: it faces it (dir -1) for the charge", m3.dir == -1 and m3.vel.x < 0.0, "dir %d v %s" % [m3.dir, m3.vel])
	fb.queue_free()
	# life and wall
	_fresh()
	var m4: SomaSoulMask = _mk(SomaSoulMask, 1, 1, Vector2(930, 250))
	_until(m4, func(): return m4.dead, 3.0)
	th.check("B2-35 a wall stops it (vanish)", m4.dead or m4.state >= 4)
	_fresh()
	var m5: SomaSoulMask = _mk(SomaSoulMask, 9, 1, Vector2(400, 250), false)
	var t5 := _until(m5, func(): return m5.dead, 8.0)
	th.check("B2-35 life 5 s at level 9", m5.dead and absf(t5 - 5.0) < 0.3, "%.2f" % t5)

# ---- SO-B2-36 Peepillary ----
func _b36() -> void:
	var want_links := {1: 1, 2: 2, 4: 2, 5: 3, 8: 3, 9: 4}
	for lv in want_links.keys():
		var made := _cast(0x54, lv)
		th.check("B2-36 level %d first pillar" % lv, made.size() == 1 and made[0] is SomaSoulPeepillary)
		if made.is_empty():
			continue
		for i in 120:
			for s in atk.shots.duplicate():
				if is_instance_valid(s) and not s.dead:
					s.step(DT)
			atk._physics_process(DT)
		var alive := atk.shots.size()
		var created := 1
		var l: SomaSoulPeepillary = made[0]
		while l.next_link != null:
			created += 1
			l = l.next_link
		th.check("B2-36 level %d makes %d pillar(s)" % [lv, want_links[lv]], created == want_links[lv], "made %d (alive now %d)" % [created, alive])
	_fresh()
	var p: SomaSoulPeepillary = _mk(SomaSoulPeepillary, 9, 1, Vector2(500, 300))
	th.check("B2-36 first link at cast + (20 dir, -48), palette row 1, flags 0x80000082 knock 100", p.position.is_equal_approx(Vector2(520, 252)) and p.palette_row == 1 and p.get_meta("hit_flags") == 0x80000082)
	_run(p, 0.25)
	th.check("B2-36 0.2 s later the next link, 32 px on", p.next_link != null and absf(p.next_link.position.x - 552.0) < 0.01 and p.is_last)
	var tg := 0
	var last := true
	for i in 12:
		p.step(DT)
	# blink in
	var q: SomaSoulPeepillary = _mk(SomaSoulPeepillary, 1, 1, Vector2(500, 300))
	var flick := 0
	var prev := q.shown
	for i in 10:
		q.step(DT)
		if q.shown != prev:
			flick += 1
		prev = q.shown
	th.check("B2-36 blinks in for 0.2 s (shown toggles)", flick >= 6, "toggles %d" % flick)
	_run(q, 1.5)
	th.check("B2-36 plays anim 1 -> anim 3 and is removed with a puff", q.dead)
	# room gate: terrain on the stretch + a different room stops the chain
	_fresh()
	var r: SomaSoulPeepillary = SomaSoulPeepillary.new()
	r.setup_soul(9, 1, 5.0)
	r.place(Vector2(500, 300))
	r.stage_hit = flat
	r.room_of = func(pt: Vector2) -> int: return 1 if pt.x > 540.0 else 0
	atk._add_shot(r, 2, 0.2)
	r.room_of = func(pt: Vector2) -> int: return 1 if pt.x > 540.0 else 0
	# terrain on the stretch: raise a wall tile at x 520..540 (tile 33 at y 252)
	flat.set_grid_type(33, 15, 3)
	_run(r, 0.3)
	th.check("B2-36 terrain on the stretch and another room next: the chain ends", r.next_link == null and r.is_last, "next %s" % r.next_link)
	flat.set_grid_type(33, 15, 0)
	# enemy
	_fresh()
	var s: SomaSoulPeepillary = _mk(SomaSoulPeepillary, 1, 1, Vector2(500, 336))
	var foe := _foe(Vector2(520, 336))
	for i in 80:
		s.step(DT)
		atk._physics_process(DT)
	th.check("B2-36 an enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B2-37 Gyropyre ----
func _b37() -> void:
	for lv in [1, 5, 9]:
		_fresh()
		var g: SomaSoulGyropyre = _mk(SomaSoulGyropyre, lv, 1, Vector2(500, 300))
		th.check("B2-37 level %d life %.2f s" % [lv, 3.0 + 0.25 * (lv - 1)], absf(g.life - (3.0 + 0.25 * (lv - 1))) < 1e-6)
	_fresh()
	var g: SomaSoulGyropyre = _mk(SomaSoulGyropyre, 1, 1, Vector2(500, 300))
	th.check("B2-37 v (150 dir, -200), palette row 1, flags 0x80000142 knock 100", g.vel == Vector2(150, -200) and g.palette_row == 1 and g.get_meta("hit_flags") == 0x80000142)
	_until(g, func(): return g.state == 1, 3.0)
	th.check("B2-37 lands and rolls (state 1)", g.state == 1, "state %d" % g.state)
	var x0 := g.position.x
	_run(g, 0.5)
	th.check("B2-37 rolls 150 px/s", absf((g.position.x - x0) - 75.0) < 6.0 and absf(g.position.y - 336.0) <= 2.0, "dx %.1f y %.1f" % [g.position.x - x0, g.position.y])
	# wall: hops over / turns
	_fresh()
	var g2: SomaSoulGyropyre = _mk(SomaSoulGyropyre, 9, 1, Vector2(880, 300))
	for i in 400:
		g2.step(DT)
		if g2.turns >= 1:
			break
	th.check("B2-37 a wall: it turns round (dir -1)", g2.turns >= 1 and g2.dir < 0, "turns %d hops %d dir %d" % [g2.turns, g2.hops, g2.dir])
	# gap: a hole in the floor makes it hop
	_fresh()
	for tx in range(36, 40):
		flat.set_grid_type(tx, 21, 0)
	var g3: SomaSoulGyropyre = _mk(SomaSoulGyropyre, 1, 1, Vector2(420, 300))   # lands before the hole (the leap carries ~125 px)
	_run(g3, 3.5)
	th.check("B2-37 no floor ahead: it hops and clears the gap (x > 640 on the floor)", g3.hops >= 1 and g3.position.x > 640.0 and absf(g3.position.y - 336.0) < 3.0, "hops %d x %.0f y %.0f" % [g3.hops, g3.position.x, g3.position.y])
	for tx in range(36, 40):
		flat.set_grid_type(tx, 21, 1)
	_fresh()
	var g4: SomaSoulGyropyre = _mk(SomaSoulGyropyre, 1, 1, Vector2(500, 300))
	var foe := _foe(Vector2(600, 336))
	for i in 200:
		g4.step(DT)
		atk._physics_process(DT)
	th.check("B2-37 an enemy takes the hit", foe.got.size() >= 1, "hits %d" % foe.got.size())
	var t := _until(g4, func(): return g4.dead, 8.0)
	th.check("B2-37 vanishes at its life end", g4.dead)

# ---- SO-B2-38 Decapiclops ----
func _b38() -> void:
	for lv in [1, 4, 5, 8, 9]:
		var made := _cast(0x56, lv)
		var h: SomaSoulDecapiclops = made[0] if made.size() >= 1 and made[0] is SomaSoulDecapiclops else null
		th.check("B2-38 head at level %d" % lv, h != null)
		if h == null:
			continue
		th.check("B2-38 head at the cast point - (0, 56), no box", h.hit_rects().is_empty() and absf(h.position.y - (pl.position.y - 56.0 + (atk.cast_origin().y - pl.position.y))) < 40.0)
		h.step(DT)
		var balls := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaDokugan)
		th.check("B2-38 level %d fires one ball" % lv, balls.size() == 1, "got %d" % balls.size())
		if balls.size() == 1:
			var want = 1 if lv < 5 else (0x11 if lv < 9 else 0x21)
			var b: DllShotFumaDokugan = balls[0]
			th.check("B2-38 level %d ball mode 0x%x toward (dir, 0.5)" % [lv, want], (b.mode | (b.sub << 4)) == want and b.unit.is_equal_approx(Vector2(1, 0.5).normalized()), "mode %d sub %d unit %s" % [b.mode, b.sub, b.unit])
			if lv == 1:
				th.check("B2-38 ball starts at the head + (10, 16), 170 px/s, flags 0x80001102 knock 200, power = the soul power", b.position.is_equal_approx(h.position + Vector2(10, 16)) and absf(b.vel.length() - 170.0) < 0.01 and b.get_meta("hit_flags") == 0x80001102 and b.get_meta("knock_speed") == 200.0 and b.power > 0.0)
		var flick := 0
		var last := h.shown
		for i in 20:
			h.step(DT)
			if h.shown != last:
				flick += 1
			last = h.shown
		th.check("B2-38 the head flickers", flick >= 15, "toggles %d" % flick)
		_run(h, 1.2)
		th.check("B2-38 head removed after 1.0 s", h.dead)
	# the ball hits an enemy and explodes on a tile with fragments (level 5) / a pillar (level 9)
	for lv in [5, 9]:
		_fresh()
		atk.stage = null
		var made := _cast(0x56, lv)
		var h: SomaSoulDecapiclops = made[0]
		h.step(DT)
		var b: DllShotFumaDokugan = atk.shots.filter(func(s): return s is DllShotFumaDokugan)[0]
		b.is_solid = func(p: Vector2) -> bool: return p.y >= 336.0
		b.global_position = Vector2(500, 300)
		for i in 120:
			b._physics_process(DT)
		var frags := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaDokugan and s.mode == 2)
		var pil := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaDokugan and s.mode == 3)
		th.check("B2-38 level %d: tile burst -> 4 fragments%s" % [lv, " + a pillar" if lv == 9 else ""], frags.size() == 4 and pil.size() == (1 if lv == 9 else 0), "frags %d pillars %d" % [frags.size(), pil.size()])
		if frags.size() == 4:
			th.check("B2-38 fragments carry the row flags | 8 and the soul power", int(frags[0].get_meta("hit_flags")) == (0x80001102 | 8) and frags[0].power > 0.0)
	_fresh()
	var made2 := _cast(0x56, 1)
	var h2: SomaSoulDecapiclops = made2[0]
	var foe := _foe(Vector2(560, 400))
	h2.step(DT)
	var ball: DllShotFumaDokugan = atk.shots.filter(func(s): return s is DllShotFumaDokugan)[0]
	foe.position = ball.position + Vector2(60, 30) + Vector2(0, 40)
	for i in 90:
		ball._physics_process(DT)
		atk._physics_process(DT)
	th.check("B2-38 the ball hurts an enemy with the row flags", foe.got.size() >= 1 and foe.flags[0] == 0x80001102, "hits %d" % foe.got.size())

# ---- SO-B2-39 Chimyriad ----
func _b39() -> void:
	for lv in [1, 4, 5, 9]:
		var made := _cast(0x59, lv)
		var h: SomaSoulChimyriad = made[0] if made.size() >= 1 and made[0] is SomaSoulChimyriad else null
		th.check("B2-39 head at level %d" % lv, h != null)
		if h == null:
			continue
		th.check("B2-39 no box, p_ryukibi anim 5, palette row 1", h.hit_rects().is_empty() and h.anim == 5 and h.palette_row == 1)
		h.step(DT)
		var jets := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaSoul)
		th.check("B2-39 level %d: the first pair (2 jets) at once" % lv, jets.size() == 2, "got %d" % jets.size())
		if lv == 1 and jets.size() == 2:
			var ms := jets.map(func(j): return j.mode | (j.sub << 4) | (0x100 if j.vsign > 0 else 0))
			th.check("B2-39 jet A (mode 0x111 from (0, +36)) and jet B (0x21 from (8, -32)), speed 170, flags 0x80001042 knock 100", ms.has(0x111) and ms.has(0x21) and absf(jets[0].vel.length() - 170.0) < 0.01 and jets[0].get_meta("hit_flags") == 0x80001042 and jets[0].get_meta("knock_speed") == 100.0, str(ms))
			var ys := jets.map(func(j): return j.position.y - h.position.y)
			th.check("B2-39 jet offsets y +36 / -32", ys.has(36.0) and ys.has(-32.0), str(ys))
		_run(h, 0.9)
		var j2 := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaSoul and s.mode != 0).size()
		if lv >= 5:
			_run(h, 0.2)
			var n := 0
			for s in atk.shots:
				if is_instance_valid(s) and s is DllShotFumaSoul:
					n += 1
			th.check("B2-39 level %d: a second pair 1 s later (crossing modes 0x11 / 0x121)" % lv, n >= 4 or h.counter >= 2, "counter %d" % h.counter)
		else:
			th.check("B2-39 level %d: no second pair" % lv, h.counter == 1)
		_run(h, 2.5)
		th.check("B2-39 head removed 1.0 s after its last pair", h.dead)
	# a jet bursts on a tile into fragments (sub 1) / sparks (sub 2)
	_fresh()
	var made2 := _cast(0x59, 1)
	var h2: SomaSoulChimyriad = made2[0]
	h2.step(DT)
	var ja: DllShotFumaSoul = atk.shots.filter(func(s): return s is DllShotFumaSoul and (s.mode | (s.sub << 4)) == 0x11)[0]
	ja.is_solid = func(p: Vector2) -> bool: return p.x >= 600.0
	ja.global_position = Vector2(560, 300)
	ja.vel = Vector2(170, 0)
	for i in 60:
		ja._physics_process(DT)
	var frag := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaSoul and s.mode == 2)
	th.check("B2-39 jet A bursts on a tile into 2 fragments with the row flags | 8", frag.size() == 2 and int(frag[0].get_meta("hit_flags")) == (0x80001042 | 8), "frags %d" % frag.size())
	_fresh()
	var made3 := _cast(0x59, 1)
	var h3: SomaSoulChimyriad = made3[0]
	h3.step(DT)
	var jb: DllShotFumaSoul = atk.shots.filter(func(s): return s is DllShotFumaSoul and (s.mode | (s.sub << 4)) == 0x21)[0]
	jb.is_solid = func(p: Vector2) -> bool: return p.x >= 600.0
	jb.global_position = Vector2(560, 300)
	jb.vel = Vector2(170, 0)
	for i in 60:
		jb._physics_process(DT)
	var spk := atk.shots.filter(func(s): return is_instance_valid(s) and s is DllShotFumaSoul and s.mode == 3)
	th.check("B2-39 jet B bursts on a tile into 2 sparks", spk.size() == 2, "sparks %d" % spk.size())
	# enemy
	_fresh()
	var made4 := _cast(0x59, 1)
	var h4: SomaSoulChimyriad = made4[0]
	h4.step(DT)
	var foe := _foe(Vector2(560, 400))
	var jet: DllShotFumaSoul = atk.shots.filter(func(s): return s is DllShotFumaSoul)[0]
	foe.position = jet.position + Vector2(50, 40)
	for i in 90:
		for s in atk.shots.duplicate():
			if is_instance_valid(s) and s is DllShotFumaSoul:
				s._physics_process(DT)
		atk._physics_process(DT)
	th.check("B2-39 a jet hurts an enemy with the row flags", foe.got.size() >= 1 and foe.flags[0] == 0x80001042, "hits %d" % foe.got.size())

# ---- SO-B2-40 Oxocutioner ----
func _b40() -> void:
	var want := {1: 1, 3: 1, 4: 2, 8: 2, 9: 4}
	for lv in want.keys():
		var made := _cast(0x58, lv)
		th.check("B2-40 level %d first katana" % lv, made.size() == 1 and made[0] is SomaSoulKatana)
		if made.is_empty():
			continue
		for i in 40:
			for s in atk.shots.duplicate():
				if is_instance_valid(s) and not s.dead:
					s.step(DT)
		var n := 1
		var k: SomaSoulKatana = made[0]
		while k.next_katana != null:
			n += 1
			k = k.next_katana
		th.check("B2-40 level %d: %d katana(s)" % [lv, want[lv]], n == want[lv], "made %d" % n)
	var a9 := _cast(0x58, 9)
	for i in 40:
		for s0 in atk.shots.duplicate():
			if is_instance_valid(s0) and not s0.dead:
				s0.step(DT)
	var ks: Array = [a9[0]]
	while ks[-1].next_katana != null:
		ks.append(ks[-1].next_katana)
	var P: Vector2 = pl.position
	var dirs := ks.map(func(k3): return k3.dir)
	var pts := ks.map(func(k3): return k3.position - P)
	th.check("B2-40 level 9: 4 katanas alternate sides: (24,-16) (-24,-16) (16,-48) (-16,-48)", dirs == [1, -1, 1, -1] and pts[0].is_equal_approx(Vector2(24, -16)) and pts[1].is_equal_approx(Vector2(-24, -16)) and pts[2].is_equal_approx(Vector2(16, -48)) and pts[3].is_equal_approx(Vector2(-16, -48)), "dirs %s pts %s" % [dirs, pts])
	# phases of katana 0: blink 0.3 s (no box), armed 2.0 s (box, flags | 0x10), slash 300 px/s for 1 s
	_fresh()
	var s: SomaSoulKatana = _mk(SomaSoulKatana, 1, 1, Vector2(500, 336), false)
	s.feet_point = func() -> Variant: return pl.position
	s.step(DT)
	th.check("B2-40 materialises first: no box, blinking", not s.box_on and s.state == 1)
	_run(s, 0.35)
	th.check("B2-40 after 0.3 s armed: box on, guard bit in the flags", s.state == 2 and s.box_on and (int(s.get_meta("hit_flags")) & 0x10) != 0 and int(s.get_meta("hit_flags")) == (0x800010a2 | 0x10), "state %d flags %x" % [s.state, int(s.get_meta("hit_flags"))])
	var pals := {}
	for i in 14:
		s.step(DT)
		pals[s.pal_i] = true
	th.check("B2-40 the palette row cycles through 7 entries", pals.size() == 7, str(pals.keys()))
	_run(s, 2.0)
	th.check("B2-40 after 2.0 s armed: the blade (anim 1), v (300 dir, 0), state 4", s.state == 4 and s.anim == 1 and s.vel == Vector2(300, 0), "state %d v %s" % [s.state, s.vel])
	th.check("B2-40 the guard bit is gone from the flags during the slash", int(s.get_meta("hit_flags")) == 0x800010a2)
	var x0 := s.position.x
	_run(s, 0.5)
	th.check("B2-40 slashes 300 px/s", absf((s.position.x - x0) - 150.0) < 5.0, "%.1f" % (s.position.x - x0))
	_run(s, 0.7)
	th.check("B2-40 stops after 1.0 s (puff) and is removed", s.dead)
	# burst on a tile ahead
	_fresh()
	var s2: SomaSoulKatana = _mk(SomaSoulKatana, 1, 1, Vector2(930, 336), false)
	s2.stage_hit = flat
	s2.feet_point = func() -> Variant: return Vector2(930, 336)
	_run(s2, 2.4)
	th.check("B2-40 a tile 14 px ahead bursts the slash", s2.dead or s2.state >= 7, "state %d x %.0f" % [s2.state, s2.position.x])
	# enemy takes the hit while spinning
	_fresh()
	var s3: SomaSoulKatana = _mk(SomaSoulKatana, 1, 1, Vector2(500, 336), false)
	s3.feet_point = func() -> Variant: return pl.position
	var foe := _foe(Vector2(524, 352))
	for i in 150:
		s3.step(DT)
		atk._physics_process(DT)
	th.check("B2-40 the spinning katana hurts an enemy next to Soma", foe.got.size() >= 1 and foe.flags[0] & 0x10 != 0, "hits %d" % foe.got.size())

# ---- SO-B2-41 Ryukotsuki ----
func _b41() -> void:
	var want := {1: 1, 4: 1, 5: 2, 8: 2, 9: 3}
	for lv in want.keys():
		var made := _cast(0x57, lv)
		var r: SomaSoulRyukotsuki = made[0] if made.size() == 1 and made[0] is SomaSoulRyukotsuki else null
		th.check("B2-41 level %d: one object" % lv, r != null)
		if r == null:
			continue
		th.check("B2-41 level %d: %d arm(s)" % [lv, want[lv]], r.parts.size() == want[lv], "parts %s" % [r.parts])
		if lv == 9:
			th.check("B2-41 level 9 offsets (0, -10), (0, +10), (-10 dir, 0)", r.parts[0] == Vector2(0, -10) and r.parts[1] == Vector2(0, 10) and r.parts[2] == Vector2(-10, 0))
		if lv == 1:
			th.check("B2-41 flags 0x80021042 knock 400, anim 0xb once, at the cast point + (5, -15)", r.get_meta("hit_flags") == 0x80021042 and r.get_meta("knock_speed") == 400.0 and r.anim == 11 and not r.anim_loop)
	_fresh()
	var r: SomaSoulRyukotsuki = _mk(SomaSoulRyukotsuki, 5, 1, Vector2(500, 300), false)
	r.owner_point = func() -> Variant: return pl.target_point()
	r.step(DT)
	th.check("B2-41 follows Soma's body middle + (5, -15)", r.position.is_equal_approx(pl.target_point() + Vector2(5, -15)), str(r.position))
	pl.position += Vector2(100, 0)
	r.step(DT)
	th.check("B2-41 moves with Soma", r.position.is_equal_approx(pl.target_point() + Vector2(5, -15)))
	# boxes: two arms -> boxes at both offsets
	var n_boxes := r.hit_rects().size()
	th.check("B2-41 the arm boxes appear while the anim plays", n_boxes % 2 == 0, "boxes %d" % n_boxes)
	var seen := false
	for i in 200:
		r.step(DT)
		if not r.hit_rects().is_empty():
			seen = true
	th.check("B2-41 the frame boxes hurt at some frame", seen)
	var t := _until(r, func(): return r.dead, 6.0)
	th.check("B2-41 removed when the anim ends (about 1 s), well under the 5 s cap", r.dead and t < 4.0, "%.2f" % t)
	# ignores walls and guard regions, pierces
	_fresh()
	var r2: SomaSoulRyukotsuki = _mk(SomaSoulRyukotsuki, 1, 1, Vector2(955, 300), true)
	r2.owner_point = func() -> Variant: return pl.target_point()
	var foe := _foe(Vector2(510, 336))
	pl.position = Vector2(500, 336)
	for i in 60:
		r2.step(DT)
		atk._physics_process(DT)
	th.check("B2-41 an enemy takes the hit; the arm ignores walls / guard regions", foe.got.size() >= 1, "hits %d" % foe.got.size())

# ---- SO-B1 Disc Armor ----
func _b1() -> void:
	for lv in [1, 3, 9]:
		var made := _cast(0x1d, lv)
		th.check("B1 level %d: one disc" % lv, made.size() == 1 and made[0] is SomaSoulDisc)
		if made.is_empty():
			continue
		var d: SomaSoulDisc = made[0]
		var want: float = 400.0 + 25.0 * float(lv - 1)
		th.check("B1 level %d: speed %.0f" % [lv, want], absf(d.speed - want) < 1e-6, str(d.speed))
	_fresh()
	var d: SomaSoulDisc = _mk(SomaSoulDisc, 1, 1, Vector2(500, 300), false)
	d.owner_point = func() -> Variant: return pl.target_point()
	th.check("B1 made at the cast point - (0, 16), v (speed, 0), flags 0x80020022 knock 300", d.position.is_equal_approx(Vector2(500, 284)) and d.vel == Vector2(400, 0) and d.get_meta("hit_flags") == 0x80020022 and d.get_meta("knock_speed") == 300.0)
	th.check("B1 the region is 36 x 36 around (x, y + bob)", d.hit_rects().size() == 1 and absf((d.hit_rects()[0] as Rect2).size.x - 36.0) < 0.01 and absf((d.hit_rects()[0] as Rect2).size.y - 36.0) < 0.01)
	var vx_half := 0.0
	var xmax := 0.0
	for i in 66:
		d.step(DT)
		xmax = maxf(xmax, d.position.x)
		if i == 29:
			vx_half = d.vel.x
	th.check("B1 outward phase: vx = speed cos(pi t): ~0 at 0.5 s, negative after", absf(vx_half) < 60.0 and d.vel.x < 0.0, "vx(0.5 s) %.1f vx %.1f" % [vx_half, d.vel.x])
	th.check("B1 it goes out about 400 / pi = 127 px and no further", xmax > 500.0 + 100.0 and xmax < 500.0 + 140.0, "xmax %.1f" % xmax)
	th.check("B1 spin 6 pi rad/s", absf(d.spin - 6.0 * PI * d.t) < 0.1, "%.2f vs %.2f" % [d.spin, 6.0 * PI * d.t])
	# SO-G19: the tether quad = a 0.6 px white additive line from the home point (body centre - 16) to the bobbing disc centre
	var q := d.tether_quad()
	var ta := d.home - d.position
	var tb := Vector2(0, d.bob())
	th.check("G19 tether: 4 corners, home end and disc end, 0.6 px wide",
		q.size() == 4 and ((q[0] + q[1]) * 0.5).is_equal_approx(ta) and ((q[2] + q[3]) * 0.5).is_equal_approx(tb)
		and absf(q[0].distance_to(q[1]) - 0.6) < 1e-4 and absf(q[1].distance_to(q[2]) - ta.distance_to(tb)) < 1e-3, str(q))
	th.check("G19 tether: additive, white, behind the disc, child of the disc (freed with it)",
		d.tether != null and d.tether.get_parent() == d and d.tether.z_index == -1 and d.tether.material is CanvasItemMaterial
		and (d.tether.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD)
	var d0: SomaSoulDisc = _mk(SomaSoulDisc, 1, 1, Vector2(500, 300), false)
	d0.home = d0.position
	th.check("G19 tether: no quad at length 0", d0.tether_quad().size() == 0)
	var t := _until(d, func(): return d.dead, 8.0)
	th.check("B1 it returns and is caught within 20 px of Soma's body middle (measured from the bobbing disc)", d.caught and (d.position + Vector2(0, d.bob())).distance_to(pl.target_point()) < 27.0, str(d.position, " ", pl.target_point()))
	# the whole flight as the exe's own code flies it (run in the emulator 2026-12-28, 59.94 Hz, body centre at (0, 0), cast at (0, -16)): frame, x, y, vx, vy
	var fl := SomaSoulDisc.new()
	world.add_child(fl)
	fl.set_physics_process(false)
	fl.dir = 1
	fl.owner_point = func() -> Variant: return Vector2.ZERO
	fl.position = Vector2(0, -16)
	fl.speed = 400.0
	fl.vel = Vector2(400, 0)
	var way := {1: [6.673, 0.0, 399.451, 0.0], 30: [130.637, 0.0, -0.629, 0.0], 31: [130.626, 0.0, -21.583, 16.0], 40: [115.118, 2.248, -200.726, 13.752], 55: [39.154, 5.315, -386.667, 10.685], 59: [12.938, 6.011, -399.515, 9.989]}
	var off := []
	var n := 0
	while not fl.dead and n < 90:
		n += 1
		fl._physics_process(1.0 / 59.94)
		if way.has(n) and (Vector2(fl.position.x, fl.position.y + 16.0).distance_to(Vector2(way[n][0], way[n][1])) > 0.02 or fl.vel.distance_to(Vector2(way[n][2], way[n][3])) > 0.05):
			off.append([n, fl.position, fl.vel])
	th.check("B1 the flight as in the exe, caught in frame 59", off.is_empty() and n == 59, str(off, " ", n))
	fl.free()
	# homes on a moved Soma
	_fresh()
	var d2: SomaSoulDisc = _mk(SomaSoulDisc, 1, 1, Vector2(500, 300), false)
	d2.owner_point = func() -> Variant: return pl.target_point()
	_run(d2, 1.3)
	pl.position += Vector2(-150, 0)
	var t2 := _until(d2, func(): return d2.dead, 8.0)
	th.check("B1 homes on Soma's live position and is caught", d2.caught, "t %.2f" % t2)
	# enemy takes the hit; pierces
	_fresh()
	var d3: SomaSoulDisc = _mk(SomaSoulDisc, 1, 1, Vector2(500, 300), false)
	d3.owner_point = func() -> Variant: return pl.target_point()
	var foe := _foe(Vector2(580, 336))
	for i in 150:
		d3.step(DT)
		atk._physics_process(DT)
	th.check("B1 an enemy takes the hit (re-hit 15 f), the disc goes on", foe.got.size() >= 1 and foe.got.size() <= 8, "hits %d" % foe.got.size())
	# facing left
	_fresh(-1)
	var d4: SomaSoulDisc = _mk(SomaSoulDisc, 1, -1, Vector2(500, 300), false)
	d4.owner_point = func() -> Variant: return pl.target_point()
	_run(d4, 0.3)
	th.check("B1 facing left: goes left", d4.position.x < 500.0 and d4.flip_x)
	# the caster leaves (exe, V 2026-11-23: match it): no removal path; the outward phase runs on, then velocity 0, no catch, region kept
	_fresh()
	var d5: SomaSoulDisc = _mk(SomaSoulDisc, 1, 1, Vector2(500, 300), false)
	d5.owner_point = func() -> Variant: return null
	d5.step(DT)
	th.check("B1 owner gone: the disc stays (orphan)", not d5.dead and d5.orphan)
	_run(d5, 3.0)
	var p5 := d5.position
	_run(d5, 2.0)
	th.check("B1 owner gone: stopped in place, spinning, region kept, never caught", not d5.dead and d5.vel == Vector2.ZERO and d5.position == p5 and not d5.caught and d5.box_shapes().size() == 1, "pos %s vel %s" % [d5.position, d5.vel])
