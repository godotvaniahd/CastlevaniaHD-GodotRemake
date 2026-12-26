# Item Compendium data (page 0x1d; docs/menus/item-compendium.md "Tabs and list", "Stat block"): tab contents (`0x823fc8a0`), the record order field (`0x823caa58`),
# sort keys / modes (`0x823fcf38`, `0x823e0788`), the stat block (`0x823fd200`), the resist grid, rarity (`0x823c9ed8`). Rows come from the *set tables via ItemDef / ItemCatalog
# (DLC rows included), the held bit from the save; texts from the text table. Pure functions: the page only draws what they return.
class_name ItemCompendiumData extends RefCounted
const GrimoireSort := preload("res://ui/menus/grimoire_sort.gd")
const TABS := 8
const TAB_KINDS := {0: [3], 1: [5, 6, 7, 8, 9, 10, 11, 12], 2: [4], 3: [4], 4: [4], 5: [4], 6: [4], 7: [13]}
const GUARD_CLASS := {2: 1, 3: 2, 4: 4, 5: 3, 6: 5}   # tab -> guard class (o0c): Head, Chest, Legs, Back, Accessory
const ORDER_COL := {3: "o94", 4: "o4c", 5: "o44", 7: "o3c", 9: "o3c", 10: "o3c", 11: "o3c", 12: "o3a", 13: "o38"}   # 0x823caa58 per kind; souls (6) and learning (8) give 0
const RARITY_COL := {3: "o90", 4: "o48", 5: "o40", 6: "o3a", 7: "o38", 8: "o38", 9: "o38", 10: "o38", 11: "o38", 12: "o36", 13: "o34"}   # 0x823c9ed8
const KEY_ALPHA := 0
const KEY_STRENGTH := 1
const KEY_VALUE := 2
const KEY_TYPE_FIRST := 3
const KEY_TYPE_LAST := 0x14
const KEY_BY_TYPE := 0x15
const KEY_DEFAULT := 0x16
const MODE_RECORD := 0   # exe sort modes (0x823fcf38)
const MODE_TYPE_CURSOR := 1
const MODE_ALPHA := 2
const MODE_STRENGTH := 3
const MODE_VALUE := 4
const MODE_BY_TYPE := 5
const STAT_ORDER := ["ATK", "DEF", "STR", "CON", "INT", "MND", "LCK"]
const GRID_COLS := ["o16", "o1a", "o28", "o24", "o14", "o1c", "o20", "o26", "o18", "o1e", "o22"]   # widgets 16..26: hammer, fire, stone, curse, sword, ice, light, poison, spear, thunder, dark
const SOUL_RESIST_GRID := {0: 4, 1: 0, 2: 8, 3: 1, 4: 5, 5: 9, 6: 6, 7: 10, 8: 7, 9: 3, 10: 2}   # soul stat id - 0x2f -> grid index
const T_ALPHA := 0x1001ab
const T_STRENGTH := 0xc0063
const T_VALUE := 0x1001ac
const T_BY_TYPE := 0x1001ad
const T_TYPE := 0x1001ae
const T_MISC := 0x1001af

static func _text(id: int, fallback := "") -> String:
	return GameText.get_text(id >> 16, id & 0xffff, fallback)

# ---- tab contents: a row needs the held bit (S + 0x1400 + id bit 0x1) and a name; ids ascending
static func tab_ids(save: SaveData, t: int) -> Array:
	var out := []
	for k in TAB_KINDS.get(t, []):
		var first := int(ItemCatalog.THRESHOLDS[k - 1])
		for i in ItemCatalog.table(k).size():
			var id := first + i
			if not save.seen(id):
				continue
			var d := ItemDef.of(id)
			if d == null or d.item_name == "":
				continue
			if t in GUARD_CLASS and d.guard_class() != int(GUARD_CLASS[t]):
				continue
			out.append(id)
	return out

# the record order field (0x823caa58)
static func order_of(id: int) -> int:
	var d := ItemDef.of(id)
	if d == null or not ORDER_COL.has(d.kind):
		return 0
	return int(d.row.get(ORDER_COL[d.kind], 0))

