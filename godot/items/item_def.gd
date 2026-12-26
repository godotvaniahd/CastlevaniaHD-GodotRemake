# Item definition layer: one object per global item id, over ItemCatalog's named rows (generated assets/json, roadmap M1/61, M2, M3).
# Typed accessors only for the fields the docs settle; every other column stays in `row` as its raw "oNN" key.
# Sources: docs/EQUIPMENT.md, EQUIPMENT_EFFECTS.md, USE_ITEM_EFFECTS.md, EQUIP_RULES.md (equip mask), SOULS.md, DLC_IDS.md.
# Not a Unity ScriptableObject: no per-item .tres, the rows come from the generated tables.
#   var d := ItemDef.of(1674)     # soul 38 "Skeleton"
#   d.soul_atk(9)                 # 48
class_name ItemDef extends RefCounted

const KIND_WEAPON := 3
const KIND_GUARD := 4
const KIND_SUBWEAPON := 5
const KIND_SOUL := 6
const KIND_DARK_MAGIC := 7
const KIND_LEARNING := 8
const KIND_GLYPH := 9
const KIND_MARTIAL_ART := 12
const KIND_USE := 13
const KIND_SPECIAL := 14
const KIND_PERSONAL_SKILL := 15

# Soulset o30 type (SOULS.md): bullet soul, enchant soul (passive stat), guardian soul.
const SOUL_BULLET := 21
const SOUL_ENCHANT := 22
const SOUL_GUARDIAN := 23

# Equip mask: the low 16 bits of this field, bit (character - 1). EQUIP_RULES.md section 4 (CONFIRMED).
# Kinds 13 (any character, local 62 excepted) and 15 (no mask check) are handled in can_equip().
const MASK_FIELD := {3: "o36", 4: "o12", 5: "o20", 6: "o0a", 7: "o2c", 8: "o2c", 9: "o2c", 10: "o2c", 11: "o2c", 12: "o2a"}
const USE_LOCAL_RESTRICTED := 62

var id := 0
var kind := -1
var item_name := ""
var desc := ""
var row := {}   # the named table record (raw "oNN" columns + name / desc)

# Definition of a global item id, or null when the id has no named row (empty slot 0, unidentified kind, missing table).
static func of(item_id: int) -> ItemDef:
	var r := ItemCatalog.row(item_id)
	if r.is_empty():
		return null
	var d := ItemDef.new()
	d.id = item_id
	d.kind = ItemCatalog.kind(item_id)
	d.row = r
	d.item_name = str(r.name) if r.get("name") != null else ""   # one DLC treasure (7330) has no text in its pack
	d.desc = str(r.get("desc", ""))
	return d

func kind_name() -> String:
	return ItemCatalog.KIND_NAMES.get(kind, "")

func local_index() -> int:
	return ItemCatalog.local_index(id)

func _f(col: String) -> int:
	return int(row.get(col, 0))

# Weapons (kind 3): item type = u32 at rec+4 (JSON o04:o06; axes 9, katanas 8, swords 4, knuckles 10, shield 14), attack = rec+0x1c (o1c, ATK min).
func weapon_type() -> int:
	return ((_f("o04") & 0xffff) << 16 | (_f("o06") & 0xffff)) if kind == KIND_WEAPON else -1

func weapon_attack() -> int:
	return _f("o1c") if kind == KIND_WEAPON else -1

## Highest ATK of the weapon (the end of a growing weapon's range; the same as weapon_attack for the others).
func weapon_attack_max() -> int:
	return _f("o1e") if kind == KIND_WEAPON else -1

## Sound id of its swing.
func weapon_se() -> int:
	return _f("o2e") if kind == KIND_WEAPON else 0

## Re-hit times in frames, packed: high byte = everyone's, low byte = Alucard's (0xff = none). PlayerSystems.rehit_seconds reads it.
func weapon_rehit_raw() -> int:
	return _f("o28") if kind == KIND_WEAPON else 0

