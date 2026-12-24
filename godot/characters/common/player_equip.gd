class_name PlayerEquip extends RefCounted
## Player equipment stats (EquipStats.fold of the worn armour; EQUIPMENT_EFFECTS.md 3-4, COMBAT.md "Player stats"), moved out of player.gd (M10 P4).
## The stat fields (equip_stat, *_regen_*, *_bonus, ...) stay on Player; Player keeps a forwarder for every function here.

var own: Player

func _init(o: Player) -> void:
	own = o

# --- Equipment stats (EquipStats.fold of the worn armour; EQUIPMENT_EFFECTS.md 3-4, COMBAT.md "Player stats") ---
# Sets the stat block the walk / dash / slide / damage / regen code reads. Called with the fold of the equipped rows.
func apply_equip(fold: Dictionary) -> void:
	own._last_fold = fold
	own.equip_stat = fold.get("stat", {})
	if own.ailments != null:
		var rb: Array = (fold.get("ailment_resist", [0, 0, 0]) as Array).duplicate()   # armour resist columns (vt+0x2fc..0x304)
		rb[PlayerAilments.POISON] = int(rb[PlayerAilments.POISON]) + int(own.enchant_stat.get(SomaSouls.OFF_POISON_RESIST, 0))   # Zombie (S+0x54) / Ectoplasm (S+0x50), SO-P2
		rb[PlayerAilments.CURSE] = int(rb[PlayerAilments.CURSE]) + int(own.enchant_stat.get(SomaSouls.OFF_CURSE_RESIST, 0))
		own.ailments.resist_bonus = rb
	own.mp_regen_equip = float(own.equip_stat.get(6, 0)) + float(own.enchant_stat.get(SomaSouls.OFF_MP_REGEN, 0))   # block[1] (t 6) + Treant: x0.2 MP/s, see _regen_mp
	own.mp_regen_walk = float(own.equip_stat.get(8, 0))    # block[3] (t 8): x1/3 MP/s while moving
	own.hp_regen_equip = float(own.equip_stat.get(7, 0)) + float(own.enchant_stat.get(SomaSouls.OFF_HP_REGEN, 0))   # block[0] (t 7) + The Creature: x0.2 HP/s, see _regen_hp
	own.succubus_heal = float(own.enchant_stat.get(SomaSouls.OFF_SUCCUBUS, 0.0))
	own.hurt_coins = int(own.enchant_stat.get(SomaSouls.OFF_COINS, 0))
	own.hp_regen_walk = float(own.equip_stat.get(9, 0))    # block[2] (t 9): x1/3 HP/s while moving
	own.equip_def = float(fold.get("def", 0))
	var b: Dictionary = fold.get("bonus", {})
	own.con_bonus = float(b.get("CON", 0))
	own.mnd_bonus = float(b.get("MND", 0))
	own.lck_bonus = float(b.get("LCK", 0))
	own.astral_ring = own.equip_stat.has(0x0f)             # Astral Ring (t 0x0f, +30): costs paid from HP, COMBAT.md "MP" (CONFIRMED)

# Message 0x114 (0x82460b38 case 0x114 -> 0x8244e268(+0xb6c)): one of the player's attacks dealt damage > 0 to an enemy. The heal applies when |value| >= 1:
# HP += int(value) (x Blessed Ankh like every positive heal, 0x8244e268), heal digits. Dead players are not healed. SO-P3.
func on_dealt_damage() -> void:
	if own.succubus_heal < 1.0 or own.dead or own.hp <= 0.0:
		return
	own.heal_int(int(own.succubus_heal))

## The shared positive heal 0x8244e268 (HP += amt x Blessed Ankh, heal digits): Succubus, the Persephone vacuum (SO-G12).
func heal_int(amount: int) -> void:
	if own.dead or own.hp <= 0.0 or amount < 1:
		return
	var amt := amount
	if own.equip_stat.get(0x25, 0) > 0:
		amt = int(float(amt) * (1.0 + 0.01 * float(own.equip_stat[0x25])))
	UseItem.apply_hp(own, amt)
	if own.get_parent() != null:
		DamageNumber.spawn_player(own, amt, DamageNumber.ROW_HEAL)

# 1 + 0.01 x block value of effect type t (the P+0x184..0x190 percents of PLAYER_PHYSICS.md).
func _boost(t: int) -> float:
	return 1.0 + 0.01 * float(own.equip_stat.get(t, 0))