# stable order of ids by precomputed keys (ascending, or descending), ties keep the incoming order
static func _stable(ids: Array, keys: Array, desc := false) -> Array:
	var idx := range(ids.size())
	idx.sort_custom(func(a: int, b: int) -> bool:
		if keys[a] != keys[b]:
			return keys[a] > keys[b] if desc else keys[a] < keys[b]
		return a < b)
	return idx.map(func(i: int): return ids[i])

# 0x823e0788: always first the base sort ascending by the record order field, then the mode's sort (stable)
static func sort_ids(ids: Array, mode: int) -> Array:
	var out := _stable(ids, ids.map(func(id: int): return order_of(id)))
	match mode:
		MODE_ALPHA:   # raw code point order like the byte compare
			return _stable(out, out.map(func(id: int) -> String: return ItemDef.of(id).item_name if ItemDef.of(id) != null else "#%d" % id))   # a damaged save may name no item
		MODE_STRENGTH:
			return _stable(out, out.map(func(id: int): return GrimoireSort.sort_key(1, id)), true)
		MODE_VALUE:
			return _stable(out, out.map(func(id: int): return GrimoireSort.sort_key(2, id)), true)
		MODE_TYPE_CURSOR, MODE_BY_TYPE:
			return _stable(out, out.map(func(id: int): return GrimoireSort.sort_key(3, id)))
	return out

# chooser keys of a tab: 0 always, 1 when tab < 6, 2 always, 0x15 on tab 1, 3..0x14 on tab 0 one per weapon type present
static func sort_keys(t: int, ids: Array) -> Array:
	var out := [KEY_ALPHA]
	if t < 6:
		out.append(KEY_STRENGTH)
	out.append(KEY_VALUE)
	if t == 1:
		out.append(KEY_BY_TYPE)
	if t == 0:
		for key in range(KEY_TYPE_FIRST, KEY_TYPE_LAST + 1):
			var wt: int = GrimoireSort.TYPE_OF_MODE[key]
			if ids.any(func(id): return ItemDef.of(id).kind == ItemDef.KIND_WEAPON and ItemDef.of(id).weapon_type() == wt):
				out.append(key)
	return out

# key -> {mode, label}; the default key (0x16): tab 1 by type, the other tabs the record order with an empty label
static func apply_key(key: int, t: int) -> Dictionary:
	if key == KEY_ALPHA:
		return {"mode": MODE_ALPHA, "label": _text(T_ALPHA, "Alphabetical")}
	if key == KEY_STRENGTH:
		return {"mode": MODE_STRENGTH, "label": _text(T_STRENGTH, "By Strength")}
	if key == KEY_VALUE:
		return {"mode": MODE_VALUE, "label": _text(T_VALUE, "By Value")}
	if key >= KEY_TYPE_FIRST and key <= KEY_TYPE_LAST:
		return {"mode": MODE_TYPE_CURSOR, "label": _text(T_BY_TYPE, "By Type")}
	if key == KEY_BY_TYPE or (key == KEY_DEFAULT and t == 1):
		return {"mode": MODE_BY_TYPE, "label": _text(T_BY_TYPE, "By Type")}
	return {"mode": MODE_RECORD, "label": ""}

# chooser row text of a key (0x823e0b50)
static func key_name(key: int) -> String:
	if key >= KEY_TYPE_FIRST and key <= KEY_TYPE_LAST:
		var n := _text(T_MISC, "Miscellaneous") if key == KEY_TYPE_LAST else GrimoireSort.sort_name(key)
		return "%s %s" % [_text(T_TYPE, "Type:"), n]
	match key:
		KEY_ALPHA: return _text(T_ALPHA, "Alphabetical")
		KEY_STRENGTH: return _text(T_STRENGTH, "By Strength")
		KEY_VALUE: return _text(T_VALUE, "By Value")
	return _text(T_BY_TYPE, "By Type")

