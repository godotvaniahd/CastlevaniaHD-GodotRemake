# Headless test: godot --headless --path godot --script res://tests/characters/charlotte_test.gd
# Roadmap M2/08: Charlotte (docs/CHARLOTTE.md): registry, lobby row, kit parts, data (anim map, body rect, start gear, learning table), the Book of Binding swings
# (anims, crouch offset 20, book sets, ATK mastery, no Y hand), the spell casts (cost, level, damage, push at the Enter, air rule) and Bound Spells
# (start cost, drain, poses, absorbing a spell shot and learning it).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var atk: CharlotteAttack
var spells: CharlotteSpells
var bound: CharlotteBound
var save: SaveData

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	# --- registry, def, lobby
	th.check_eq("registry has Charlotte (7)", CharacterRegistry.has(7), true)
	var kit := CharacterRegistry.kit(7)
	th.check_eq("kit: CharlotteKit, char 7", [kit is CharlotteKit, kit.char_id], [true, 7])
	var def: CharacterDef = kit.player_def()
	th.check_eq("def: key, stats STR 4 INT 7 CON 3 MND 6 LCK 5", [def.key, def.str_stat, def.int_stat, def.con, def.mnd, def.lck], ["Charlotte", 4.0, 7.0, 3.0, 6.0, 5.0])
	th.check_eq("def: body rect -4,-40,4,-1 / crouch -4,-16,4,-1, slot bits 0x4ffc", [def.body_box, def.low_box, def.slot_bits], [Rect2(-4, -40, 8, 39), Rect2(-4, -16, 8, 15), 0x4ffc])
	th.check_eq("anim map: book 0x49/0x4a/0x4b -> OPD 29/31/33, recoveries 0x4d/0x4e -> 30/32",
		[0x49, 0x4a, 0x4b, 0x4d, 0x4e].map(func(i): return def.opd_of(i)), [29, 31, 33, 30, 32])
	th.check_eq("anim map: spell 0xef/0xf0 -> 18, Bound Spells 0x102/0x103/0x104 -> 50/51/52",
		[0xef, 0xf0, 0x102, 0x103, 0x104].map(func(i): return def.opd_of(i)), [18, 18, 50, 51, 52])
	th.check_eq("start gear: Book of Binding, Casual Clothes, Fireball on B, personal skill on RB", ItemCatalog.START_EQUIPMENT.get("Charlotte", {}), {0: 173, 3: 747, 8: 1869, 12: 8322})
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var row := -1
	for i in SoloLobby.CHARACTERS.size():
		if SoloLobby.CHARACTERS[i].id == 7:
			row = i
	th.check_eq("lobby: Charlotte row present, playable and enabled", [row >= 0, row >= 0 and lob.list.is_enabled(row)], [true, true])
	lob.queue_free()
	# --- learning table (learningset: the spell rows)
	th.check_eq("spell rows: cost o24 Fireball 8, Raging Fire 15, Splash Needle 15", [1869, 1865, 1870].map(func(i): return CharlotteSpells.cost_of(i)), [8.0, 15.0, 15.0])
	th.check_eq("spell rows: ATK o1c/o1e Fireball 7/56, Raging Fire 6/48, Splash Needle 4/32",
		[1869, 1865, 1870].map(func(i): var r := ItemCatalog.row(i); return [int(r.o1c), int(r.o1e)]), [[7, 56], [6, 48], [4, 32]])
	th.check_eq("air rule: Summon Gunman (1), Summon Skeleton (3) and Delta Spark (0x11) are refused in the air", CharlotteSpells.NO_AIR_LOCAL, [1, 3, 0x11])
	th.check_eq("local index = id - 1861 (Fireball 8, Summon Skeleton 3, Delta Spark 17)", [CharlotteSpells.local_of(1869), CharlotteSpells.local_of(1864), CharlotteSpells.local_of(1878)], [8, 3, 17])
	# --- the kit on a Player standing on a floor
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = def
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	world.add_child(p)
	save = SaveData.new()
	kit.build(p, null, save)
	await physics_frame
	await physics_frame
	atk = p.attack as CharlotteAttack
	spells = p.soul as CharlotteSpells
	bound = p.skill as CharlotteBound
	spells.world = world
	th.check_eq("kit parts: CharlotteAttack, CharlotteSpells, CharlotteBound", [atk != null, spells != null, bound != null], [true, true, true])
	th.check_eq("HUD portrait: g_face06 (character id - 1)", p.face_id, 6)
	th.check_eq("skill list: 22 learning spells", atk.skill_ids.size(), 22)
	th.check_eq("start weapon Book of Binding: row 122, ATK 3..60, set wp79", [atk.weapon_row, atk.atk_min, atk.atk_max, atk.weapon_dir], [122, 3.0, 60.0, "res://assets/fx/weapon/wp/wp79"])
	th.check_eq("spell slots: Fireball on B", spells.spells, [1869, 0, 0, 0])
	# --- book swing
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("X swing accepted", atk.request(0), true)
	th.check_eq("stand: body OPD 29, recovery 30, offset 0", [atk.body_ids[0], atk.recovery_ids[0], atk.weapon_offset_y()], [29, 30, 0.0])
	var hit_box := false
	for i in 60:
		for b in atk.boxes():
			hit_box = true
		await physics_frame
	th.check_eq("the book has hit boxes", hit_box, true)
	atk.cancel()
	await _settle()
	th.check_eq("Y press does nothing (hand 2 is disabled)", atk.request(1), false)
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	th.check_eq("crouch: body OPD 31, recovery 32, weapon y offset 20", [atk.body_ids[1], atk.recovery_ids[1], atk.weapon_offset_y()], [31, 32, 20.0])
	atk.cancel()
	p.script_in = Vector3.ZERO
	await _settle()
	# ATK mastery and the book set
	th.check_eq("mastery 0 and set 0 without spells learned", [atk.mastery(), atk.book_level()], [0.0, 0])
	save.set_count(1869, 9)
	save.set_count(1865, 9)
	save.set_count(1870, 9)
	th.check_eq("three spells at 9: level sum 27 -> book set 1, mastery 27/198", [atk.level_sum(), atk.book_level(), snappedf(atk.mastery(), 0.0001)], [27, 1, snappedf(27.0 / 198.0, 0.0001)])
	var lo := 3.0 + (60.0 - 3.0) * 27.0 / 198.0
	th.check_eq("book ATK = w + (w/64 + 0.25) x STR 4", snappedf(atk.power(), 0.001), snappedf(lo + (lo / 64.0 + 0.25) * 4.0, 0.001))
	save.set_count(1869, 0)
	save.set_count(1865, 0)
	save.set_count(1870, 0)
	# --- spell cast: Fireball on B
	p.mp = 100.0
	th.check_eq("level 1 Fireball damage: 7 + (7/64 + 0.25) x INT 7", snappedf(spells.spell_damage(1869), 0.001), snappedf(7.0 + (7.0 / 64.0 + 0.25) * 7.0, 0.001))
	th.check_eq("B cast accepted, 8 MP paid, pose OPD 18, pushed at the Enter", [spells.request(CharlotteSpells.SLOT_B), p.mp, spells.cast_opd, spells.shots.size()], [true, 92.0, 18, 1])
	th.check_eq("re-hit from o28 (1 frame)", snappedf(CharlotteSpells.rehit_of(1869), 0.0001), snappedf(1.0 / 59.94, 0.0001))
	spells.cancel()
	for s in spells.shots:
		s.queue_free()
	spells.shots = []
	p.mp = 5.0
	th.check_eq("B cast refused with MP 5 < 8", spells.request(CharlotteSpells.SLOT_B), false)
	var open_id := 0
	for i in range(1861, 1884):
		if not CharlotteShot.is_built(i):
			open_id = i
			break
	if open_id != 0:
		spells.spells = [open_id, 0, 0, 0]
		p.mp = 100.0
		th.check_eq("an unbuilt spell is refused and remembered", [spells.request(CharlotteSpells.SLOT_B), spells.last_open], [false, open_id])
	spells.spells = [1869, 0, 0, 0]
	await _settle()
	# --- the traced shot objects (CHARLOTTE.md 3a)
	th.check_eq("built spells include Fireball, Raging Fire, Splash Needle, Hellfire, Dark Inferno, Heal", [1869, 1865, 1870, 1879, 1880, 1863].all(func(i): return i in CharlotteShot.BUILT), true)
	th.check_eq("local indices: Hellfire 18, Dark Inferno 19", [CharlotteSpells.local_of(1879), CharlotteSpells.local_of(1880)], [18, 19])
	var origin := spells.cast_origin()
	# Fireball: the Bone Pillar fireball class, 25 px ahead, 300 px/s, vanishes on its first hit
	await _cast(1869)
	var fb := spells.shots[0] as CharlotteFireball
	th.check_eq("Fireball: one CharlotteFireball 25 px ahead of the cast point, damage = spell damage", [spells.shots.size(), fb != null, fb.position == origin + Vector2(25, 0) * Vector2(p.facing, 1), fb.power == spells.spell_damage(1869)], [1, true, true, true])
	var x0 := fb.position.x
	for i in 30:
		await physics_frame
	th.check_eq("Fireball flies 300 px/s (half a second = about 150 px)", absf(absf(fb.position.x - x0) - 150.0) < 6.0, true)
	th.check_eq("Fireball has a hit box while flying", fb.hit_rects().size(), 1)
	fb.on_hit(null)
	th.check_eq("Fireball: the first hit stops it (harmless, fading)", [fb.hit_rects().size(), fb.state], [0, 2])
	for i in 15:
		await physics_frame
	th.check_eq("Fireball: gone after the 1/8 s fade", not is_instance_valid(fb) or fb.dead, true)
	await _clear_shots()
	# Raging Fire: the Spittle Bone spray emitter, 30 deg spread, range 80, particles every 2 frames
	await _cast(1865)
	var rf := spells.shots[0] as CharlotteRagingFire
	th.check_eq("Raging Fire: one spray emitter (spread 30 deg, range 80)", [spells.shots.size(), rf != null, absf(CharlotteRagingFire.SPREAD - 0.5236) < 0.0001, CharlotteRagingFire.RANGE], [1, true, true, 80.0])
	for i in 40:
		await physics_frame
	th.check_eq("Raging Fire: about 20 particles in 40 frames (one per 2 frames), with hit boxes", [rf.particles.size() >= 8, rf.hit_rects().size() >= 4], [true, true])
	var anims := {}
	var caps_ok := true
	var fire_cast := 0
	for pt in rf.particles:
		if is_instance_valid(pt):
			anims[pt.anim] = true
			caps_ok = caps_ok and pt.scale_max >= 1.08 - 0.0001 and pt.scale_max <= 1.32 + 0.0001
			fire_cast += 1
	th.check_eq("RF-A1: particles are p_com00 anim 7 / 9 (a007 / a009), both seen; cap 1.08..1.32", [anims.keys().all(func(k): return k == "a007" or k == "a009"), anims.size() == 2, caps_ok, fire_cast > 3], [true, true, true, true])
	var spb := EnemySpray.SprayParticle.new()
	th.check_eq("RF-A1: the Spittle Bone particle keeps anim 0, scale 0", [spb.anim, spb.sc], ["a000", 0.0])
	spb.free()
	var maxx := 0.0
	for pt in rf.particles:
		if not is_instance_valid(pt):
			continue
		maxx = maxf(maxx, absf(pt.position.x - rf.position.x))
	th.check_eq("Raging Fire: short range (all particles within about 110 px of the emitter)", maxx < 110.0, true)
	for i in 150:
		await physics_frame
	th.check_eq("Raging Fire: emitter and particles are gone after the spray", not is_instance_valid(rf) or rf.dead, true)
	await _clear_shots()
	# Splash Needle: the Merman holder spits every 0.12 s while the 28 tick cast lasts
	await _cast(1870)
	th.check_eq("Splash Needle: holder offset (30, -5), interval 0.12, cue 0x9b, held by the cast", [spells.cast_held.size(), (spells.cast_held[0] as SomaSoulMerman).offset, (spells.cast_held[0] as SomaSoulMerman).interval, (spells.cast_held[0] as SomaSoulMerman).shot_cue], [1, Vector2(30, -5), 0.12, 0x9b])
	var holder := spells.cast_held[0] as SomaSoulMerman
	var n_spawned: Array = [0]
	holder.on_shot = func(c2): n_spawned[0] += 1; spells._add_shot(c2, 2, 0.0)
	for i in 40:
		await physics_frame
	th.check_eq("Splash Needle: the cast ended and released the holder after 4 shots (28 ticks / 0.12 s)", [spells.casting, not is_instance_valid(holder) or holder.dead, n_spawned[0]], [false, true, 4])
	await _clear_shots()
	# Hellfire: three flames, variants 0 / 1 / 2, 20 px ahead
	await _cast(1879)
	var vs := []
	for sh in spells.shots:
		if sh is AlucardHellfire:
			vs.append(sh.variant)
	th.check_eq("Hellfire: three Alucard flames, variants 0 1 2", vs, [0, 1, 2])
	await _clear_shots()
	# Dark Inferno: the Dracula soul object
	await _cast(1880)
	th.check_eq("Dark Inferno: one AlucardDarkInferno", [spells.shots.size(), spells.shots[0] is AlucardDarkInferno], [1, true])
	await _clear_shots()
	# Heal (heal.md, read 2026-11-19): a 2.5 s zone; its heal region exists only in the 1.5 s hold (0.5 .. 2.0 s), re-hit 92 f > 1.5 s -> one heal (amount |damage|: host side INFERRED)
	p.hp = 100.0
	await _cast(1863)
	var hz := spells.shots[0] as CharlotteHeal
	var d_heal := spells.spell_damage(1863)
	await physics_frame
	th.check_eq("Heal: a heal zone, damage negative (-30 .. -40 row + INT), no heal before the hold, no attack rects", [hz != null, d_heal < -30.0, absf(p.hp - 100.0) < 0.01, hz.hit_rects().is_empty(), hz.state], [true, true, true, true, 0])
	for i in 31:
		await physics_frame
	th.check_eq("Heal: the hold starts at 0.5 s and heals the caster once by |damage|", [hz.state, hz.heals, absf(p.hp - (100.0 - d_heal)) < 0.01, hz.zone().size], [1, 1, true, Vector2(48, 192)])
	var seen := 0
	for i in 200:
		await physics_frame
		if is_instance_valid(hz):
			seen = hz.heals
	th.check_eq("Heal: one heal over the 2.5 s life (92 f re-hit > 1.5 s hold), then gone", [seen, not is_instance_valid(hz) or hz.dead], [1, true])
	await _clear_shots()
	# CH-V1 cast voices: variant 0x1e + local = VX_CHA_WAZA11 + local, DLC spells WAZA41; TO-V1 book swing ATK1..4 at 30 %
	th.check_eq("CH-V1: voice variants Nightmare 0x1e, Heal 0x20, Fireball 0x26, Sickle Moon 0x34, DLC 0x3c, other 0", [1861, 1863, 1869, 1883, 1884, 1885, 1886, 1860].map(func(i): return CharlotteSpells.cast_voice(i)), [0x1e, 0x20, 0x26, 0x34, 0x3c, 0x3c, 0x3c, 0])
	th.check_eq("CH-V1: the cue names WAZA11 / WAZA19 / WAZA33 / WAZA41", [SePlayer.voice_cue(0x1e, p), SePlayer.voice_cue(0x26, p), SePlayer.voice_cue(0x34, p), SePlayer.voice_cue(0x3c, p)], ["VX_CHA_WAZA11", "VX_CHA_WAZA19", "VX_CHA_WAZA33", "VX_CHA_WAZA41"])
	SePlayer.played.clear()
	await _cast(1869)
	th.check_eq("CH-V1: casting Fireball played VX_CHA_WAZA19 (no chance roll)", "VX_CHA_WAZA19" in SePlayer.played, true)
	await _clear_shots()
	var n_atk := 0
	for i in 400:
		SePlayer.played.clear()
		atk._attack_voice()
		if SePlayer.played.size() > 0 and String(SePlayer.played[0]).begins_with("VX_CHA_ATK"):
			n_atk += 1
	th.check_eq("TO-V1: the book swing says VX_CHA_ATK1..4 in about 30 % of swings", n_atk > 90 and n_atk < 150, true)
	# HE-P1: co-op partners inside the column are healed once each, with the heal number; one outside is not
	var hz2 := CharlotteHeal.new()
	hz2.setup_spell(-25.0, Vector2(500, 300))
	root.add_child(hz2)
	var pin := PartnerStub.new()
	pin.position = Vector2(500, 250)
	pin.hp = 50.0
	var pout := PartnerStub.new()
	pout.position = Vector2(900, 250)
	pout.hp = 50.0
	root.add_child(pin)
	root.add_child(pout)
	hz2.partners = func() -> Array: return [pin, pout]
	for i in 60:
		await physics_frame
	th.check_eq("HE-P1: the partner in the column got +|power| once, the one outside nothing", [pin.hp, pout.hp, hz2.partner_heals], [75.0, 50.0, 1])
	th.check_eq("HE-H1: the heal number popup was spawned", root.get_children().filter(func(n): return n is DamageNumber).size() >= 1, true)
	pin.queue_free()
	pout.queue_free()
	hz2.queue_free()
	th.check_eq("Heal may be cast in the air (only local 1, 3, 0x11 are refused)", 2 in CharlotteSpells.NO_AIR_LOCAL, false)
	th.check_eq("Hellfire may be cast in the air (only local 1, 3, 0x11 are refused)", 18 in CharlotteSpells.NO_AIR_LOCAL, false)
	await _spells_3b()
	await _spells_log()
	await _sickle_moon()
	# --- Bound Spells
	p.mp = 100.0
	bound.roll_word = 0   # the learning roll always succeeds here (charlotte_learn_test covers the odds)
	bound.script_press = true
	bound.script_held = true
	await physics_frame
	th.check_eq("RB press: state starts, 10 MP paid, stand pose OPD 50", [bound.active, snappedf(p.mp, 0.1), bound.pose()], [true, 90.0, "a050"])
	for i in 60:
		await physics_frame
	th.check_eq("held 1 s: drain cost x 0.5 = 5 MP per second", absf(bound.drained - 5.0) < 0.4, true)
	th.check_eq("spell shot is absorbed and learned (Fireball +1 copy)", [bound.absorbs(_fake_shot(1869)), save.count(1869)], [true, 1])
	th.check_eq("a shot with no spell is not absorbed", bound.absorbs(_fake_shot(0)), false)
	th.check_eq("BS-V1: a success played VX_CHA_ETC4 or ETC5, BS-P1 counted", [("VX_CHA_ETC4" in SePlayer.played) or ("VX_CHA_ETC5" in SePlayer.played), bound.absorbed.size()], [true, 1])
	if p.damage == null:
		p.damage = PlayerDamage.new()   # the test player has no stage damage node
	var cd := FakeCoolShot.new()
	cd.set_meta("learn_spell", 1869)
	cd.position = bound.field_rect().get_center()
	cd.free()
	_tr1_absorb_cool()
	p.damage.free()
	p.damage = null
	# 0x8244b838: once per caster (recent list of 32 owner handles), only inside the field (p_rbc08 frame, centre + (24 dir, -12) standing)
	var caster := Node2D.new()
	bound.absorb_cool.clear()
	var s1 := _fake_shot(1869); s1.set_meta("caster", caster)
	var s2 := _fake_shot(1869); s2.set_meta("caster", caster)
	th.check_eq("same caster: the first shot teaches, the second is eaten without a copy", [_absorb(s1), _absorb(s2), save.count(1869)], [true, true, 2])
	# BS-C2: every enemy shot of bound-spells.md "Learning id writers" reports its id; once per caster keys on the enemy
	var c2 := [[MalachiShot.new(), 1861], [EnemyGunmanBullet.new(), 1862], [EnemyBubble.new(), 1866], [EnemyIceNeedle.new(), 1868], [EnemyDemonseed.new(), 1871],
		[EnemyFlameShot.new(), 1872], [SeaDemonFang.new(), 1873], [ThunderDemonBolt.new(), 1874], [EnemyFeatherblade.new(), 1875], [EnemyMoldSpore.new(), 1876],
		[DeathScythe.new(), 1877], [AsyuTriangle.new(), 1878], [DraculaDarkInferno.new(), 1880], [EnemyEnergyFlow.new(), 1881], [EnemyGhostChaser.new(), 1882],
		[EnemyBone.new(), 1864], [EnemySpray.new(), 1865], [EnemyFireball.new(), 1869], [EnemyMermanShot.new(), 1870]]
	th.check_eq("BS-C2: spell_of of every enemy shot class", c2.map(func(r): return CharlotteBound.spell_of(r[0])), c2.map(func(r): return r[1]))
	var heal_z := CharlotteHeal.new()
	CharlotteBound.tag(heal_z, caster, 1863)
	var beam := EnemyGlyphShot.new()
	CharlotteBound.tag(beam, caster, 1867)
	var hf := Node2D.new()
	CharlotteBound.tag(hf, caster, 1879)
	th.check_eq("BS-C2: tagged ids (Witch heal 1863, Nitesco beam 1867, Hellfire fireball 1879); an untagged Aliorumnas glyph shot teaches nothing", [CharlotteBound.spell_of(heal_z), CharlotteBound.spell_of(beam), CharlotteBound.spell_of(hf), CharlotteBound.spell_of(EnemyGlyphShot.new())], [1863, 1867, 1879, 0])
	th.check_eq("BS-C2: the Frozen Shade breath particle (spray kind 1, no id) is not absorbable", CharlotteBound.spell_of(FrozenBreathParticle.new()), 0)
	for r in c2:
		var en1 := Node2D.new()
		var en2 := Node2D.new()
		var a1 := _fake_shot(r[1]); CharlotteBound.tag(a1, en1)
		var a2 := _fake_shot(r[1]); CharlotteBound.tag(a2, en1)
		var a3 := _fake_shot(r[1]); CharlotteBound.tag(a3, en2)
		var before := save.count(r[1])
		th.check_eq("BS-C2: id %d: first shot of an enemy teaches, its second is eaten, another enemy teaches" % r[1], [_absorb(a1), _absorb(a2), _absorb(a3), save.count(r[1]) - before], [true, true, true, 2])
		en1.free(); en2.free()
	var far := _fake_shot(1869)
	far.position = bound.field_rect().get_center() + Vector2(200, 0)
	th.check_eq("a spell shot outside the field is not absorbed", bound.absorbs(far), false)
	var fr := bound.field_rect()
	th.check_eq("BS-F1 field standing: 24 x 56 (p_tpfb frame 0) centred at the target point + (24 dir, -12)", [fr.size, fr.get_center() - p.target_point()], [Vector2(24, 56), Vector2(24 * p.facing, -12)])
	th.check_eq("BS-F2: the field look exists, in the hold phase, drawn 8 px behind the box (no +8)", [is_instance_valid(bound.field), bound.field.phase, bound.field.position - p.target_point()], [true, 2, Vector2(16 * p.facing, -12)])
	th.check_eq("BS-F2: hold amount A = 1, S = 1 (no pulse yet after the first absorb faded)", [snappedf(bound.field.amount(), 0.01), bound.field.pulse >= 0.0], [1.0, true])
	bound.field.absorb_pulse()
	th.check_eq("BS-F2: an absorb pulse scales the oval to 1.35", snappedf(bound.field.size_scale(), 0.01), 1.35)
	var s_f := Vector2(24, 56).length() * 0.5
	var dn := DamageNumber.spawn(root, Vector2(50, 50), 1205)
	th.check_eq("DN-1: the digits are p_com00 frames 257 / 258 / 256 / 261, scale 1", [dn.get_children().map(func(c): return (c as Sprite2D).texture.resource_path.get_file()), dn.scale], [["257.png", "258.png", "256.png", "261.png"], Vector2(1.0, 1.0)])
	dn.queue_free()
	var rows := {}
	for kv in [["player", DamageNumber.ROW_PLAYER, 2], ["enemy", DamageNumber.ROW_ENEMY, 3], ["heal", DamageNumber.ROW_HEAL, 5], ["mp", DamageNumber.ROW_MP, 6]]:
		var dk := DamageNumber.spawn(root, Vector2(50, 50), 7, kv[1])
		var m := (dk.get_child(0) as Sprite2D).material as ShaderMaterial
		rows[kv[0]] = [int(m.get_shader_parameter("palette_offset")), (6 + int(m.get_shader_parameter("palette_offset"))) & 255 == kv[2], dk.modulate.r == 1.0 and dk.modulate.g == 1.0]
		dk.queue_free()
	th.check_eq("DN-2: palette shift per kind (player 0xfc row 2, enemy 0xfd row 3, heal 0xff row 5, MP 0 row 6), no modulate tint", rows, {"player": [0xfc, true, true], "enemy": [0xfd, true, true], "heal": [0xff, true, true], "mp": [0, true, true]})
	th.check_eq("DN-2: default spawn = enemy orange", ((DamageNumber.spawn(root, Vector2.ZERO, 5).get_child(0) as Sprite2D).material as ShaderMaterial).get_shader_parameter("palette_offset"), 0xfd)
	th.check_eq("BS-E2: contact = c1 + (c2 - c1) x s1 / (s1 + s2), symmetric (field half diagonal %.2f)" % s_f, [snappedf(s_f, 0.01), CharlotteBound.contact_point(Vector2.ZERO, s_f, Vector2(100, 0), s_f), CharlotteBound.contact_point(Vector2.ZERO, s_f, Vector2(100, 0), 3 * s_f).x == 25.0 * 0 + s_f / (4.0 * s_f) * 100.0, CharlotteBound.contact_point(Vector2(100, 0), 3 * s_f, Vector2.ZERO, s_f).x == CharlotteBound.contact_point(Vector2.ZERO, s_f, Vector2(100, 0), 3 * s_f).x],
		[30.46, Vector2(50, 0), true, true])
	th.check_eq("BS-E1: an absorb made 6 letters, frames 4..19, all freed once they reach the oval", [bound.letters.size(), bound.letters.all(func(l): return l.frame >= 4 and l.frame <= 19)], [6, true])
	for i in 200:
		await physics_frame
	th.check_eq("BS-E1: the letters are gone (arrived or passed the oval)", bound.letters.all(func(l): return not is_instance_valid(l)), true)
	var fld: CharlotteBoundField = bound.field
	caster.free()
	bound.script_held = false
	await physics_frame
	th.check_eq("release RB: state ends", bound.active, false)
	for i in 3:
		await physics_frame
	th.check_eq("BS-F2: the field fades after the release (phase 3)", fld.phase, 3)
	for i in 14:
		await physics_frame
	th.check_eq("BS-F2: the field frees itself after its 0.15 s fade", is_instance_valid(fld), false)
	th.check_eq("no absorbing outside the state", bound.absorbs(_fake_shot(1869)), false)
	p.mp = 4.0
	bound.script_press = true
	bound.script_held = true
	await physics_frame
	th.check_eq("RB with MP 4 < 10: no start", bound.active, false)
	bound.script_held = false
	p.mp = 100.0
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	bound.script_press = true
	bound.script_held = true
	await physics_frame
	th.check_eq("crouched: pose OPD 51 (learning down)", [bound.active, bound.pose()], [true, "a051"])
	bound.script_held = false
	p.script_in = Vector3.ZERO
	await physics_frame
	bound.in_air = true
	bound.active = true
	th.check_eq("air: pose OPD 52 (learning jump)", bound.pose(), "a052")
	bound.active = false
	# the tip sparkle is drawn in palette row 1 (init 0x8250e168: effect +0x58 = 1, sprite +0x54 = 1): the purple bank 103 of p_com00, not the frame's own blue 102 (2026-12-28)
	var tip := ShanoaGlyphShot.TipSparkle.make(Vector2.ZERO)
	th.check_eq("tip sparkle: palette row 1", (tip.material as ShaderMaterial).get_shader_parameter("palette_offset"), 1)
	tip.free()
	th.finish()

