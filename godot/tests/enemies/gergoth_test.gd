# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_test.gd   (docs/roadmap/M1/29)
# Checks the documented values (EnemyParam row, phase rule, chooser table, floor messages, beam power) and that he sleeps and wakes.
# The attack timings and the look are not checked here (V side-by-side open, roadmap 29).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0
const DIR := "res://assets/enemies/boss_fafni_00"

class StubFloor extends Node2D:   # stands in for GimmickFafniFloor: rect() and message() only
	var box := Rect2()
	var msgs: Array = []
	var state := 0   # GimmickFafniFloor.INTACT until a message arrives
	func rect() -> Rect2:
		return box
	func message(byte: int, _impact: Vector2) -> void:
		msgs.append(byte)
		state = 2 if byte == 0 else 3

func _wait(s: float) -> void:
	await create_timer(s, true, true).timeout

func _make(target: Node2D, x := 200.0) -> EnemyGergoth:
	var e := EnemyGergoth.new()
	e.position = Vector2(x, FLOOR)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(1000, FLOOR)
	root.add_child(target)
	var e := _make(target)
	th.check("EnemyParam HP 1200 ATK 20 DEF 0, boss", e.max_hp == 1200.0 and e.atk == 20.0 and e.def == 0.0 and e.boss, "%s %s %s" % [e.max_hp, e.atk, e.def])
	await _wait(0.5)
	th.check("starts asleep (state 3, anim 4)", e.state == EnemyGergoth.S_ASLEEP and e.jp.anim == EnemyGergoth.A_SLEEP, "state=%d anim=%d" % [e.state, e.jp.anim])
	th.check("dropped to the floor", e.position.y == FLOOR, "y=%.1f" % e.position.y)

	# Attack boxes (vt+0x9c 0x82298250, pts8 0x823cf090): 7 jnt2 records, all body + attack, each deals ATK.
	var pts: Array = e.jp.sk.points8
	th.check("jnt2 pts8: 7 records, all flags 3 (0x40000009)", pts.size() == 7 and pts.all(func(r): return int(r[6]) == 3), str(pts.size()))
	var bx: Array = e.boxes()
	th.check("boxes(): one per record, sized (b3 >> 1) x (b4 >> 1) x 2", bx.size() == 7 and absf(bx[0].size.x - 44.0) < 0.01 and absf(bx[0].size.y - 36.0) < 0.01, str(bx[0]) if bx.size() > 0 else "none")
	th.check("hurt and contact boxes are all 7", e.hurt_boxes().size() == 7 and e.contact_boxes().size() == 7)
	# Box 0 = joint 10 + 28 px along the pts angle (raw u16 0x7301, sprite draws the joint at wx/wy with facing mirror).
	var jp0: JntPlayer = e.jp
	var th0 := jp0.cur_a[10] * TAU / 65536.0 + float(0x7301) * TAU / 65536.0
	var jx0 := jp0.joint_pos(10).x
	var sx0 := -1.0 if jp0.flip else 1.0   # b4 = 36: bit 3 clear, so x follows facing only
	var c0 := Vector2(e.position.x + jx0 + sx0 * cos(th0) * 28.0, e.position.y + jp0.joint_pos(10).y + sin(th0) * 28.0)
	th.check("box 0 centre = joint 10 + 28 px along the pts angle", bx.size() > 0 and bx[0].get_center().distance_to(c0) < 0.01, "%s vs %s" % [bx[0].get_center() if bx.size() > 0 else "-", c0])
	# Ground anchor (M7/10, 0x823d0e48): the from-pose anchor joint sits at the object x and anchorY above the object y in every anim.
	var anch_ok := true
	for an in [0, 0x20, 5, 0x31, 0x1c, 0x1e, 0x15, 0x1a]:
		jp0.play(an, true)
		for t in 25:
			jp0.tick()
		var pz: Dictionary = jp0.sk.poses[jp0.from_pose]
		if int(pz.anchor) >= 0:
			var q := jp0.joint_pos(int(pz.anchor))
			if absf(q.y + float(pz.anchorY)) > 0.01:
				anch_ok = false
	th.check("anchor joint pinned at -anchorY (y) in every anim; its x travel is root motion (M7/11)", anch_ok)
	jp0.play(EnemyGergoth.A_SLEEP, true)
	# Each box deals the same contact damage (power ATK x 1.0): a player rect on each box centre.
	var dmg: Array = []
	for b in bx:
		dmg.append(e.contact_damage(Rect2(b.get_center() - Vector2(4, 4), Vector2(8, 8)), 0.0, 0.0, 100.0))
	th.check("every box deals the same ATK-based contact damage", dmg.size() == 7 and dmg[0] > 0.0 and dmg.all(func(x): return x == dmg[0]), str(dmg))
	var dead := _make(target, 500.0)
	dead.state = EnemyGergoth.S_DEATH
	th.check("no boxes when dead", dead.boxes().is_empty())

	# Phase rule: while not broken, one hit cannot take HP below 50 % (also wakes him).
	var woke := [false]
	e.boss_fight_started.connect(func() -> void: woke[0] = true)
	e.receive_hit(1.0e6)
	th.check("hit wakes him at once and starts the boss fight signal", e.state == EnemyGergoth.S_WAKE and woke[0], "state=%d" % e.state)
	th.check("phase rule: HP clamps at 50 % before the floor break", e.hp == 600.0 and not e.removed, "hp=%.1f" % e.hp)

	# Wake sequence: wake (anim 0xb) -> roar (anim 3) -> idle. Time bound: the anims are a few seconds.
	var t := 0.0
	while e.state != EnemyGergoth.S_IDLE and t < 15.0:
		await _wait(0.1)
		t += 0.1
	th.check("wake and roar finish (state not 4 or 5)", e.state != EnemyGergoth.S_WAKE and e.state != EnemyGergoth.S_ROAR, "state=%d after %.1f s" % [e.state, t])

	# Chooser table (0x82299608), pure function.
	var ch := EnemyGergoth.choose_attack
	th.check("same room, target behind -> jump (2)", ch.call(true, true, 0.0, false, 1, 500.0, 3).state == EnemyGergoth.S_JUMP)
	var table := []
	for r in 6:
		table.append(ch.call(true, false, 0.0, false, 1, 500.0, r).state)
	th.check("same room rolls 0..5 -> charge, laser, jump, vacuum, lash, slide", table == [6, 8, 2, 10, 16, 17], str(table))
	var before: Dictionary = ch.call(false, false, 0.0, false, 1, 500.0, 0)
	th.check("other room, before the break -> laser (8), not angled when level", before.state == EnemyGergoth.S_LASER and not before.angled)
	var up: Dictionary = ch.call(false, false, -60.0, false, 1, 500.0, 0)
	th.check("other room, target 60 px above -> angled laser", up.state == EnemyGergoth.S_LASER and up.angled)
	var after: Dictionary = ch.call(false, false, 10.0, true, 1, 3300.0, 0)   # 0x82299608: facing 1 and x < 3320 (facing 0: x > 3280)
	th.check("other room, after the break, level target -> state 6 beam", after.state == EnemyGergoth.S_CHARGE)
	var after_far: Dictionary = ch.call(false, false, 10.0, true, 1, 3340.0, 0)   # facing 1 at x 3340: past 3320 -> the laser
	th.check("other room, after the break, facing +x at x 3340 -> laser", after_far.state == EnemyGergoth.S_LASER)
	var after_l: Dictionary = ch.call(false, false, 10.0, true, -1, 3300.0, 0)   # facing 0 at x 3300 > 3280 -> beam
	th.check("other room, after the break, facing -x at x 3300 -> state 6 beam", after_l.state == EnemyGergoth.S_CHARGE)
	var after_up: Dictionary = ch.call(false, false, -60.0, true, 1, 3340.0, 0)   # facing 1 past 3320: the laser branch
	th.check("after the break, 60 px above is not angled (threshold -80)", after_up.state == EnemyGergoth.S_LASER and not after_up.angled)

	# Floor messages (state 12): the stomp floor is 100 px below him, the cracked one 192 px below.
	var fa := StubFloor.new()
	fa.box = Rect2(0, 350, 400, 16)
	var fb := StubFloor.new()
	fb.box = Rect2(0, 440, 400, 16)
	root.add_child(fa)
	root.add_child(fb)
	e.fafni_floors = [fa, fb]
	e.position = Vector2(100, 250)
	th.check("stomp finds the floor 100 px below and sends byte 1", e._stomp_floor() and fa.msgs == [1], str(fa.msgs))
	th.check("the crack ray finds the stomped floor's own quads first: byte 0 to it", e._crack_below() and fa.msgs == [1, 0] and fb.msgs.is_empty(), str(fa.msgs))
	th.check("then (it is cracked, skipped) the floor 192 px below gets byte 0", e._crack_below() and fb.msgs == [0], str(fb.msgs))

	# Beam: power ATK x 1.5, flags 0x40000001, its ray is hit boxes.
	var beams := []
	e.spawn_shot = func(s) -> void: beams.append(s)
	e.position = Vector2(200, FLOOR)
	e._fire_beam()
	var b = beams[0] if beams.size() > 0 else null
	th.check("laser beam power ATK x 1.5 and flags 0x40000001", b != null and b.atk == 30.0 and b.flags == 0x40000001, "atk=%s" % (b.atk if b != null else "-"))
	if b != null:   # the strip registers its boxes from the end of the 0.5 s grow (+0x1c4, docs "Beam object RE 2026-11-14")
		for i in 32: b._physics_process(1.0 / 60.0)
	th.check("beam ray gives hit boxes (after the grow)", b != null and b.hit_rects().size() > 0)
	if b != null:
		b.free()
	# G-F1: F = mouth + 4097 x d0, beam start = mouth + 48 x d0 (stored at the charge start)
	e._laser_far = e._mouth() + e._head_axis() * EnemyGergoth.LASER_FAR
	th.check("laser far point F = mouth + 4097 d0", absf(EnemyGergoth.LASER_FAR - 4097.0) < 0.001 and absf((e._laser_far - e._mouth()).length() - 4097.0) < 0.01)
	e._laser_start = e._mouth() + e._head_axis() * 48.0
	e._fire_beam()
	th.check("beam starts 48 d0 from the mouth", beams.size() > 1 and beams[1].position.distance_to(e._mouth()) > 47.9 and beams[1].position.distance_to(e._mouth()) < 48.1)
	for bb in beams:
		if is_instance_valid(bb): bb.free()

	# Leg armour (0x8229ceb8): pools max HP x 0.1 (x 0.3 hard); leg hits halve the attack value; x4 once broken; either pool at 0 breaks both.
	var lg := _make(target, 700.0)
	lg.broken = true   # no 50 % clamp
	th.check("armour pools 120 each (HP 1200 x 0.1)", lg.armour_a == 120.0 and lg.armour_b == 120.0 and not lg.leg_a_broken, "%s %s" % [lg.armour_a, lg.armour_b])
	var hardg := EnemyGergoth.new()
	hardg.max_hp = 1200.0
	hardg.hard = true
	hardg._init_legs()
	th.check("hard mode pools 360 (x 0.3)", hardg.armour_a == 360.0, str(hardg.armour_a))
	hardg.free()
	var hp0 := lg.hp
	lg.receive_hit(60.0)
	var body_d := hp0 - lg.hp
	var hp1 := lg.hp
	lg.hit_part = EnemyGergoth.LEG_A
	lg.receive_hit(60.0)
	var leg_d := hp1 - lg.hp
	th.check("leg hit deals about half a body hit", leg_d > 0.0 and leg_d < body_d and absf(leg_d - body_d * 0.5) <= 1.5, "body=%s leg=%s" % [body_d, leg_d])
	th.check("leg hit takes the damage off leg A's pool only", lg.armour_a == 120.0 - leg_d and lg.armour_b == 120.0, "%s %s" % [lg.armour_a, lg.armour_b])
	var nb := 0
	while not lg.leg_a_broken and nb < 100:
		lg.hit_part = EnemyGergoth.LEG_A
		lg.receive_hit(60.0)
		nb += 1
	th.check("pool at 0 breaks both leggings", lg.leg_a_broken and lg.leg_b_broken and nb > 1, "after %d hits" % nb)
	var hp2 := lg.hp
	lg.hit_part = EnemyGergoth.LEG_B
	lg.receive_hit(60.0)
	var leg2 := hp2 - lg.hp
	th.check("broken leg takes about 2x a body hit", absf(leg2 - body_d * 2.0) <= 3.0, "body=%s leg=%s" % [body_d, leg2])
	var hp3 := lg.hp
	lg.receive_hit(60.0)
	th.check("body hits unchanged after the legs break", absf((hp3 - lg.hp) - body_d) <= 0.01)

	# Lash projectile: ATK x 0.5, flags 0x40000001, one per update while the lash flag is set.
	var spits := []
	lg.spawn_shot = func(sp) -> void: spits.append(sp)
	lg.lash_on = true
	lg.sub = 3   # lash hold (0x29), the +0xf434 window (MEASURED V Xenia log)
	lg.timer = 0.5
	lg._lash_step(0.016)
	th.check("lash flag spawns a tongue (class 0x824ac220) ATK x 0.5, flags 0x40000001, max length 6..12", spits.size() == 1 and spits[0] is EnemyCaveTrollTongue and spits[0].atk == 10.0 and spits[0].flags == 0x40000001 and spits[0].max_len >= 6.0 and spits[0].max_len <= 12.0 and spits[0].life == 1.0 and absf(spits[0].dir.length() - 1.0) < 0.001)
	for sp in spits:
		sp.free()

	# Wake event: stage start arms the 30 s clock (vt+0x54); he wakes when it runs out.
	var wk := _make(target, 900.0)
	wk.arm()
	wk.arm_t = EnemyGergoth.ARM_T - 0.05
	await _wait(0.3)
	th.check("armed clock wakes him after 30 s without a hit", wk.state == EnemyGergoth.S_WAKE or wk.state == EnemyGergoth.S_ROAR, "state=%d" % wk.state)

	# Shatter trigger: below 75 % HP and not broken, the decision is the floor break (state 12).
	var s := _make(target, 400.0)
	s.hp = 700.0
	s.state = EnemyGergoth.S_IDLE
	s._decide()
	th.check("below 75 % HP and not broken -> floor shatter (12)", s.state == EnemyGergoth.S_SHATTER, "state=%d" % s.state)
	# Broken: the 50 % clamp is gone, one hit can kill him.
	var died := [false]
	s.died.connect(func(_x) -> void: died[0] = true)
	s.broken = true
	s.hp = 600.0
	s.receive_hit(1.0e6)
	th.check("after the floor break the clamp is gone (death)", s.hp == 0.0 and died[0], "hp=%.1f" % s.hp)

	th.finish()