# cursor after a sort: 0, or the first weapon of the chosen type; top = clamp(cursor - 1, 0, count - 12)
static func cursor_after(ids: Array, key: int) -> int:
	if key >= KEY_TYPE_FIRST and key <= KEY_TYPE_LAST:
		var wt: int = GrimoireSort.TYPE_OF_MODE[key]
		for i in ids.size():
			var d := ItemDef.of(ids[i])
			if d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == wt:
				return i
	return 0

static func top_for(cursor: int, count: int, rows := 12) -> int:
	return clampi(cursor - 1, 0, maxi(count - rows, 0))

# ---- stat block (0x823fd200): {ATK, DEF, STR, CON, INT, MND, LCK} entries only for the stats the kind shows; values clamp -999..999 when drawn
static func _bonus(row: Dictionary, cols: Array) -> Dictionary:
	var out := {}
	for i in 5:
		out[["STR", "CON", "INT", "MND", "LCK"][i]] = int(row.get(cols[i], 0))
	return out

static func stat_block(d: ItemDef) -> Dictionary:
	var r := d.row
	var out := {}
	match d.kind:
		ItemDef.KIND_WEAPON:
			out = _bonus(r, ["o0e", "o12", "o10", "o14", "o16"])
			out.ATK = absi(d.weapon_attack())
			out.DEF = d._f("o20")
		ItemDef.KIND_GUARD:
			out = _bonus(r, ["o2e", "o32", "o30", "o34", "o36"])
			if d.guard_effect_type() == 0x18 or d.guard_effect_type() == 0x19:   # Sunstone / Moonstone: all five = +0x2c
				for k in ["STR", "CON", "INT", "MND", "LCK"]:
					out[k] = d.guard_effect_value()
			out.DEF = d.guard_def()
		ItemDef.KIND_SUBWEAPON:
			out.ATK = absi(d._f("o0a"))
		ItemDef.KIND_SOUL:
			out = _soul_stats(d)
		ItemDef.KIND_DARK_MAGIC, ItemDef.KIND_LEARNING, ItemDef.KIND_GLYPH, 10, 11:
			out = _bonus(r, ["o0e", "o12", "o10", "o14", "o16"])
			out.ATK = absi(d._f("o1c"))
			out.DEF = d._f("o20")
		ItemDef.KIND_USE:
			out = _bonus(r, ["o1e", "o22", "o20", "o24", "o26"])
	return out

# soul rows: an effect id 0x24..0x28 (enchant stat-up) fills STR / INT / CON / MND / LCK with the level-1 value; other souls ATK, DEF (+0x26) and the bonus columns (trigger CONFIRMED, item-compendium.md Stat block; level 1 = o22:
# `0x8246eb20`)
static func _soul_stats(d: ItemDef) -> Dictionary:
	var eff := d.soul_enchant_stat()
	var v := d.soul_atk(1)
	if eff >= 0x24 and eff <= 0x28:
		return {["STR", "INT", "CON", "MND", "LCK"][eff - 0x24]: v}
	var out := _bonus(d.row, ["o14", "o18", "o16", "o1a", "o1c"])
	out.ATK = absi(v)
	out.DEF = d._f("o26")
	return out

# resist grid values (11, widgets 16..26) of a guard; resist souls (stat id 0x2f..0x39) fill the cell of SOUL_RESIST_GRID
static func resist_grid(d: ItemDef) -> Array:
	var out := []
	out.resize(11)
	out.fill(0)
	if d.kind == ItemDef.KIND_GUARD:
		for k in 11:
			out[k] = int(d.row.get(GRID_COLS[k], 0))
	elif d.kind == ItemDef.KIND_SOUL:
		var eff := d.soul_enchant_stat() - 0x2f
		if SOUL_RESIST_GRID.has(eff):
			out[int(SOUL_RESIST_GRID[eff])] = d.soul_atk(1)
	return out

# rarity stars 1..5 (0 -> 1), `0x823c9ed8`
static func rarity(d: ItemDef) -> int:
	if not RARITY_COL.has(d.kind):
		return 1
	return clampi(int(d.row.get(RARITY_COL[d.kind], 0)), 1, 5)

static func clamp_stat(v: int) -> int:
	return clampi(v, -999, 999)
