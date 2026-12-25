# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/equip_effects_test.gd
# Armour effects in Soma's damage path and regen (roadmap M1/73, docs/EQUIPMENT_EFFECTS.md 3-4): DEF from armour and weapon (0x8245aa88),
# HP regen (t 9 / t 7), Impervious Mail block, Ancient Armor, Berserker Mail, Fury Plate, Spiked / Combo Boots kick factor, accessory slots.
extends SceneTree
var th := TestHarness.new(self)

static func _named(kind: int, n: String) -> int:
	var t := ItemCatalog.table(kind)
	for i in t.size():
		if str(t[i].get("name", "")) == n:
			return (551 if kind == 4 else 51) + i
	return 0

func _fold(names: Array) -> Dictionary:
	var defs := []
	for n in names:
		defs.append(ItemDef.of(_named(4, n)))
	return EquipStats.fold(defs)

func _mk(names := []) -> Player:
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
	p.tree_exiting.connect(p.damage.free)   # this off-tree fixture advances damage timers explicitly
	p.apply_equip(_fold(names))
	p.hp = 300.0
	return p

func _init() -> void:
	# --- DEF: guard o3c of every worn piece + weapon o20 (x2 for a two-hander) + 0.5 x CON (+ bonus) ---
	var f := _fold(["Heavy Armor", "Healing Mail"])
	th.check("fold def = sum of o3c (33 + 12)", f["def"] == 45, str(f["def"]))
	var p := _mk(["Heavy Armor"])
	await physics_frame
	th.check("DEF = 33 + 0.5 x 5 + CON bonus 5/2", absf(p.defense() - (33.0 + 0.5 * (5.0 + 5.0))) < 0.001, str(p.defense()))
	th.check("M = MND + armour MND bonus", absf(p.magic_defense() - (5.0 + float(_fold(["Heavy Armor"])["bonus"]["MND"]))) < 0.001, str(p.magic_defense()))
	p.apply_equip({})
	th.check("nothing worn: DEF = 0.5 x CON = 2.5", absf(p.defense() - 2.5) < 0.001, str(p.defense()))
	var sword := ItemDef.of(_named(3, "Axe"))
	var wd := int(sword.row.get("o20", 0)) * (2 if int(sword.row.get("o0a", 0)) & 0x2000 else 1)
	th.check("weapon DEF counted per hand", EquipStats.fold([sword])["def"] == wd, str(wd))
	var shield := 0
	var wt := ItemCatalog.table(3)
	for i in wt.size():
		if int(wt[i].get("o20", 0)) > 0 and not int(wt[i].get("o0a", 0)) & 0x2000:
			shield = 51 + i
			break
	if shield != 0:
		var sd := ItemDef.of(shield)
		th.check("one-handed weapon with DEF counts once", EquipStats.fold([sd])["def"] == int(sd.row["o20"]), str(sd.row["o20"]))
	# damage through DEF: ATK 40 vs DEF
	var d_plain := CvDamage.enemy_hits_player(40.0, 0x40000009, 2.5, 5.0, 300.0, [])
	var d_heavy := CvDamage.enemy_hits_player(40.0, 0x40000009, 33.0 + 5.0, 5.0, 300.0, [])
	th.check("armour DEF lowers the hit", d_heavy < d_plain, "%s < %s" % [d_heavy, d_plain])
	p.queue_free()

	# --- HP regen: t 9 (Healing Mail 1) = 1/3 HP/s while walking only ---
	p = _mk(["Healing Mail"])
	await physics_frame
	th.check("Healing Mail: hp_regen_walk 1", p.hp_regen_walk == 1.0)
	p.hp = 100.0
	p.moving = false
	p._regen_hp(3.0)
	th.check("standing: no HP regen", absf(p.hp - 100.0) < 0.0001, str(p.hp))
	p.moving = true
	p._regen_hp(3.0)
	th.check("walking: +1 HP in 3 s", absf(p.hp - 101.0) < 0.0001, str(p.hp))
	p.hp = 299.9
	p._regen_hp(3.0)
	th.check("clamped to max HP", p.hp == p.max_hp, str(p.hp))
	p.apply_equip({"stat": {7: 5}})
	p.moving = false
	p.hp = 100.0
	p._regen_hp(1.0)
	th.check("t 7 x0.2: 5 -> 1 HP/s standing", absf(p.hp - 101.0) < 0.0001, str(p.hp))
	p.dead = true
	p.hp = 50.0
	p._regen_hp(10.0)
	th.check("no regen while dead", p.hp == 50.0)
	p.queue_free()

	# --- Impervious Mail: roll % 10000 < 10 x (LCK + 80) ---
	p = _mk(["Impervious Mail"])
	await physics_frame
	var pd: PlayerDamage = p.damage
	th.check("block threshold = (5 + 80) x 10", p.block_threshold() == 850, str(p.block_threshold()))
	var nblock := [0]
	pd.blocked.connect(func(): nblock[0] += 1)
	pd.roll_override = 849
	th.check("roll 849: blocked, take_hit false", not pd.take_hit(100.0, 400.0))
	th.check("blocked: no damage, no invincibility", p.hp == 300.0 and not pd.invincible() and nblock[0] == 1)
	pd.roll_override = 850
	th.check("roll 850: hit goes through", pd.take_hit(100.0, 400.0) and p.hp < 300.0, str(p.hp))
	p.hp = 300.0
	pd.hit_count = 0; pd.post_inv = 0.0; pd.rehit_list.clear(); p.hurt_t = 0.0; p.knock = false
	pd.roll_override = 0
	th.check("percent damage (0x10000) cannot be blocked", pd.take_hit(30.0, 400.0, false, 0x10000) and p.hp < 300.0)
	p.queue_free()
	p = _mk([])
	await physics_frame
	p.damage.roll_override = 0
	th.check("no Impervious Mail: never blocked", p.block_threshold() == 0 and p.damage.take_hit(10.0, 400.0))
	p.queue_free()

	# --- Ancient Armor: every hit = max HP x 20% = 60, whatever the damage ---
	p = _mk(["Ancient Armor"])
	await physics_frame
	p.damage.take_hit(5.0, 400.0)
	th.check("Ancient Armor: hit of 5 deals 60", absf(p.hp - 240.0) < 0.001, str(p.hp))
	p.queue_free()

	# --- Berserker Mail: damage taken x1.5; its CON bonus -20 lowers DEF ---
	p = _mk(["Berserker Mail"])
	await physics_frame
	p.damage.take_hit(100.0, 400.0)
	th.check("Berserker Mail: 100 -> 150", absf(p.hp - 150.0) < 0.001, str(p.hp))
	th.check("Berserker Mail: dealt x1.5", absf(p.damage_dealt_mult() - 1.5) < 0.0001)
	th.check("Berserker CON -20 in DEF", absf(p.defense() - 0.5 * (5.0 - 20.0)) < 0.001, str(p.defense()))
	p.queue_free()
	# HP -= (int)damage after Berserker (0x8244bf10): 10.7 x 1.5 = 16.05 -> 16
	p = _mk(["Berserker Mail"])
	await physics_frame
	p.damage.take_hit(10.7, 400.0)
	th.check("damage truncated to int: 10.7 x 1.5 -> 16", p.hp == 284.0, str(p.hp))
	p.queue_free()
	# Feather Gear x0.8 then minimum 1 inside 0x82452198, before Berserker: 1 -> 0.8 -> 1 -> 1.5 -> 1
	p = _mk(["Feather Gear", "Berserker Mail"])
	await physics_frame
	p.damage.take_hit(1.0, 400.0)
	th.check("Feather min 1 before Berserker: 1 HP", p.hp == 299.0, str(p.hp))
	p.queue_free()
	# Feather Gear does not scale percent damage (0x82452198 percent branch)
	p = _mk(["Feather Gear"])
	await physics_frame
	th.check("Feather Gear worn (t 0x1b)", p.equip_stat.get(0x1b, 0) < 0, str(p.equip_stat))
	p.damage.take_hit(30.0, 400.0, false, 0x10000)
	th.check("Feather Gear: percent hit not x0.8", p.hp == 270.0, str(p.hp))
	p.hp = 300.0
	p.damage.hit_count = 0; p.damage.post_inv = 0.0; p.damage.rehit_list.clear(); p.hurt_t = 0.0; p.knock = false
	p.damage.take_hit(30.0, 400.0)
	th.check("Feather Gear: normal hit x0.8 = 24", p.hp == 276.0, str(p.hp))
	p.queue_free()

	# --- Fury Plate: 10 s DEF x1.5 after a hit ---
	p = _mk(["Fury Plate"])
	await physics_frame
	var base_def: float = 8.0 + 2.5
	th.check("Fury Plate before a hit: plain DEF", absf(p.defense() - base_def) < 0.001, str(p.defense()))
	p.damage.take_hit(10.0, 400.0)
	th.check("Fury Plate after a hit: DEF x1.5", absf(p.defense() - base_def * 1.5) < 0.001, str(p.defense()))
	p.damage.fury_t = 0.02
	p.damage._physics_process(0.1)
	th.check("Fury timer runs out", absf(p.defense() - base_def) < 0.001, str(p.defense()))
	p.queue_free()

	# --- Dragon Helm: enemy DEF x0.8 (attacker side) ---
	p = _mk(["Dragon Helm"])
	await physics_frame
	th.check("Dragon Helm: enemy DEF x0.8", absf(p.enemy_def_mult() - 0.8) < 0.0001)
	p.queue_free()

	# --- Spiked / Combo Boots: kick factor 1 + 0.01 x (50 + 10 x kick hits), reset on the ground ---
	p = _mk(["Spiked Boots"])
	await physics_frame
	th.check("Spiked Boots: x1.5", absf(p.kick_equip_mult() - 1.5) < 0.0001)
	p.apply_equip(_fold(["Spiked Boots", "Combo Boots"]))
	p.air = Player.Air.KICK
	p.kick_hit(); p.kick_hit(); p.kick_hit()
	th.check("3 kick hits: 1 + 0.01 x (50 + 30)", absf(p.kick_equip_mult() - 1.8) < 0.0001, str(p.kick_equip_mult()))
	p.air = Player.Air.FALL
	p.on_ground = true
	await physics_frame
	th.check("kick counter resets on the ground", p.kick_hits == 0 and absf(p.kick_equip_mult() - 1.5) < 0.0001)
	p.queue_free()

	# --- accessory slots: two rings count, a third replaces the first (menu model; EQUIP_RULES section 3 class 6 -> slots 6, 7) ---
	var m := DebugInventoryModel.for_soma()
	for n in ["Sage Ring", "Chaos Ring", "Gold Ring"]:
		m.add(_named(4, n))
		m.equip(_named(4, n))
	var worn := EquipStats.fold(m.equipped_defs())
	th.check("two accessory slots: Chaos + Gold worn, Sage replaced", worn["stat"].get(6, 0) == 2 and worn["stat"].get(0x0b, 0) == 1, str(worn["stat"]))

	th.finish()
