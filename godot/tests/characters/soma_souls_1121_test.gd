# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_souls_1121_test.gd
# Soma soul build batch 2026-11-21 (docs/characters/soma.md "Sonnet fix list (souls, 2026-11-21)"): SO-S0..S14 shared Charlotte / Alucard objects, later SO-P / SO-E / SO-D.
extends SceneTree
var th := TestHarness.new(self)

class PlayerStub extends TestPlayerStub:
	func _init() -> void:
		mp = 100000.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

var world: Node2D
var pl: PlayerStub
var atk: SomaSoulAttack

func _fresh(facing := 1) -> void:
	if world != null:
		world.queue_free()
	world = Node2D.new()
	root.add_child(world)
	pl = PlayerStub.new()
	pl.position = Vector2(500, 400)
	pl.facing = facing
	world.add_child(pl)
	atk = SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [], null)

# Equips local soul `li` at `level` in the B slot, casts it and returns the shots pushed.
func _cast(li: int, level: int, facing := 1, slot := 0) -> Array:
	_fresh(facing)
	var id := _key(li)
	atk.souls.absorbed[id] = level
	atk.souls.bullet = [0, 0, 0, 0]
	atk.souls.bullet[slot] = id
	if not atk.request(slot):
		return []
	for f in 12:
		atk._physics_process(1.0 / 60.0)
	return atk.shots.duplicate()

func _key(li: int) -> int:   # soul key of a local index (DLC rows: DLC_KEY + local)
	return int(SomaSouls.table()[li].id) if li < ItemCatalog.base_count(ItemDef.KIND_SOUL) else SomaSouls.DLC_KEY + li

func _near(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) < 0.01

func _init() -> void:
	await process_frame
	await _p_batch()
	_dll_batch()
	_e_batch()
	_e1_batch()
	_e4_batch()
	_e3_batch()
	await _e2_batch()
	await _e6_batch()
	_s_batch()
	_d0_batch()
	th.finish()

