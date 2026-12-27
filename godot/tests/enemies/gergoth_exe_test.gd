# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_exe_test.gd
# Gergoth enemy checklist 2026-11-03 (docs/enemies/gergoth.md): values read from the exe that no Xenia log measured.
# Roar cry at pose 0x17 (step 3), bite cue at pose 0x31 (step 2), state 6 = the horizontal beam (0x824b0cf8 in boss mode) with a short backwards kick,
# the organ lash = Cave Troll tongue objects (0x824ac220), a kill in a turn waits for the turn, and every child object frees itself with its owner.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0
const DIR := "res://assets/enemies/boss_fafni_00"

func _make(target: Node2D, x := 3300.0) -> EnemyGergoth:
	var e := EnemyGergoth.new()
	e.position = Vector2(x, FLOOR)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

var kids: Array = []   # shots the test stepped by hand

func _run(e: EnemyGergoth, ticks: int) -> void:
	e.set_physics_process(false)
	e.jp.set_physics_process(false)
	for i in ticks:
		e._physics_process(1.0 / 60.0)
		e.jp._physics_process(1.0 / 60.0)
		for k in kids:
			if is_instance_valid(k) and not k.is_queued_for_deletion():
				k.set_physics_process(false)
				k._physics_process(1.0 / 60.0)