# Walk speed 90 x (1 + 0.01 x (P.184 + P.188)): run speed max (Winged 50 / Mercury 20, t 1) and the Heavy Armor slow (min -20, t 0x1e).
# Applied everywhere the walk speed is (ground walk, air control). FACTS "Base walk speed" (CONFIRMED 0x830ab2e8).
func walk_speed() -> float:
	return own.base_speed() * (1.0 + 0.01 * float(own.equip_stat.get(1, 0) + own.equip_stat.get(0x1e, 0)))

# Damage taken x(1 + v/100) while the Feather Gear value v (t 0x1b) is negative: -20 -> x0.8 (0x82452198, CONFIRMED code).
func damage_taken_mult() -> float:
	return 1.0 + 0.01 * minf(float(own.equip_stat.get(0x1b, 0)), 0.0)

# Soma DEF (0x82451aa8): (equip DEF + 0.5 x (CON + CON bonus)) x (1 + 0.01 x t 0x22 while the Fury Plate timer runs). The timer is PlayerDamage.fury_t.
func defense() -> float:
	var fury := float(own.equip_stat.get(0x22, 0)) if own.damage != null and own.damage.fury_t > 0.0 else 0.0
	return CvDamage.player_def(own.equip_def, own.con + own.con_bonus, float(own.equip_stat.get(0x22, 0)), fury > 0.0)

func magic_defense() -> float:   # M = MND base + bonus (0x82452198)
	return own.mnd + own.mnd_bonus

# Resistance to the eight elements in percent, CvDamage.ELEM_BITS order: worn armour + resist soul (0x82452198 reads vt+0x320.. + vt+0x2d8.. as integers). Negative = weak.
# A skeleton walks no equipment slot, soul included (0x8245abe8).
func elem_resist() -> Array:
	if SkeletonForm.is_skeleton(own):
		return [0, 0, 0, 0, 0, 0, 0, 0]
	var out: Array = EquipStats.worn_elem_resist(own._last_fold).duplicate()
	for i in 8:
		out[i] = int(out[i]) + int(own.enchant_stat.get(SomaSouls.RESIST_OFFSET[i], 0))
	return out

# Attack flags of the elements with resistance > 0 (*param_6 of 0x82452198): the hit effect 0x82228d38 leaves these out (call 0x8244c3b4).
func resisted_flags() -> int:
	var r := elem_resist()
	var out := 0
	for i in 8:
		if r[i] > 0:
			out |= int(CvDamage.ELEM_BITS[i])
	return out

# Block roll (resolver 0x8244bf10): blocked if RNG % 10000 < 10 x int(LCK + bonus) + int(10 x t 0x1c); no Impervious Mail = never.
func block_threshold() -> int:
	return int(own.lck + own.lck_bonus) * 10 + int(float(own.equip_stat.get(0x1c, 0)) * 10.0) if own.equip_stat.get(0x1c, 0) > 0 else 0

# Ancient Armor (t 0x1d > 0): every hit that gets through deals max HP x v x 0.01 instead of the computed damage (0x8244bf10).
func ancient_damage() -> float:
	return own.max_hp * float(own.equip_stat.get(0x1d, 0)) * 0.01

# Berserker Mail (t 0x2b > 0): damage taken x (1 + v/100) (0x8244bf10); the same stat scales damage dealt (0x8245f478), see damage_dealt_mult.
func berserker_taken_mult() -> float:
	return 1.0 + 0.01 * float(own.equip_stat.get(0x2b, 0)) if own.equip_stat.get(0x2b, 0) > 0 else 1.0

func damage_dealt_mult() -> float:   # attacker side, enemy hits (0x8245f478); applied through HitCheck.strike
	return own.berserker_taken_mult()

func enemy_def_mult() -> float:   # Dragon Helm (t 0x29 > 0): enemy DEF x (1 - v/100) (0x8245f3c8); applied through HitCheck.strike
	return 1.0 - 0.01 * float(own.equip_stat.get(0x29, 0)) if own.equip_stat.get(0x29, 0) > 0 else 1.0

# Spiked Boots (t 3) and Combo Boots (t 4 x kick hits): kick attack power x (1 + 0.01 x (s3 + s4 x obj+0x258)), anims 0x2d / 0x2e (0x830a63d0).
# Used by kick_power() (CHARACTER_PHYSICS.md "Dive kick").
func kick_equip_mult() -> float:
	return 1.0 + 0.01 * float(own.equip_stat.get(3, 0) + own.equip_stat.get(4, 0) * own.kick_hits)