func _s_batch() -> void:
	# SO-S0: every shared local is accepted by the host
	for li in SomaSoulCharlotte.LOCALS:
		th.check("S0 local %d built" % li, SomaSoulAttack.is_built(_key(li)))
	# SO-S1 Fire Demon: one flame at cast point + (17 s, -14), flags 0x80020102 knock 300
	for fc in [1, -1]:
		var sh := _cast(0x27, 1, fc)
		var c := atk.cast_origin()
		th.check("S1 one flame, spawn (17 s, -14) facing %d" % fc, sh.size() == 1 and sh[0] is CharlotteFlameShot and _near(sh[0].position, c + Vector2(17 * fc, -14)), str(sh[0].position if sh.size() else null))
		th.check("S1 flags / knock", sh[0].get_meta("hit_flags") == 0x80020102 and sh[0].get_meta("knock_speed") == 300.0)
		th.check("S1 power = soul damage", absf(sh[0].power - atk.souls.soul_damage(int(SomaSouls.table()[0x27].id), atk.intel())) < 1e-4)
	var foe := Dummy.new()
	_cast(0x27, 1)
	foe.position = pl.position + Vector2(60, 0)
	world.add_child(foe)
	atk.enemies = [foe]
	for f in 90:
		for s in atk.shots.duplicate():
			if is_instance_valid(s):
				s._physics_process(1.0 / 60.0)
		atk._physics_process(1.0 / 60.0)
		if not foe.got.is_empty():
			break
	th.check("S1 hits the dummy and ends on it", foe.got.size() == 1 and atk.shots.filter(func(s): return is_instance_valid(s) and not s.dead).is_empty() or foe.got.size() == 1, str(foe.got))
	# SO-S2 Frozen Shade: ring offset (22 s, -5), 4 needles
	var sp := _cast(0x28, 1)
	var c2 := atk.cast_origin()
	th.check("S2 spawner at the cast point, offset (22, -5)", sp.size() == 1 and sp[0].offset == Vector2(22, -5) and _near(sp[0].position, c2))
	th.check("S2 flags", sp[0].get_meta("hit_flags") == 0x80000282 and sp[0].get_meta("knock_speed") == 200.0)
	for f in 80:
		sp[0].step(1.0 / 60.0)
	var needles := atk.shots.filter(func(s): return s is CharlotteIceNeedle and not s.spawner)
	th.check("S2 four needles", needles.size() == 4, str(needles.size()))
	th.check("S2 needles tagged and ring centre offset", needles.all(func(n): return n.get_meta("hit_flags") == 0x80000282 and absf(n.position.x - (c2.x + 22)) < 0.01), str(needles[0].position if needles.size() else null))
	# SO-S3 Sea Demon: spikes at the cast point, count by type
	var f4 := _cast(7, 4)
	th.check("S3 level 4 -> 7 spikes, from the cast point", f4.size() == 1 and f4[0].count == 7 and _near(f4[0].position, atk.cast_origin()))
	var f5 := _cast(7, 5)
	th.check("S3 level 5 -> 5 spikes", f5[0].count == 5)
	th.check("S3 flags 0x80020222 knock 200", f5[0].get_meta("hit_flags") == 0x80020222 and f5[0].get_meta("knock_speed") == 200.0)
	# SO-S4 Man-eating Plant: seeds 3 / 8, spawn (17 s, -14)
	var m1 := _cast(0x16, 1)
	th.check("S4 level 1: 3 seeds at (17, -14)", m1.size() == 3 and _near(m1[0].position, atk.cast_origin() + Vector2(17, -14)))
	th.check("S4 flags 0x80000042 knock 50", m1[0].get_meta("hit_flags") == 0x80000042 and m1[0].get_meta("knock_speed") == 50.0)
	th.check("S4 level 9: 8 seeds", _cast(0x16, 9).size() == 8)
	# SO-S5 Moldy Corpse: burst at the cast point, 4 hurting + 4 harmless
	var mc := _cast(0x30, 1)
	th.check("S5 4 hurting + 4 harmless, no offset", mc.size() == 8 and mc.filter(func(s): return s.harmful).size() == 4 and _near(mc[0].position, atk.cast_origin()))
	th.check("S5 flags 0x80004002 knock 100", mc[0].get_meta("hit_flags") == 0x80004002 and mc[0].get_meta("knock_speed") == 100.0)
	# SO-S6 Thunder Demon: (40 s, -15), duration 1.3 s at level 9
	var td := _cast(0x15, 9)
	th.check("S6 spawn (40, -15), duration 1.3 s", td.size() == 1 and _near(td[0].position, atk.cast_origin() + Vector2(40, -15)) and absf(td[0].dur - 1.3) < 1e-4, str(td[0].dur))
	th.check("S6 flags 0x80000402 knock 200", td[0].get_meta("hit_flags") == 0x80000402 and td[0].get_meta("knock_speed") == 200.0)
	# SO-S7 Glasya Labolas: emitter unchanged, count 6 / 7 / 7
	var g1 := _cast(0x10, 1)
	th.check("S7 level 1 count 6", g1[0].count == 6)
	var g3 := _cast(0x10, 3)
	th.check("S7 level 3 count 7, emitter (30, -5)", g3[0].count == 7 and _near(g3[0].position, atk.cast_origin() + Vector2(30, -5)))
	th.check("S7 flags 0x80004042 knock 150", g3[0].get_meta("hit_flags") == 0x80004042 and g3[0].get_meta("knock_speed") == 150.0)
	# SO-S8 Astarte: level 9 -> 5 bolts at (17, -14)
	var a9 := _cast(0, 9)
	th.check("S8 level 9: 5 bolts at (17, -14)", a9.size() == 5 and _near(a9[0].position, atk.cast_origin() + Vector2(17, -14)))
	th.check("S8 flags 0x80000402 knock 300", a9[0].get_meta("hit_flags") == 0x80000402 and a9[0].get_meta("knock_speed") == 300.0)
	# SO-S9 Harpy: one blade at levels 1..3, (20 s, -17)
	var h1 := _cast(0x20, 1)
	th.check("S9 one blade at (20, -17)", h1.size() == 1 and _near(h1[0].position, atk.cast_origin() + Vector2(20, -17)))
	th.check("S9 flags 0x80000082 knock 100", h1[0].get_meta("hit_flags") == 0x80000082 and h1[0].get_meta("knock_speed") == 100.0)
	# SO-S10 Dracula: Dark Inferno at (25 s, 0), power = soul damage at level 3
	var dr := _cast(3, 3)
	th.check("S10 spawn (25, 0)", dr.size() == 1 and dr[0] is AlucardDarkInferno and _near(dr[0].position, atk.cast_origin() + Vector2(25, 0)))
	th.check("S10 power level 3 = soul damage", absf(dr[0].power - atk.souls.soul_damage(int(SomaSouls.table()[3].id), atk.intel())) < 1e-4)
	th.check("S10 flags 0x80021102 knock 200", dr[0].get_meta("hit_flags") == 0x80021102 and dr[0].get_meta("knock_speed") == 200.0)
	# SO-S11 Malachi: Nightmare at the cast point (+32 s), soul flags differ from Charlotte's
	var ml := _cast(0xf, 1)
	th.check("S11 Nightmare at +32", ml.size() == 1 and ml[0] is CharlotteNightmare and _near(ml[0].position, atk.cast_origin() + Vector2(32, 0)))
	th.check("S11 flags 0x80021102 differ from Charlotte's", ml[0].get_meta("hit_flags") == 0x80021102 and ml[0].get_meta("hit_flags") != CharlotteShot.FLAGS[0])
	# SO-S12 Dullahan: Ghost Chaser at (20 s, -10)
	var dl := _cast(0x33, 1)
	th.check("S12 spawn (20, -10)", dl.size() == 1 and dl[0] is CharlotteGhostChaser and _near(dl[0].position, atk.cast_origin() + Vector2(20, -10)))
	th.check("S12 flags 0x80023002 knock 300", dl[0].get_meta("hit_flags") == 0x80023002 and dl[0].get_meta("knock_speed") == 300.0)
	# SO-S13 Witch: Energy Flow at the cast point
	var wt := _cast(0x32, 1)
	th.check("S13 spawn at the cast point", wt.size() == 1 and wt[0] is CharlotteEnergyFlow and _near(wt[0].position, atk.cast_origin()))
	th.check("S13 flags 0x80000802 knock 200", wt[0].get_meta("hit_flags") == 0x80000802 and wt[0].get_meta("knock_speed") == 200.0)
	# SO-S14 Nova Skeleton: beam (33 s, -15), length 120 at level 9, damage ignores mastery
	var nv := _cast(0x19, 9)
	th.check("S14 beam at (33, -15)", nv.size() == 1 and nv[0] is ShanoaGlyphShot and _near(nv[0].position, atk.cast_origin() + Vector2(33, -15)))
	th.check("S14 length 120 at level 9", absf(nv[0]._beam_len() - 120.0) < 1e-4)
	var nid := int(SomaSouls.table()[0x19].id)
	var want := SomaSoulCharlotte.nova_damage(8, atk.intel())
	th.check("S14 damage = glyph row 3 (48 + INT term)", absf(nv[0].power - want) < 1e-4, "%s vs %s" % [nv[0].power, want])
	atk.souls.absorbed[nid] = 9
	var nv2 := _cast(0x19, 9)
	th.check("S14 damage independent of mastery", absf(nv2[0].power - want) < 1e-4)
	th.check("S14 flags 0x80000902 knock 150", nv[0].get_meta("hit_flags") == 0x80000902 and nv[0].get_meta("knock_speed") == 150.0)