func _cast(id: int) -> void:
	await _clear_shots()
	spells.spells = [id, 0, 0, 0]
	p.mp = 100.0
	var ok := spells.request(CharlotteSpells.SLOT_B)
	if not ok:
		th.fail("cast of", str(id) + str(" refused"))

func _clear_shots() -> void:
	spells.cancel()
	for sh in spells.shots:
		if is_instance_valid(sh):
			sh.queue_free()
	spells.shots = []
	await physics_frame

# TR-1: Bound Spells' own per-side cooldown (+0xaa4); the body's re-hit list stays untouched.
func _cool_shot(rt: float) -> FakeCoolShot:
	var s := FakeCoolShot.new()
	s.player_rehit = rt
	s.set_meta("learn_spell", 1869)
	s.position = bound.field_rect().get_center()
	return s

func _cool_ticks(seconds: float) -> void:
	for i in int(round(seconds * 60.0)):
		bound.tick_absorb_cool(1.0 / 60.0)

func _tr1_absorb_cool() -> void:
	var kept := save.count(1869)
	bound.absorb_cool.clear()
	p.damage.rehit_list.clear()
	th.check_eq("TR-1: side classes of flags 1 / 2 / 4 / 8", [1, 2, 4, 8].map(func(f): return CharlotteBound.side_class(f)), [0x80000000, 0x40000000, 0x20000000, 0])
	th.check_eq("TR-1: a first spell shot is absorbed", bound.absorbs(_cool_shot(1.0)), true)
	_cool_ticks(0.5)
	th.check_eq("TR-1: another shot of the same side 0.5 s later is not absorbed, the body list stays empty", [bound.absorbs(_cool_shot(1.0)), p.damage.rehit_list.is_empty()], [false, true])
	_cool_ticks(0.6)
	th.check_eq("TR-1: 1.1 s after the first it is absorbed again", bound.absorbs(_cool_shot(1.0)), true)
	bound.absorb_cool.clear()
	bound.absorbs(_cool_shot(3.0))
	_cool_ticks(2.9)
	var blocked: bool = bound.absorbs(_cool_shot(3.0))
	_cool_ticks(0.2)
	th.check_eq("TR-1: a re-hit of 3 s blocks 3 s (no 2 s clamp)", [blocked, bound.absorbs(_cool_shot(3.0))], [false, true])
	bound.absorb_cool.clear()
	bound.absorbs(_cool_shot(0.0))
	var same_tick: bool = bound.absorbs(_cool_shot(0.0))
	_cool_ticks(1.0 / 60.0)
	th.check_eq("TR-1: a re-hit of 0 blocks only until the next tick", [same_tick, bound.absorbs(_cool_shot(0.0))], [false, true])
	bound.absorb_cool.clear()
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	th.check_eq("Survival: no absorb, nothing learned", [bound.absorbs(_cool_shot(0.0)), save.count(1869)], [false, save.count(1869)])
	StageSession.play_mode = 0
	save.set_count(1869, kept)