## Row of its weapon art, -1 = none.
func weapon_art_row() -> int:
	return _f("o2a") - 1 if kind == KIND_WEAPON else -1

## Alucard: steps until the next swing may start, first body animation, palette row.
func weapon_busy_steps() -> int:
	return _f("o26") & 0xff if kind == KIND_WEAPON else 0

func weapon_anim_base() -> int:
	return _f("o40") if kind == KIND_WEAPON else 0

func weapon_palette_row() -> int:
	return _f("o42") if kind == KIND_WEAPON else 0

# Soma's weapon OPD number: first non-0xff byte of the u32 at rec+0x50 (charId 1; o50 high half, o52 low half), low byte first.
# -1 = none: exactly the weapons Soma cannot equip (equip mask o36 bit 0 clear, 55 rows); every weapon Soma can equip lists exactly one byte
# (checked on all 135 rows, ATTACK_AND_CANDLES.md 3b), so "first byte" is the whole list.
func soma_opd() -> int:
	if kind != KIND_WEAPON:
		return -1
	var v: int = (_f("o50") & 0xffff) << 16 | (_f("o52") & 0xffff)
	for i in 4:
		var b := (v >> (8 * i)) & 0xff
		if b != 0xff:
			return b
	return -1

# Weapon flags u32 at rec+8 (o08:o0a): low 12 bits = element/ailment mask (WEAPON_FLAG_TABLE, exe table 0x821ca1e4), 0x2000 two-handed
# (EQUIP_RULES.md 5; also the DLL voice variant 5), 0x4000 = the swing is cut on landing (ATTACK_AND_CANDLES.md 3b).
const WEAPON_FLAG_TABLE := [0x20, 0x40, 0x80, 0x100, 0x200, 0x400, 0x800, 0x1000, 0, 0x2000, 0x4000, 0x8000]

func weapon_flags_raw() -> int:
	return ((_f("o08") & 0xffff) << 16 | (_f("o0a") & 0xffff)) if kind == KIND_WEAPON else 0

# Attack flags of the weapon hit object (0x82450fa8): OR of the table entry for each of bits 0..11 of rec+8; rec+0x0c != 0 adds 0x20000.
func weapon_hit_flags() -> int:
	if kind != KIND_WEAPON:
		return 0
	var raw := weapon_flags_raw()
	var out := 0
	for i in 12:
		if raw & (1 << i):
			out |= int(WEAPON_FLAG_TABLE[i])
	if _f("o0c") != 0:
		out |= 0x20000
	return out

func weapon_two_handed() -> bool:
	return kind == KIND_WEAPON and (weapon_flags_raw() & 0x2000) != 0

# rec+0x0c signed (Axe 200, swords 100, knuckles 50): the attacker value the enemy hit handler stores as "knockback" (+0x1cc, enemy death-part fling).
func weapon_knockback() -> int:
	return _f("o0c") if kind == KIND_WEAPON else 0

# rec+0x28 byte 0 (JSON o28 high byte) x 1/59.94 s: hit registration float (Axe 45 -> 0.751 s).
func weapon_hit_float() -> float:
	return float((_f("o28") >> 8) & 0xff) / 59.94 if kind == KIND_WEAPON else 0.0

# Guard (kind 4): o0e effect type t and o2c effect value v (EQUIPMENT_EFFECTS.md section 1; the stat meaning is open).
# o3c DEF matches docs/guide.md but no exe reader is traced yet (INFERRED).
func guard_effect_type() -> int:
	return _f("o0e") if kind == KIND_GUARD else -1

func guard_effect_value() -> int:
	return _f("o2c") if kind == KIND_GUARD else -1

## Signed resistance of the armour to the eight elements (guardset o14..o22 = Slash, Blow, Stab, Fire, Ice, Thunder, Light, Dark: the CvDamage.ELEM_BITS order; negative = weak).
const GUARD_ELEM_COLS := ["o14", "o16", "o18", "o1a", "o1c", "o1e", "o20", "o22"]

