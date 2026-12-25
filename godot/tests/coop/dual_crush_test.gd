# Headless test: godot --headless --path godot/godot --script res://tests/coop/dual_crush_test.gd   (roadmap M5/14, docs/COOP.md "Dual Crush")
# Pair table for all 81 pairs + Simon / Fuma; range box |dx| <= 24, |dy| <= 8 between the body-rect anchors; 0.05 s contact; MP gate (both >= 60);
# the whole offline flow with two local players (standby, joiner, start, glide, MP paid once each, one union object per player, joiner param 1);
# union power / re-hit / flags; early ends (leaving the floor); the placeholder object hits an enemy once per re-hit time; objects free with their owner.
extends SceneTree
var th := TestHarness.new(self)

const DT := 1.0 / 60.0
# COOP.md table rows written as names (A = initiator row, B = joiner column), an encoding separate from UnionTable.PAIR.
const ROWS := {
	1: ["Aura", "Megiddo", "Bloody", "Bloody", "Bloody", "Cocytus", "Phlegethon", "Thor", "Aura"],
	2: ["Megiddo", "Aura", "Bloody", "Bloody", "Bloody", "Cocytus", "Phlegethon", "Thor", "Aura"],
	3: ["Bloody", "Bloody", "Holy", "Holy", "Holy", "Thunder", "Blades", "Thunder", "Aura"],
	4: ["Bloody", "Bloody", "Holy", "Holy", "Holy", "Thunder", "Thunder", "Thunder", "Aura"],
	5: ["Bloody", "Bloody", "Holy", "Holy", "Holy", "Thunder", "Thunder", "Thunder", "Aura"],
	6: ["Cocytus", "Cocytus", "Cocytus", "Cocytus", "Cocytus", "Cocytus", "Cocytus", "Cocytus", "Cocytus"],
	7: ["Phlegethon", "Phlegethon", "Blades", "Phlegethon", "Phlegethon", "Phlegethon", "Phlegethon", "Phlegethon", "Phlegethon"],
	8: ["Thor", "Thor", "Thor", "Thor", "Thor", "Thor", "Thor", "Thor", "Thor"],
	9: ["Aura", "Aura", "Aura", "Aura", "Aura", "Cocytus", "Phlegethon", "Thor", "Aura"],
}
const IDX := {"Holy": 0, "Bloody": 1, "Megiddo": 2, "Blades": 3, "Thunder": 4, "Thor": 5, "Cocytus": 6, "Phlegethon": 7, "Aura": 8}

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var hits := 0
	var last_power := 0.0
	var last_flags := 0
	var hit_from := Vector2.ZERO
	var hit_knock := 0.0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -32), Vector2(16, 32))]
	func receive_hit(pw: float, fl: int) -> float:
		hits += 1
		last_power = pw
		last_flags = fl
		return pw

