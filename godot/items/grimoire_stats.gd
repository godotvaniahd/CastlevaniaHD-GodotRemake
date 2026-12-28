# Stat block shown on the Grimoire pages (MENU_REFERENCE.md #9): ATK, DEF, STR, CON, INT, MND, LCK and max HP / MP of a character for a
# given set of equip words. Base values from the character's own record (player_default.def / player_<name>.def, 0x8245c6e8 -> 0x8245ce90 = CharacterDef).
#   ATK = int(w + (w / 64 + 0.25) * STR + Miser Ring bonus)   w = weapon ATK of hand 1 (X) with its growth (WeaponGrowth)   (COMBAT.md, 0x8245d178 / 0x82452658)
#   DEF = int(equip DEF + 0.5 * (CON + CON bonus))   equip DEF = both hands' rec+0x20 + the 6 armour slots' rec+0x3c   (EQUIPMENT_EFFECTS.md 4b)
#   STR / INT / CON / MND / LCK = base + armour bonus columns + the enchant soul's stat (CONFIRMED fold; names INFERRED)
# Check against the Xenia capture (Axe + Tailcoat, MENU_REFERENCE #9): ATK 9, DEF 3, STR..LCK 5; HP 303 (see HP_FROM_WEAPON).
# Gap: Status is GOOD (ailments are not shown).
class_name GrimoireStats extends RefCounted

const BASE := {"STR": 5, "CON": 5, "INT": 5, "MND": 5, "LCK": 5}   # Soma's row, for an id without a record
const ORDER := ["ATK", "DEF", "STR", "CON", "INT", "MND", "LCK"]
# soul enchant stat offset (SomaSouls.ENCHANT_OFFSET) -> stat name
const ENCHANT_NAME := {0x1c: "STR", 0x20: "INT", 0x24: "CON", 0x28: "MND", 0x2c: "LCK", 0x08: "HP", 0x0c: "MP"}
# The capture shows HP 303 with the Axe and the Axe text "HP up 3": weapon column o18 = 3 on the Axe (INFERRED HP bonus; other weapons are 0 in the sample read).
const HP_FROM_WEAPON := "o18"
const MP_FROM_WEAPON := "o1a"   # 0x8245df78, CONFIRMED (PLAYER_SYSTEMS.md 9)

## The character's own base row: STR INT CON MND LCK, HP, MP.
static func base_of(char_id: int) -> Dictionary:
	var d: CharacterDef = CharacterRegistry.kit(char_id).player_def() if CharacterRegistry.has(char_id) else null
	if d == null:
		return {"STR": 5, "CON": 5, "INT": 5, "MND": 5, "LCK": 5, "HP": 300, "MP": 100}
	return {"STR": int(d.str_stat), "CON": int(d.con), "INT": int(d.int_stat), "MND": int(d.mnd), "LCK": int(d.lck), "HP": int(d.hp), "MP": int(d.mp)}

## The 11 resistance totals as the pages print them, row by row beside their icons: strike, fire, stone, curse / slash, ice, light, poison / pierce, thunder, dark
## (getters 0x823e45e0..0x823e4950 = status block +0x34 +0x3c +0x58 +0x50 +0x30 +0x40 +0x48 +0x54 +0x38 +0x44 +0x4c of 0x8245d9a0): worn armour plus the resist enchant soul.
static func resist_totals(save: SaveData, char_id: int, words := {}) -> Array:
	var out := range(11).map(func(_k: int) -> int: return 0)
	for slot in range(2, 8):
		var id: int = words.get(slot, save.equip(char_id, slot))
		var d := ItemDef.of(id) if id != 0 else null
		if d != null and d.kind == ItemDef.KIND_GUARD:
			for k in 11:
				out[k] += int(d.row.get(ItemCompendiumData.GRID_COLS[k], 0))
	var ench: int = words.get(13, save.equip(char_id, 13))
	if ench != 0:
		var s := SomaSouls.new()
		s.save = save
		s.enchant = SomaSouls.key_of_item(ench)
		var st := s.enchant_stats()
		for i in SomaSouls.RESIST_OFFSET.size():
			if st.has(SomaSouls.RESIST_OFFSET[i]):
				out[int(ItemCompendiumData.SOUL_RESIST_GRID[i])] += int(st[SomaSouls.RESIST_OFFSET[i]])
	return out

# words: slot -> item id overrides on top of the save's equip words (hands 0/1, armour 2..7, enchant 13).
static func compute(save: SaveData, char_id: int, words := {}) -> Dictionary:
	var w := func(slot: int) -> int: return int(words.get(slot, save.equip(char_id, slot)))
	var defs: Array = []
	var w0: int = w.call(0)
	var w1: int = w.call(1)
	var d0 := ItemDef.of(w0) if w0 != 0 else null
	var d1 := ItemDef.of(w1) if w1 != 0 else null
	if d0 != null:
		defs.append(d0)
	if d1 != null and not (w1 == w0 and d1.weapon_two_handed()):   # a two-hander in both words is one def: the fold counts it twice
		defs.append(d1)
	for s in range(2, 8):
		var id: int = w.call(s)
		if id != 0 and ItemDef.of(id) != null:
			defs.append(ItemDef.of(id))
	var fold := EquipStats.fold(defs)
	var bonus: Dictionary = fold.bonus.duplicate()
	var base := base_of(char_id)
	var hp := int(base.HP) + int(bonus.get("HP", 0))
	var mp := int(base.MP) + int(bonus.get("MP", 0))
	for d in defs:
		if d.kind == ItemDef.KIND_WEAPON:
			hp += int(d.row.get(HP_FROM_WEAPON, 0))
			mp += int(d.row.get(MP_FROM_WEAPON, 0))
	var ench: int = w.call(13)
	if ench != 0:   # enchant soul: stat-up at its level (SomaSouls.enchant_stats rules)
		var s := SomaSouls.new()
		s.save = save
		s.enchant = SomaSouls.key_of_item(ench)
		for off in s.enchant_stats():
			var nm: String = ENCHANT_NAME.get(off, "")
			if nm == "HP":
				hp += s.enchant_stats()[off]
			elif nm == "MP":
				mp += s.enchant_stats()[off]
			elif nm != "":
				bonus[nm] = int(bonus.get(nm, 0)) + s.enchant_stats()[off]
	var out := {}
	for k in BASE:
		out[k] = int(base[k]) + int(bonus.get(k, 0))
	var wk := WeaponGrowth.atk(save, char_id, d0.local_index(), float(d0.weapon_attack()), float(d0.weapon_attack_max())) if d0 != null else 0.0
	out["ATK"] = int(wk + (wk / 64.0 + 0.25) * float(out["STR"]) + EquipStats.gold_atk(fold.stat, save.gold())) if d0 != null else 0
	out["DEF"] = int(float(fold.def) + 0.5 * float(out["CON"]))
	out["HP"] = hp
	out["MP"] = mp
	out["stat"] = fold.stat   # folded effect counts / values by effect type t (Monster Compendium: rings t 0x0a / 0x0e, Gambler Glasses t 5)
	return out