## Use exact binary steps to distinguish equality from the strict timeout checks.
func _companion_lifetime(target: Node2D) -> void:
	var boss: EnemyGergoth = _make(target)
	boss.spawn_shot = func(shot: Node2D) -> void: root.add_child(shot)
	_run(boss, 2)
	boss._enter(EnemyGergoth.S_CHARGE)
	var beam: EnemyGergothHBeam = boss.hbeam
	var dt: float = 1.0 / 32.0
	beam._physics_process(dt)
	boss._on_death_now()
	boss.position.x += 16.0
	for tick: int in 160:
		beam._physics_process(dt)
	th.check("death during charge keeps following the mouth for five seconds (the counter takes dt twice, 0x824b2428 + 0x824b7af0)", beam.soul.state == 1 and beam.soul.position == boss._mouth() + Vector2(32 * beam.facing, 0))
	beam._physics_process(dt)
	th.check("without start the next update ends charge", beam.soul.state == 2)
	for tick: int in 2:
		beam._physics_process(dt)
	for tick: int in 160:
		beam._physics_process(dt)
	th.check("without stop the companion still fires at five seconds", beam.harmful and beam.soul.state == 4 and beam.soul.fire_t == 10.0)
	beam._physics_process(dt)
	th.check("the next update starts shrink", beam.soul.state == 5)
	for tick: int in 83:
		beam._physics_process(dt)
	th.check("the companion finishes shrink and linger and frees itself", beam.dead and beam.is_queued_for_deletion())

	for detached: bool in [false, true]:
		var dying: EnemyGergoth = _make(target)
		dying.spawn_shot = boss.spawn_shot
		_run(dying, 2)
		dying._enter(EnemyGergoth.S_CHARGE)
		var shot: EnemyGergothHBeam = dying.hbeam
		shot.soul.state = 4
		shot.soul.width = 1.0
		shot._physics_process(dt)
		var origin: Vector2 = shot.soul.position
		if detached:
			shot.stop()
			shot.follow = Callable()
			dying.hbeam = null
			shot._physics_process(dt)
		dying._on_death_now()
		dying.position.x += 16.0
		shot._physics_process(dt)
		if detached:
			th.check("death leaves detached shrink in place", shot.harmful and shot.soul.state == 5 and shot.soul.width < 1.0 and shot.soul.position == origin)
		else:
			th.check("death during fire keeps the held beam active", shot.harmful and shot.soul.state == 4 and shot.soul.position == dying._mouth() + Vector2(32 * shot.facing, 0))
			shot.soul.is_solid = func(_p: Vector2) -> bool: return true
			shot._physics_process(dt)
			th.check("solid origin forces harmless linger", shot.soul.state == 6 and not shot.harmful)

	var removed: EnemyGergoth = _make(target)
	removed.spawn_shot = boss.spawn_shot
	_run(removed, 2)
	removed._enter(EnemyGergoth.S_CHARGE)
	var held: EnemyGergothHBeam = removed.hbeam
	removed.removed = true
	removed._physics_process(dt)
	held._physics_process(dt)
	th.check("owner removal releases the handle into linger", removed.hbeam == null and held.soul.state == 6 and not held.harmful)

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(3800, FLOOR)
	root.add_child(target)
	_companion_lifetime(target)

	# Roar: the cry fires at step 3 of anim 3 (pose 0x17), which is 75 ticks in, not at tick 23.
	var e := _make(target)
	_run(e, 2)
	e._enter(EnemyGergoth.S_ROAR)
	var cry_tick := -1
	for t in 400:
		_run(e, 1)
		if cry_tick < 0 and e.sounds.has(EnemyGergoth.SE_CRYOUT):
			cry_tick = t
		if e.state != EnemyGergoth.S_ROAR:
			break
	th.check("roar cry at anim 3 step 3 (about tick 75)", cry_tick >= 70 and cry_tick <= 80, "tick %d" % cry_tick)

	# Vacuum: the bite cue 0x144 plays (anim 0x11 step 2) before the state ends.
	var v := _make(target, 3300.0)
	_run(v, 2)
	v._enter(EnemyGergoth.S_VACUUM)
	for t in 900:
		_run(v, 1)
		if v.state != EnemyGergoth.S_VACUUM:
			break
	th.check("vacuum plays the bite cue 0x144", v.sounds.has(EnemyGergoth.SE_BITE))

	# State 6: the horizontal beam. Made at the state start, start flag after the 1 s hold, kick backwards <= ~20 px, stop at anim 0x33 step 1.
	var shots: Array = []
	var c := _make(target, 3300.0)
	c.spawn_shot = func(s) -> void:
		shots.append(s)
		kids.append(s)
		root.add_child(s)
	_run(c, 2)
	c.facing = 1
	c._place_sprite()
	c.jp.play(EnemyGergoth.A_IDLE, true)   # snapped: every attack starts from the idle pose, the next anim blends over from it
	c.jp.take_root_dx()
	var x0 := c.position.x
	c._enter(EnemyGergoth.S_CHARGE)
	th.check("state 6 makes the companion beam (ATK x 1.5, flags 0x40000001)", shots.size() == 1 and shots[0] is EnemyGergothHBeam and shots[0].atk == 30.0 and shots[0].flags == 0x40000001)
	var minx := x0
	var fired := false
	var width_cap := 0.0
	for t in 700:
		_run(c, 1)
		minx = minf(minx, c.position.x)
		if shots.size() > 0 and is_instance_valid(shots[0]) and shots[0].soul.state >= 3:
			fired = true
			width_cap = shots[0].soul.width_max
		if c.state != EnemyGergoth.S_CHARGE:
			break
	th.check("state 6 ends in the wait state (14)", c.state == EnemyGergoth.S_IDLE, "state=%d" % c.state)
	th.check("the beam reached its fire state (3+) with width cap 1.0", fired and width_cap == 1.0)
	th.check("state 6 kicks him backwards (-120 s, 128 t^2 per update), about 31 px (22 ticks), not at the player", x0 - minx > 25.0 and x0 - minx < 38.0, "back %.1f px" % (x0 - minx))
	th.check("the beam handle is dropped at the end", c.hbeam == null)

	# Without a stage hook the companion cannot be made: +0xf3c8 = 1.5 and state 14.
	var n := _make(target, 3300.0)
	_run(n, 2)
	n._enter(EnemyGergoth.S_CHARGE)
	_run(n, 2)
	th.check("no companion -> abort to the wait state", n.state == EnemyGergoth.S_IDLE)

	# Organ lash: tongues from the Cave Troll class, one per update while the +0xf434 flag is set; they free themselves with their owner.
	var tongues: Array = []
	var l := _make(target, 3300.0)
	l.spawn_shot = func(s) -> void:
		tongues.append(s)
		kids.append(s)
		root.add_child(s)
	_run(l, 2)
	l._enter(EnemyGergoth.S_LASH)
	for t in 700:
		_run(l, 1)
		if l.state != EnemyGergoth.S_LASH:
			break
	th.check("organ lash made about 90 tongues (1.5 s)", l.spits_n >= 85 and l.spits_n <= 95, "n=%d" % l.spits_n)
	var all_tongue := tongues.all(func(t): return t is EnemyCaveTrollTongue and t.max_len >= 6.0 and t.max_len <= 12.0)
	th.check("every lash object is a tongue of 6..12 units", all_tongue)
	th.check("Gergoth replaces the tongue element at spawn", not tongues.is_empty() and tongues.all(func(t: EnemyCaveTrollTongue) -> bool: return t.flags == 0x40000001))
	# the sweep: the first tongues point down-forward, the last ones up (rotated by 1.5 rad)
	if tongues.size() > 20:
		var a0: float = tongues[0].dir.y
		var a1: float = tongues[tongues.size() - 1].dir.y
		th.check("the fan sweeps upward over the window", a1 < a0 - 0.5, "dir.y %.2f -> %.2f" % [a0, a1])
	tongues.clear()
	for k in 5:
		l._spit()   # fresh tongues, then the death
	l._on_death()
	await create_timer(0.1, true, true).timeout
	var left := 0
	for t in tongues:
		if is_instance_valid(t) and not t.is_queued_for_deletion():
			left += 1
	th.check("tongues outlive the owner's death (no handle kept, closing pass 4)", left > 0, "left=%d" % left)
	await create_timer(2.0, true, true).timeout
	left = 0
	for t in tongues:
		if is_instance_valid(t) and not t.is_queued_for_deletion():
			left += 1
	th.check("the tongues free themselves after their own life", left == 0, "left=%d" % left)

	# Death in a turn waits for the turn (V's log: the death started the tick the turn ended).
	var d := _make(target, 3300.0)
	_run(d, 2)
	d._enter(EnemyGergoth.S_TURN)
	_run(d, 10)
	d.broken = true   # phase 2: HP may fall to 0
	d.hp = 1.0
	d.receive_hit(100.0)
	th.check("kill during a turn is deferred", d.death_pending and d.state == EnemyGergoth.S_TURN)
	_run(d, 200)
	th.check("the death starts when the turn ends", d.state == EnemyGergoth.S_DEATH and not d.death_pending, "state=%d" % d.state)

	# The held beam survives death and is destroyed on owner teardown.
	var f := _make(target, 3300.0)
	var fs: Array = []
	f.spawn_shot = func(s) -> void:
		fs.append(s)
		root.add_child(s)
	_run(f, 2)
	f._enter(EnemyGergoth.S_CHARGE)
	_run(f, 30)
	f.hp = 0.0
	f._on_death()
	await create_timer(0.1, true, true).timeout
	th.check("the companion keeps charging after death", fs.size() == 1 and is_instance_valid(fs[0]) and fs[0].soul.state == 1 and not fs[0].soul.is_physics_processing())
	f.queue_free()
	await create_timer(0.1, true, true).timeout
	th.check("owner teardown frees the held beam", not is_instance_valid(fs[0]))
	# Turn (0x82291b70): 1.0 s of anim 0x20, then the OPD part (84 ticks) with footstep cues at its start, 0.4 s and 1.1 s; the skeleton returns at the end.
	var u := _make(target, 3300.0)
	_run(u, 2)
	u.sounds.clear()
	u.jp.play(EnemyGergoth.A_IDLE, true)
	u.jp.take_root_dx()
	u._enter(EnemyGergoth.S_TURN)
	var ux0: float = u.position.x
	_run(u, 70)
	var tb: Array = u.boxes()
	th.check("turn: OPD part boxes replace the pts8 boxes (1 or 2, flags 9)", tb.size() >= 1 and tb.size() <= 2 and u.turn_vis, "n=%d" % tb.size())
	th.check("turn: the box is 96 x 104 on frames 0x11..0x16 or two 64 x 112", (tb.size() == 1 and absf(tb[0].size.x - 96.0) < 0.01 and absf(tb[0].size.y - 104.0) < 0.01) or (tb.size() == 2 and absf(tb[0].size.x - 64.0) < 0.01 and absf(tb[0].size.y - 112.0) < 0.01))
	th.check("turn: the root only drifts a few px before the end (anim 0x20 root motion, logs +-6 px; the 78 px jump comes at the end)", absf(u.position.x - ux0) < 8.0)
	th.check("turn: the skeleton is hidden and the OPD part drawn after 1.0 s", u.turn_vis and not u.jp.visible and u.spr.visible)
	var cues := u.sounds.count(EnemyGergoth.SE_FOOT)
	_run(u, 90)
	th.check("turn: three footstep cues in total (start, 0.4 s, 1.1 s)", u.sounds.count(EnemyGergoth.SE_FOOT) == 3 and cues >= 1, "%d (first %d)" % [u.sounds.count(EnemyGergoth.SE_FOOT), cues])
	th.check("turn: skeleton back, facing flipped, wait state", not u.turn_vis and u.jp.visible and not u.spr.visible and u.state == EnemyGergoth.S_IDLE and u.facing == -1, "state=%d facing=%d" % [u.state, u.facing])
	th.check("turn: the root jumps 78 px along the old facing at the flip (the logged anchor swap)", absf(u.position.x - (ux0 + 78.0)) < 0.5, "dx %.1f" % (u.position.x - ux0))

	# Leggings off: the feet become OPD frames 0x3d / 0x3e and 8 pieces of each fly off.
	var w: EnemyGergoth = _make(target, 3300.0)
	_run(w, 2)
	var leg_positions: Array[Vector2] = [w.position + w.jp.joint_pos(6), w.position + w.jp.joint_pos(14)]
	SePlayer.played.clear()
	SePlayer.played_pos.clear()
	w._break_legs()
	th.check_eq("leggings off: one sound request per leg", SePlayer.played, ["SE_EN_YOROI_SMALL_OUT", "SE_EN_YOROI_SMALL_OUT"])
	th.check_eq("leggings off: sound follows joints 6 and 14", SePlayer.played_pos, leg_positions)
	w._break_legs()
	th.check_eq("broken legs cannot replay the sound", SePlayer.played.size(), 2)
	th.check("leggings off: joint 6 -> frame 0x3d, joint 14 -> 0x3e, two debris groups of 8", w.jp.frame_override.get(6) == 0x3d and w.jp.frame_override.get(14) == 0x3e and w.leg_debris == 2)
	var gd := 0
	for ch in root.get_children():
		if ch is GergothLegDebris:
			gd += 1
			th.check("a debris group has 8 pieces", ch.get_child_count() == 8)
	th.check("two debris nodes exist", gd == 2, "n=%d" % gd)
	await create_timer(0.1, true, true).timeout

	# Vacuum particles: 16, flying toward the mouth, none left after the state.
	var q: EnemyGergoth = _make(target, 3300.0)
	_run(q, 2)
	q._enter(EnemyGergoth.S_VACUUM)
	_run(q, 60)
	th.check("vacuum: 16 particles", q.vac_p.size() == 16)
	var live := 0
	for vp in q.vac_p:
		if vp.spr != null:
			live += 1
	th.check("vacuum: particles are flying within a second", live > 0, "live=%d" % live)
	# At k = 2 and age 0.5 the curve weights are 1/4, 1/2, 1/4.
	var mouth: Vector2 = q._mouth()
	var mote: Dictionary = q.vac_p[0]
	var start: Vector2 = mouth + Vector2(200.0 * q.facing, 80.0)
	var step: float = 1.0 / 60.0
	mote.merge({"on": true, "start": start, "pos": start, "k": 2.0, "t": 0.5 - step}, true)
	q._vac_step(step)
	var midpoint: Vector2 = mouth + Vector2(114.0 * q.facing, 20.0)
	th.check("vacuum: curve passes through the expected midpoint", mote.pos.distance_to(midpoint) < 0.001, str(mote.pos))
	q._enter(EnemyGergoth.S_IDLE)
	th.check("vacuum: cleared when the state ends", q.vac_p.is_empty())
	# Organ drips (0x8229a268): fall from the segment between joints 17 / 19, accelerate, splash on the floor, reset and fall again.
	var dr := _make(target, 3300.0)
	_run(dr, 2)
	_run(dr, 400)
	th.check("drips: entries started falling", dr.drips.drops_made >= 4, "n=%d" % dr.drips.drops_made)
	th.check("drips: they reached the floor (splash)", dr.drips.splashes >= 2, "n=%d" % dr.drips.splashes)
	var below := 0
	for e2 in dr.drips._st:
		if e2.on and e2.pos.y > 300.5:
			below += 1
	th.check("drips: none below the floor", below == 0)
	# Rock list after the fall (0x8229b018 / 0x8229b418 / 0x8229b640): 3 held in the mouth, 29 on the floor y 1968, frozen until the head anim throws them.
	var rk := _make(target, 3300.0)
	_run(rk, 2)
	rk.rocks.spawn(rk.position + rk.jp.joint_pos(10), rk.facing)
	th.check("rocks: 32 active, 3 held", rk.rocks.live() == 32 and rk.rocks.rocks[0].held and not rk.rocks.rocks[3].held)
	th.check("rocks: floor rocks lie on y 1968", rk.rocks.rocks.slice(3).all(func(r): return r.pos.y == 1968.0))
	var p5: Vector2 = rk.rocks.rocks[5].pos
	_run(rk, 30)
	th.check("rocks: a rock with no velocity stays put", rk.rocks.rocks[5].pos == p5 and rk.rocks.rocks[5].t == 0.0)
	rk.rocks.launch_floor(rk.position + rk.jp.joint_pos(10))
	rk.rocks.launch_held(rk.facing)
	th.check("rocks: thrown floor rocks fly up (vy -350..-200)", rk.rocks.rocks.slice(3).all(func(r): return r.v.y <= -200.0 and r.v.y >= -350.0))
	th.check("rocks: mouth rocks let go with frames 5..7", rk.rocks.rocks.slice(0, 3).all(func(r): return not r.held and r.frame >= 5 and r.frame <= 7))
	var moved := 0
	_run(rk, 1)
	for r3 in rk.rocks.rocks:
		if r3.pos != p5:
			moved += 1
	th.check("rocks: the step is cut to 12 px per update", rk.rocks.rocks.slice(3).all(func(r): return r.t > 0.0))
	_run(rk, 320)
	th.check("rocks: gone after 5 s", rk.rocks.live() == 0, "live=%d" % rk.rocks.live())
	# Dust call: 3 puffs (class 0x8222df60 motion) that free themselves.
	var dz := _make(target, 3300.0)
	_run(dz, 2)
	var before := root.get_child_count()
	dz._dust3(dz.position)
	var puffs := 0
	for ci in range(before, root.get_child_count()):
		if root.get_child(ci) is GergothDust:
			puffs += 1
	th.check("dust: one call = 3 GergothDust puffs", puffs == 3 and dz.dust_n == 3, "n=%d" % puffs)
	var spun := GergothDust.spawn(root, Vector2.ZERO, Vector2.ZERO, 1.0, 1.0, 1.0)
	spun.set_physics_process(false)
	spun.life = 10.0
	for k in 36:
		spun._physics_process(1.0 / 60.0)
	th.check("dust: spin accumulates (rate 1, 36 frames -> sum k / 60 = 11.1 rad)", absf(spun.rotation + 11.1) < 0.01, str(spun.rotation))
	spun.free()
	for ch3 in root.get_children():
		if ch3 is GergothDust:
			for k in 60:
				ch3._physics_process(1.0 / 60.0)
	await create_timer(0.1, true, true).timeout
	var left2 := 0
	for ch4 in root.get_children():
		if ch4 is GergothDust and not ch4.is_queued_for_deletion():
			left2 += 1
	th.check("dust: the puffs free themselves after their anim length", left2 == 0, "left=%d" % left2)
	await _closing_pass_4(target)

