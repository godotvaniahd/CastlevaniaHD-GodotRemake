# Headless test: godot --headless --path godot --script res://tests/characters/alucard_spells_test.gd
# Roadmap M2/06: Alucard's spells: Hellfire (tap / hold = Dark Inferno), Tetra Spirit, Dark Metamorphosis with the blood heal, Soul Steal.
# Values: CHARACTERS.md "Alucard spells". Prints PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

func _player(world: Node2D) -> Player:
	var h := StageHit.new()
	h.w = 80; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	for ty in range(20, 30):   # wall at x = 800..815
		h.data[(ty * h.w + 50) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	return p

func _init() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var d := Dummy.new()
	d.position = Vector2(500, FLOOR)
	world.add_child(d)
	var atk := AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	var sp := AlucardSpells.new()
	p.add_child(sp)
	sp.setup_alucard(p, world, p.def, atk, null)
	sp.enemies = [d]
	p.soul = sp
	await physics_frame
	# --- Hellfire: 10 MP, cast anim 0xef, flame at the cast point, 10 px/s +10 per tick up to 300, damage 8 + (8/64 + 0.25) * 5, hits every frame (re-hit 1 tick)
	sp.spells[0] = AlucardSpells.HELLFIRE
	p.mp = 100.0
	p.facing = 1
	th.check_near("hellfire accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("hellfire paid 10 MP", p.mp, 90.0, 0.01)
	th.check_near("hellfire cast anim 0xef", sp.cast_opd, p.def.opd_of(0xef), 0)
	th.check_near("no flame at the Enter frame (pushed at 1/3 s)", sp.shots.size(), 0, 0)
	sp.script_b = 0   # tap: B released
	var t0 := 0
	while sp.shots.is_empty() and t0 < 60:
		await physics_frame
		t0 += 1
	th.check_near("three flames at 1/3 s", sp.shots.size(), 3, 0)
	th.check_near("push time about 20 ticks", t0, 20, 2)
	var vars := []
	for s in sp.shots:
		vars.append(s.variant)
	th.check_near("variants 0 1 2", vars[0] * 100 + vars[1] * 10 + vars[2], 12, 0)
	var h: AlucardHellfire = sp.shots[0]
	th.check_eq("contact h", [h.get_meta("hit_flags", 0), h.get_meta("knock_speed", 0.0)] if h != null else [], [0x80000102, 100.0])
	th.check_near("flame spawns at the cast point", h.position.distance_to(p.target_point()), 0.0, 0.01)
	th.check_near("hellfire damage", h.power, 8.0 + (8.0 / 64.0 + 0.25) * 5.0, 0.001)
	th.check_near("hellfire re-hit one tick", h.get_meta("rehit_time"), 1.0 / 59.94, 0.0001)
	await physics_frame   # state 0
	await physics_frame   # first moving tick: speed 10
	th.check_near("first velocity 10", h.vel.x, 10.0, 0.01)
	for i in 4:
		await physics_frame
	th.check_near("speed ramps by 10 per tick", h.vel.x, 50.0, 0.01)
	var hit_frames := 0
	for i in 120:
		await physics_frame
		if not is_instance_valid(h) or h.dead or h.exploded:
			break
	th.check_near("flame hit the dummy ahead", 1.0 if d.got.size() > 0 else 0.0, 1.0, 0)
	th.check_near("flame max speed 300", 300.0 if (not is_instance_valid(h) or h.speed >= 300.0) else h.speed, 300.0, 0.01)
	for i in 120:
		await physics_frame
		if not is_instance_valid(h) or h.dead:
			break
	th.check_near("flame ends at the wall or its life", 1.0 if (not is_instance_valid(h) or h.dead or h.exploded) else 0.0, 1.0, 0)
	# AL-I-2 (CONFIRMED 0x823c2230 = the dynamic overlay byte only): a plain grid wall does not stop it; a gimmick (overlay) wall at x = 800 does
	for ty in p.hit.h:
		p.hit.set_type(800 >> 4, ty, 3)
	var w := AlucardHellfire.new()   # wall: a flame started 100 px before the wall at x = 800 explodes there
	w.setup_spell(1, 9.0, Vector2(700, FLOOR - 20))
	w.overlay_at = p.hit.overlay_point
	w.is_solid = p.hit.point
	world.add_child(w)
	for i in 120:
		await physics_frame
		if w.exploded or w.dead:
			break
	th.check_near("flame explodes at the wall", 1.0 if w.exploded else 0.0, 1.0, 0)
	th.check_near("flame stopped at the wall", w.position.x, 800.0, 6.0)
	th.check_near("no hit boxes after the explosion", w.hit_rects().size(), 0, 0)
	# Sway (MEASURED, Xenia log alu_hell): variant 2 rises with slope -(y - (y0 - 15)) / 15 (1.0 at the start), 1-tick lag; after 9 updates (state 0 + 8 moving)
	# the flame is 4.157 px up (log row t+8: 2329.5 -> 2325.343), it settles at exactly 15 px and never overshoots; variant 1 mirrors it downward.
	var sw: Array = []
	for v in [1, 2]:
		var f := AlucardHellfire.new()
		f.variant = v
		f.setup_spell(1, 9.0, Vector2(100, 200))
		world.add_child(f)
		sw.append(f)
	for i in 9: await physics_frame
	th.check_near("sway up 4.157 px after 9 updates (log)", sw[1].position.y - 200.0, -4.157, 0.1)
	th.check_near("sway down mirrors it", sw[0].position.y - 200.0, 4.157, 0.1)
	var over := 0.0
	for i in 40:
		await physics_frame
		over = maxf(over, 200.0 - sw[1].position.y)
	th.check_near("sway settles 15 px up", sw[1].position.y - 200.0, -15.0, 0.05)
	th.check_near("sway never overshoots 15 px", over, 15.0, 0.05)
	th.check_near("sway down settles 15 px", sw[0].position.y - 200.0, 15.0, 0.05)
	for f in sw:
		f.queue_free()
	# --- Tetra Spirit: 30 MP, four spirits at the offsets, Summon Spirit damage
	for i in 90: await physics_frame
	sp.spells[0] = AlucardSpells.TETRA_SPIRIT
	p.mp = 100.0
	var n0 := sp.shots.size()
	th.check_near("tetra accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("tetra paid 30 MP", p.mp, 70.0, 0.01)
	th.check_near("four spirits", sp.shots.size() - n0, 4, 0)
	var s0: AlucardSpirit = sp.shots[n0]
	th.check_eq("contact s0", [s0.get_meta("hit_flags", 0), s0.get_meta("knock_speed", 0.0)] if s0 != null else [], [0x80001002, 200.0])
	var s3: AlucardSpirit = sp.shots[n0 + 3]
	th.check_near("spirit 0 offset x -60", s0.position.x, p.target_point().x - 60.0, 0.01)
	th.check_near("spirit 3 offset y -50 - 60", s3.position.y, p.target_point().y - 50.0 - 60.0, 0.01)
	th.check_near("only spirit 0 plays the sound", 1.0 if (not s0.silent and s3.silent) else 0.0, 1.0, 0)
	th.check_near("tetra spirit damage = Summon Spirit record", s0.power, 5.0 + (5.0 / 64.0 + 0.25) * 5.0, 0.001)
	for i in 200: await physics_frame
	# --- Hold B: Hellfire with B still held at 1/3 s -> Dark Inferno (Dracula soul object): damage 12 + (12/64 + 0.25) * 5, slow start 40 px/s, cap 160
	sp.spells[0] = AlucardSpells.HELLFIRE
	p.mp = 100.0
	n0 = sp.shots.size()
	sp.script_b = 1
	th.check_near("hold cast accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	t0 = 0
	while sp.shots.size() == n0 and t0 < 60:
		await physics_frame
		t0 += 1
	th.check_near("one Dark Inferno at 1/3 s", sp.shots.size() - n0, 1, 0)
	var di: AlucardDarkInferno = sp.shots[n0] if sp.shots.size() > n0 and sp.shots[n0] is AlucardDarkInferno else null
	th.check_eq("contact di", [di.get_meta("hit_flags", 0), di.get_meta("knock_speed", 0.0)] if di != null else [], [0x80021102, 200.0])
	th.check_near("shot is the Dark Inferno", 1.0 if di != null else 0.0, 1.0, 0)
	if di != null:
		th.check_near("dark inferno damage", di.power, 12.0 + (12.0 / 64.0 + 0.25) * 5.0, 0.001)
		th.check_near("dark inferno spawns 25 px ahead", di.position.x, p.target_point().x + 25.0, 0.01)
		th.check_near("dark inferno rehit 20 ticks", di.get_meta("rehit_time"), 20.0 / 59.94, 0.0001)
		for i in 240:
			await physics_frame
			if di.state == 2 and di.speed >= 160.0:
				break
		th.check_near("dark inferno reaches 160 px/s", di.speed, 160.0, 0.5)
		for i in 600:
			await physics_frame
			if not is_instance_valid(di) or di.dead:
				break
		th.check_near("dark inferno ends", 1.0 if (not is_instance_valid(di) or di.dead) else 0.0, 1.0, 0)
	# --- DI-P1: a puff starts still, accelerates (orb vx, -100), life 0.7 s with alpha 1 -> 0, the bom anim loops
	var dw := Node2D.new()
	world.add_child(dw)
	var dd := AlucardDarkInferno.new()
	dw.add_child(dd)
	dd.position = Vector2(100, 100)
	dd.vel = Vector2(100.0, 0.0)
	dd._puff()
	var pf: AnimatedSprite2D = null
	for c in dw.get_children():
		if c is AlucardDarkInferno.DarkPuff:
			pf = c
	th.check_near("puff spawned", 1.0 if pf != null else 0.0, 1.0, 0)
	if pf != null:
		var p0: Vector2 = pf.position
		th.check_near("puff starts still", pf.v.length(), 0.0, 0.001)
		th.check_near("bom loops", 1.0 if pf.sprite_frames.get_animation_loop(AlucardDarkInferno.ANIM_BOM) else 0.0, 1.0, 0)
		for i in 30: await physics_frame
		var dtm: float = 30.0 / Engine.physics_ticks_per_second
		th.check_near("puff x after 0.5 s = 0.5 vx t^2", pf.position.x - p0.x, 0.5 * 100.0 * dtm * dtm, 2.5)
		th.check_near("puff y after 0.5 s = -50 t^2", pf.position.y - p0.y, -50.0 * dtm * dtm, 1.5)
		th.check_near("puff alpha after 0.5 s", pf.modulate.a, (0.7 - dtm) / 0.7, 0.05)
		for i in 20: await physics_frame
		th.check_near("puff freed at 0.7 s", 1.0 if (not is_instance_valid(pf) or pf.is_queued_for_deletion()) else 0.0, 1.0, 0)
	dw.queue_free()
	sp.script_b = -1
	for i in 90: await physics_frame
	# --- Hellfire without MP is refused
	for i in 90: await physics_frame
	p.mp = 5.0
	th.check_near("hellfire refused without MP", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 0.0, 0)
	# --- Dark Metamorphosis: 10 MP, anim 8, no shot, an aura that lives 120 s or until RB
	sp.spells[0] = AlucardSpells.DARK_METAMORPHOSIS
	p.mp = 100.0
	th.check_near("dm accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("dm paid 10 MP", p.mp, 90.0, 0.01)
	th.check_near("dm cast anim 8 -> OPD 23", sp.cast_opd, 23, 0)
	var shots_before := sp.shots.size()
	for i in 40: await physics_frame
	th.check_near("dm aura alive", 1.0 if sp.dark_meta_active() else 0.0, 1.0, 0)
	th.check_near("dm pushes no shot", sp.shots.size(), shots_before, 0)
	for i in 240: await physics_frame
	th.check_near("dm rings finished after 3 s: steady state", sp.dark_meta.state, 2, 0)
	# Recast (MEASURED, alu_meta): the old aura enters state 3 on the tick the new one spawns and fades at 0.5/s from its current intensity
	var old_dm: AlucardDarkMeta = sp.dark_meta
	for i in 120: await physics_frame
	p.mp = 100.0
	th.check_near("dm recast accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("old aura fades (state 3)", old_dm.state, 3, 0)
	th.check_near("new aura replaces it", 1.0 if sp.dark_meta != old_dm and sp.dark_meta_active() else 0.0, 1.0, 0)
	var fade_ticks := 0
	var i0 := old_dm.intensity
	while is_instance_valid(old_dm) and not old_dm.dead and fade_ticks < 200:
		await physics_frame
		fade_ticks += 1
	th.check_near("old aura gone after intensity / 0.5 s", fade_ticks, i0 / 0.5 * 60.0, 3.0)
	for i in 240: await physics_frame
	th.check_near("new aura steady", sp.dark_meta.state, 2, 0)
	# --- Blood heal (0x82228938 / 0x8222c230 / 0x8222bd18): slash blood inside the body box while the aura lives = ceil(0.1 x droplets inside)
	p.hp = 100.0
	var hp0 := p.hp
	var b := BloodEffect.spawn(world, p.body_rect().get_center(), Vector2(1, 0), 0x20, 0)
	th.check_near("slash on a bleeding enemy makes blood", 1.0 if b != null else 0.0, 1.0, 0)
	th.check_near("no blood from a bloodless enemy (o4a -1)", 1.0 if BloodEffect.spawn(world, Vector2.ZERO, Vector2.ONE, 0x20, -1) == null else 0.0, 1.0, 0)
	th.check_near("no blood from a blunt hit", 1.0 if BloodEffect.spawn(world, Vector2.ZERO, Vector2.ONE, 0x40, 0) == null else 0.0, 1.0, 0)
	for i in 60: await physics_frame
	th.check_near("blood in the body box heals up to 10 HP", sp.healed, 10.0, 2.0)
	th.check_near("hp rose by the heal", p.hp - hp0, sp.healed, 0.001)
	var healed0 := sp.healed
	BloodEffect.spawn(world, p.body_rect().get_center() + Vector2(0, -200), Vector2(1, 0), 0x20, 0)
	for i in 60: await physics_frame
	th.check_near("blood away from the body heals nothing", sp.healed - healed0, 0.0, 0.0)
	sp.dark_meta.cancel_press = true
	await physics_frame
	await physics_frame
	th.check_near("dm ends (Mist)", 1.0 if sp.dark_meta_active() else 0.0, 0.0, 0)
	BloodEffect.spawn(world, p.body_rect().get_center(), Vector2(1, 0), 0x20, 0)
	healed0 = sp.healed
	for i in 60: await physics_frame
	th.check_near("no blood heal without the aura", sp.healed - healed0, 0.0, 0.0)
	# --- Soul Steal (0x8253cc98): 30 MP, field at the cast point - 60, circle r 90 live after the flash grew (0.25 s) until 2.0 s in all, re-hit 0.5 s, one sparkle per hit;
	# whole object 138 ticks (MEASURED, alu_steal: grow 0.25 + live 1.75 + shrink 0.25 s)
	for i in 30: await physics_frame
	d.position = Vector2(380, FLOOR)
	d.got.clear()
	sp.spells[0] = AlucardSpells.SOUL_STEAL
	p.mp = 100.0
	var n1 := sp.shots.size()
	th.check_near("soul steal accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("soul steal paid 30 MP", p.mp, 70.0, 0.01)
	var ss: AlucardSoulSteal = sp.shots[n1] if sp.shots.size() > n1 and sp.shots[n1] is AlucardSoulSteal else null
	th.check_eq("contact ss", [ss.get_meta("hit_flags", 0), ss.get_meta("knock_speed", 0.0)] if ss != null else [], [0x80001002, 200.0])
	th.check_near("soul steal field pushed", 1.0 if ss != null else 0.0, 1.0, 0)
	if ss != null:
		th.check_near("field 60 px above the cast point", ss.position.y, p.target_point().y - 60.0, 0.01)
		th.check_near("soul steal damage 9 + (9/64 + 0.25) x 5", ss.power, 9.0 + (9.0 / 64.0 + 0.25) * 5.0, 0.001)
		var t1 := 0
		while not ss.active() and t1 < 120:
			await physics_frame
			t1 += 1
		th.check_near("field live after the 0.25 s flash (log: 17 ticks)", t1, 16, 2)
		th.check_near("no hit before the field is live", d.got.size(), 0, 0)
		var t2 := t1
		while ss.active() and t2 < 300:
			await physics_frame
			t2 += 1
		th.check_near("field off at 2.0 s in all (log: state 4 at 2.04 s)", t2, 120, 2)
		th.check_near("field hits every 0.5 s while live (0.25 .. 2.0 s: 4 hits)", d.got.size(), 4, 1)
		th.check_near("one sparkle per hit", ss.particles.size(), d.got.size(), 0)
		var far := Dummy.new()
		far.position = Vector2(320 + 120, FLOOR - 200)
		th.check_near("circle test: a box 120 px away is outside r 90", 1.0 if ss.overlaps(far.hurt_boxes()) else 0.0, 0.0, 0)
		var t3 := t2
		while is_instance_valid(ss) and t3 < 600:
			await physics_frame
			t3 += 1
		th.check_near("field ends after the flash shrinks", 1.0 if not is_instance_valid(ss) else 0.0, 1.0, 0)
		th.check_near("whole Soul Steal life 138 ticks (log)", t3, 137, 3)
		for i in 200: await physics_frame
		var left := 0
		for q in world.get_children():
			if q is AlucardSoulParticle:
				left += 1
		th.check_near("sparkles reached Alucard and vanished (trail crosses fade within 1 s more)", left, 0, 0)
	# --- VB-V2: an accepted B request adds 1 to the shared obj+0x280 count (AlucardAttack.accepted); a refusal (MP short) does not
	for i in 120: await physics_frame
	sp.cooldowns = [0.0, 0.0, 0.0, 0.0]
	var a0 := atk.accepted
	p.mp = 0.0
	th.check_near("VB-V2 refused (no MP)", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 0.0, 0)
	th.check_near("VB-V2 refusal not counted", atk.accepted - a0, 0, 0)
	p.mp = 100.0
	th.check_near("VB-V2 B spell accepted", 1.0 if sp.request(SomaSouls.SLOT_B) else 0.0, 1.0, 0)
	th.check_near("VB-V2 accepted B spell counted", atk.accepted - a0, 1, 0)
	th.finish()