func _mk(defs: Array) -> Array:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var ps: Array = []
	for d in defs:
		var p := Player.new()
		p.hit = hit
		if d != "":
			p.def = load(d)
		root.add_child(p)
		p.set_physics_process(false)
		p.use_script = true
		ps.append(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", ps)
	for p in ps:
		var pd := PlayerDamage.new()
		p.add_child(pd)
		pd.setup(p, so)
		pd.set_physics_process(false)
		p.damage = pd
	var hud := Hud.create(ps)
	root.add_child(hud)
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	s.coop_death.local_slots = [0, 1]
	s.dual_crush.local_slots = s.coop_death.local_slots
	s.dual_crush.set_physics_process(false)
	return [ps, so, s]

func _place(p: Player, at: Vector2) -> void:
	p.position = at
	p.fx = at.x
	p.fy = at.y
	p.vel = Vector2.ZERO

func _frames(ps: Array, dc: DualCrush, n: int) -> void:
	for _i in n:
		for p in ps:
			p._physics_process(DT)
		dc.step(DT)

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	await th.setup()
	# ---- pair table: all 81 pairs, then every pair with Simon (10) / Fuma (11) on either side
	var bad := []
	for a in range(1, 10):
		for b in range(1, 10):
			if UnionTable.pair_index(a, b) != int(IDX[ROWS[a][b - 1]]):
				bad.append([a, b])
	th.check("pair table: all 81 pairs match COOP.md (A = initiator)", bad.is_empty(), str(bad))
	var aura := true
	for x in range(1, 12):
		for y in [10, 11]:
			aura = aura and UnionTable.pair_index(x, y) == UnionTable.AURA_BLAST and UnionTable.pair_index(y, x) == UnionTable.AURA_BLAST
	th.check("pair table: Simon / Fuma on either side -> Aura Blast", aura)
	th.check("pair table: not symmetric (3+6 Thunder X, 6+3 Cocytus; 1+6 = 6+1 Cocytus)", UnionTable.pair_index(3, 6) == 4 and UnionTable.pair_index(6, 3) == 6 and UnionTable.pair_index(1, 6) == 6 and UnionTable.pair_index(6, 1) == 6)
	for move: int in 9:
		th.check("category 9 marker on union %d" % move, (UnionTable.flags(move) & 0x200000) != 0)
	# ---- unionset core (TU values): cost, duration, re-hit, flags, power
	th.check("union rows: 9 rows, MP cost 60 each", UnionTable.rows().size() == 9 and range(9).all(func(i): return UnionTable.cost(i) == 60.0))
	th.check("duration o1a / 59.94: Holy 4.0 s, Phlegethon 1.0 s, Aura 1.33 s", absf(UnionTable.duration(0) - 4.004) < 0.01 and absf(UnionTable.duration(7) - 1.001) < 0.01 and absf(UnionTable.duration(8) - 1.3347) < 0.01)
	th.check("re-hit o18 / 59.94: Megiddo 0.83 s, Thousand Blades 1 f", absf(UnionTable.rehit(2) - 50.0 * TargetRehit.FRAME_S) < 1e-6 and absf(UnionTable.rehit(3) - TargetRehit.FRAME_S) < 1e-6)
	th.check("flags: Megiddo 0x80200002 | o0c 136 (0x100 | 0x1000) | 0x20000 (o08 < 0)", UnionTable.flags(2) == (0x80200002 | 0x100 | 0x1000 | 0x20000), "%x" % UnionTable.flags(2))
	th.check("flags: Thousand Blades o08 50 > 0 -> no 0x20000; o0c 4 -> 0x80", UnionTable.flags(3) == (0x80200002 | 0x80))
	var d := 130.0
	th.check("power: d + (d/64 + 0.25) x INT (own INT)", is_equal_approx(UnionTable.power(2, 10.0), d + (d / 64.0 + 0.25) * 10.0))
	th.check("power: partner INT averaged", is_equal_approx(UnionTable.power(2, 10.0, 30.0), d + (d / 64.0 + 0.25) * 20.0))
	th.check("power: x 2 on Hard before the INT term", is_equal_approx(UnionTable.power(2, 10.0, -1.0, true), 2.0 * d + (2.0 * d / 64.0 + 0.25) * 10.0))
	# ---- co-op stage: Soma (slot 0) and Alucard (slot 1)
	var k := _mk(["", "res://characters/alucard/alucard.tres"])
	var ps: Array = k[0]
	var s: StageSession = k[2]
	var dc: DualCrush = s.dual_crush
	th.check("co-op: a DualCrush node exists and players point at it", dc != null and ps[0].dual == dc and ps[1].dual == dc)
	var a: Player = ps[0]
	var b: Player = ps[1]
	var st: Vector2 = k[1].start_point(0)
	_place(a, st)
	_place(b, st + Vector2(200, 0))
	_frames(ps, dc, 120)   # settle on the floor, landing over, idle
	th.check("both idle on the floor (DLL state 1)", a.on_ground and b.on_ground and a.exe_state in DualCrush.TRIGGER_STATES and b.exe_state in DualCrush.TRIGGER_STATES, "%d %d" % [a.exe_state, b.exe_state])
	# range box between the anchors (body box centre x, feet - 1)
	var cases := [[Vector2(24, 0), true], [Vector2(-24, 0), true], [Vector2(25, 0), false], [Vector2(0, 8), true], [Vector2(0, -8), true], [Vector2(0, 9), false], [Vector2(24, 8), true], [Vector2(24.5, 8), false]]
	var rok := true
	for c in cases:
		_place(b, a.position + c[0])
		rok = rok and DualCrush.in_range(a, b) == c[1]
	th.check("range: only |dx| <= 24 and |dy| <= 8 px", rok)
	_place(b, a.position + Vector2(20, 0))
	b.facing = -1
	# contact 0.05 s and the press
	var pressed := {0: false, 1: false}
	dc.press = func(sl: int) -> bool: return pressed[sl]
	a.mp = 100.0
	b.mp = 100.0
	pressed[0] = true
	dc.step(DT)
	dc.step(DT)
	th.check("contact: no standby before 0.05 s in range", not dc.rec(0).standby_req and dc.rec(0).partner == -1)
	dc.step(DT)
	dc.step(DT)
	th.check("contact: standby request after 0.05 s, initiator, partner = slot 1", dc.rec(0).standby_req and dc.rec(0).initiator and dc.rec(0).partner == 1)
	dc.rec(0).standby_req = false
	dc.rec(0).partner = -1
	# MP gate: the partner below 60
	b.mp = 59.0
	dc.rec(0).contact = 0.0
	for _i in 6:
		dc.step(DT)
	th.check("MP gate: partner MP 59 -> no standby", not dc.rec(0).standby_req)
	b.mp = 100.0
	a.mp = 59.0
	for _i in 2:
		dc.step(DT)
	th.check("MP gate: own MP 59 -> no standby", not dc.rec(0).standby_req)
	a.mp = 100.0
	dc.step(DT)
	th.check("MP gate: both 100 -> standby request", dc.rec(0).standby_req)
	# A enters standby on its own update
	pressed[0] = false
	a._physics_process(DT)
	th.check("standby: A in 0x22, faces B (side 0 -> right), exe state 0x22", dc.state_of(0) == DualCrush.STANDBY and a.facing == 1 and a.exe_state == DualCrush.STANDBY)
	th.check("standby: A's voice names the partner (VX_SOM_ALCD)", SePlayer.played.has("VX_SOM_ALCD"))
	# B in range of A standing by for it: joiner
	pressed[1] = true
	for _i in 4:
		dc.step(DT)
	th.check("joiner: B's request points at A with flag 0", dc.rec(1).standby_req and not dc.rec(1).initiator and dc.rec(1).partner == 0)
	pressed[1] = false
	var mp_a := a.mp
	var mp_b := b.mp
	b._physics_process(DT)
	th.check("joiner: B in standby, faces A (left)", dc.state_of(1) == DualCrush.STANDBY and b.facing == -1)
	dc.step(DT)   # start checks -> start requests (0x8244fd40 fields)
	th.check("start: both start requested, index = Megiddo (Soma A, Alucard B)", dc.rec(0).start_req and dc.rec(1).start_req and dc.rec(0).index == UnionTable.MEGIDDO and dc.rec(1).index == UnionTable.MEGIDDO)
	th.check("start: joiner target x = initiator x + 24 (B on A's right), y = own y", is_equal_approx(dc.rec(1).tx, a.position.x + 24.0) and is_equal_approx(dc.rec(1).ty, b.position.y))
	_frames(ps, dc, 1)   # -> 0x23
	th.check("ready: both in 0x23", dc.state_of(0) == DualCrush.READY and dc.state_of(1) == DualCrush.READY)
	_frames(ps, dc, 2)   # go -> 0x24
	th.check("move: both in 0x24", dc.state_of(0) == DualCrush.MOVE and dc.state_of(1) == DualCrush.MOVE)
	th.check("move: each paid 60 MP once (+ regen only)", absf((mp_a - a.mp) - 60.0) < 1.0 and absf((mp_b - b.mp) - 60.0) < 1.0, "%f %f" % [mp_a - a.mp, mp_b - b.mp])
	th.check("move: SE 0x186 from the initiator", SePlayer.played.has(SePlayer.cue(DualCrush.SE_START)))
	var spawned := []
	dc.union_spawned.connect(func(sl, o): spawned.append([sl, o]))
	_frames(ps, dc, int(0.3 / DT) + 1)
	th.check("glide: B at the target x after 0.3 s, A kept its x", is_equal_approx(b.position.x, a.position.x + 24.0))
	th.check("no union object before 0.3 + 0.5 s", spawned.is_empty())
	_frames(ps, dc, int(0.5 / DT) + 2)
	th.check("push: two union objects, one per player, joiner param 1", spawned.size() == 2 and spawned.any(func(e): return e[0] == 0 and e[1].param == 0) and spawned.any(func(e): return e[0] == 1 and e[1].param == 1))
	th.check("push: Megiddo objects with the INT average", spawned.size() == 2 and spawned[0][1] is UnionMegiddo and is_equal_approx(spawned[0][1].power, UnionTable.power(2, UnionTable.int_of(spawned[0][1].owner_player), UnionTable.int_of(spawned[0][1].partner))))
	th.check("push: WAZA03 voices", SePlayer.played.has("VX_SOM_WAZA03"))
	await process_frame
	var mg: UnionMegiddo = spawned[0][1]
	th.check("Megiddo: the DRA3 dome runs with the ctor radius 96", is_instance_valid(mg.dome) and mg.dome.radius == 96.0 and mg.dome.is_inside_tree())
	mg.dome.set_physics_process(false)
	for _i in 60:
		mg.dome._physics_process(DT)
	var mcs: Array = mg.dome.circles()
	var mc: Vector2 = mg.dome.centre()
	th.check("Megiddo: player ctor rise 16 px from spawn.y + 16", mg.dome.rise_px == 16.0 and mg.dome.floor_pt.is_equal_approx(mg.position + Vector2(0.0, 16.0)))
	th.check("Megiddo: at full rise (u = pi/2) the dome centre returns to spawn.y", mg.dome.u == PI * 0.5 and absf(mc.y - mg.position.y) < 0.5, str(mc, mg.position))
	th.check("Megiddo: the 3 hit circles sit on the 16 px rise, not spawn.y - 58",
		mcs.size() == 3 and mcs[0][0].is_equal_approx(mc + Vector2(0, -48)) and mcs[1][0].is_equal_approx(mc + Vector2(48, -24)) and mcs[2][0].is_equal_approx(mc + Vector2(-48, -24))
		and is_equal_approx(mcs[0][1], 72.0) and absf(mcs[0][0].y - (mg.position.y - 48.0)) < 0.5 and absf(mc.y - (mg.position.y - 58.0)) > 40.0, str(mcs))
	var dra3_dome := DraculaMegiddo.new()
	th.check("Megiddo: DRA3's default rise stays 58 px", dra3_dome.rise_px == 58.0)
	dra3_dome.free()
	# the move ends o1a / 59.94 s after the push
	_frames(ps, dc, int(UnionTable.duration(2) / DT) - 5)
	th.check("move: still running just before o1a / 59.94 s", dc.state_of(0) == DualCrush.MOVE)
	_frames(ps, dc, 10)
	th.check("move: both idle again after o1a / 59.94 s", dc.state_of(0) == 0 and dc.state_of(1) == 0)
	# no flinch in the move except Thousand Blades
	dc.rec(0).state = DualCrush.MOVE
	dc.rec(0).index = UnionTable.MEGIDDO
	th.check("hit rule: 0x24 (not Thousand Blades) holds the hit", dc.holds_hit(a))
	dc.rec(0).index = UnionTable.THOUSAND_BLADES
	th.check("hit rule: Thousand Blades flinches", not dc.holds_hit(a))
	dc.rec(0).state = 0
	# early end: standby left when the floor goes
	_place(b, a.position + Vector2(20, 0))
	dc.rec(0).contact = 0.0
	a.mp = 100.0   # both paid 60 in the move above
	b.mp = 100.0
	pressed[0] = true
	for _i in 4:
		dc.step(DT)
	pressed[0] = false
	a._physics_process(DT)
	th.check("standby again", dc.state_of(0) == DualCrush.STANDBY)
	a.on_ground = false
	a._physics_process(DT)
	th.check("early end: leaving the floor ends standby (fall)", dc.state_of(0) == 0)
	_frames(ps, dc, 60)
	# placeholder object: one hit per re-hit time, gone after its lifetime and with its owner
	var w := CharacterAttack.new()
	w.player = a
	a.attack = w
	var e := Dummy.new()
	e.position = a.position + Vector2(40, 0)
	root.add_child(e)
	w.enemies = [e]
	var ho := UnionObject.new()   # the shared base, constructed directly (all nine indices now have real subclasses; see _phlegethon for index 7)
	ho.setup(a, null, UnionTable.PHLEGETHON, 0)   # PHLEGETHON index only for its power / flags / re-hit / duration values
	root.add_child(ho)
	ho.set_physics_process(false)
	ho.step(DT)
	th.check("placeholder: hits with the union power and flags", e.hits == 1 and is_equal_approx(e.last_power, UnionTable.power(UnionTable.PHLEGETHON, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(UnionTable.PHLEGETHON))
	var n := int(UnionTable.rehit(UnionTable.PHLEGETHON) / DT)
	for _i in n - 2:
		ho.step(DT)
	th.check("placeholder: no second hit inside o18 / 59.94 s", e.hits == 1)
	for _i in 4:
		ho.step(DT)
	th.check("placeholder: hits again after the re-hit time", e.hits == 2)
	for _i in int(UnionTable.duration(UnionTable.PHLEGETHON) / DT) + 2:
		if ho.dead: break
		ho.step(DT)
	th.check("placeholder: dead after o1a / 59.94 s", ho.dead)
	_holy(a, w, e)
	_aura(a, w, e)
	_thunder(a, w, e)
	_cocytus(a, w, e)
	_phlegethon(a, w, e)
	_bloody(a, w, e)
	await _thor(a, w, e)
	await _blades(a, w, e, dc)
	var own := Node2D.new()   # a stand-alone owner (freeing a stage player would leave the gimmicks pointing at it)
	own.position = a.position
	root.add_child(own)
	var ho2 := UnionObject.make(UnionTable.BLOODY_CROSS)
	ho2.setup(own, a, UnionTable.BLOODY_CROSS, 1)
	root.add_child(ho2)
	var th2 := UnionObject.make(UnionTable.THOR) as UnionThor
	th2.setup(own, a, UnionTable.THOR, 1)
	root.add_child(th2)
	var hc := UnionObject.make(UnionTable.HOLY_CROSS)
	hc.setup(own, null, UnionTable.HOLY_CROSS, 0)
	root.add_child(hc)
	var own_centre: Vector2 = own.target_point() if own.has_method("target_point") else own.position + Vector2(0, -20)
	th.check("Thor: joiner param 1 -> mirrored kind 1, ctor delay 1.0 s, at the body centre (0x82448730) + (0, -16)", is_instance_valid(th2.thor) and th2.thor.kind == 1 and th2.thor.sgn == -1.0 and th2.thor.delay == 1.0 and th2.thor.position == own_centre + Vector2(0, -16))
	await process_frame
	var thor_node := th2.thor
	th.check("Thor: the DRA3 object runs in the level", is_instance_valid(thor_node) and thor_node.is_inside_tree())
	own.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	await process_frame
	th.check("objects free themselves with their owner", not is_instance_valid(ho2) and not is_instance_valid(th2) and not is_instance_valid(thor_node) and not is_instance_valid(hc))
	var own2 := Node2D.new()
	own2.position = a.position
	root.add_child(own2)
	var lvl := Node2D.new()
	root.add_child(lvl)
	var au2 := UnionObject.make(UnionTable.AURA_BLAST) as UnionAuraBlast
	au2.setup(own2, null, UnionTable.AURA_BLAST, 0)
	lvl.add_child(au2)
	for _i in 20:
		au2.step(DT)
	var had := au2.rays.size()
	own2.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	await process_frame
	th.check("Aura Blast: owner gone -> the object and its rays are freed", had > 0 and lvl.get_child_count() == 0, "%d %d" % [had, lvl.get_child_count()])
	lvl.queue_free()
	await process_frame
	th.finish()

## Holy Cross (docs/attacks/union/holy-cross.md): body-centre spawn, 8 orbs gather over the 4 s charge, then a 6-beam blast; own-clock lifetime, shared key 0x20, SE 0x183/0x1f/0xbe.
func _holy(a: Player, w: CharacterAttack, e: Dummy) -> void:
	SePlayer.played.clear()
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.HOLY_CROSS) as UnionHolyCross
	th.check("Holy Cross: the factory makes UnionHolyCross", u != null)
	u.setup(a, null, UnionTable.HOLY_CROSS, 0)
	th.check("Holy Cross: at the owner's body centre (0x82448730), not the feet", u.position == a.target_point())
	th.check("Holy Cross: 8 orbs gather", u.orbs.size() == 8)
	lvl.add_child(u)
	u.set_physics_process(false)
	th.check("Holy Cross: charge SE 0x183", SePlayer.played.has(SePlayer.cue(UnionHolyCross.SE_CHARGE)))
	# an enemy on the first beam, past the short charge beams (<= 40 px) so it is only hit by the blast
	var o: Vector2 = u.position + u.emit
	var d := Vector2(cos(UnionHolyCross.ANGLES[0]), sin(UnionHolyCross.ANGLES[0]))
	e.position = o + d * 150.0 + Vector2(0, 16)   # the hurt box's centre (pos + (0,-16)) sits on the beam at reach 150
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()
	u.done.clear()
	# an enemy inside the short charge beam band is struck during the charge, but enemy contact never triggers the blast (+0x16d is host release only)
	e.position = o + d * 10.0 + Vector2(0, 16)
	var frames := 0
	for _i in 90:
		u.step(DT)
		frames += 1
	th.check("Holy Cross: the charge beam hits a dummy inside its band", e.hits >= 1 and (not u.done.is_empty() or not u.rehit_list.is_empty()), "%d hits" % e.hits)
	th.check("Holy Cross: enemy contact during the charge does NOT trigger an early blast", u.phase == 0 and frames * DT < UnionHolyCross.CHARGE)
	e.position = o + d * 150.0 + Vector2(0, 16)   # back past the short charge beams, on the blast's path
	e.hits = 0
	u.rehit_list.clear()
	u.done.clear()
	# the rest of the charge: no blast yet, no hit (the enemy is past the charge beams)
	while u.phase == 0 and frames < 360:
		u.step(DT)
		frames += 1
	th.check("Holy Cross: ~4.0 s charge, then the blast (phase 1)", u.phase == 1 and absf(frames * DT - UnionHolyCross.CHARGE) < 0.1, "%.3f s" % (frames * DT))
	th.check("Holy Cross: no enemy hit during the charge", e.hits == 0)
	th.check("Holy Cross: blast SE 0xbe", SePlayer.played.has(SePlayer.cue(UnionHolyCross.SE_BLAST)))
	th.check("Holy Cross: orb SE 0x1f during the charge", SePlayer.played.has(SePlayer.cue(UnionHolyCross.SE_ORB)))
	# the blast: the beams expand and hit the enemy with the union power / flags
	while u.phase == 1 and frames < 500:
		u.step(DT)
		frames += 1
	th.check("Holy Cross: the blast beams hit with the union power and flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(0, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(0), "%d hits" % e.hits)
	th.check("Holy Cross: the 6 beams share one re-hit list (<= 2 hits over ~1.67 s)", e.hits <= int(UnionHolyCross.BLAST / UnionTable.rehit(0)) + 1, "%d hits" % e.hits)
	th.check("Holy Cross: ends by its own clock (4.0 + 1.667 s), not o1a 4.0 s", u.dead and absf(frames * DT - (UnionHolyCross.CHARGE + UnionHolyCross.BLAST)) < 0.1, "%.3f s" % (frames * DT))
	# PS3-holy-cross-4: the orbs outlive the removed parent, shrink 1-(3t')^2 over 1/3 s, then free themselves
	th.check("Holy Cross: parent removed -> orbs not freed yet, shrink starts at full scale", not u.is_queued_for_deletion() and u.orb_shrink == 0.0 and UnionHolyCross.orb_scale(5.0, u.orb_shrink) == 1.0)
	for _i in 10:
		u.step(DT)   # 0.167 s into the shrink
	th.check("Holy Cross: shrink ramp 1-(3t')^2 (0.75 at 1/6 s)", absf(UnionHolyCross.orb_scale(5.0, u.orb_shrink) - (1.0 - pow(3.0 * u.orb_shrink, 2.0))) < 1e-6 and u.orb_shrink > 0.16 and not u.is_queued_for_deletion())
	for _i in 11:
		u.step(DT)
	th.check("Holy Cross: orbs self-remove after 1/3 s of shrink", u.is_queued_for_deletion())
	# released orbs register their own attack quad while scale +0x18c >= 0.2 (0x82526e30, PS3-holy-cross-2)
	th.check("Holy Cross: orb scale (3t)^2 grows to 1 at 1/3 s and holds; parent-removal shrink 1-(3t')^2 to 0 at 1/3 s (PS3-holy-cross-4)", UnionHolyCross.orb_scale(0.149) < 0.2 and UnionHolyCross.orb_scale(0.15) >= 0.2 and UnionHolyCross.orb_scale(0.34) == 1.0 and UnionHolyCross.orb_scale(0.9) == 1.0 and UnionHolyCross.orb_scale(0.9, 0.34) == 0.0 and absf(UnionHolyCross.orb_scale(0.9, 0.1) - 0.91) < 1e-6)
	th.check("Holy Cross: emit point is 60 px DOWN (+y), x 0 (PS3-holy-cross-3)", u.emit == Vector2(0.0, 60.0))
	var u3 := UnionObject.make(UnionTable.HOLY_CROSS) as UnionHolyCross
	u3.setup(a, null, UnionTable.HOLY_CROSS, 0)
	lvl.add_child(u3)
	u3.set_physics_process(false)
	u3.step(DT)   # first orb released, scale 0
	var beams_only := u3.regions().size()
	for _i in 10:
		u3.step(DT)   # 0.167 s after release
	th.check("Holy Cross: a released orb adds its quad once scale >= 0.2", u3.regions().size() == beams_only + 1 and u3.released == 1, "%d -> %d" % [beams_only, u3.regions().size()])
	var oq: HitQuad = u3.regions()[-1]
	var oc: Vector2 = u3.position + u3._orb_pos(u3.orbs[0])
	th.check("Holy Cross: orb quad = x +-30, y -115..+15 about the orb", oq.pts[0].is_equal_approx(oc + Vector2(-30, -115)) and oq.pts[2].is_equal_approx(oc + Vector2(30, 15)))
	for _i in 70:
		u3.step(DT)   # 0.87 s after release: still full scale (no per-orb absorb timer)
	th.check("Holy Cross: a released orb stays at full scale 0.87 s after release", u3.orbs[0].age > 0.85 and UnionHolyCross.orb_scale(u3.orbs[0].age, u3.orb_shrink) == 1.0)
	u3.finish()
	th.check("Holy Cross: orb quad still live right after parent removal", u3.regions().size() >= 1)
	for _i in 18:
		u3.step(DT)   # 0.3 s of shrink: scale 0.19 < 0.2
	th.check("Holy Cross: an orb's quad ends once its scale falls below 0.2 after parent removal", u3.regions().is_empty())
	u3.queue_free()
	# host release (+0x16d = 1 via 0x824ce540 / vt+0x5c 0x8249c260): request_release() during charge blasts on the next step
	SePlayer.played.clear()
	var u2 := UnionObject.make(UnionTable.HOLY_CROSS) as UnionHolyCross
	u2.setup(a, null, UnionTable.HOLY_CROSS, 0)
	lvl.add_child(u2)
	u2.set_physics_process(false)
	for _i in 30:
		u2.step(DT)
	u2.request_release()
	th.check("Holy Cross: request_release() during charge waits for the next step", u2.phase == 0 and not SePlayer.played.has(SePlayer.cue(UnionHolyCross.SE_BLAST)))
	u2.step(DT)
	th.check("Holy Cross: request_release() during charge blasts on the next step (phase 1, SE 0xbe)", u2.phase == 1 and SePlayer.played.has(SePlayer.cue(UnionHolyCross.SE_BLAST)))
	u2.request_release()   # harmless in phase 1 and after finish()
	var phase_after := u2.phase
	for _i in int(UnionHolyCross.BLAST / DT) + 2:
		u2.step(DT)
	u2.request_release()
	u2.step(DT)
	th.check("Holy Cross: request_release() in blast / after finish is harmless", phase_after == 1 and u2.dead)
	lvl.queue_free()

## Thor's Hammer (docs/attacks/union/thors-hammer.md): the hammer object takes weaponskillset id 124 (category 4 row 10) o08 = 100 knock; the bolts keep union row 149's knock 300.
func _thor(a: Player, w: CharacterAttack, e: Dummy) -> void:
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.THOR) as UnionThor
	u.setup(a, null, UnionTable.THOR, 0)
	lvl.add_child(u)
	u.set_physics_process(false)
	await process_frame   # the deferred DraculaThor add_child
	u.thor.set_physics_process(false)
	u.thor._physics_process(DT)   # first update: spawns the hammer
	var h := u.thor.hammer
	th.check("Thor: the first update spawns the hammer", is_instance_valid(h))
	h.set_physics_process(false)
	e.position = h.position + Vector2(0, 16)   # hurt box centre (pos + (0,-16)) on the hammer point
	e.hits = 0
	e.hit_knock = 0.0
	w.enemies = [e]
	h._physics_process(DT)   # the hammer's own first update arms it
	var guard := 0
	while h.boxes.is_empty() and guard < 4:
		h._physics_process(DT)   # 3 / 60 s > 0.04 s: four sparks make the hit boxes for that single update
		guard += 1
	th.check("Thor: the hammer spark boxes are live", not h.boxes.is_empty(), "%d boxes" % h.boxes.size())
	u.step(DT)   # UnionThor.step walks the hammer boxes with HAMMER_KNOCK
	th.check("Thor: the hammer hit lands with the union hammer power / flags", e.hits == 1 and is_equal_approx(e.last_power, u.hammer_power()) and e.last_flags == UnionThor.HAMMER_FLAGS, "%d hits" % e.hits)
	th.check("Thor: the hammer hit applies knockback 100 (weaponskillset id 124 o08), not 0", is_equal_approx(e.hit_knock, 100.0), str(e.hit_knock))
	th.check("Thor: the bolts keep union row 149's knock 300", is_equal_approx(u.knock, 300.0), str(u.knock))
	lvl.queue_free()

## Aura Blast (docs/attacks/union/aura-blast.md): angles, cadence, march / snap, beam and end-box regions, one re-hit list for all rays, own lifetime.
func _aura(a: Player, w: CharacterAttack, e: Dummy) -> void:
	var total := 0
	for n in 13:
		total += UnionAuraBlast.step_angles(n).size()
	var first := UnionAuraBlast.step_angles(0)
	th.check("Aura Blast: 13 steps, 25 rays, from -45 / 225 deg to straight up", total == 25 and is_equal_approx(first[0], 5.0 * PI / 4.0) and is_equal_approx(first[1], 7.0 * PI / 4.0) and is_equal_approx(UnionAuraBlast.step_angles(12)[0], PI / 2.0))
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.AURA_BLAST) as UnionAuraBlast
	u.setup(a, null, UnionTable.AURA_BLAST, 0)
	th.check("Aura Blast: at the body centre + 12 px", u.position == a.target_point() + Vector2(12, 0))
	lvl.add_child(u)
	u.set_physics_process(false)
	e.position = u.position + Vector2(40, 16)   # on the first right-hand rays
	e.hits = 0
	w.enemies = [e]
	u.step(DT)
	th.check("Aura Blast: first step makes 2 rays", u.rays.size() == 2 and u.steps_done == 1)
	var frames := 1
	while u.steps_done < 13 and frames < 120:
		u.step(DT)
		frames += 1
	th.check("Aura Blast: all 25 rays out after 12 x 0.0583 s", u.rays.size() == 25 and absf(frames * DT - 12.0 * UnionAuraBlast.STEP_S) < 0.05, "%d rays, %.3f s" % [u.rays.size(), frames * DT])
	var up_ray: UnionAuraBlast.Ray = u.rays[-1]
	var hit: StageHit = a.hit
	th.check("Aura Blast: the straight-up ray stops on a surface above", up_ray.e.y < up_ray.q.y and absf(up_ray.e.x - up_ray.q.x) < 0.01 and hit.solid(int(up_ray.e.x), int(up_ray.e.y) - 1), str(up_ray.q, up_ray.e))
	th.check("Aura Blast: a young ray has its beam region", up_ray.shapes().size() >= 1)
	th.check("Aura Blast: every ray has a length", u.rays.all(func(r): return r.e.distance_to(r.q) > 0.0))
	var t0: float = u.parts[0].t
	th.check("Aura Blast: part 2 plays at 0.7x anim speed with full alpha (PS3-aura-blast-1)", t0 > 0.0 and absf(u.parts[2].t / t0 - 0.7) < 0.01 and u.parts[2].spr.modulate.a == 1.0, "%f %f" % [t0, u.parts[2].t])
	th.check("Aura Blast: parts z WEAPON+1, beam z PLAYER, impact / spark parts WEAPON+1", u.fx.z_index == DrawOrder.WEAPON + 1 and up_ray.z_index == DrawOrder.PLAYER and up_ray.impact.spr.z_index == DrawOrder.WEAPON + 1 and up_ray.sparks[0].part.spr.z_index == DrawOrder.WEAPON + 1)
	th.check("Aura Blast: hits with the union power and flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(8, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(8), "%d" % e.hits)
	th.check("Aura Blast: the rays share one re-hit list (at most one hit per 0.15 s)", e.hits <= int(frames * DT / UnionTable.rehit(8)) + 1, "%d" % e.hits)
	while not u.dead and frames < 300:
		u.step(DT)
		frames += 1
	th.check("Aura Blast: ends by its own clock (last ray 0.7 + 1.2 s), not o1a 1.33 s", u.dead and absf(frames * DT - 1.9) < 0.08, "%.3f s" % (frames * DT))
	th.check("Aura Blast: no ray left", lvl.get_children().all(func(c): return c.is_queued_for_deletion()))
	lvl.queue_free()

## Thunder Cross (docs/attacks/union/thunder-cross.md): body-centre spawn, 1.0 s charge, 4 static bolts at i*pi/2 snapped to walls, own 3.5 s clock, SE 0x1c9/0x1ca.
func _thunder(a: Player, w: CharacterAttack, e: Dummy) -> void:
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.THUNDER_CROSS) as UnionThunderCross
	th.check("Thunder Cross: the factory makes UnionThunderCross", u != null)
	u.setup(a, null, UnionTable.THUNDER_CROSS, 0)
	th.check("Thunder Cross: at the owner's body centre (0x82448730), not the feet", u.position == a.target_point())
	th.check("Thunder Cross: its own 3.5 s clock, not o1a / 59.94", u.life_max == UnionThunderCross.LIFE and absf(u.life_max - 3.5) < 1e-6)
	lvl.add_child(u)
	u.set_physics_process(false)
	th.check("Thunder Cross: cast SE 0x1c9 (SE_WAZA_TCROSS1)", SePlayer.played.has(SePlayer.cue(0x1c9)))
	u.step(DT)
	th.check("Thunder Cross: no bolts during the 1.0 s charge (+0x184)", u.bolts.is_empty() and not u.spawned)
	var frames := 1
	while not u.spawned and frames < 120:
		u.step(DT)
		frames += 1
	th.check("Thunder Cross: 4 bolts after ~1.0 s charge", u.bolts.size() == 4 and absf(frames * DT - UnionThunderCross.CHARGE) < 0.05, "%d bolts, %.3f s" % [u.bolts.size(), frames * DT])
	th.check("Thunder Cross: bolts at angles 0 / pi2 / pi / 3pi2 (a +)", is_equal_approx(u.bolts[0].angle, 0.0) and is_equal_approx(u.bolts[1].angle, PI / 2.0) and is_equal_approx(u.bolts[2].angle, PI) and is_equal_approx(u.bolts[3].angle, 3.0 * PI / 2.0))
	th.check("Thunder Cross: each bolt a swept region with length", u.bolts.all(func(b): return b.shapes().size() == 1 and b.end_pt.distance_to(b.position) > 0.0))
	th.check("Thunder Cross: at least one bolt snaps to a wall in stage00", u.bolts.any(func(b): return b.hit_wall))
	var ang0: float = u.bolts[0].angle
	u.step(DT)
	u.step(DT)
	th.check("Thunder Cross: bolts are static (spin +0x1b8 = 0)", is_instance_valid(u.bolts[0]) and is_equal_approx(u.bolts[0].angle, ang0))
	var best: UnionThunderCross.Bolt = u.bolts[0]   # the longest bolt (an open direction), to put the dummy on its band
	for b in u.bolts:
		if b.end_pt.distance_to(b.position) > best.end_pt.distance_to(best.position):
			best = b
	e.position = (best.position + best.end_pt) * 0.5 + Vector2(0, 16)   # the hurt box's centre (pos + (0, -16)) lands on the bolt's midpoint
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()   # a fresh frame (the static-check steps above may have left the dummy on cooldown)
	u.done.clear()
	u.step(DT)
	th.check("Thunder Cross: hits with the union power and flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(4, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(4), "%d" % e.hits)
	th.check("Thunder Cross: crackle SE 0x1ca every 0.2 s", SePlayer.played.has(SePlayer.cue(0x1ca)))
	while not u.dead and frames < 300:
		u.step(DT)
		frames += 1
	th.check("Thunder Cross: ends by its own 3.5 s clock", u.dead and absf(frames * DT - UnionThunderCross.LIFE) < 0.1, "%.3f s" % (frames * DT))
	# the object and its 4 bolts are freed; wall sparks are separate objects that end on their own clock
	var bolts_left := lvl.get_children().filter(func(c): return c is UnionThunderCross.Bolt and not c.is_queued_for_deletion())
	th.check("Thunder Cross: object and its 4 bolts freed", bolts_left.is_empty() and u.is_queued_for_deletion(), "%d bolts" % bolts_left.size())
	lvl.queue_free()

## Cocytus (docs/attacks/union/cocytus.md): body-centre +-12 spawn, a ground ice field (hit region, key 0x20), ICE element (0x200, no freeze status), re-hit 0.2003 s, own clock, SE 0x1cb/0x1cc.
func _cocytus(a: Player, w: CharacterAttack, e: Dummy) -> void:
	SePlayer.played.clear()
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.COCYTUS) as UnionCocytus
	th.check("Cocytus: the factory makes UnionCocytus", u != null)
	u.setup(a, null, UnionTable.COCYTUS, 0)   # param 0 -> +12 px by side
	th.check("Cocytus: at the owner's body centre (0x82448730) + 12 px, not the feet", u.position == a.target_point() + Vector2(UnionCocytus.POINT_X, 0))
	th.check("Cocytus: ICE element flag 0x200, no 0x20000 (o08 300 > 0), no freeze status bit", UnionTable.flags(6) == 0x80200202, "%x" % UnionTable.flags(6))
	th.check("Cocytus: sp06 clock rise 1.2179 + wait 0.2 + field 3.0447 s (PS3-cocytus-1)", absf(UnionCocytus.RISE - 1.21789) < 1e-3 and absf(UnionCocytus.FIELD - 3.0447) < 1e-3 and absf(u.life_max - (UnionCocytus.RISE + 0.2 + UnionCocytus.FIELD + UnionCocytus.FADE)) < 1e-4)
	th.check("Cocytus: own clock outlasts the o1a / 59.94 lock", u.life_max > UnionTable.duration(6))
	lvl.add_child(u)
	u.set_physics_process(false)
	th.check("Cocytus: rise SE 0x1cb (SE_WAZA_COCYTUS1)", SePlayer.played.has(SePlayer.cue(UnionCocytus.SE_RISE)))
	# an enemy inside frame 7's hit2 rect (x -29..27, y -96..0 from the point)
	e.position = u.position + Vector2(0, -32)   # hurt box centre (pos + (0,-16)) = point + (0, -48)
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()
	u.done.clear()
	# rise + wait + frames 0..6 at 0.4x: no field box (and no hit), SE 0x1cc at the state-2 restart
	var frames := 0
	while u.life < UnionCocytus.FIELD_START + 0.1 and frames < 200:
		u.step(DT)
		frames += 1
	th.check("Cocytus: no field box during the rise, wait and frames 0..6 (PS3-cocytus-2)", u.regions().is_empty() and e.hits == 0, "%d" % e.hits)
	th.check("Cocytus: field SE 0x1cc (SE_WAZA_COCYTUS2) at the state-2 restart", SePlayer.played.has(SePlayer.cue(UnionCocytus.SE_FIELD)))
	while u.regions().is_empty() and frames < 400:
		u.step(DT)
		frames += 1
	th.check("Cocytus: frame 7 box goes live 0.876 s into state 4", absf(u.life - (UnionCocytus.FIELD_START + UnionCocytus.BOX_DELAY)) < 0.04 and absf(UnionCocytus.BOX_DELAY - 0.876) < 1e-3, "%.3f" % u.life)
	th.check("Cocytus: the box is frame 7's hit2 rect (-29, -48, 56, 96) on the 48 px lifted point", u.regions().size() == 1 and u.regions()[0] == Rect2(u.position + Vector2(-29, -96), Vector2(56, 96)))
	# hit with the union power and flags, once per re-hit time
	e.hits = 0
	u.rehit_list.clear()
	u.done.clear()
	u.step(DT)
	th.check("Cocytus: hits with the union power and ICE flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(6, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(6), "%d" % e.hits)
	var n := int(UnionTable.rehit(6) / DT)
	var before := e.hits
	for _i in n - 2:
		u.step(DT)
	th.check("Cocytus: re-hit o18 / 59.94 = 0.2003 s (no second hit inside it)", e.hits == before, "%d" % e.hits)
	for _i in 4:
		u.step(DT)
	th.check("Cocytus: hits again after the re-hit time", e.hits == before + 1)
	# region gone during the fade, dead by its own clock
	var guard := 0
	while not u.dead and u.life < UnionCocytus.FIELD_END + 0.01 and guard < 600:
		u.step(DT)
		guard += 1
	th.check("Cocytus: the region ends when state 4 is over (fade has no hit)", u.regions().is_empty())
	# it is still alive after o1a (own clock outlasts the o1a lock)
	th.check("Cocytus: still alive after the o1a / 59.94 lock (own clock)", not u.dead and u.life > UnionTable.duration(6))
	guard = 0
	while not u.dead and guard < 120:
		u.step(DT)
		guard += 1
	th.check("Cocytus: ends by its own clock (rise + field + fade), not o1a", u.dead and u.life >= u.life_max)
	th.check("Cocytus: object freed", u.is_queued_for_deletion())
	lvl.queue_free()

## Phlegethon (docs/attacks/union/phlegethon.md): PS3 Shot_Phlegethon. Body-centre spawn, a ground field of scorching flames laid BOTH sides of the point (hit region, key 0x20),
## FIRE element (0x100), re-hit 0.500 s, own clock (build 0.64 + hold 3.5 + fade 1.5 = 5.64 s) far outlasting the 1.001 s o1a lock; not breakable.
func _phlegethon(a: Player, w: CharacterAttack, e: Dummy) -> void:
	SePlayer.played.clear()
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.PHLEGETHON) as UnionPhlegethon
	th.check("Phlegethon: the factory makes UnionPhlegethon", u != null)
	u.setup(a, null, UnionTable.PHLEGETHON, 0)   # param 0 -> dir +1
	th.check("Phlegethon: at the owner's body centre (0x82448730), not the feet", u.position == a.target_point())
	th.check("Phlegethon: FIRE element flag 0x100, no 0x20000 (o08 200 > 0), no bit 3 / 8 (not breakable)", UnionTable.flags(7) == 0x80200102 and (UnionTable.flags(7) & 8) == 0, "%x" % UnionTable.flags(7))
	th.check("Phlegethon: own clock (build + hold + fade = 5.64 s), not o1a / 59.94 = 1.001 s", absf(u.life_max - (UnionPhlegethon.BUILD + UnionPhlegethon.HOLD + UnionPhlegethon.FADE)) < 1e-4 and u.life_max > UnionTable.duration(7))
	th.check("Phlegethon: param 0 -> dir +1", u.dir == 1.0)
	var u1 := UnionObject.make(UnionTable.PHLEGETHON) as UnionPhlegethon
	lvl.add_child(u1)
	u1.set_physics_process(false)
	u1.setup(a, null, UnionTable.PHLEGETHON, 1)   # param 1 -> dir -1 (flames lean the other way)
	th.check("Phlegethon: param 1 -> dir -1", u1.dir == -1.0)
	lvl.add_child(u)
	u.set_physics_process(false)
	# an enemy standing in the ground flame band, to the right of the point
	e.position = u.position + Vector2(60, 16 + UnionPhlegethon.FIELD_TOP + UnionPhlegethon.FIELD_H * 0.5)   # hurt box centre (pos + (0,-16)) sits inside the band
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()
	u.done.clear()
	# step through the build so the field reaches full reach
	var frames := 0
	while u.life < UnionPhlegethon.BUILD and frames < 60:
		u.step(DT)
		frames += 1
	th.check("Phlegethon: a ground flame-field region once the field is built (both sides of the point)", not u.regions().is_empty() and u.regions()[0] is Rect2 and u.regions()[0].position.x < u.position.x and u.regions()[0].end.x > u.position.x)
	# hit with the union power and FIRE flags, once per re-hit time
	e.hits = 0
	u.rehit_list.clear()
	u.done.clear()
	u.step(DT)
	th.check("Phlegethon: hits with the union power and FIRE flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(7, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(7), "%d" % e.hits)
	var n := int(UnionTable.rehit(7) / DT)
	var before := e.hits
	for _i in n - 2:
		u.step(DT)
	th.check("Phlegethon: re-hit o18 / 59.94 = 0.500 s (no second hit inside it)", e.hits == before, "%d" % e.hits)
	for _i in 4:
		u.step(DT)
	th.check("Phlegethon: hits again after the re-hit time", e.hits == before + 1)
	# it is still alive well after o1a (own clock outlasts the 1.001 s lock)
	var guard := 0
	while not u.dead and u.life < UnionTable.duration(7) + 0.5 and guard < 200:
		u.step(DT)
		guard += 1
	th.check("Phlegethon: still alive after the o1a / 59.94 lock (own clock)", not u.dead and u.life > UnionTable.duration(7))
	# region gone by the end of the fade, dead by its own clock
	guard = 0
	while not u.dead and guard < 600:
		u.step(DT)
		guard += 1
	th.check("Phlegethon: ends by its own clock (build + hold + fade), not o1a", u.dead and u.life >= u.life_max)
	th.check("Phlegethon: object freed", u.is_queued_for_deletion())
	lvl.queue_free()

## Bloody Cross (docs/attacks/union/bloody-cross.md): PS3 Shot_BloodyCross, NOT a status-ailment move. Body-centre Grand Cross (vertical + horizontal bars = the hit region),
## own 3-phase clock grow 0.5 + hold 3.0 + fade 0.2 = ~3.7 s (NOT o1a / 59.94 = 3.5 s), shared key 0x20, no own SE; a per-enemy crimson cross burst on each new hit.
func _bloody(a: Player, w: CharacterAttack, e: Dummy) -> void:
	SePlayer.played.clear()
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.BLOODY_CROSS) as UnionBloodyCross
	th.check("Bloody Cross: the factory makes UnionBloodyCross", u != null)
	u.setup(a, null, UnionTable.BLOODY_CROSS, 0)
	th.check("Bloody Cross: at the owner's body centre (0x82448730), not the feet", u.position == a.target_point())
	th.check("Bloody Cross: own clock grow 0.5 + hold 3.0 + fade 0.2 = ~3.7 s, not o1a / 59.94 = 3.5 s", absf(u.life_max - (UnionBloodyCross.GROW + UnionBloodyCross.HOLD + UnionBloodyCross.FADE)) < 1e-6 and u.life_max > UnionTable.duration(1))
	th.check("Bloody Cross: not breakable (flags 0x80220022 = player | o0c bit0 0x20 | 0x20000 (o08 < 0); no bit 3 / 8)", UnionTable.flags(1) == (0x80200002 | 0x20 | 0x20000) and (UnionTable.flags(1) & 8) == 0, "%x" % UnionTable.flags(1))
	lvl.add_child(u)
	u.set_physics_process(false)
	# an enemy on the vertical bar, above the body centre (hurt box centre pos + (0,-16))
	e.position = u.position + Vector2(0, -40 + 16)
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()
	u.done.clear()
	# grow phase: the cross forms and the region grows
	u.step(DT)
	th.check("Bloody Cross: a Grand Cross region (vertical + horizontal bars) once it grows", u.regions().size() == 2 and u.regions().all(func(r): return r is Rect2))
	var frames := 1
	while u.phase == 0 and frames < 60:
		u.step(DT)
		frames += 1
	th.check("Bloody Cross: grow -> hold after ~0.5 s", u.phase == 1 and absf(frames * DT - UnionBloodyCross.GROW) < 0.05, "%.3f s" % (frames * DT))
	# hit with the union power and flags, once per re-hit time, and a per-enemy burst spawned
	e.hits = 0
	u.rehit_list.clear()
	u.done.clear()
	u.bursts.clear()
	u.step(DT)
	th.check("Bloody Cross: hits with the union power and flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(1, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(1), "%d" % e.hits)
	th.check("Bloody Cross: a crimson cross burst spawns on the struck enemy (the 0x8253D6D0 sub-object)", u.bursts.size() == 1)
	var n := int(UnionTable.rehit(1) / DT)
	var before := e.hits
	for _i in n - 2:
		u.step(DT)
	th.check("Bloody Cross: re-hit o18 / 59.94 = 0.834 s (no second hit inside it)", e.hits == before, "%d" % e.hits)
	for _i in 4:
		u.step(DT)
	th.check("Bloody Cross: hits again after the re-hit time", e.hits == before + 1)
	# hold -> fade -> dead by the own clock; the region ends in the fade
	var guard := 0
	while u.phase < 2 and guard < 400:
		u.step(DT)
		guard += 1
	th.check("Bloody Cross: the region ends in the fade (no box)", u.regions().is_empty())
	th.check("Bloody Cross: still alive after the o1a / 59.94 lock (own clock outlasts it)", not u.dead and u.life > UnionTable.duration(1))
	guard = 0
	while not u.dead and guard < 120:
		u.step(DT)
		guard += 1
	th.check("Bloody Cross: ends by its own clock (grow + hold + fade), not o1a", u.dead and u.life >= u.life_max)
	th.check("Bloody Cross: object freed", u.is_queued_for_deletion())
	lvl.queue_free()

## Thousand Blades (docs/attacks/union/thousand-blades.md): body-centre spawner, 50 knives over ~2.0 s (interval 0.04 s), throw side = param (0 +x / 1 -x),
## all knives share one re-hit list (key 0x20, 0.017 s = flurry), own-clock lifetime, SE 0xb4 per knife; Thousand Blades is the one move whose joiner flinches.
func _blades(a: Player, w: CharacterAttack, e: Dummy, dc: DualCrush) -> void:
	SePlayer.played.clear()
	var lvl := Node2D.new()
	root.add_child(lvl)
	var u := UnionObject.make(UnionTable.THOUSAND_BLADES) as UnionThousandBlades
	th.check("Thousand Blades: the factory makes UnionThousandBlades", u != null)
	u.setup(a, null, UnionTable.THOUSAND_BLADES, 0)   # param 0 (Jonathan id 3) -> +x throw
	th.check("Thousand Blades: at the owner's body centre (0x82448730), not the feet", u.position == a.target_point())
	th.check("Thousand Blades: not breakable (flags 0x80200082 carry no bit 3 / 8)", UnionTable.flags(3) == (0x80200002 | 0x80) and (UnionTable.flags(3) & 8) == 0)
	th.check("Thousand Blades: the knives are the Knife subweapon (no life of their own but 60 s), not o1a", u.life_max >= BelmontKnife.LIFE)
	lvl.add_child(u)
	u.set_physics_process(false)
	# one knife per interval (0.04 s; the exe resets the timer to 0, so at 60 fps the crossing takes 3 frames); the first knife flies +x (param 0)
	for _i in 3:
		u.step(DT)
	th.check("Thousand Blades: first knife after the interval, flies +x (param 0)", u.spawned == 1 and u.blades.size() == 1 and u.sign_x == 1.0 and u.blades[0].vel == Vector2(600, 0))
	th.check("Thousand Blades: the knife is the Knife subweapon object (p_uy00 frame 15), flying level", u.blades[0] is BelmontKnife and u.blades[0].frame == 15 and u.blades[0].rotation == 0.0)
	th.check("Thousand Blades: knife SE 0xb4 per spawn", SePlayer.played.has(SePlayer.cue(UnionThousandBlades.SE_KNIFE)))
	# an enemy in the knives' band, in front of the body centre: hit by the stream, many times (shared short re-hit)
	e.position = u.position + Vector2(50, 16 + (UnionThousandBlades.Y_LO + UnionThousandBlades.Y_HI) * 0.5)   # hurt box centre (pos + (0, -16)) sits in the knife band [-18, -5]
	e.hits = 0
	w.enemies = [e]
	u.rehit_list.clear()
	u.done.clear()
	for _i in 40:
		u.step(DT)
	th.check("Thousand Blades: the knives hit with the union power and flags", e.hits >= 1 and is_equal_approx(e.last_power, UnionTable.power(3, UnionTable.int_of(a))) and e.last_flags == UnionTable.flags(3), "%d hits" % e.hits)
	th.check("Thousand Blades: every knife that lands ends (one hit each)", e.hits >= 3 and e.hits <= u.spawned and u.blades.size() == u.spawned - e.hits, "%d hits, %d of %d left" % [e.hits, u.blades.size(), u.spawned])
	# spawn-rate: all 50 out after ~2.5 s (interval 0.04 s = 3 frames at 60 fps, reset-to-0)
	var frames := 43
	while u.spawned < UnionThousandBlades.COUNT and frames < 300:
		u.step(DT)
		frames += 1
	th.check("Thousand Blades: 50 knives over ~2.5 s (interval 0.04 s, 3 frames each)", u.spawned == UnionThousandBlades.COUNT and absf(frames * DT - 2.5) < 0.2, "%d knives, %.3f s" % [u.spawned, frames * DT])
	# the object lives on until the last knife is gone (here: it reaches the enemy, or 60 s without a wall), then frees
	var guard := 0
	while not u.dead and guard < 3800:
		u.step(DT)
		guard += 1
	th.check("Thousand Blades: ends when all 50 thrown and the last knife is gone", u.dead and u.is_queued_for_deletion(), "%.3f s after the last spawn" % (guard * DT))
	lvl.queue_free()
	# param 1 (e.g. Charlotte id 7) -> -x throw
	var lvl2 := Node2D.new()
	root.add_child(lvl2)
	var u2 := UnionObject.make(UnionTable.THOUSAND_BLADES) as UnionThousandBlades
	u2.setup(a, null, UnionTable.THOUSAND_BLADES, 1)
	lvl2.add_child(u2)
	u2.set_physics_process(false)
	for _i in 3:
		u2.step(DT)
	th.check("Thousand Blades: param 1 throws -x (side flips the spawn / velocity sign)", u2.sign_x == -1.0 and u2.blades.size() == 1 and u2.blades[0].vel.x < 0.0 and u2.blades[0].position.x < u2.position.x)
	# joiner-flinch path intact: Thousand Blades is the one move whose 0x24 does not hold the hit
	dc.rec(0).state = DualCrush.MOVE
	dc.rec(0).index = UnionTable.THOUSAND_BLADES
	th.check("Thousand Blades: the joiner flinches in 0x24 (holds_hit false)", not dc.holds_hit(a))
	dc.rec(0).index = UnionTable.MEGIDDO
	th.check("Thousand Blades: other moves still hold the hit in 0x24", dc.holds_hit(a))
	dc.rec(0).state = 0
	# frees with its owner (physics on, like the Aura Blast free-check)
	var own := Node2D.new()
	own.position = a.position
	root.add_child(own)
	var lvl3 := Node2D.new()
	root.add_child(lvl3)
	var u3 := UnionObject.make(UnionTable.THOUSAND_BLADES) as UnionThousandBlades
	u3.setup(own, null, UnionTable.THOUSAND_BLADES, 0)
	lvl3.add_child(u3)
	for _i in 10:
		u3.step(DT)
	var had := u3.blades.size()
	own.queue_free()
	await process_frame
	for _i in 60:   # the knives' line trails fade out on their own
		await physics_frame
	await process_frame
	th.check("Thousand Blades: owner gone -> the object and its knives are freed", had > 0 and lvl3.get_child_count() == 0, "%d %d" % [had, lvl3.get_child_count()])
	lvl2.queue_free()
	lvl3.queue_free()