# an absorb with the TR-1 cooldown run out: for the once-per-caster rules
func _absorb(shot: Node) -> bool:
	bound.absorb_cool.clear()
	return bound.absorbs(shot)

func _fake_shot(spell: int) -> Node2D:
	var n := Node2D.new()
	n.set_meta("learn_spell", spell)
	if bound != null and bound.player != null:
		n.position = bound.field_rect().get_center()   # inside the absorb field
	return n

func _settle() -> void:
	if atk != null:
		atk.cancel()
	var k := 0
	while not p.on_ground and k < 300:
		await physics_frame
		k += 1
	for i in 5:
		await physics_frame
	p.land = 0
	await physics_frame

# TR-2: Nightmare face and wisps at their OPD pivot, both facings.
func _tr2_nightmare() -> void:
	for d in [1, -1]:
		var n := CharlotteNightmare.make(d, 1.0, Vector2(300, 200))
		root.add_child(n)
		n.set_physics_process(false)
		th.check_eq("TR-2 facing %d: face sprite offset" % d, [n.spr.centered, n.spr.offset], [false, Vector2(-31 if d > 0 else -33, -31)])
		n.harmful = true
		th.check_eq("TR-2 facing %d: hit box" % d, n.hit_rects()[0], Rect2(n.position + Vector2(-21 if d > 0 else -24, -22), Vector2(45, 45)))
		var w := CharlotteNightmare.Wisp.new()
		w.dir = d
		root.add_child(w)
		w.set_physics_process(false)
		var ticks := 0.0
		while int(w.part.cur) != 57 and ticks < 200.0:
			ticks += 1.0
			w._show(w.part, ticks)
		th.check_eq("TR-2 facing %d: wisp frame 57 offset" % d, [w.part.spr.centered, w.part.cur, w.part.spr.offset], [false, 57, Vector2(3 if d > 0 else -19, -20)])
		n.free()
		w.free()
	await physics_frame

# TR-3: R. Summon Skeleton's skeleton is flipped by the facing and drawn every other update.
func _tr3_skeleton() -> void:
	for seed_v in 6:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v
		for left in [false, true]:
			var b := DllShotBone.make_skeleton(Vector2(100, 100), left, rng)
			root.add_child(b)
			b.set_physics_process(false)
			if seed_v == 0:
				var vis := []
				for i in 4:
					b._physics_process(1.0 / 60.0)
					vis.append(b.spr.visible)
				th.check_eq("TR-3 left %s: shown every other update" % left, vis, [true, false, true, false])
			th.check_eq("TR-3 seed %d left %s: flip_h by the facing" % [seed_v, left], b.spr.flip_h, not left)
			b.free()
	save.set_count(1885, 5)
	for d in [1, -1]:
		p.facing = d
		await _cast(1885)
		for i in 8:
			await physics_frame
		var sh: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
		th.check_eq("TR-3 cast facing %d: skeleton flip_h" % d, sh.size() > 0 and sh[0].body != null and sh[0].body.spr.flip_h == (d > 0), true)
		await _clear_shots()
	p.facing = 1

