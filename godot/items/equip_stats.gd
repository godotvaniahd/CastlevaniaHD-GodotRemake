# Equipped armour folded into the stat block, the way 0x8245e2b0 does it (docs/EQUIPMENT_EFFECTS.md sections 2-3; the fold rules are CONFIRMED from the decompile).
# Input: ItemDef rows (guard and weapon rows give stat bonuses and DEF, guard rows the effect; other rows are ignored). Output:
#   {"stat": {t: value}, "bonus": {"STR": n, ...}, "def": n}
# "def" = 0x8245aa88: weapon rec+0x20 of both hands (a two-handed weapon fills both, so it counts twice) + guard rec+0x3c of the 6 armour slots (CONFIRMED).
# stat keys are effect types t (GetStat n). Values are raw block sums: the per-second regen scales are in regen_per_second().
# Applied to Soma by Player.apply_equip (walk, slide, back-dash, DEF, damage taken, block, HP / MP regen, Astral Ring, Fury Plate, Berserker); the rest is open in roadmap M1/73.
class_name EquipStats extends RefCounted

const MAX_T := 0x2b
const COUNT_T := [0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x12]   # +1 per item (0x11 is listed "+1 per item" in EQUIPMENT.md; not in the code rule, OPEN)
const NEG_T := [0x14, 0x15, 0x16, 0x1b, 0x1e]             # only v < 0 counts
const MAX_T_LIST := [1, 2, 0x24]                          # keep the largest v
const MIN_T := 0x1e                                       # keep the smallest v (Heavy Armor)
const REGEN_T := [6, 7, 8, 9]                             # added to blocks 1, 0, 3, 2 (scaled later)
const DAY_T := 0x18                                       # Sunstone: v on the five stats when 6 <= local hour < 18 (0x8245ec14, 0x8245ece8, CONFIRMED)
const NIGHT_T := 0x19                                     # Moonstone: the other hours
const MISER_T := 0x0d                                     # Miser Ring count
const FIVE_STATS := ["STR", "INT", "CON", "MND", "LCK"]
const WEAPON_BONUS := {"STR": "o0e", "INT": "o10", "CON": "o12", "MND": "o14", "LCK": "o16"}   # 0x8245df78; HP o18 / MP o1a are added by GrimoireStats.compute

# Names for the effects the docs settle. Other t give "stat N (open)".
const NAMES := {
	1: "run speed (max)", 2: "slide (max)", 6: "MP regen (x0.2 /s)", 7: "HP regen (x0.2 /s)",
	8: "MP while moving (x1/3 /s)", 9: "HP while moving (x1/3 /s)", 0x0a: "soul drop rings", 0x0e: "item drop rings",
	0x12: "heart-mode drops", 0x13: "strong hit cleared", 0x17: "flinch time", 0x1b: "damage taken, strong knockback",
	0x1c: "block chance", 0x1d: "hit = max HP x v/100", 0x1e: "slow (min)", 0x24: "back-dash speed (max)",
	3: "kick damage %", 4: "kick damage % per kick", 0x22: "DEF % for 10 s after a hit", 0x29: "enemy DEF cut %", 0x2b: "damage dealt and taken %",
}

static func stat_name(t: int) -> String:
	return NAMES.get(t, "stat %d (open)" % t)

## The armour part of the element resistance (without the enchant soul), all zero for an empty fold.
static func worn_elem_resist(folded: Dictionary) -> Array:
	return folded.get("elem_resist", [0, 0, 0, 0, 0, 0, 0, 0])

# Stat block of the given rows. `hour` = local hour for the day / night stones (-1 = now); like the game's, it is read only when the stats are rebuilt.
static func fold(defs: Array, hour := -1) -> Dictionary:
	if hour < 0:
		hour = int(Time.get_time_dict_from_system().hour)
	var stat := {}
	var bonus := {}
	var def_sum := 0
	var elem := [0, 0, 0, 0, 0, 0, 0, 0]   # element resist bonus, CvDamage.ELEM_BITS order (0x8245e2b0 -> 0x8245ad10)
	var ail := [0, 0, 0]   # ailment resist bonus [poison, curse, stone] = guard columns o26 / o24 / o28 (PlayerAilments.RESIST_COL)
	for name in ItemDef.GUARD_BONUS:
		bonus[name] = 0
	for d in defs:
		if d != null and d.kind == ItemDef.KIND_WEAPON:
			def_sum += int(d.row.get("o20", 0)) * (2 if int(d.row.get("o0a", 0)) & 0x2000 else 1)
			for name in WEAPON_BONUS:   # once per listed def: a two-hander is listed once, two one-handers twice
				bonus[name] += int(d.row.get(WEAPON_BONUS[name], 0))
		if d == null or d.kind != ItemDef.KIND_GUARD:
			continue
		def_sum += d.guard_def()
		var er: Array = d.guard_elem_resist()
		for i in 8:
			elem[i] += int(er[i])
		for i in 3:
			ail[i] += int(d.row.get(PlayerAilments.RESIST_COL[i], 0))
		for name in ItemDef.GUARD_BONUS:
			bonus[name] += d.row.get(ItemDef.GUARD_BONUS[name], 0)
		var t: int = d.guard_effect_type()
		var v: int = d.guard_effect_value()
		if t < 1 or t > MAX_T:
			continue
		if t == DAY_T or t == NIGHT_T:
			if (hour >= 6 and hour < 18) == (t == DAY_T):
				for name in FIVE_STATS:
					bonus[name] += v
			continue
		if COUNT_T.has(t):
			stat[t] = int(stat.get(t, 0)) + 1
		elif NEG_T.has(t) and v >= 0 or not NEG_T.has(t) and v <= 0:
			continue
		elif MAX_T_LIST.has(t):
			if not stat.has(t) or v > stat[t]:
				stat[t] = v
		elif t == MIN_T:
			if not stat.has(t) or v < stat[t]:
				stat[t] = v
		else:
			stat[t] = int(stat.get(t, 0)) + v
	return {"stat": stat, "elem_resist": elem, "bonus": bonus, "def": def_sum, "ailment_resist": ail}

## Miser Ring bonus on the player ATK (0x8245f188): count x min(gold x 0.000001, 10), kept as a fraction.
static func gold_atk(stat: Dictionary, gold: int) -> float:
	return float(int(stat.get(MISER_T, 0))) * minf(float(gold) * 0.000001, 10.0)

# Per-second rates from a folded stat block: block 0 (t 7) and 1 (t 6) x 0.2, block 2 (t 9) and 3 (t 8) x 1/3 (0x8245b008, CONFIRMED).
static func regen_per_second(stat: Dictionary) -> Dictionary:
	return {
		"hp_still": float(stat.get(7, 0)) * 0.2,
		"mp_still": float(stat.get(6, 0)) * 0.2,
		"hp_move": float(stat.get(9, 0)) / 3.0,
		"mp_move": float(stat.get(8, 0)) / 3.0,
	}
