# The info line of an item (0x823e4ab0), shared by the gear pages, the equipment list (Grimoire) and the Shop.
# entries(): [{part (0 = left widgets, HP / LV.; 1 = right widgets, MP), label, value (int = drawn on its own in blue / red, null = none)}].
# Kind 2 = gear bonus "HP" / "MP" + value; 3 / 4 = "HP%+d" / "MP%+d" (+ "/TIME" for a period); 1 = "LV. n" / "MP cost": an item with an MP cost always takes this form.
# Souls: only class 3 with stat 0x29 / 0x2a (ItemDef.soul_hp_mp_value; no shipped soul has one).
class_name ItemInfoLine

# The description above it (0x824340d8 tail; the same code on the gear pages, the lists, the compendium and Martial Arts): the text's own line breaks, no wrap; the first line
# stands at the widget's table y, the line gap floor(42 / 1.5 - 38 + 0.5) = -10 on arrab's line metric 38 gives (38 - 10) x 1.5 px at 1080p.
const DESC_PITCH := 42.0

static func entries(save: SaveData, char_id: int, id: int) -> Array:
	var out: Array = []
	var d := ItemDef.of(id) if id != 0 else null
	if d == null:
		return out
	var cost := d.mp_cost()
	match d.kind:
		ItemDef.KIND_WEAPON, ItemDef.KIND_GUARD:
			var h := d._f("o18") if d.kind == ItemDef.KIND_WEAPON else d._f("o38")
			var m := d._f("o1a") if d.kind == ItemDef.KIND_WEAPON else d._f("o3a")
			if h != 0:
				out.append({"part": 0, "label": "LV. %d" % h, "value": null} if cost > 0 else {"part": 0, "label": "HP", "value": h})
			if m != 0 and cost <= 0:
				out.append({"part": 1, "label": "MP", "value": m})
		ItemDef.KIND_SOUL:   # 0x823e4e58 (MN-equipment-pages-11)
			var sv: Variant = d.soul_hp_mp_value(save.count(id))
			if sv != null:
				var hp := d.soul_enchant_stat() == 0x29
				out.append({"part": 0 if hp else 1, "label": "%s%+d" % ["HP" if hp else "MP", int(sv)], "value": null})
		ItemDef.KIND_SUBWEAPON, 9, 10, 11:
			out.append({"part": 0, "label": "LV. %d" % save.subweapon_level(char_id, id), "value": null})   # not owned: LV. 0
		ItemDef.KIND_USE:
			var t := "/TIME" if d.use_period() > 0 else ""
			if d.use_type() in [0, 2]:
				out.append({"part": 0, "label": "HP%+d%s" % [d.use_amount(), t], "value": null})
			if d.use_type() in [1, 2]:
				out.append({"part": 1, "label": "MP%+d%s" % [d.use_amount(), t], "value": null})
	if cost > 0:
		out.append({"part": 1, "label": "MP %d" % cost, "value": null})
	return out