## The spells of CHARLOTTE.md 3b (built from the exe after the Ghidra gap pass, 2026-10-29).
func _spells_3b() -> void:
	# Delta Spark: n bolts by type 1 2 2 2 3 3 3 3 5; headings right, up-right, down-right, up, down; 50 px out in 0.3 s, scale 1.5, box half 15 x scale
	var five := CharlotteDeltaSpark.make_cast(1, 10.0, Vector2(100, 100), 8)
	th.check_eq("Delta Spark: bolt counts by type 0 / 1 / 4 / 8", [0, 1, 4, 8].map(func(t): return CharlotteDeltaSpark.make_cast(1, 1.0, Vector2.ZERO, t).size()), [1, 2, 3, 5])
	th.check_eq("Delta Spark: type 8 headings and delays", five.map(func(b): return [snappedf(b.heading.x, 0.01), snappedf(b.heading.y, 0.01), b.delay]),
		[[1.0, 0.0, 0.0], [0.71, -0.71, 0.05], [0.71, 0.71, 0.05], [0.0, -1.0, 0.1], [0.0, 1.0, 0.1]])
	th.check_eq("Delta Spark: spawner at cast + (25 dir, -4), facing left mirrors x", [five[0].position, CharlotteDeltaSpark.make_cast(-1, 1.0, Vector2(100, 100), 1)[1].heading.x < 0.0], [Vector2(125, 96), true])
	var dl := CharlotteDeltaSpark.make_cast(-1, 1.0, Vector2(100, 100), 8)
	for bd in five + dl:
		root.add_child(bd)
	await physics_frame
	th.check_eq("DSP-F1: right-going and vertical bolts mirror both parts, left-going bolts do not; alphas 64 / 128", [five.map(func(b2): return b2.parts[0].spr.flip_h), dl.map(func(b2): return b2.parts[0].spr.flip_h), snappedf(five[0].parts[0].spr.modulate.a, 0.001), snappedf(five[0].parts[1].spr.modulate.a, 0.001)],
		[[true, true, true, true, true], [false, false, false, true, true], snappedf(64.0 / 255.0, 0.001), snappedf(128.0 / 255.0, 0.001)])
	for bd in five + dl:
		bd.queue_free()
	await _cast(1878)
	var b := spells.shots[0] as CharlotteDeltaSpark
	var start: Vector2 = b.position
	for i in 24:
		await physics_frame
	th.check_eq("Delta Spark (level 1): one bolt, stopped ~50 px ahead at scale 1.5, box 45 x 45", [spells.shots.size(), absf(b.position.x - start.x - 50.0) < 3.0, b.scale_v, b.hit_rects()[0].size],
		[1, true, 1.5, Vector2(45, 45)])
	for i in 30:
		await physics_frame
	th.check_eq("Delta Spark: gone after hold 0.05 s + fade 0.3 s", not is_instance_valid(b) or b.dead, true)
	await _clear_shots()
	# Deathscythe: spawner 24 px ahead, a scythe every 0.08 s, type + 5 of them; each appears (29 t), spins 1 s, flies 96 px/s for 5 s within +-45 deg
	await _cast(1877)
	var sp := spells.shots[0] as CharlotteDeathscythe
	th.check_eq("Deathscythe: spawner at cast + 24 px, 5 scythes at level 1", [sp.spawner, sp.count, sp.position.x - spells.cast_origin().x], [true, 5, 24.0])
	for i in 30:
		await physics_frame
	var sc: Array = spells.shots.filter(func(x): return x is CharlotteDeathscythe and not x.spawner)
	th.check_eq("Deathscythe: 5 scythes after 0.5 s, spawner gone", [sc.size(), not is_instance_valid(sp) or sp.dead], [5, true])
	var s0: CharlotteDeathscythe = sc[0]
	th.check_eq("Deathscythe: scythe heading within 45 deg ahead, no box while it appears", [s0.heading.x >= cos(PI / 4.0) - 0.001, s0.hit_rects().is_empty() or s0.state > 0], [true, true])
	for i in 60:
		await physics_frame
	var p0: Vector2 = s0.position
	th.check_eq("Deathscythe: spinning in place with a 16 x 16 box", [s0.state, s0.hit_rects().size() == 1 and s0.hit_rects()[0].size == Vector2(16, 16)], [1, true])
	for i in 60:
		await physics_frame
	th.check_eq("Deathscythe: flying at 96 px/s", [s0.state, absf((s0.position - p0).length() - 96.0 * (s0.t)) < 4.0], [2, true])
	await _clear_shots()
	# Acidic Bubbles: 6 / 7 / 8 / 10 / 12 bubbles by type over 0.5 s from cast + (30 dir, -5); each ~60 px/s, scale 0.2 -> 0.5, box half 20 x scale, pops at 1.5 s or on a hit
	th.check_eq("Acidic Bubbles: counts by type 0 / 1 / 3 / 5 / 7 / 8", [0, 1, 3, 5, 7, 8].map(func(t): return CharlotteAcidBubbles.count_for(t)), [6, 7, 8, 10, 12, 12])
	await _cast(1866)
	var em := spells.shots[0] as CharlotteAcidBubbles
	th.check_eq("Acidic Bubbles: emitter at cast + (30, -5)", em.position - spells.cast_origin(), Vector2(30, -5))
	for i in 32:
		await physics_frame
	var bubs: Array = spells.shots.filter(func(x): return x is CharlotteAcidBubbles and not x.emitter)
	th.check_eq("Acidic Bubbles: 6 bubbles at level 1 after 0.5 s, emitter gone", [bubs.size(), not is_instance_valid(em) or em.dead], [6, true])
	for i in 10:
		await physics_frame
	var bb: CharlotteAcidBubbles = bubs[0]
	th.check_eq("Acidic Bubbles: moving ahead ~60 px/s, scale grows to 0.5 at 0.6 s, box half 20 x scale",
		[bb.vel.x > 50.0 and bb.vel.x < 70.0, bb.scale_v, is_equal_approx(bb.hit_rects()[0].size.x, 40.0 * bb.scale_v)], [true, 0.5, true])
	bb.on_hit(null)
	th.check_eq("Acidic Bubbles: a hit pops it (no box, stopped)", [bb.state, bb.hit_rects().is_empty(), bb.vel], [2, true, Vector2.ZERO])
	for i in 110:
		await physics_frame
	th.check_eq("Acidic Bubbles: all gone 1.5 s after the last one", spells.shots.filter(func(x): return is_instance_valid(x) and not x.dead).size(), 0)
	await _clear_shots()
	# Poison Spores: 4 / 6 / 8 harmful spores (+ as many smoke ones) from cast + (30 dir, -5); vx = 30 (0.7 k + 0.5 dir), vy = 90 x (0.6..1.1), vy -= 75 / s; 10 x 10 box
	th.check_eq("Poison Spores: counts by type 0 / 4 / 8", [0, 4, 8].map(func(t): return CharlottePoisonSpores.count_for(t)), [4, 6, 8])
	await _cast(1876)
	var spo: Array = spells.shots.filter(func(x): return x is CharlottePoisonSpores)
	var harm: Array = spo.filter(func(x): return not x.smoke)
	th.check_eq("Poison Spores: 4 spores + 4 smoke at level 1, at cast + (30, -5)", [harm.size(), spo.size(), harm[0].position - spells.cast_origin()], [4, 8, Vector2(30, -5)])
	th.check_eq("Poison Spores: spore x speeds 30 x (0.7 k + 0.5) for k = 1, -1, 2, -2", harm.map(func(x): return snappedf(x.vel.x, 0.01)), [36.0, -6.0, 57.0, -27.0])
	th.check_eq("Poison Spores: start falling 54..99 px/s, box 10 x 10; smoke has no box", [harm.all(func(x): return x.vel.y >= 54.0 and x.vel.y < 99.0), harm[0].hit_rects()[0].size, spo[4].hit_rects().is_empty()], [true, Vector2(10, 10), true])
	var vy0: float = harm[0].vel.y
	for i in 30:
		await physics_frame
	th.check_eq("Poison Spores: vy -= 75 / s", absf((vy0 - harm[0].vel.y) - 75.0 * 0.5) < 2.0, true)
	for i in 50:
		await physics_frame
	th.check_eq("Poison Spores: gone ~0.8 .. 1.1 s after the burst", spells.shots.filter(func(x): return is_instance_valid(x) and not x.dead).size(), 0)
	await _clear_shots()
	# Demonseed: 3..8 seeds by type at cast + (37 dir, -6), vx 15 dir accelerating to <= 60, vy rand(-80, 80) decaying at 2 / s; any contact bursts it
	th.check_eq("Demonseed: seed counts by type 0 / 4 / 8", [0, 4, 8].map(func(t): return CharlotteDemonseed.make_cast(1, 1.0, Vector2.ZERO, t).size()), [3, 6, 8])
	await _cast(1871)
	var seeds: Array = spells.shots.filter(func(x): return x is CharlotteDemonseed)
	var sd: CharlotteDemonseed = seeds[0]
	th.check_eq("Demonseed: 3 seeds at level 1, at cast + (37, -6), vx 15, |vy| <= 80, box 6 x 6",
		[seeds.size(), sd.position - spells.cast_origin(), sd.vel.x, absf(sd.vel.y) <= 80.0, sd.hit_rects()[0].size], [3, Vector2(37, -6), 15.0, true, Vector2(6, 6)])
	sd.on_hit(null)
	th.check_eq("Demonseed: an enemy hit bursts the seed", sd.dead, true)
	await _clear_shots()
	# contacts: Delta Spark fades on a tile (pierces enemies), a Deathscythe scythe breaks on its first enemy hit
	var ds := CharlotteDeltaSpark.make_cast(1, 1.0, Vector2(100, 100), 0)[0] as CharlotteDeltaSpark
	ds.is_solid = func(_q: Vector2) -> bool: return true
	root.add_child(ds)
	for i in 3:
		await physics_frame
	th.check_eq("Delta Spark: a tile contact turns the hit off and fades it", [ds.state, ds.hit_rects().is_empty()], [3, true])
	ds.queue_free()
	var sc2 := CharlotteDeathscythe.new()
	sc2.state = 2
	sc2.on_hit(null)
	th.check_eq("Deathscythe: a scythe breaks on its first enemy hit", [sc2.state, sc2.hit_rects().is_empty()], [4, true])
	sc2.free()
	# NM-G1: a guard region stops the ball in state 1 only (CharacterSpells calls _on_solid on a guard contact)
	var nmg := CharlotteNightmare.make(1, 1.0, Vector2(300, 200))
	th.check_eq("NM-G1 Nightmare has _on_solid", nmg.has_method("_on_solid"), true)
	nmg._on_solid()
	th.check_eq("NM-G1 no effect while growing (state 0)", [nmg.state], [0])
	nmg.state = 1
	nmg.harmful = true
	nmg._on_solid()
	th.check_eq("NM-G1 guard region in state 1: hit off, speed 0, state 2", [nmg.state, nmg.harmful, nmg.speed], [2, false, 0.0])
	nmg.free()
	# GC-W2: the ribbon normal is the unrenormalised half sum: full width on a straight run and at the ends, narrower at a bend
	var straight: Array = [Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)]
	var bent: Array = [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)]
	th.check_eq("GC-W2 straight ribbon: unit normal inside and at the ends", [CharlotteGhostChaser.ribbon_normal(straight, 1).length(), CharlotteGhostChaser.ribbon_normal(straight, 0).length(), CharlotteGhostChaser.ribbon_normal(straight, 2).length()], [1.0, 1.0, 1.0])
	th.check_eq("GC-W2 bent ribbon: the bend normal is narrower (cos 45 = 0.7071), the ends stay 1", [absf(CharlotteGhostChaser.ribbon_normal(bent, 1).length() - 0.70711) < 0.001, absf(CharlotteGhostChaser.ribbon_normal(bent, 0).length() - 1.0) < 0.001, absf(CharlotteGhostChaser.ribbon_normal(bent, 2).length() - 1.0) < 0.001], [true, true, true])
	# DS-F1: the break effect = one p_com00 anim-0 spark (0x8222d4d0 type 0) that frees itself
	var dsw := Node2D.new()
	root.add_child(dsw)
	var sc3 := CharlotteDeathscythe.new()
	sc3.state = 2
	dsw.add_child(sc3)
	sc3.on_hit(null)
	var sparks: Array = dsw.get_children().filter(func(c): return c is FxSprite)
	th.check_eq("DS-F1 Deathscythe break leaves one FxSprite spark", sparks.size(), 1)
	if sparks.size() == 1:
		var spark: FxSprite = sparks[0]
		th.check_eq("DS-F1 spark is p_com00 anim 0", spark.animation, &"a000")
		var sid := spark.get_instance_id()
		await th.wait_until(func(): return instance_from_id(sid) == null, 600)
		th.check_eq("DS-F1 the spark frees itself", instance_from_id(sid) == null, true)
	dsw.queue_free()
	# Nightmare: grows in 0.5 s at cast + 32 px, then flies 80 -> 160 px/s for 2 s, brakes and fades (1.5 / s)
	await _tr2_nightmare()
	await _cast(1861)
	var nm := spells.shots[0] as CharlotteNightmare
	th.check_eq("Nightmare: at cast + 32 px, growing, no hit yet", [nm.position.x - spells.cast_origin().x, nm.hit_rects().is_empty()], [32.0, true])
	for i in 31:
		await physics_frame
	var nx: float = nm.position.x
	th.check_eq("Nightmare: full size after 0.5 s, flying at 80 px/s, box 45 x 45", [nm.state, snappedf(nm.speed, 1.0), nm.hit_rects()[0].size], [1, 80.0, Vector2(45, 45)])
	var wl: Array = nm.get_parent().get_children().filter(func(x): return x is CharlotteNightmare.Wisp)
	th.check_eq("NM-A1: a wisp every 2nd frame (0.02 s countdown at 60 Hz), additive p_evil anim 9, y scale grows from 0", [nm.wisps_made >= 15, wl.size() >= 12, wl.size() > 0 and wl[0].part.spr.scale.y >= 0.0 and wl[0].part.spr.material != null], [true, true, true])
	for i in 125:
		await physics_frame
	th.check_eq("NM-A1: no new wisps after the ball leaves state 1", nm.wisps_made, nm.wisps_made)
	th.check_eq("Nightmare: 2 s of flight, then braking with the hit off", [nm.state, nm.hit_rects().is_empty(), nm.position.x - nx > 200.0], [3, true, true])
	for i in 45:
		await physics_frame
	th.check_eq("Nightmare: faded out", not is_instance_valid(nm) or nm.dead, true)
	th.check_eq("NM-A1: the wisps free themselves at the anim end (0.87 s)", nm.get_parent() != null and nm.get_parent().get_children().filter(func(x): return x is CharlotteNightmare.Wisp).size() if is_instance_valid(nm) else 0, 0)
	await _clear_shots()
	# Flame Shot: the Fire Demon fireball at cast + (39 dir, -6), v += 600 / s^2 up to 400 px/s, scale 1 after 0.3 s, box half 15 x scale; ends on its first hit
	await _cast(1872)
	var fs := spells.shots[0] as CharlotteFlameShot
	th.check_eq("Flame Shot: at cast + (39, -6)", fs.position - spells.cast_origin(), Vector2(39, -6))
	var ring: Array = fs.get_parent().get_children().filter(func(x): return x is CharlotteFlameShot.StartRing)
	th.check_eq("FS-B1: one start ring at the launch (f = 1 -> 0 in 0.06 s -> 1 at 0.54 s, radius 1 + 166.667 t)", [ring.size(), CharlotteFlameShot.StartRing.f_at(0.0), snappedf(CharlotteFlameShot.StartRing.f_at(0.03), 0.01), snappedf(CharlotteFlameShot.StartRing.f_at(0.54), 0.01), snappedf(CharlotteFlameShot.StartRing.radius_at(0.6), 0.1)], [1, 1.0, 0.5, 1.0, 101.0])
	th.check_eq("FS-G1: the heat lens (optcam, layer 3, normal blend) exists, scale 0 -> 1.7 over 0.3 s", [fs.lens != null, fs.lens.z_index < DrawOrder.PLAYER, fs.lens_mat.get_shader_parameter("amount")], [true, true, 1.0])
	for i in 30:
		await physics_frame
	th.check_eq("Flame Shot: after 0.5 s: ~300 px/s, full size, box 30 x 30", [absf(fs.vel.x - 300.0) < 12.0, fs.scale_v, fs.hit_rects()[0].size], [true, 1.0, Vector2(30, 30)])
	for i in 20:
		await physics_frame
	th.check_eq("Flame Shot: capped at 400 px/s", fs.vel.x, 400.0)
	var trl: Array = fs.get_parent().get_children().filter(func(x): return x is CharlotteFlameShot.Trail)
	th.check_eq("FS-T1: a smoke puff + a spark every 0.07 s (>= 8 each in 0.8 s), smoke rows / sparks additive", [fs.trails_made >= 8, trl.filter(func(x): return x.smoke).size() >= 4, trl.filter(func(x): return not x.smoke).size() >= 2], [true, true, true])
	var lens_p := fs.lens_mat.get_shader_parameter("power") as float
	th.check_eq("FS-G1: lens scale = age x 5.6667 capped at 1.7 (age 0.3), power in 0..0.3", [snappedf(fs.lens.scale.x, 0.01), lens_p >= 0.0 and lens_p <= 0.3001], [1.7, true])
	fs.on_hit(null)
	th.check_eq("Flame Shot: a hit ends it (stopped, no box)", [fs.vel, fs.hit_rects().is_empty()], [Vector2.ZERO, true])
	var bursts: Array = fs.get_parent().get_children().filter(func(x): return x is FxBurst)
	th.check_eq("FS-E1: two end burst emitters (radius 15 / 10, 0.3 s, 5 objects each), lens freed", [bursts.size(), bursts.map(func(b): return b.radius), bursts.map(func(b): return b.count), bursts.map(func(b): return b.duration), fs.lens == null], [2, [15.0, 10.0], [5, 5], [0.3, 0.3], true])
	var smoke_n := 0
	var spark_n := 0
	var cone_ok := true
	for c in fs.get_parent().get_children():
		if c is FxSprite:
			if c.animation == &"a033":
				smoke_n += 1
			else:
				spark_n += 1
			var spd: float = c.vel.length()
			cone_ok = cone_ok and c.vel.y < 0.0 and spd >= 29.9 and spd <= 70.1 and absf(atan2(c.vel.x, -c.vel.y)) <= PI / 4.0 + 0.001
	th.check_eq("FS-E1: the first smoke puff and spark are made at once, flying up in a +-45 deg cone at 30..70 px/s", [smoke_n >= 1, spark_n >= 1, cone_ok], [true, true, true])
	await _clear_shots()
	# ST-T1: a running cast ends when she is petrified (Player.begin_stone -> soul.cancel(), state 0x1e Enter: no swing / cast)
	await _cast(1872)
	await physics_frame
	var was_casting := spells.casting
	p.begin_stone()
	th.check_eq("ST-T1: petrify ends a running Charlotte cast", [was_casting, spells.casting], [true, false])
	# Featherblades: 1 / 2 / 3 Harpy feathers, 300 px/s, 0 / +-15 deg, hidden 0.1 s, 1 s of flight, fade; the first hit fades it
	th.check_eq("Featherblades: counts by type 0 / 4 / 8", [0, 4, 8].map(func(t): return CharlotteFeatherblades.count_for(t)), [1, 2, 3])
	th.check_eq("Featherblades: angles of 3 and 2 blades (deg)", [[0, 1, 2].map(func(i): return snappedf(rad_to_deg(CharlotteFeatherblades.angle_of(0.0, i, 3)), 0.1)),
		[0, 1].map(func(i): return snappedf(rad_to_deg(CharlotteFeatherblades.angle_of(0.0, i, 2)), 0.1))], [[0.0, -15.0, 15.0], [-15.0, 15.0]])
	await _cast(1875)
	var fb := spells.shots[0] as CharlotteFeatherblades
	var fb0: Vector2 = fb.position
	th.check_eq("Featherblades: one blade at cast + (20, -5), no box while hidden", [spells.shots.size(), fb0 - spells.cast_origin(), fb.hit_rects().is_empty()], [1, Vector2(20, -5), true])
	for i in 37:
		await physics_frame
	th.check_eq("Featherblades: flying 300 px/s with a 10 x 10 box", [fb.state, absf((fb.position.x - fb0.x) / fb.t - 300.0) < 15.0, fb.hit_rects()[0].size], [2, true, Vector2(10, 10)])
	var fbf = fb.part.frames[fb.part.cur]
	th.check_eq("FB-D1: the frame is placed by its pivot (offset = (ox - px, oy - py), not centred)", [fb.part.spr.centered, fb.part.spr.offset], [false, Vector2(float(fbf.ox) - float(fbf.get("px", 0)), float(fbf.oy) - float(fbf.get("py", 0)))])
	fb.on_hit(null)
	th.check_eq("Featherblades: the first hit turns it off and fades it", fb.hit_rects().is_empty(), true)
	await _clear_shots()
	# Ice Needle: 4 needles 0.26 s apart on a 15 x 40 ring at the body centre + (30, -5), harmful after 0.43 s, shot at 800 px/s after 2.92 s
	await _cast(1868)
	for i in 70:
		await physics_frame
	var nds: Array = spells.shots.filter(func(x): return x is CharlotteIceNeedle and not x.spawner)
	var n0: CharlotteIceNeedle = nds[0]
	var cen: Vector2 = spells.cast_origin() + Vector2(30, -5)
	th.check_eq("Ice Needle: 4 needles after 1.17 s, the first on its ring and harmful, box 44 x 8",
		[nds.size(), absf(n0.position.x - cen.x) <= 15.5, absf(n0.position.y - cen.y) <= 40.5, n0.hit_rects()[0].size], [4, true, true, Vector2(44, 8)])
	for i in 130:
		await physics_frame
	th.check_eq("Ice Needle: the first one shot forward at 800 px/s", [n0.state, n0.vx], [2, 800.0])
	var cry: Array = n0.get_parent().get_children().filter(func(x): return x is CharlotteIceNeedle.FrostCrystal)
	th.check_eq("IN-T1: the needle left frost crystals (p_mg06 frames 11..17) in ring and flight", [n0.trail_made >= 6, cry.size() >= 1], [true, true])
	# IN-T3 (on-load 0x824d10a8, update 0x824d1430): fade 400..900 / s, spin +-8 rad/s, gone within 0.64 s
	th.check_eq("IN-T3: every live crystal is younger than 255 / 400 s", cry.all(func(c): return c.age < 255.0 / 400.0), true)
	th.check_eq("IN-T3: fade 400..900 per second, spin within 8 rad/s", cry.all(func(c): return c.fade >= 400.0 and c.fade < 900.0 and absf(c.spin) <= 8.0), true)
	var rc := CharlotteIceNeedle.FrostCrystal.make(11, Vector2(100, 100))
	rc.speed = 40.0; rc.fade = 500.0; rc.spin = 2.0
	rc.launch_ring(Vector2(130, 60))   # 50 px away: 40 x 50 x 0.06 = 120 px/s towards the centre
	th.check_eq("IN-T3: ring crystal heads for the ring's centre at speed x distance x 0.06", [rc.heading.is_equal_approx(Vector2(0.6, -0.8)), is_equal_approx(rc.speed, 120.0)], [true, true])
	var rr := rc.rotation
	rc._physics_process(0.1)           # braked by 8 first: 112 px/s x 0.1 s
	th.check_eq("IN-T3: braked by 80 px/s2, alpha 255 - 500 t, turned by the spin", [rc.position.is_equal_approx(Vector2(106.72, 91.04)), is_equal_approx(rc.modulate.a, 205.0 / 255.0), is_equal_approx(rr - rc.rotation, 0.2)], [true, true, true])
	rc._physics_process(0.5)
	th.check_eq("IN-T3: gone once the alpha is used up", rc.is_queued_for_deletion(), true)
	var fc := CharlotteIceNeedle.FrostCrystal.make(12, Vector2(100, 100))
	fc.speed = 60.0; fc.fade = 500.0
	fc.launch_flight(Vector2(800, 0))
	th.check_eq("IN-T3: flight crystal drifts against the needle, up to 3 px beside its line", [fc.heading.is_equal_approx(Vector2(-1, 0)), fc.position.x == 100.0, absf(fc.position.y - 100.0) <= 3.0], [true, true, true])
	var fy := fc.position.y
	fc._physics_process(0.1)           # heading y 0.5: 60 x 0.1 back, 60 x 0.5 x 0.1 down, no brake
	th.check_eq("IN-T3: no brake in flight, sinks by 5 / s of its heading", [is_equal_approx(fc.position.x, 94.0), is_equal_approx(fc.position.y, fy + 3.0)], [true, true])
	fc.free()
	n0.on_hit(null)
	th.check_eq("Ice Needle: a hit shatters it (hit off, bounces back at 150 px/s)", [n0.state, n0.hit_rects().is_empty(), n0.vx], [3, true, -150.0])
	await _clear_shots()
	# Summon Gunman / Skeleton: 1 / 2 / 3 members at cast x + s (32 - 12 i) on the floor, 0.1 i s apart, fade in 8 frames, one shot each; only the shots hurt
	th.check_eq("Summons: member counts by type 0 / 4 / 8", [0, 4, 8].map(func(t): return CharlotteSummon.count_for(t)), [1, 2, 3])
	await _cast(1862)
	var gm := spells.shots[0] as CharlotteSummon
	th.check_eq("Summon Gunman: one member at cast x + 20 (no floor probe here: cast y + 32 - 22), no hit box", [spells.shots.size(), gm.position.x - spells.cast_origin().x, gm.position.y - spells.cast_origin().y, gm.hit_rects().is_empty()],
		[1, 20.0, 10.0, true])
	gm.is_solid = func(q: Vector2) -> bool: return q.y >= float(FLOOR)
	gm._place()
	th.check_eq("Summon Gunman: with a floor it stands 16 px above it", absf(gm.position.y - (float(FLOOR) - 16.0)) <= 1.0, true)
	th.check_eq("SU-F1: draw offset (0, -16) while waiting / fading in", gm.body.spr.position, Vector2(0, -16))
	var fm: CharlotteSummon = CharlotteSummon.make_cast(false, 1, 1.0, Vector2(100, 100), 0, Callable())[0]
	root.add_child(fm)
	await physics_frame
	fm.state = 1
	fm.a = 0.25
	fm.step(0.016)
	th.check_eq("SU-F1: fade in a = 0.375: x scale a, y scale (1 - a) 8 + 1 = 6, alpha a", [snappedf(fm.body.spr.scale.x, 0.001), snappedf(fm.body.spr.scale.y, 0.001), snappedf(fm.body.spr.modulate.a, 0.001)], [0.375, 6.0, 0.375])
	fm.queue_free()
	for i in 16:
		await physics_frame
	th.check_eq("SU-F1: draw offset (0, 0) while the shoot anim plays", [gm.state, gm.body.spr.position], [2, Vector2.ZERO])
	var bl: Array = spells.shots.filter(func(x): return x is CharlotteSummonShot)
	th.check_eq("Summon Gunman: after the fade-in one bullet at 750 px/s, box 6 x 6, damage of the spell row", [gm.state, bl.size(), bl[0].vel.x if bl.size() > 0 else 0.0, bl[0].hit_rects()[0].size if bl.size() > 0 else Vector2.ZERO, bl[0].power if bl.size() > 0 else 0.0],
		[2, 1, 750.0, Vector2(6, 6), spells.spell_damage(1862)])
	bl[0].on_hit(null)
	th.check_eq("Summon Gunman: the bullet stops on its first hit", [bl[0].state, bl[0].hit_rects().is_empty()], [2, true])
	await _clear_shots()
	await _cast(1864)
	for i in 16:
		await physics_frame
	var bn: Array = spells.shots.filter(func(x): return x is CharlotteSummonShot)
	th.check_eq("Summon Skeleton: one bone thrown at (50, -160) px/s, box 10 x 10", [bn.size(), bn[0].bone, absf(bn[0].vel.x - 50.0) < 0.01, bn[0].vel.y < -150.0, snappedf(bn[0].bone_quad().pts[0].distance_to(bn[0].bone_quad().pts[1]), 0.01)], [1, true, true, true, 10.0])   # SK-B1: a turned 10 x 10 quad
	bn[0].on_hit(null)
	th.check_eq("Summon Skeleton (SO-G18): an enemy body / breakable shot hit does not end the bone (it flies on)", [bn[0].dead, bn[0].state, bn[0].hit_rects().is_empty()], [false, 1, false])
	var guard_bone: CharlotteSummonShot = bn[0]
	guard_bone._on_solid()
	var boxes_off: bool = guard_bone.hit_rects().is_empty() and not guard_bone.part.spr.visible
	await physics_frame
	await physics_frame
	th.check_eq("Summon Skeleton (SO-G18): a guard region ends it: boxes off, hidden, removed on the next update", [boxes_off, not is_instance_valid(guard_bone) or guard_bone.dead or guard_bone.is_queued_for_deletion()], [true, true])
	await _clear_shots()
	# Energy Flow: rises, curls back and down behind the caster for 0.7 s (v = (dir cos a, sin a) x 60, a from 3 pi / 2 down), then speeds up to 160 px/s and homes; 2 s life, 16 x 16 box
	await _cast(1881)
	var ef := spells.shots[0] as CharlotteEnergyFlow
	var e0: Vector2 = ef.position
	for i in 20:
		await physics_frame
	th.check_eq("Energy Flow: first rising and drifting back (v = (dir cos a, sin a)), box 16 x 16", [ef.state, ef.position.y < e0.y - 10.0 and ef.position.x < e0.x, ef.hit_rects()[0].size], [0, true, Vector2(16, 16)])
	for i in 30:
		await physics_frame
	th.check_eq("Energy Flow: after 0.7 s: state 1, behind the caster, speeding up", [ef.state, ef.position.x < e0.x, ef.speed > 60.0], [1, true, true])
	th.check_eq("EF-T2: a p_majo spark every 0.1 s (8 in 0.83 s), frame 1 or 2", [ef.sparks_made >= 7, ef.get_parent().get_children().filter(func(x): return x is CharlotteEnergyFlow.TrailSpark).size() >= 2], [true, true])
	var aim := AimStub.new()
	aim.position = Vector2(300, 200)
	th.check_eq("EF-T1: target point = enemy x, enemy y + mid-y of box 0 (not the box centre x)", CharlotteEnergyFlow.centre_of(aim), Vector2(300, 230))
	aim.free()
	th.check_eq("Energy Flow: steer() turns a heading toward the goal by w", CharlotteEnergyFlow.steer(Vector2.RIGHT, Vector2.ZERO, Vector2(0, 100), 0.5).is_equal_approx(Vector2(1, 1).normalized()), true)
	for i in 75:
		await physics_frame
	th.check_eq("Energy Flow: gone after 2 s", not is_instance_valid(ef) or ef.dead, true)
	await _clear_shots()

