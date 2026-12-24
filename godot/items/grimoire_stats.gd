# Stat block shown on the Grimoire pages (MENU_REFERENCE.md #9): ATK, DEF, STR, CON, INT, MND, LCK and max HP / MP of a character for a
# given set of equip words. Soma only (base values from player_default.def, COMBAT.md table).
#   ATK = int(w + (w / 64 + 0.25) * STR)         w = weapon ATK of hand 1 (X), mastery 0 -> rec min (o1c)   (COMBAT.md, 0x8245d178 / 0x82452658)
#   DEF = int(equip DEF + 0.5 * (CON + CON bonus))   equip DEF = both hands' rec+0x20 + the 6 armour slots' rec+0x3c   (EQUIPMENT_EFFECTS.md 4b)
#   STR / INT / CON / MND / LCK = base 5 + armour bonus columns + the enchant soul's stat (CONFIRMED fold; names INFERRED)
# Check against the Xenia capture (Axe + Tailcoat, MENU_REFERENCE #9): ATK 9, DEF 3, STR..LCK 5; HP 303 (see HP_FROM_WEAPON).
# Gaps: the gold-scaled ATK bonus (0x8245f188, INFERRED) is not added; weapon mastery is 0; Status is GOOD (ailments are not shown).
class_name GrimoireStats extends RefCounted

const BASE := {"STR": 5, "CON": 5, "INT": 5, "MND": 5, "LCK": 5}
const BASE_HP := 300
const BASE_MP := 100
const ORDER := ["ATK", "DEF", "STR", "CON", "INT", "MND", "LCK"]
# soul enchant stat offset (SomaSouls.ENCHANT_OFFSET) -> stat name
const ENCHANT_NAME := {0x1c: "STR", 0x20: "INT", 0x24: "CON", 0x28: "MND", 0x2c: "LCK", 0x08: "HP", 0x0c: "MP"}
# The capture shows HP 303 with the Axe and the Axe text "HP up 3": weapon column o18 = 3 on the Axe (INFERRED HP bonus; other weapons are 0 in the sample read).
const HP_FROM_WEAPON := "o18"
const MP_FROM_WEAPON := "o1a"   # 0x8245df78, CONFIRMED (PLAYER_SYSTEMS.md 9)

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
	var hp := BASE_HP + int(bonus.get("HP", 0))
	var mp := BASE_MP + int(bonus.get("MP", 0))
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
		out[k] = BASE[k] + int(bonus.get(k, 0))
	var wk: float = float(d0.weapon_attack()) if d0 != null else 0.0
	out["ATK"] = int(wk + (wk / 64.0 + 0.25) * float(out["STR"])) if d0 != null else 0
	out["DEF"] = int(float(fold.def) + 0.5 * float(out["CON"]))
	out["HP"] = hp
	out["MP"] = mp
	out["stat"] = fold.stat   # folded effect counts / values by effect type t (Monster Compendium: rings t 0x0a / 0x0e, Gambler Glasses t 5)
	return out