func guard_elem_resist() -> Array:
	return GUARD_ELEM_COLS.map(func(c: String) -> int: return _f(c)) if kind == KIND_GUARD else [0, 0, 0, 0, 0, 0, 0, 0]

func guard_def() -> int:
	return _f("o3c") if kind == KIND_GUARD else -1

# Use item (kind 13), USE_ITEM_EFFECTS.md field map: o10 type (0 HP, 1 MP, 2 HP+MP, 3 cure only, 4 no branch),
# o12 amount (negative = damage), o14 period, o18 duration, o1c ailment bits, o1e..o26 five stat values (stat ids open).
func use_type() -> int:
	return _f("o10") if kind == KIND_USE else -1

func use_amount() -> int:
	return _f("o12") if kind == KIND_USE else 0

func use_period() -> int:
	return _f("o14") if kind == KIND_USE else 0

func use_duration() -> int:
	return _f("o18") if kind == KIND_USE else 0

func use_ailment_bits() -> int:
	return _f("o1c") if kind == KIND_USE else 0

func use_stat_values() -> Array:
	var out := []
	if kind == KIND_USE:
		for col in ["o1e", "o20", "o22", "o24", "o26"]:
			out.append(_f(col))
	return out

# MP cost: weapon o24, subweapon o10, soul o2a, dark magic o24 (docs/EQUIPMENT.md, SOULS.md, CHARACTERS.md "Alucard spells"). -1 where the docs give no cost column.
func mp_cost() -> int:
	match kind:
		KIND_WEAPON:
			return _f("o24")
		KIND_SUBWEAPON:
			return _f("o10")
		KIND_SOUL:
			return _f("o2a")
		KIND_DARK_MAGIC:
			return _f("o24")   # 0x823ca298 case 7 (CONFIRMED)
		KIND_MARTIAL_ART:
			return _f("o22")   # martialartsset MP (JONATHAN.md 5, CONFIRMED)
	return -1

# Per-item carry cap of the count picker (0x823c9b70, docs/menus/equipment-pages.md "carry cap"): kinds 0..2 0; use items 0 for Water of Life, else the
# record's o0e; special items the record's o0e; personal skills 1; every other kind 9. Not the storage cap (SaveData.cap, 0x823c9800).
static func carry_cap(item_id: int) -> int:
	var k := ItemCatalog.kind(item_id)
	if k <= 2:
		return 0
	if k == KIND_USE or k == KIND_SPECIAL:
		if item_id == SaveData.WATER_OF_LIFE:
			return 0
		var d := ItemDef.of(item_id)
		return d._f("o0e") if d != null else 0
	return 1 if k == KIND_PERSONAL_SKILL else 9

# The info box's soul HP / MP value (0x823e4e58): class o0c 3 with stat o0e 0x29 (HP) / 0x2a (MP) only, else null. e = SomaSouls.effective_level(level, cap)
# (0x823cace0); with e and cap non-zero: trunc(o22 + (o24 - o22) x t), t = clamp((e - 1) / (cap - 1), 0, 1), cap 1 -> 0.5. No shipped soul matches.
func soul_hp_mp_value(level: int) -> Variant:
	if soul_enchant_class() != 3 or not soul_enchant_stat() in [0x29, 0x2a]:
		return null
	var cap := soul_max_level()
	var e := SomaSouls.effective_level(level, cap)
	if e == 0 or cap == 0:
		return null
	var t := 0.5 if cap == 1 else clampf(float(e - 1) / float(cap - 1), 0.0, 1.0)
	return int(_f("o22") + (_f("o24") - _f("o22")) * t)

# Soul rows (kind 6): type o30, enchant class o0c and stat id o0e (SomaSouls.enchant_stats), max level o34, ATK o22 at level 1, o24 at the cap.
func soul_type() -> int:
	return _f("o30") if kind == KIND_SOUL else -1