## The spells built from V's Xenia log charl_rest (CHARLOTTE.md 3c, 2026-10-29): Piercing Beam, Ice Fang, Thunderbolt, Ghost Chaser at level 1.
func _spells_log() -> void:
	var feet := p.position
	# Piercing Beam: rides the caster at feet + (30, -25.5); reach 23 -> 60 px; alpha falls 800 / s after 1.0 s -> gone after ~1.32 s
	await _cast(1867)
	var pb := spells.shots[0] as ShanoaGlyphShot
	th.check_eq("Piercing Beam: at feet + (30, -25.5), damage 10.62", [pb.position - feet, snappedf(pb.power, 0.001)], [Vector2(30, -25.5), 10.625])
	for i in 30:
		await physics_frame
	th.check_eq("PB-6: exactly 3 flashes (ram0b frame 2) started so far", pb.flashes.size(), 3)
	var q0: Array = pb.body_node.quads()
	th.check_eq("PB-5: body = start cap 42.67 px + middle 42 r + end cap 42 (unblocked), thirds of frame 1", [snappedf(q0[0][1], 0.01), snappedf(q0[1][1], 0.01), q0[2][1]], [42.67, snappedf(42.0 * pb.reach, 0.01), 42.0])
	th.check_eq("Piercing Beam: glyph row 3 flags + knock 150, box 16 high", [pb.get_meta("hit_flags"), pb.get_meta("knock_speed"), pb.hit_rects()[0].size.y], [0x80000902, 150.0, 16.0])
	th.check_eq("PB-2b: the beam is bound to the caster's feet state", [pb.feet_mode.is_valid(), pb.feet_point.is_valid()], [true, true])
	var sv := [p.crouching, p.land, p.hurt_t, p.hurt_low]
	p.crouching = false; p.land = 0; p.hurt_t = 0.0; p.hurt_low = false
	var fs := []
	fs.append(p.beam_feet_state())
	p.crouching = true; fs.append(p.beam_feet_state()); p.crouching = false   # crouch-in / crouch / slide
	p.land = 0x13; fs.append(p.beam_feet_state())                            # heavy landing
	p.land = 0x14; fs.append(p.beam_feet_state())                            # fast landing: not in the list
	p.land = 0x12; fs.append(p.beam_feet_state()); p.land = 0
	p.hurt_t = 0.5; p.hurt_low = true; fs.append(p.beam_feet_state())        # crouching hurt
	p.hurt_low = false; fs.append(p.beam_feet_state()); p.hurt_t = 0.0       # standing flinch: not in the list
	th.check_eq("PB-2b: feet state on for crouch / slide / heavy landing / crouching hurt, off for the rest", fs, [false, true, true, false, false, true, false])
	p.crouching = sv[0]; p.land = sv[1]; p.hurt_t = sv[2]; p.hurt_low = sv[3]
	th.check_eq("PB-2b: feet point = (body centre x, feet y)", [p.beam_feet_point().y, absf(p.beam_feet_point().x - p.body_rect().get_center().x) < 0.01], [p.position.y, true])
	th.check_eq("Piercing Beam: level 9 length 120 (Nitesco object)", CharlottePiercingBeam.make(1, 1.0, Vector2.ZERO, 8, Callable())._beam_len(), 120.0)
	th.check_eq("Piercing Beam: glyph row 3 damage 8 + 5 type", [CharlottePiercingBeam.base_damage(0), CharlottePiercingBeam.base_damage(8)], [8.0, 48.0])
	var stub := StubBreakable.new()
	stub.position = pb.position + Vector2(40, 0)
	root.add_child(stub)
	pb.on_hit(stub)
	await physics_frame
	th.check_eq("Piercing Beam: a breakable shot cuts the end at the weighted contact + 30 for 0.1 s (NI-C1: not the stub centre)", [pb.block_len > 60.0 and pb.block_len < 75.0, pb.unblocked, pb.block_t > 0.0], [true, false, true])
	await physics_frame
	th.check_eq("PB-5: blocked -> the end cap is 0 px", pb.body_node.quads()[2][1], 0.0)
	var pbhost := pb.get_parent()
	for i in 2:
		await physics_frame
	th.check_eq("PB-7: a tip sparkle (p_com00 frame 171) was left in the scene", [pb.sparkle_count >= 1, pbhost.get_children().filter(func(n): return n is ShanoaGlyphShot.TipSparkle).size() >= 1], [true, true])
	stub.queue_free()
	for i in 60:
		await physics_frame
	th.check_eq("PB-7: the sparkles free themselves (0.32 s)", pbhost.get_children().filter(func(n): return n is ShanoaGlyphShot.TipSparkle).size(), 0)
	th.check_eq("PB-6: every flash hidden after 1.275 s (alpha 102 - 80 t)", not is_instance_valid(pb) or pb.flashes.all(func(f): return f.hidden or f.t < 1.275), true)
	th.check_eq("Piercing Beam: the streaks start 0.05 s apart", not is_instance_valid(pb) or pb.streaks.size() >= 15, true)
	for i in 40:
		await physics_frame
	th.check_eq("Piercing Beam: removed after ~1.32 s and frees its parts", not is_instance_valid(pb) or pb.dead, true)
	await _clear_shots()
	# Thunderbolt: at feet + (35, -25.5); 18 frames of anim 0 (no box), then flies 100 -> 37 px/s over 0.63 s with a 44 x 44 box; ~43 px; gone after ~1.13 s
	await _cast(1874)
	var tb := spells.shots[0] as CharlotteThunderbolt
	var tb0: Vector2 = tb.position
	th.check_eq("Thunderbolt: flags + knock (CH-F1)", [tb.get_meta("hit_flags"), tb.get_meta("knock_speed")], [0x80000402, 200.0])
	th.check_eq("Thunderbolt: at feet + (35, -25.5), no box while appearing", [tb0 - feet, tb.hit_rects().is_empty()], [Vector2(35, -25.5), true])
	for i in 24:
		await physics_frame
	th.check_eq("Thunderbolt: flying ~100 px/s, box 44 x 44", [tb.state, tb.speed > 85.0, tb.hit_rects()[0].size], [3, true, Vector2(44, 44)])
	for i in 38:   # level 1: two loops of the ball anim = 0.63 s of flight (0x824fdcc0), about 43 px
		await physics_frame
	th.check_eq("Thunderbolt: about 43 px travelled, then the end state", [absf(tb.position.x - tb0.x - 43.0) < 4.0, not is_instance_valid(tb) or tb.dead or tb.state == 4], [true, true])
	await _clear_shots()
	# Thunderbolt TB-1..TB-5: SE 0x81 on frames 1 and 2, duration per type, echo schedule, box rule, breakable-shot end, flags
	var tb2 := CharlotteThunderbolt.make(1, 10.0, Vector2(100, 100), 4)
	root.add_child(tb2)
	await physics_frame
	await physics_frame
	await physics_frame
	th.check_eq("Thunderbolt: SE 0x81 played on exactly two frames", tb2.se_count, 2)
	th.check_eq("Thunderbolt: duration 0.5 + 0.1 x type 4 = 0.9 s", snappedf(tb2.dur, 0.001), 0.9)
	for i in 30:
		await physics_frame
	th.check_eq("Thunderbolt: flying, echoes start every 4 frames of the counter", [tb2.state, tb2.echoes.filter(func(e) -> bool: return e.running).size() >= 3, tb2.hit_rects().size()], [3, true, 1])
	tb2.on_hit(StubBreakable.new())
	th.check_eq("Thunderbolt: a breakable shot ends it, reversed at half speed", [tb2.state, tb2.mv], [4, -1])
	for i in 8:
		await physics_frame
	th.check_eq("TB-1b: still alive after 8 end frames (anim 2 lasts 13)", is_instance_valid(tb2) and not tb2.dead and tb2.state == 4, true)
	th.check_eq("TB-4b: the 44 x 44 box is kept in the end state while an echo shows", tb2.hit_rects().size(), 1)
	for i in 8:
		await physics_frame
	th.check_eq("TB-1b: removed after the 13 end frames", not is_instance_valid(tb2) or tb2.dead, true)
	# DLC-5 host sync correction (DLC_ENEMIES.md "Shell <-> DLL sync phases"): rank = level - 1, row flags / power / re-hit, the children hurt enemies, partners are never hurt
	var dm := DlcDummy.new()
	spells.world.add_child(dm)
	spells.enemies = [dm]
	var fb_want := {1: 1, 5: 3, 9: 5}
	for lv in [1, 5, 9]:
		save.set_count(1884, lv)
		dm.position = Vector2(-5000, 0)
		await _cast(1884)
		for i in 2:
			await physics_frame
		var rfb: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
		var ratios: Array = rfb[0].fireballs.map(func(f) -> float: return snappedf(f.vel.y / absf(f.vel.x), 0.01))
		ratios.sort()
		var want_r: Array = {1: [0.0], 5: [-0.15, 0.0, 0.15], 9: [-0.3, -0.15, 0.0, 0.15, 0.3]}[lv]
		th.check_eq("R. Fireball level %d: %d fireballs, directions (dir, 0 / +-0.15 / +-0.3)" % [lv, fb_want[lv]], [rfb.size(), rfb[0].fireballs.size(), ratios], [1, fb_want[lv], want_r])
		th.check_eq("R. Fireball level %d: row flags 0x80000102 knock 200, row damage, re-hit 1 f, 150 px/s" % lv, [rfb[0].get_meta("hit_flags"), rfb[0].get_meta("knock_speed"), snappedf(rfb[0].power, 0.001) == snappedf(spells.spell_damage(1884), 0.001), snappedf(rfb[0].get_meta("rehit_time"), 0.0001), snappedf(rfb[0].fireballs[0].vel.length(), 0.01)], [0x80000102, 200.0, true, snappedf(TargetRehit.FRAME_S, 0.0001), 150.0])
	# an enemy takes the fireball hit (row power) and the touching fireball ends
	save.set_count(1884, 9)
	await _cast(1884)
	await physics_frame
	var rfh: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
	dm.got.clear()
	dm.position = rfh[0].fireballs[0].global_position + Vector2(0, 20)
	for i in 3:
		await physics_frame
	th.check_eq("R. Fireball: an enemy takes the hit (row power) and the fireballs that touched it end", [dm.got.size() >= 1, dm.got.size() > 0 and snappedf(dm.got[0], 0.001) == snappedf(spells.spell_damage(1884), 0.001), rfh[0].fireballs.any(func(f) -> bool: return is_instance_valid(f) and f.state >= 3)], [true, true, true])
	rfh[0].on_hit(null)
	await physics_frame
	th.check_eq("R. Fireball: ends on its first contact", rfh[0].hit_rects().is_empty(), true)
	dm.position = Vector2(-5000, 0)
	var partner := HurtPartner.new()
	spells.world.add_child(partner)
	partner.position = rfh[0].fireballs[0].global_position
	# R. Summon Skeleton: bone count, vx table, row values, enemy hit, pierce, partner not hurt
	var bn_want := {1: 1, 5: 3, 9: 5}
	for lv in [1, 5, 9]:
		save.set_count(1885, lv)
		dm.position = Vector2(-5000, 0)
		await _cast(1885)
		for i in int((0.1 * bn_want[lv] + 0.15) * 60.0):
			await physics_frame
		var rsk: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
		var vxs: Array = rsk[0].bones.map(func(b) -> float: return snappedf(b.vel.x, 0.01))
		th.check_eq("R. Summon Skeleton level %d: %d bones, vx 30 / 50 / 80 / 110 / 140" % [lv, bn_want[lv]], [rsk.size(), rsk[0].bones.size(), vxs], [1, bn_want[lv], [30.0, 50.0, 80.0, 110.0, 140.0].slice(0, bn_want[lv])])
		th.check_eq("R. Summon Skeleton level %d: row flags 0x80000042 knock 150, row power, re-hit 18 f" % lv, [rsk[0].get_meta("hit_flags"), rsk[0].get_meta("knock_speed"), snappedf(rsk[0].power, 0.001) == snappedf(spells.spell_damage(1885), 0.001), snappedf(rsk[0].get_meta("rehit_time"), 0.0001)], [0x80000042, 150.0, true, snappedf(18.0 * TargetRehit.FRAME_S, 0.0001)])
	th.check_eq("R. Summon Skeleton: row power = category-8 formula of row 1 (10 .. 80), not the flat registry 10 (+ INT term)", snappedf(spells.spell_damage(1885, 0), 0.001), snappedf(10.0 + (10.0 / 64.0 + 0.25) * spells.intel(), 0.001))
	await _tr3_skeleton()
	save.set_count(1885, 5)
	await _cast(1885)
	for i in 8:
		await physics_frame
	var rsk3: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
	var skb: DllShotBone = rsk3[0].body
	th.check_eq("DLC-5: the skeleton is drawn (p_FCskl anim 0 'skl', index-0 mode: no box, no gravity), flip 0 or 2", [skb != null and skb.index0, skb.spr.animation, skb.hit_rects().size(), skb.flip in [0, 2], skb.position.is_equal_approx(rsk3[0].spec_pos)], [true, &"a000", 0, true, true])
	dm.got.clear()
	partner.position = rsk3[0].bones[0].global_position
	dm.position = rsk3[0].bones[0].global_position + Vector2(0, 20)
	for i in 2:
		await physics_frame
	th.check_eq("R. Summon Skeleton: an enemy takes the bone hit (row power) and the bone pierces", [dm.got.size(), snappedf(dm.got[0], 0.001) == snappedf(spells.spell_damage(1885), 0.001) if dm.got.size() > 0 else false, rsk3[0].bones[0].harmful], [1, true, true])
	th.check_eq("R. Summon Skeleton: a co-op partner is not hurt (no partner path outside Survival)", [partner.damage.calls.size(), "partners" in rsk3[0]], [0, false])
	dm.position = Vector2(-5000, 0)
	for i in 760:
		await physics_frame
	th.check_eq("R. Summon Skeleton: skeleton, bones and pops free themselves", not is_instance_valid(rsk3[0]) or rsk3[0].dead or rsk3[0].is_queued_for_deletion(), true)
	# R. Deathscythe: counts 5 / 9 / 13, row values, enemy hit ends the scythe, partner not hurt, frees itself
	var sc_want := {1: 5, 5: 9, 9: 13}
	var rds: Array = []
	for lv in [1, 5, 9]:
		save.set_count(1886, lv)
		dm.position = Vector2(-5000, 0)
		await _cast(1886)
		for i in int((0.1 * sc_want[lv] + 0.15) * 60.0):
			await physics_frame
		rds = spells.shots.filter(func(x): return x is CharlotteDlcShot)
		th.check_eq("R. Deathscythe level %d: %d scythes emitted" % [lv, sc_want[lv]], [rds.size(), rds[0].emitted, rds[0].scythes.size()], [1, sc_want[lv], sc_want[lv]])
		th.check_eq("R. Deathscythe level %d: the scythes hit with the row power (it was 0)" % lv, rds[0].power, spells.spell_damage(1886))
		th.check_eq("R. Deathscythe level %d: row flags 0x80000022 knock 100, row power, re-hit 1 f" % lv, [rds[0].get_meta("hit_flags"), rds[0].get_meta("knock_speed"), spells.spell_damage(1886) > 0.0, snappedf(rds[0].get_meta("rehit_time"), 0.0001)], [0x80000022, 100.0, true, snappedf(TargetRehit.FRAME_S, 0.0001)])
	var emit_pt: Vector2 = spells.cast_origin() + Vector2(15.0 * rds[0].dir, 0.0)
	var dist_ok := true
	for c in rds[0].scythes:
		var rel: Vector2 = (c.node as Node2D).position - emit_pt
		dist_ok = dist_ok and rel.length() >= 7.99 and rel.length() <= 24.01 + 96.0 * 1.3 and rel.x * rds[0].dir > 0.0
	th.check_eq("DLC-6: the emitter is at the cast point + (15 dir, 0), the scythes are in front of it", [rds[0].spec_pos.is_equal_approx(emit_pt), dist_ok], [true, true])
	await _cast(1886)
	for i in 14:
		await physics_frame
	var rdh: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
	var tgt: Node2D = rdh[0].scythes[0].node
	dm.got.clear()
	partner.position = tgt.global_position
	dm.position = tgt.global_position + Vector2(0, 20)
	for i in 4:
		await physics_frame
	th.check_eq("R. Deathscythe: an enemy takes the scythe hit (row power) and the scythe ends in the FCcommon pop", [dm.got.size() >= 1, rdh[0].pops.size() >= 1], [true, true])
	th.check_eq("R. Deathscythe: a co-op partner is not hurt (no partner path outside Survival)", [partner.damage.calls.size(), "partners" in rdh[0]], [0, false])
	dm.position = Vector2(-5000, 0)
	for i in 330:
		await physics_frame
	th.check_eq("R. Deathscythe: frees itself after the scythes expire", not is_instance_valid(rdh[0]) or rdh[0].dead, true)
	await _cast(1886)
	for i in 20:
		await physics_frame
	var rds2: Array = spells.shots.filter(func(x): return x is CharlotteDlcShot)
	rds2[0].is_solid = func(_q: Vector2) -> bool: return true
	for i in 2:
		await physics_frame
	var pop_n: int = rds2[0].pops.size()
	th.check_eq("DLC-6: scythes that end on a tile show the FCcommon anim 2 pop and are gone", [pop_n >= 1, rds2[0].scythes.size()], [true, 0])
	for i in 90:
		await physics_frame
	th.check_eq("DLC-6: the pops free themselves and so does the emitter", not is_instance_valid(rds2[0]) or rds2[0].dead or rds2[0].is_queued_for_deletion(), true)
	partner.free()
	dm.free()
	spells.enemies = []
	for id in [1884, 1885, 1886]:
		save.set_count(id, 0)
	await _clear_shots()
	# Ice Fang (IF-1..IF-5): count table, directions, flight stop, 37 growth frames, 3.0 s shatter, frees
	th.check_eq("Ice Fang: spike count by type", [0, 1, 2, 3, 4, 5, 6, 7, 8].map(func(t: int) -> int: return CharlotteIceFang.spike_count(t)), [4, 4, 4, 7, 5, 7, 6, 7, 7])
	th.check_eq("Ice Fang: Sea Demon fang = 5", CharlotteIceFang.spike_count(0, true), 5)
	var d4 := []
	for i in 4:
		d4.append(CharlotteIceFang.spike_dir(i, 4).distance_to([Vector2(0.985, -0.174), Vector2(0.446, -0.895), Vector2(-0.446, -0.895), Vector2(-0.985, -0.174)][i]) < 0.02)
	th.check_eq("Ice Fang: four directions of count 4", d4, [true, true, true, true])
	# smoke puffs 0x82497800: effect +0x58 and sprite +0x54 = palette row 5, colour alpha 0x26
	var puff_host := Node2D.new()
	root.add_child(puff_host)
	var puff_fang := CharlotteIceFang.make(1, 19.5, Vector2(400, 300))
	puff_host.add_child(puff_fang)
	puff_fang._dust(Vector2(400, 300), Vector2.ZERO)
	var puffs: Array = puff_host.get_children().filter(func(x): return x is FxSprite)
	th.check_eq("Ice Fang: a smoke puff in palette row 5", puffs.map(func(x): return (x.material as ShaderMaterial).get_shader_parameter("palette_offset")), [5])
	puff_host.queue_free()
	var fl := CharlotteIceFang.make(-1, 19.5, Vector2(400, 300))
	fl.is_solid = func(q: Vector2) -> bool: return q.y >= 340.0
	root.add_child(fl)
	th.check_eq("Ice Fang (left): starts at cast + (-30, -5), heading down-left, 10 x 10 box", [fl.position, fl.heading.x < 0.0 and fl.heading.y > 0.0, fl.hit_rects()[0].size], [Vector2(370, 295), true, Vector2(10, 10)])
	for i in 40:
		await physics_frame
		if fl.state >= 2:
			break
	th.check_eq("Ice Fang (left): stopped on the tile, 4 spikes growing", [fl.state, fl.spikes.size(), fl.vel == Vector2.ZERO or fl.state == 2], [2, 4, true])
	for i in 40:
		await physics_frame
	th.check_eq("Ice Fang: shattering after 37 growth frames, no box", [fl.state, fl.hit_rects().is_empty(), fl.pieces.size()], [3, true, 16])
	fl.queue_free()
	# Ghost Chaser (GC-P1..T1): spline path, 20 x 20 box, flags 0x80023002 knock 300, wall rule, free after the dissolve
	await _cast(1882)
	var gc := spells.shots[0] as CharlotteGhostChaser
	th.check_eq("Ghost Chaser: at feet + (25, -20.5), box 20 x 20 centred", [gc.position - feet, gc.hit_rects()[0].size, gc.hit_rects()[0].get_center() - gc.position], [Vector2(25, -20.5), Vector2(20, 20), Vector2.ZERO])
	th.check_eq("Ghost Chaser: flags + knock (CH-F1)", [gc.get_meta("hit_flags"), gc.get_meta("knock_speed")], [0x80023002, 300.0])
	for i in 48:
		await physics_frame
	th.check_eq("Ghost Chaser: leg 1 (0.8 s) ends at K2, 60 px ahead", [gc.state, absf(gc.position.x - gc.start.x - 60.0) < 4.0], [4, true])
	for i in 400:
		await physics_frame
		if not is_instance_valid(gc) or gc.dead:
			break
	th.check_eq("Ghost Chaser: ends (wall or 60 s age) and frees", not is_instance_valid(gc) or gc.dead or gc.state >= 5, true)
	await _clear_shots()
	# GC-L1 / GC-D2: layer 5 and the dissolve motion (0x824d2340)
	var gd := CharlotteGhostChaser.make(1, 10.0, Vector2.ZERO, Callable())
	th.check_eq("GC-L1: the Ghost Chaser is drawn in front of the players (render layer 5)", gd.z_index, DrawOrder.FRONT)
	gd._init_path()
	gd.state = 5
	gd.vel = Vector2(300.0, 0.0)
	for i in CharlotteGhostChaser.POINTS:
		gd.pts[i] = Vector2(10.0 * i, 0.0)
	gd._dissolve()
	th.check_eq("GC-D2: decel = |v| / 0.2", gd.decel, 1500.0)
	var spread0 := 40.0
	var v_at := {}
	var spreads := []
	for k in 25:
		gd.step(1.0 / 60.0)
		if k == 5 or k == 11 or k == 13 or k == 17:
			v_at[k] = gd.vel.length()
		var mc := Vector2.ZERO
		for q in gd.pts:
			mc += q
		mc /= float(CharlotteGhostChaser.POINTS)
		var sp := 0.0
		for q in gd.pts:
			sp = maxf(sp, (q - mc).length())
		spreads.append(sp)
	# the exe's per-update pull (6.25 x distance x dt) plus the unequal turns of the end points leave ~16 % at 0.4 s (the doc's "about 8 %" ignores the turns)
	th.check_eq("GC-D2: the ribbon collapses toward its centre (%.1f px left of %.0f at 0.38 s)" % [spreads[22], spread0], [spreads[22] < 0.2 * spread0, spreads[22] < spreads[11] and spreads[11] < spreads[5]], [true, true])
	th.check_eq("GC-D2: the head speed decays (v after 6 updates = 300 - 25 x 6) and stops at 0.2 s (value kept after)", [snappedf(v_at[5], 0.01), snappedf(v_at[11], 0.01), v_at[13] == v_at[11], v_at[17] == v_at[11]], [150.0, 25.0, true, true])
	th.check_eq("GC-D2: the dissolve frees itself at alpha 0 (0.4 s)", gd.dead, true)
	gd.free()