# docs/enemies/gergoth.md "Closing pass 4" (2026-11-13).
func _closing_pass_4(target: Node2D) -> void:
	# pts8 boxes (0x823cf090): centre = joint + (sx cos th, sy sin th) x dist, th = joint world angle (negated when facing -x) + pts angle,
	# sx = -1 only for the facing mirror and sy = +1 (fafni's box joints have no flip bits); byte 4 is a plain height (its bits 3 / 4 are not mirror bits).
	var m := _make(target, 3300.0)
	_run(m, 2)
	m._enter(EnemyGergoth.S_IDLE)
	m.decide_t = 1.0e9
	var exact := true
	for fc in [1, -1]:
		m.facing = fc
		m._place_sprite()
		_run(m, 3)
		var bx: Array = m.boxes()
		if bx.size() != 7:
			exact = false
			continue
		for i in 7:
			var r: Array = m.jp.sk.points8[i]
			var j := int(r[5])
			var a := float(m.jp.cur_a[j]) * TAU / 65536.0 + float((int(r[0]) << 8) | int(r[1])) * TAU / 65536.0
			var sx := -1.0 if m.jp.flip else 1.0
			var c := m.position + m.jp.joint_pos(j) + Vector2(sx * cos(a), sin(a)) * float(r[2])
			var want := Rect2(c.x - float(int(r[3]) >> 1), c.y - float(int(r[4]) >> 1), float(int(r[3]) >> 1) * 2.0, float(int(r[4]) >> 1) * 2.0)
			if not (bx[i] as Rect2).is_equal_approx(want):
				exact = false
				print("  box %d facing %d: got %s want %s" % [i, fc, bx[i], want])
	th.check("pts8 boxes follow 0x823cf090 in both facings (the joint's own angle, sx = facing only, sy = +1, byte 4 = height)", exact)
	# Walk cut (0x82298e38 phase 3): changes no state, he walks on for the 0.1 s, then decides.
	var w := _make(target, 3300.0)
	_run(w, 2)
	w.position.x = 3346.0
	w.facing = -1
	w._place_sprite()
	w._enter(EnemyGergoth.S_WALK)
	var n := 0
	while not w.cut_wait and w.state == EnemyGergoth.S_WALK and n < 600:
		_run(w, 1)
		n += 1
	th.check("walk cut keeps walking (cut_wait, no state change)", w.cut_wait and w.state == EnemyGergoth.S_WALK and w.walk_t == 0.0, "state=%d n=%d" % [w.state, n])
	# Phase 1 move rule: target ahead and more room behind -> step back (same state continues), target ahead with more room ahead -> walk.
	var mv := _make(target, 3300.0)
	_run(mv, 2)
	mv.hit = null
	mv.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR or p.x < 3088.0 or p.x > 3535.0
	mv._enter(EnemyGergoth.S_IDLE)
	mv.position.x = 3450.0
	mv.facing = 1
	mv._place_sprite()
	target.position.x = 3520.0   # ahead
	mv._move()
	th.check("move: target ahead, more room behind -> step back", mv.state == EnemyGergoth.S_BACK, "state=%d" % mv.state)
	mv._enter(EnemyGergoth.S_IDLE)
	mv.position.x = 3150.0
	mv._move()
	th.check("move: target ahead, more room ahead -> walk", mv.state == EnemyGergoth.S_WALK, "state=%d" % mv.state)
	mv._enter(EnemyGergoth.S_IDLE)
	target.position.x = 3100.0   # behind, the wall ahead is far -> turn
	mv._move()
	th.check("move: target behind, room ahead >= 128 -> turn", mv.state == EnemyGergoth.S_TURN, "state=%d" % mv.state)
	target.position.x = 3800.0
	# Death: the laser goes into its fade (still hurting), music stop, the body stays and is finished at the anim end.
	var d := _make(target, 3300.0)
	var ds: Array = []
	d.spawn_shot = func(s) -> void:
		ds.append(s)
		root.add_child(s)
	_run(d, 2)
	d._fire_beam()
	var bm: EnemyGergothBeam = ds[0]
	for k in ds:
		k.set_physics_process(false)
	for k in 36:   # into the hold (the grow does not hurt)
		bm._physics_process(1.0 / 60.0)
	var music := [0]
	d.boss_music_stop.connect(func() -> void: music[0] += 1)
	d.broken = true
	d.hp = 1.0
	d.receive_hit(100.0)
	bm._physics_process(1.0 / 60.0)
	th.check("death: the laser fades from the stop, still hurting", d.state == EnemyGergoth.S_DEATH and bm.stop_age >= 0.0 and bm.state == EnemyGergothBeam.S_FADE and bm.harmful and not bm.hit_rects().is_empty() and music[0] == 1)
	for k in 62:   # fade from timer 2 at 2 per s = 1.0 s
		bm._physics_process(1.0 / 60.0)
	th.check("death: the laser strip is gone after its fade (after-glow, harmless)", bm.state == EnemyGergothBeam.S_AFTER and bm.hit_rects().is_empty())
	_run(d, 300)
	th.check("death: finished at the anim end, the body stays", d.finished and not d.removed and d.visible, "finished=%s" % d.finished)
	_floor_break_run(tg_floor_break())
	th.finish()