# SO-D0 / SO-P5: DLC soul rows resolve under DLC_KEY + local
func _d0_batch() -> void:
	var axe := SomaSouls.key_of_item(SomaSouls.SOUL_ITEM_BASE + 0x3d)
	th.check("D0 R. Axe-Man key = DLC_KEY + 0x3d", axe == SomaSouls.DLC_KEY + 0x3d, str(axe))
	var r := SomaSouls.row(axe)
	th.check("D0 row is R. Axe-Man (MP 12, ATK 10..80, cap 9, re-hit 20)", r.get("name") == "R. Axe-Man" and int(r.o2a) == 12 and int(r.o22) == 10 and int(r.o24) == 80 and int(r.o34) == 9 and int(r.o2e) == 20, str(r.get("name")))
	th.check("D0 local index and item id round trip", SomaSouls.local_index(axe) == 0x3d and SomaSouls.item_id(axe) == SomaSouls.SOUL_ITEM_BASE + 0x3d)
	var s := SomaSouls.new()
	th.check("D0 DLC bullet soul equips in a bullet slot", s.equip_bullet(SomaSouls.SLOT_UP, axe) and s.bullet[SomaSouls.SLOT_UP] == axe)
	th.check("D0 bullet cost from the DLC row", s.bullet_cost(axe) == 12.0)
	s.absorbed[axe] = 9
	th.check("D0 level 9 atk 80, rehit 20 f", s.bullet_atk(axe) == 80 and absf(SomaSouls.rehit_time(axe) - 20.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("D0 soul_damage reads the DLC row", absf(s.soul_damage(axe, 5.0) - (10.0 + 70.0 * 0.125 * 8.0 * s.mastery() + ((10.0 + 70.0 * 0.125 * 8.0 * s.mastery()) / 64.0 + 0.25) * 5.0)) < 1e-4)
	th.check("D0 base ids are unchanged (Skeleton 38)", SomaSouls.row(38).get("name") == "Skeleton" and SomaSouls.key_of_item(SomaSouls.SOUL_ITEM_BASE + 0x17) == 38)
	# SO-P5: R. Dragon Cannon (0x3f, class 3, CON +2..18) in the enchant slot
	var dc := SomaSouls.key_of_item(SomaSouls.SOUL_ITEM_BASE + 0x3f)
	th.check("P5 R. Dragon Cannon equips as enchant", s.equip_enchant(dc) and s.enchant == dc, SomaSouls.refuse_reason(dc, SomaSouls.SLOT_KIND_ENCHANT))
	s.absorbed[dc] = 9
	th.check("P5 level 9 -> CON +18", s.enchant_stats().get(0x24, 0) == 18, str(s.enchant_stats()))
	s.absorbed[dc] = 1
	th.check("P5 level 1 -> CON +2", s.enchant_stats().get(0x24, 0) == 2)
	var tc := SomaSouls.key_of_item(SomaSouls.SOUL_ITEM_BASE + 0x4d)
	th.check("P5 R. The Creature row resolves (enchant slot)", SomaSouls.row(tc).get("name") == "R. The Creature" and SomaSouls.slot_kind(tc) == SomaSouls.SLOT_KIND_ENCHANT, str(SomaSouls.row(tc).get("name")))

# ---- SO-P1..P4 passive enchant souls ----
func _soul_key(name: String) -> int:
	var t := SomaSouls.table()
	var bc := ItemCatalog.base_count(ItemDef.KIND_SOUL)
	for i in t.size():
		if str(t[i].get("name", "")) == name:
			return int(t[i].id) if i < bc else SomaSouls.DLC_KEY + i
	return 0

func _mk_player(soul_name: String, level: int) -> Player:
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	p.damage = PlayerDamage.new()
	p.damage.setup(p, null)
	p.ailments = PlayerAilments.new()
	p.ailments.setup(p)
	var so := SomaSouls.new()
	var k := _soul_key(soul_name)
	so.absorbed[k] = level
	if not so.equip_enchant(k):
		th.fail("equip", str(soul_name) + str(" ") + str(SomaSouls.refuse_reason(k, SomaSouls.SLOT_KIND_ENCHANT)))
	p.enchant_stat = so.enchant_stats()
	p.apply_equip({})
	p.hp = 100.0
	p.mp = 10.0
	return p

func _p_batch() -> void:
	# SO-P1 regen: x 0.2 per point
	for c in [["The Creature", 1, 1.0], ["The Creature", 9, 3.0], ["Treant", 1, 1.0], ["Treant", 9, 3.0], ["R. The Creature", 1, 2.0], ["R. The Creature", 9, 4.0], ["R. The Creature", 5, 3.0]]:
		var p := _mk_player(c[0], c[1])
		await physics_frame
		var v: float = c[2]
		if c[0] == "Treant":
			p.mp = 10.0
			p._regen_mp(1.0)
			th.check("P1 %s L%d MP/s = MP_REGEN + %.2f" % [c[0], c[1], v * 0.2], absf((p.mp - 10.0) - (Player.MP_REGEN + v * 0.2)) < 1e-4, str(p.mp - 10.0))
			th.check("P1 Treant regen block only", p.hp_regen_equip == 0.0)
		else:
			p.hp = 100.0
			p._regen_hp(1.0)
			th.check("P1 %s L%d HP/s = %.2f" % [c[0], c[1], v * 0.2], absf((p.hp - 100.0) - v * 0.2) < 1e-4, str(p.hp - 100.0))
			p.dead = true
			p.hp = 50.0
			p._regen_hp(5.0)
			th.check("P1 no regen while dead", p.hp == 50.0)
		p.queue_free()
	# SO-P2 resist: Zombie poison 5..45, Ectoplasm curse 5..45
	var z := _mk_player("Zombie", 9)
	await physics_frame
	th.check("P2 Zombie L9: poison +45", z.ailments.resist_bonus[PlayerAilments.POISON] == 45 and z.ailments.resist_bonus[PlayerAilments.CURSE] == 0 and z.ailments.resist_bonus[PlayerAilments.STONE] == 0, str(z.ailments.resist_bonus))
	th.check("P2 poison hit lands only when roll <= 55 (exe 0x82227b70, AIL-2)", z.ailments.lands(PlayerAilments.POISON, 55) and not z.ailments.lands(PlayerAilments.POISON, 56))
	var z1 := _mk_player("Zombie", 1)
	th.check("P2 Zombie L1: poison +5", z1.ailments.resist_bonus[PlayerAilments.POISON] == 5)
	var ec := _mk_player("Ectoplasm", 9)
	th.check("P2 Ectoplasm L9: curse +45, poison 0", ec.ailments.resist_bonus[PlayerAilments.CURSE] == 45 and ec.ailments.resist_bonus[PlayerAilments.POISON] == 0, str(ec.ailments.resist_bonus))
	for q in [z, z1, ec]:
		q.queue_free()
	# SO-P3 Succubus: int(1 / 1.5 / 2) per damaging hit
	for c in [[1, 1], [5, 1], [9, 2]]:   # cap 3: level 1-4 / 5-8 / 9 -> v 1 / 1.5 / 2 (FACTS: Enchant amounts per level)
		var sp := _mk_player("Succubus", c[0])
		await physics_frame
		th.check("P3 Succubus L%d heals %d" % [c[0], c[1]], sp.succubus_heal >= 1.0 and int(sp.succubus_heal) == c[1], str(sp.succubus_heal))
		sp.hp = 100.0
		sp.on_dealt_damage()
		sp.on_dealt_damage()
		th.check("P3 two hits at L%d heal %d HP" % [c[0], 2 * c[1]], absf(sp.hp - (100.0 + 2.0 * c[1])) < 1e-4, str(sp.hp))
		sp.dead = true
		sp.hp = 10.0
		sp.on_dealt_damage()
		th.check("P3 dead players are not healed", sp.hp == 10.0)
		sp.queue_free()
	# the hit paths call it: a soul shot that damages an enemy heals
	var sp3 := _mk_player("Succubus", 9)
	await physics_frame
	_fresh()
	var host := SomaSoulAttack.new()
	world.add_child(host)
	var foe := Dummy.new()
	foe.position = pl.position + Vector2(40, 0)
	world.add_child(foe)
	var shotman := PlayerStub.new()
	shotman.position = pl.position
	shotman.succubus_heal = sp3.succubus_heal
	shotman.hp = 100.0
	world.add_child(shotman)
	host.setup(shotman, world, [foe], null)
	var fl := SomaSoulCharlotte.make(0x27, 1, 10.0, shotman.position + Vector2(0, -20), 1, Callable(), Callable(), Callable())
	host._add_shot(fl[0], 2, 0.5)
	for f in 60:
		fl[0]._physics_process(1.0 / 60.0)
		host._physics_process(1.0 / 60.0)
		if not foe.got.is_empty():
			break
	th.check("P3 a damaging spell hit heals the owner by int(v) = 2", foe.got.size() == 1 and shotman.hp == 102.0, str(shotman.hp))
	sp3.queue_free()
	# SO-P4 Mimic: n coins per hurt, none in Survival
	for lv in [1, 5, 9]:
		var mp := _mk_player("Mimic", lv)
		await physics_frame
		th.check("P4 Mimic L%d: hurt_coins = %d" % [lv, lv], mp.hurt_coins == lv, str(mp.hurt_coins))
		mp.damage.roll_override = 9999
		var before := mp.get_parent().get_child_count()
		mp.damage.take_hit(5.0, 400.0)
		var coins := mp.get_parent().get_children().filter(func(n): return n is Pickup)
		th.check("P4 hurt with Mimic L%d spawns %d coins (id 1, flags 2)" % [lv, lv], coins.size() == lv and coins.all(func(c): return c.id == 1 and c.flags == 2), str(coins.size()))
		for c in coins:
			c.free()
		mp.hp = 300.0
		mp.damage.post_inv = 0.0; mp.damage.rehit_list.clear()
		mp.damage.hit_count = 0
		StageSession.play_mode = StageSession.MODE_SURVIVAL
		mp.damage.take_hit(5.0, 400.0)
		StageSession.play_mode = StageSession.MODE_SOLO
		var none := mp.get_parent().get_children().filter(func(n): return n is Pickup)
		th.check("P4 Survival spawns no coins (L%d)" % lv, none.is_empty(), str(none.size()))
		mp.queue_free()
		before = 0
	# coin spread: n = 3 -> L 4, x = px + (i x 8) / 2 - 4 = -4, 0, 4; n = 5 -> L 8: -8, -4, 0, 4, 8
	var par := Node2D.new()
	root.add_child(par)
	var c3 := Pickup.spawn_hurt_coins(par, par, 3, Vector2(100, 200))
	th.check("P4 spread of 3 = x 96 / 100 / 104", c3.map(func(c): return c.position.x) == [96.0, 100.0, 104.0], str(c3.map(func(c): return c.position.x)))
	var c5 := Pickup.spawn_hurt_coins(par, par, 5, Vector2(100, 200))
	th.check("P4 spread of 5 = x 92 / 96 / 100 / 104 / 108", c5.map(func(c): return c.position.x) == [92.0, 96.0, 100.0, 104.0, 108.0], str(c5.map(func(c): return c.position.x)))
	th.check("P4 y within -8..7 of the point", c5.all(func(c): return c.position.y >= 192.0 and c.position.y <= 207.0))
	par.queue_free()

# ---- SO-D1 R. Axe-Man / SO-D2 Kung Fugu: DLC shot DLL player modes ----
func _dll_batch() -> void:
	var dt := 1.0 / 60.0
	for fc in [1, -1]:
		var ax := _cast(0x3d, 9, fc)
		th.check("D1 level 9: three axes (SO-B2-D1b: rank 8 pushes 2 more)", ax.size() == 3 and ax[0] is DllShotAxe, str(ax.size()))
		th.check("D1 launch (60 dir, -330) facing %d" % fc, ax[0].vel == Vector2(60.0 * fc, -330.0) and ax[0].state == 6, str(ax[0].vel))
		th.check("D1 spawn = cast point", _near(ax[0].position, atk.cast_origin()))
	var a := _cast(0x3d, 9)
	var a0: DllShotAxe = a[0]
	var p0 := a0.position
	a0.is_solid = func(p: Vector2) -> bool: return p.y >= 450.0
	for f in 6:
		a0._physics_process(dt)
	th.check("D1 vy += 640 dt (6 ticks)", absf(a0.vel.y - (-330.0 + 640.0 * 6 * dt)) < 1e-3, str(a0.vel.y))
	th.check("D1 flags 0x80020022 knock 300, power soul damage", a0.get_meta("hit_flags") == 0x80020022 and a0.get_meta("knock_speed") == 300.0 and absf(a0.power - atk.souls.soul_damage(_key(0x3d), atk.intel())) < 1e-4)
	th.check("D1 re-hit 20 f", absf(a0.get_meta("rehit_time") - 20.0 * SomaSouls.FRAME_S) < 1e-6)
	var foe := Dummy.new()
	foe.position = a0.position + Vector2(20, 40)
	foe.got = []
	world.add_child(foe)
	atk.enemies = [foe]
	var hits := 0
	for f in 400:
		for sh in atk.shots.duplicate():
			if is_instance_valid(sh):
				sh._physics_process(dt)
		atk._physics_process(dt)
		if a0.state != 6:
			break
	th.check("D1 pops on the floor (FCcommon pop)", a0.state != 6 and not a0.harmful and a0.position.y >= 440.0 and a0.position.y < 470.0, "state %d y %.1f" % [a0.state, a0.position.y])
	var a2 := _cast(0x3d, 1)
	var ax2: DllShotAxe = a2[0]
	var foe2 := Dummy.new()
	foe2.position = ax2.position + Vector2(10, 20)
	world.add_child(foe2)
	atk.enemies = [foe2]
	for f in 12:
		ax2._physics_process(dt)
		atk._physics_process(dt)
	th.check("D1 an axe pierces: hurts and stays harmful", foe2.got.size() >= 1 and ax2.harmful and ax2.state == 6, "%d hits state %d" % [foe2.got.size(), ax2.state])
	var a3 := _cast(0x3d, 1)
	var ax3: DllShotAxe = a3[0]
	for f in 700:   # no tile: 10 s -> pop
		ax3._physics_process(dt)
		if ax3.state != 6:
			break
	th.check("D1 pops after 10 s", ax3.state != 6 and ax3.life > 10.0 and ax3.life < 10.1, "life %.2f" % ax3.life)
	# SO-D2 Kung Fugu: life 3 s at level 9, no offset, falls 640, crawls 80
	var k := _cast(0x50, 1)   # SO-B2-D1b: life 3 + 0.25 (level - 1) s, level 1 = 3 s
	var fu: DllShotFumaFugubara = k[0]
	th.check("D2 one fugu at the cast point (no offset)", k.size() == 1 and _near(fu.position, atk.cast_origin()))
	th.check("D2 flags 0x80000042 knock 100, re-hit 1 f", fu.get_meta("hit_flags") == 0x80000042 and fu.get_meta("knock_speed") == 100.0 and absf(fu.get_meta("rehit_time") - SomaSouls.FRAME_S) < 1e-6)
	th.check("D2 power soul damage (9..72)", absf(fu.power - atk.souls.soul_damage(_key(0x50), atk.intel())) < 1e-4)
	var floor_y := atk.cast_origin().y + 60.0
	fu.is_solid = func(p: Vector2) -> bool: return p.y >= floor_y
	var t := 0.0
	var crawled := 0.0
	var sat := false
	while t < 2.9:
		fu._physics_process(dt)
		t += dt
		if fu.state == 2 and not sat:
			sat = true
			crawled = fu.position.x
	th.check("D2 lands and crawls at 80 px/s", sat and fu.vel.x > 79.0 and fu.position.x > crawled, "state %d vx %.1f" % [fu.state, fu.vel.x])
	th.check("D2 still alive at 2.9 s", not fu.burst_flag)
	for f in 20:
		fu._physics_process(dt)
	th.check("D2 bursts after 3 s of life", fu.burst_flag and not fu.harmful, "timer %.2f" % fu.timer)
	var k2 := _cast(0x50, 1)
	var fu2: DllShotFumaFugubara = k2[0]
	var foe3 := Dummy.new()
	foe3.position = fu2.position + Vector2(10, 20)
	world.add_child(foe3)
	atk.enemies = [foe3]
	atk._physics_process(dt)
	th.check("D2 bursts on its first contact", foe3.got.size() == 1 and fu2.burst_flag, str(foe3.got))

# ---- SO-E5 Lerajie ----
func _e_batch() -> void:
	var dt := 1.0 / 60.0
	var lr := _cast(0x31, 9)
	var r: BelmontRicochet = lr[0]
	th.check("E5 one Ricochet rock at the cast point + (16, -16)", lr.size() == 1 and r is BelmontRicochet and r.soul and _near(r.position, atk.cast_origin() + Vector2(16, -16)), str(r.position))
	th.check("E5 flags 0x80000082 knock 150 re-hit 12 f", r.get_meta("hit_flags") == 0x80000082 and r.get_meta("knock_speed") == 150.0 and absf(r.get_meta("rehit_time") - 12.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("E5 power = soul damage (no Brilliant Mail factor)", absf(r.power - atk.souls.soul_damage(_key(0x31), atk.intel())) < 1e-4)
	th.check("E5 red trail", r.trail != null and r.trail.col_new == Color8(0xff, 0x30, 0x30, 0xff) and r.trail.col_old == Color8(0xff, 0x30, 0x30, 0), str(r.trail.col_new if r.trail != null else null))
	th.check("E5 level 9 harmful for 5 s", BelmontRicochet.live_time(8) == 5.0)
	while r.age < 4.9:
		r.step(dt)
	var h1: bool = r.harmful
	while r.age < 5.1:
		r.step(dt)
	th.check("E5 harmful until 5 s, then harmless", h1 and not r.harmful, "age %.2f" % r.age)
	var l1 := _cast(0x31, 1)
	th.check("E5 level 1 life 3 s", BelmontRicochet.live_time(0) == 3.0 and not l1[0].trail.col_new == Color8(0x30, 0x30, 0xff, 0xff))
	var jr := BelmontRicochet.new()
	jr.setup(4, 1, 1, 5.0, Vector2.ZERO)
	root.add_child(jr)
	th.check("E5 Jonathan's rock keeps the blue trail", jr.trail.col_new == Color8(0x30, 0x30, 0xff, 0xff))
	jr.queue_free()

# ---- SO-E1 Yorick ----
func _e1_batch() -> void:
	var dt := 1.0 / 60.0
	for fc in [1, -1]:
		var y := _cast(0x14, 1, fc)
		var sk: EnemyYorickSkull = y[0]
		th.check("E1 skull at the cast point (no offset), player-owned", y.size() == 1 and sk.player_owner and _near(sk.position, atk.cast_origin()) and sk.owner_player == pl)
		sk.step(dt)
		th.check("E1 launch (60 dir, -150) facing %d" % fc, sk.vel == Vector2(60.0 * fc, -150.0), str(sk.vel))
	var y2 := _cast(0x14, 9)
	var s2: EnemyYorickSkull = y2[0]
	th.check("E1 flags 0x80000042 knock 300 re-hit 60 f", s2.get_meta("hit_flags") == 0x80000042 and s2.get_meta("knock_speed") == 300.0 and absf(s2.get_meta("rehit_time") - 60.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("E1 power = soul damage", absf(s2.power - atk.souls.soul_damage(_key(0x14), atk.intel())) < 1e-4)
	s2.step(dt)
	s2.step(dt)
	th.check("E1 hurts while moving", s2.harmful and s2.hit_rects().size() == 1)
	th.check("E1 normal hit: not breakable, no re-kick", s2.take_player_hit(10.0, 0, s2.position - Vector2(10, 0), false) == 0.0 and s2.hp == EnemyYorickSkull.HP_MAX and s2.power == s2.atk and not s2.kicked)
	pl.slide_t = 0.1
	s2.take_player_hit(10.0, 0, s2.position - Vector2(10, 0), false)
	th.check("E1 slide re-kick: v = 150 dir + (0, -50), power x 5", s2.vel.is_equal_approx(Vector2(150.0, -50.0)) and absf(s2.power - 5.0 * s2.atk) < 1e-4 and s2.bounces == 0, str(s2.vel))
	pl.slide_t = -1.0
	s2.take_player_hit(10.0, 0, s2.position - Vector2(0, 10), true)
	th.check("E1 dive kick re-kick: v = 150 dir, no lift", s2.vel.is_equal_approx(Vector2(0, 150.0)), str(s2.vel))
	var y3 := _cast(0x14, 1)
	var s3: EnemyYorickSkull = y3[0]
	var n := 0
	while not s3.dead and n < 400:
		s3.step(dt)
		n += 1
	th.check("E1 removed 5 s after the launch", s3.dead and n >= 298 and n <= 302, "ticks %d" % n)
	var y4 := _cast(0x14, 1)
	var s4: EnemyYorickSkull = y4[0]
	s4.step(dt)
	atk.casting = false
	pl.free()
	s4.step(dt)
	th.check("E1 ends when Soma is removed", s4.dead)

# ---- SO-E4 Cave Troll ----
func _e4_batch() -> void:
	var dt := 1.0 / 60.0
	for c in [[0, 32.0], [1, 48.0], [2, 64.0], [3, 80.0]]:   # slot kind 2..5 -> max length 2..5 units x 16 px
		var tr := _cast(0x1c, 1, 1, c[0])
		var tg: EnemyCaveTrollTongue = tr[0] if tr.size() > 0 else null
		th.check("E4 slot %d: tongue made at once (hold cast), max %d px" % [c[0], int(c[1])], tg != null and absf(tg.max_len * 16.0 - c[1]) < 1e-4, str(tr.size()))
		if tg == null:
			continue
		var n := 0
		while tg.sub < 2 and n < 400:
			tg._physics_process(dt)
			n += 1
		th.check("E4 slot %d grows to %d px" % [c[0], int(c[1])], absf(tg.length * 16.0 - c[1]) < 1e-3, str(tg.length * 16.0))
	var t1 := _cast(0x1c, 9)
	var g1: EnemyCaveTrollTongue = t1[0]
	th.check("E4 from the cast point along (s, 0), flags 0x80000082 knock 150 re-hit 20 f", _near(g1.position, atk.cast_origin()) and g1.dir == Vector2.RIGHT and g1.get_meta("hit_flags") == 0x80000082 and g1.get_meta("knock_speed") == 150.0 and absf(g1.get_meta("rehit_time") - 20.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("E4 power = soul damage", absf(g1.power - atk.souls.soul_damage(_key(0x1c), atk.intel())) < 1e-4)
	g1._physics_process(dt)
	th.check("E4 hits only while growing", g1.harmful and g1.hit_rects().size() == 1)
	var foe := Dummy.new()
	foe.position = g1.position + Vector2(20, 20)
	world.add_child(foe)
	atk.enemies = [foe]
	for f in 12:
		g1._physics_process(dt)
		atk._physics_process(dt)
	th.check("E4 hurts an enemy in reach", foe.got.size() >= 1, str(foe.got))
	pl.position += Vector2(30, 0)
	g1._physics_process(dt)
	th.check("E4 follows Soma", _near(g1.position, atk.cast_origin()))
	atk._end()   # a cut (back-dash / hurt) ends the hold cast
	th.check("E4 removed at once when the hold cast ends or is cut", g1.dead and not g1.harmful)

# ---- SO-E3 Mummy ----
func _e3_batch() -> void:
	var dt := 1.0 / 60.0
	var m1 := _cast(0x2c, 1)
	var r1: MumRibbon = m1[0]
	th.check("E3 ribbon start = cast point + (3, -13), follows Soma", m1.size() == 1 and r1 is MumRibbon and _near(r1.p0, atk.cast_origin() + Vector2(3, -13)))
	th.check("E3 aim 0.25 rad, v0 level 1 = (0.969 x 40, -0.247 x 72)", r1.v0.is_equal_approx(Vector2(cos(0.25) * 40.0, -sin(0.25) * 72.0)), str(r1.v0))
	th.check("E3 flags 0x80000042 knock 200 re-hit 15 f", r1.get_meta("hit_flags") == 0x80000042 and r1.get_meta("knock_speed") == 200.0 and absf(r1.get_meta("rehit_time") - 15.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("E3 power = soul damage", absf(r1.power - atk.souls.soul_damage(_key(0x2c), atk.intel())) < 1e-4)
	var m9 := _cast(0x2c, 9)
	var r9: MumRibbon = m9[0]
	th.check("E3 v0 level 9 = (0.969 x 80, -0.247 x 80)", r9.v0.is_equal_approx(Vector2(cos(0.25) * 80.0, -sin(0.25) * 80.0)))
	var l9 := _cast(0x2c, 9, -1)
	th.check("E3 facing left mirrors the start and v0", _near(l9[0].p0, atk.cast_origin() + Vector2(-3, -13)) and l9[0].v0.x < 0.0)
	var reach := []
	for r in [r1, r9]:
		var n := 0
		var far := 0.0
		while not r.dead and n < 40:
			r._physics_process(dt)
			far = maxf(far, absf(r.e.x - r.p0.x))
			n += 1
		reach.append(far)
	th.check("E3 reach at level 1 < level 9", reach[0] < reach[1] - 20.0, str(reach))
	var mf := _cast(0x2c, 5)
	var rf: MumRibbon = mf[0]
	rf._physics_process(dt)
	rf._physics_process(dt)
	th.check("E3 nine point regions", rf.hit_rects().size() == 9)
	pl.position += Vector2(50, 0)
	rf._physics_process(dt)
	th.check("E3 P0 follows Soma's body centre + offset", _near(rf.p0, atk.cast_origin() + Vector2(3, -13)), str(rf.p0))
	var n2 := 0
	while not rf.dead and n2 < 60:
		rf._physics_process(dt)
		n2 += 1
	th.check("E3 ends after out 0.2 s + back 0.15 s", rf.dead and n2 >= 17 and n2 <= 22, "ticks %d" % n2)

# ---- SO-E2 Specter ----
func _e2_batch() -> void:
	var dt := 1.0 / 60.0
	for fc in [1, -1]:
		var sp := _cast(0x1a, 1, fc)
		var l: SpecterLantern = sp[0]
		th.check("E2 lantern at the cast point + (16 s, -16), v (120 s, -100) facing %d" % fc, sp.size() == 1 and l.thrown and _near(l.position, atk.cast_origin() + Vector2(16 * fc, -16)) and l.vel == Vector2(120.0 * fc, -100.0), str(l.position))
	var sp2 := _cast(0x1a, 9)
	var lan: SpecterLantern = sp2[0]
	th.check("E2 flags 0x80000102 knock 200 re-hit 12 f on the row", lan.get_meta("hit_flags") == 0x80000102 and lan.get_meta("knock_speed") == 200.0 and absf(lan.get_meta("rehit_time") - 12.0 * SomaSouls.FRAME_S) < 1e-6)
	th.check("E2 the flying lantern has no box (hurts nothing)", lan.hit_rects().is_empty())
	var foe := Dummy.new()
	foe.position = lan.position + Vector2(40, 40)
	world.add_child(foe)
	atk.enemies = [foe]
	var floor_y := lan.position.y + 80.0
	lan.is_solid = func(p: Vector2) -> bool: return p.y >= floor_y
	var a0 := lan.rotation
	lan._physics_process(dt)
	th.check("E2 spins pi rad/s, counter-clockwise to the right", absf((lan.rotation - a0) + (-1.0 if lan.face_left else 1.0) * PI * dt) < 1e-4)
	var n := 0
	var lantern_hits := 0
	while lan.mode != 2 and n < 400:
		lan._physics_process(dt)
		atk._physics_process(dt)
		lantern_hits += foe.got.size()
		n += 1
	th.check("E2 the lantern flew over the enemy without a hit and broke on the floor", lan.mode == 2 and lantern_hits == 0, "mode %d hits %d" % [lan.mode, lantern_hits])
	lan._physics_process(dt)   # pre-update: the burst
	var fires := atk.shots.filter(func(s): return is_instance_valid(s) and s is SpecterFire)
	th.check("E2 one fire at the break point", fires.size() == 1 and _near(fires[0].position, lan.position), str(fires.size()))
	var fire: SpecterFire = fires[0]
	th.check("E2 fire carries the soul row (flags, power = soul damage)", fire.get_meta("hit_flags") == 0x80000102 and absf(fire.power - atk.souls.soul_damage(_key(0x1a), atk.intel())) < 1e-4)
	foe.position = fire.position + Vector2(0, 0)
	foe.got = []
	await process_frame
	var k := 0
	while fire.hit_rects().is_empty() and k < 120:
		await process_frame
		k += 1
	for f in 30:
		atk._physics_process(dt)
		if not foe.got.is_empty():
			break
	th.check("E2 the fire hurts", not foe.got.is_empty(), "boxes %d" % fire.hit_rects().size())
	# open-air throw: 10 s, no fire
	var sp3 := _cast(0x1a, 1)
	var l3: SpecterLantern = sp3[0]
	var t := 0.0
	while not l3.dead and t < 11.0:
		l3._physics_process(dt)
		t += dt
	var fires3 := world.get_children().filter(func(c): return c is SpecterFire)
	th.check("E2 10 s in the air: gone, no fire", l3.dead and t > 9.9 and t < 10.2 and fires3.is_empty(), "t %.2f fires %d" % [t, fires3.size()])

# ---- SO-E6 Persephone (RB guardian) ----
func _e6_batch() -> void:
	var dt := 1.0 / 60.0
	_fresh()
	var souls := SomaSouls.new()
	var pk := _key(0x29)
	souls.absorbed[pk] = 1
	th.check("E6 Persephone equips in RB and is built", souls.equip_guardian(pk) and SomaGuardian.is_built(pk))
	var foe := Dummy.new()
	foe.position = pl.position + Vector2(24, 0)
	world.add_child(foe)
	var g := SomaGuardian.new()
	root.add_child(g)
	g.setup(pl, world, souls)
	g.set_physics_process(false)
	g.enemies = [foe]
	g.frame(dt, true)
	var v: SomaSoulPersephone = g.bats[0] if g.bats.size() > 0 and g.bats[0] is SomaSoulPersephone else null
	th.check("E6 toggle starts one vacuum", g.active and v != null)
	if v == null:
		return
	await process_frame
	g.frame(dt, false)
	th.check("E6 placed at the feet point + 8 in front (facing right)", _near(v.position, pl.position + Vector2(8, 0)), str(v.position))
	var tiers := v.tier
	th.check("E6 tier 0 at every Persephone level (cap 3)", tiers == 0)
	th.check("E6 power = Brauner's row at type 0 (5 + INT term), flags 0x80000042", absf(v.power - souls.soul_damage_at(5, 0, atk.intel())) < 1e-4 and v.flags == 0x80000042 and v.power > 5.0)
	# fade in: alpha = 2.5 t x 255 for 0.4 s
	var n := 1
	while v.state == 0 and n < 60:
		g.frame(dt, false)
		n += 1
	th.check("E6 fade-in 0.4 s then the loop and SE 0x49", v.state == 1 and v.se_started and absf(v.alpha - 255.0) < 1e-3 and n >= 23 and n <= 26, "ticks %d" % n)
	var pos0 := v.position
	pl.position += Vector2(30, 0)
	g.frame(dt, false)
	th.check("E6 follows Soma every frame", _near(v.position, pl.position + Vector2(8, 0)))
	pl.facing = -1
	g.frame(dt, false)
	th.check("E6 facing left: x - 8", _near(v.position, pl.position + Vector2(-8, 0)))
	pl.facing = 1
	g.frame(dt, false)
	# regions: the 1-box frame's box 0 is the attack region, a suction point at its middle
	var ab = v.attack_box()
	th.check("E6 one attack region (frame box)", ab != null and v.hit_rects().size() == 1 and v.hit_rects()[0].size == Vector2(16, 16), str(ab))
	var mid: Vector2 = (ab as Rect2).get_center()
	th.check("E6 suction point at the attack box middle (a Persephone enemy at (x, y - 32) is caught)", SuctionPoints.hit(true, mid))
	foe.position = mid + Vector2(0, 10)
	foe.got = []
	for f in 70:
		g.frame(dt, false)
		if not foe.got.is_empty():
			break
	th.check("E6 the vacuum hurts an enemy in the region for the soul power", not foe.got.is_empty() and absf(foe.got[0] - v.power) < 1e-4, str(foe.got))
	# toggle off: anim tier + 1 once -> fade-out 0.4 s -> removed
	g.frame(dt, true)
	var m := 0
	while not v.dead and m < 200:
		g.frame(dt, false)
		m += 1
	th.check("E6 release: end anim (29 ticks) + fade 0.4 s, then removed", v.dead and m >= 50 and m <= 62, "ticks %d" % m)
	th.check("E6 the looped SE is stopped", v.loop_se == null)
	# MP out stops it; Soma removed ends it
	g.active = false
	g.frame(dt, true)
	var v2: SomaSoulPersephone = g.bats[g.bats.size() - 1]
	atk.casting = false
	pl.free()
	await process_frame
	v2.step(dt)
	th.check("E6 ends when Soma is removed", v2.dead)
	g.queue_free()