func soul_enchant_class() -> int:
	return _f("o0c") if kind == KIND_SOUL else -1

func soul_enchant_stat() -> int:
	return _f("o0e") if kind == KIND_SOUL else -1

func soul_max_level() -> int:
	return _f("o34") if kind == KIND_SOUL else 0

func is_bullet_soul() -> bool:
	return soul_type() == SOUL_BULLET

func is_enchant_soul() -> bool:
	return soul_type() == SOUL_ENCHANT

# ATK of a soul at an absorb level (1..9), level-scaled as SomaSouls.scaled (0x8245ede8). 0 for non-soul rows.
func soul_atk(level := 1) -> int:
	return SomaSouls.scaled(row, level) if kind == KIND_SOUL else 0

# Equip mask field value (low 16 bits), or -1 when the kind has no mask field.
func equip_mask() -> int:
	if not MASK_FIELD.has(kind):
		return -1
	return _f(MASK_FIELD[kind]) & 0xffff

# Mask check for a 1-based character id (EQUIP_RULES.md sections 1 and 4). Kind 15 fails it (section 4 note).
func can_equip(char_id: int) -> bool:
	if char_id < 1 or char_id > 16:
		return false
	if kind == KIND_USE:
		var idx := local_index()
		return idx != USE_LOCAL_RESTRICTED or char_id == 8 or char_id == 9
	var mask := equip_mask()
	return mask >= 0 and (mask >> (char_id - 1)) & 1 == 1

# Guard slot class (o0c): 1 head, 2 body, 3 cloak, 4 legs / feet, 5 accessory (EQUIP_RULES section 2; kinds INFERRED).
func guard_class() -> int:
	return _f("o0c") if kind == KIND_GUARD else -1

# Armour bonus columns (EQUIPMENT_EFFECTS.md section 1): copied into the stat block (CONFIRMED); the names are INFERRED.
const GUARD_BONUS := {"STR": "o2e", "INT": "o30", "CON": "o32", "MND": "o34", "LCK": "o36", "HP": "o38", "MP": "o3a"}

# Lines for the debug menu: the settled fields of this row, with the tag on the ones that are not fully settled.
func stat_lines() -> PackedStringArray:
	var out := PackedStringArray()
	match kind:
		KIND_WEAPON:
			out.append("attack %d, type %d, MP %d" % [weapon_attack(), weapon_type(), mp_cost()])
		KIND_SUBWEAPON:
			out.append("MP %d (o10)" % mp_cost())
		KIND_GUARD:
			var t := guard_effect_type()
			if t > 0:
				out.append("effect t=%d (%s) v=%d" % [t, EquipStats.stat_name(t), guard_effect_value()])
			for name in GUARD_BONUS:
				var v := _f(GUARD_BONUS[name])
				if v != 0:
					out.append("%s %+d (INFERRED name)" % [name, v])
			out.append("DEF %d (INFERRED)" % guard_def())
		KIND_USE:
			out.append("%s, amount %d (o12)" % [USE_TYPE_NAMES.get(use_type(), "type %d" % use_type()), use_amount()])
			if use_period() > 0 or use_duration() > 0:
				out.append("period %d, duration %d (unit INFERRED)" % [use_period(), use_duration()])
			var stats := use_stat_values()
			if stats.any(func(v): return v != 0):
				out.append("stat values %s (stat ids OPEN)" % str(stats))
		KIND_SOUL:
			var type_name := "bullet" if is_bullet_soul() else ("enchant" if is_enchant_soul() else "guardian" if soul_type() == SOUL_GUARDIAN else "type %d" % soul_type())
			out.append("%s, MP %d, ATK %d at L1 .. %d at L%d" % [type_name, mp_cost(), soul_atk(1), soul_atk(soul_max_level()), soul_max_level()])
	return out

const USE_TYPE_NAMES := {0: "HP", 1: "MP", 2: "HP+MP", 3: "cure", 4: "no branch"}