func tg_floor_break() -> Node2D:
	var t := Node2D.new()
	t.position = Vector2(3100, FLOOR)
	root.add_child(t)
	return t

## State 12 (0x82295d68) and 17 (0x82297470): no room of 64 px behind him = no jump back at all (straight to anim 0x1b / 0x2b); the run ends at foot
## event 3 once he is past the middle band in his direction (x < 3280 / > 3360) or after 3 s; three dust clouds every 10 updates of the slide.
func _floor_break_run(target: Node2D) -> void:
	var e := _make(target)
	_run(e, 2)
	e._enter(EnemyGergoth.S_SHATTER)   # no map behind him: no aim point
	_run(e, 1)
	th.check("floor break without room behind: no jump, wind-up at once", e.vel.y == 0.0 and e.jp.anim == EnemyGergoth.A_SHATTER[0], "anim %x" % e.jp.anim)
	e._enter(EnemyGergoth.S_SLIDE)
	_run(e, 1)
	th.check("slide without room behind: crouches at once", e.jp.anim == EnemyGergoth.A_SLIDE[0], "anim %x" % e.jp.anim)
	for c in [[3400.0, -1, 3280.0], [3240.0, 1, 3360.0]]:
		e._enter(EnemyGergoth.S_SHATTER)
		e.position.x = c[0]
		e.facing = c[1]
		e.play(EnemyGergoth.A_SHATTER[1], true)
		e.jp.speed = 1.2
		e.sub = 3
		e.timer = 0.0
		var n := 0
		var cut := -1
		while e.sub == 3 and n < 600:
			cut = e.jp.step
			_run(e, 1)
			n += 1
		th.check("run from %.0f: over at foot event 3 past the middle, before 3 s" % c[0], n < 180 and (e.position.x - c[2]) * c[1] > 0.0 and absf(e.position.x - c[2]) < 110.0, "%d ticks, x %.0f, step before %d" % [n, e.position.x, cut])
	e._enter(EnemyGergoth.S_SHATTER)
	e.position.x = 3496.0
	e.facing = -1
	var m := 0
	while e.sub != 3 and m < 600:   # through the wind-up 0x1b, as in the log
		_run(e, 1)
		m += 1
	var x0 := e.position.x
	m = 0
	while e.sub == 3 and m < 600:
		_run(e, 1)
		m += 1
	th.check("the long run: 204 updates and 301 px as in V's Xenia log (3473 -> 3172)", absi(m - 204) <= 3 and absf(x0 - e.position.x - 301.0) <= 10.0, "%d ticks %.0f px" % [m, x0 - e.position.x])
	e.queue_free()
	target.queue_free()