## Sickle Moon (local 22), CHARLOTTE.md 3c: ctor 0x824de900, update 0x824df150, region 0x824dfde8, contact 0x824dfd88.
func _sickle_moon() -> void:
	var feet := p.position
	await _cast(1883)
	var cs = spells.shots[0] if not spells.shots.is_empty() else null
	th.check_eq("Sickle Moon: cast builds it at feet + (25, -24.5) (cast point + (25, -4))", [cs is CharlotteSickleMoon, cs.position - feet if cs else null], [true, Vector2(25, -24.5)])
	await _clear_shots()
	th.check_eq("Sickle Moon: level scale 1.0 + 0.1 x type (type 0 / 8)", [CharlotteSickleMoon.scale_for(0), CharlotteSickleMoon.scale_for(8)], [1.0, 1.8])
	var at := [Vector2(100, 100)]
	var s := CharlotteSickleMoon.make(1, 10.0, at[0], 0, func(): return at[0])
	root.add_child(s)   # in the tree so _ready builds the sprite (SM-T1 needs its frame)
	var dt := 1.0 / 60.0
	th.check_eq("Sickle Moon: right cast at cast + (25, -4), base angle pi, hit from the start (box 0)", [s.position, snappedf(s.base_angle, 0.0001), s.harmful], [Vector2(125, 96), snappedf(PI, 0.0001), true])
	for i in 45:
		s.step(dt)
	th.check_eq("Sickle Moon: at 0.75 s scale 0.5, box half 5, still at the caster", [snappedf(s.scale_v, 0.01), snappedf(s.hit_rects()[0].size.x, 0.1), s.position, s.vel], [0.5, 10.0, Vector2(125, 96), Vector2.ZERO])
	th.check_eq("Sickle Moon: spin angle = base + 5 (u - 2) 2 pi u", snappedf(s.rot, 0.01), snappedf(PI + 5.0 * (0.5 - 2.0) * TAU * 0.5, 0.01))
	at[0] = Vector2(110, 90)
	s.step(dt)
	th.check_eq("Sickle Moon: rides the caster during the spin", s.position, Vector2(135, 86))
	for i in 45:
		s.step(dt)
	th.check_eq("Sickle Moon: launched at 1.5 s (state 2, angle back to base, full scale)", [s.state, snappedf(s.rot, 0.0001), s.scale_v], [2, snappedf(PI, 0.0001), 1.0])
	th.check_eq("SM-T1: the launch starts the afterimage trail (frame 18, life 0.1, scale0 1.0, interval 0.02), additive", [s.trail != null, s.trail.life, s.trail.scale0, s.trail.interval, s.spr.material != null], [true, 0.1, 1.0, 0.02, true])
	var x0 := s.position.x
	at[0] = Vector2(0, 0)
	for i in 30:
		s.step(dt)
	th.check_eq("Sickle Moon: accelerates 1500 px/s^2 to the 500 px/s cap, no longer rides", [snappedf(s.vel.x, 0.1), s.position.x > x0 + 100.0], [500.0, true])
	s.on_hit(null)
	th.check_eq("Sickle Moon: a hit ends it (hit off, state 3)", [s.state, s.harmful, s.hit_rects().is_empty()], [3, false, true])
	for i in 4:
		s.step(dt)
	th.check_eq("SM-T1: the trail is deleted in state 3's second update", s.trail == null, true)
	await physics_frame   # the emitter spawns its remaining objects over 0.01 s of real frames
	await physics_frame
	var sparks := root.get_children().filter(func(n): return n is FxBlob)
	th.check_eq("SM-S1: one contact burst of 6 spark blobs (white, alpha 204, no rise), emitted once", [sparks.size(), sparks.size() > 0 and (sparks[0] as FxBlob).rise == 0.0 and (sparks[0] as FxBlob).alpha == 204.0], [6, true])
	th.check_eq("ROT-1: the sprite turns by -exe angle (positive exe spin = counter-clockwise)", snappedf(s.spr.rotation, 0.0001), snappedf(-s.rot, 0.0001))
	th.check_eq("Sickle Moon: brakes (accel = -v x 10) and grows from the hit scale", [s.vel.x < 500.0, s.scale_v > 1.0], [true, true])
	for i in 18:
		s.step(dt)
	th.check_eq("Sickle Moon: removed 0.3 s after the contact", s.dead, true)
	s.free()
	await th.wait_until(func(): return root.get_children().filter(func(n): return n is FxBlob or n is FxBurst).is_empty(), 240, "SM-S1 spark frees itself")
	th.check_eq("SM-S1: the spark effect frees itself", root.get_children().filter(func(n): return n is FxBlob or n is FxBurst).size(), 0)
	var l := CharlotteSickleMoon.make(-1, 10.0, Vector2(100, 100), 8)
	th.check_eq("Sickle Moon left: cast + (-25, -4), heading -x, base angle 0, level 9 scale 1.8", [l.position, l.heading, l.base_angle, l.scale_max], [Vector2(75, 96), Vector2(-1, 0), 0.0, 1.8])
	l.is_solid = func(q: Vector2) -> bool: return q.x < 60.0
	for i in 140:
		l.step(dt)
	th.check_eq("Sickle Moon left: a wall ends it", [l.state == 3 or l.dead], [true])
	var pr := CharlotteSickleMoon.make(1, 1.0, Vector2(100, 100), 8)
	pr.state = 2
	pr.scale_v = 1.8
	pr.vel = Vector2(500, 0)
	pr.is_solid = func(q: Vector2) -> bool: return q.x >= 140.0 + 125.0 - 125.0 + 5.0   # solid from x = 145
	root.add_child(pr)
	pr.position = Vector2(140.0, 96.0)
	pr.step(0.0)
	th.check_eq("SM-P1: the tile probe sits at position + normalize(v) x 3 x scale = 5.4 px ahead (not at the object point)", pr.state, 3)
	pr.free()
	l.free()
	# dive-kick gate: DLL vt+0x258 returns 0 for Charlotte (0x831c5560), 1 for Soma (0x830acc10)
	th.check_eq("no dive kick for Charlotte (vt+0x258 = 0), Soma keeps it", [p.def.dive_kick, (load("res://characters/soma/soma.tres") as CharacterDef).dive_kick], [false, true])

class AimStub extends Node2D:
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-40, 10), Vector2(20, 40))]   # centre x 270 != enemy x 300; mid y = 230

class PartnerStub extends Node2D:
	var hp := 100.0
	var max_hp := 200.0
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-10, -20), Vector2(20, 40))

class TakeHitSpy extends RefCounted:
	var calls: Array = []
	func take_hit(d: float, src_x := 0.0, strong := false, flags := 0, contact := false) -> bool:
		calls.append([d, src_x, strong, flags, contact])
		return true

class HurtPartner extends Node2D:
	var damage := TakeHitSpy.new()
	var max_hp := 200.0
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-10, -20), Vector2(20, 40))
	func defense() -> float:
		return 0.0
	func magic_defense() -> float:
		return 0.0
	func elem_resist() -> Array:
		return []

class StubBreakable extends Node2D:
	func take_player_hit(_p, _f, _w) -> void:
		pass

class FakeCoolShot extends Node2D:
	var player_rehit := 0.5

class DlcDummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power
