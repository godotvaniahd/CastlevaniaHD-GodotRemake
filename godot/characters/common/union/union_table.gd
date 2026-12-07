# Dual Crush data (docs/COOP.md "Dual Crush", roadmap M5/13 closed 2026-12-07, M5/14): the 9x9 pair table 0x821c9fb8, the unionset.dat rows (UNON, getter by
# INDEX 0..8 = 0x8246ef10; assets/json/unionset_named.json carries the TU values) and the skill-base getters every union object reads (0x82534a18):
# power 0x82533878 (category 9), re-hit 0x82533c60 = o18 / 59.94 s, flags 0x82533088 (o0c element bits, o08 < 0 -> 0x20000), knock |o08| (0x82533418).
# All CONFIRMED (COOP.md). o0a / o16 / o1e / o22 are never read by any code (o16 is NOT a hit count).
class_name UnionTable extends RefCounted

const HOLY_CROSS := 0
const BLOODY_CROSS := 1
const MEGIDDO := 2
const THOUSAND_BLADES := 3
const THUNDER_CROSS := 4
const THOR := 5
const COCYTUS := 6
const PHLEGETHON := 7
const AURA_BLAST := 8
const COUNT := 9
const FIRST_ID := 144                 # skill ids 144..152 = index 0..8
const NAMES := ["Holy Cross", "Bloody Cross", "Demonic Megiddo", "Thousand Blades", "Thunder Cross", "Thor's Hammer", "Cocytus", "Phlegethon", "Aura Blast"]

## 0x821c9fb8: index = PAIR[(idA - 1) * 9 + (idB - 1)], A = the initiator (CONFIRMED 2026-12-07), character ids vt+0x240 (Soma 1 .. Maria 9).
const PAIR := [
	8, 2, 1, 1, 1, 6, 7, 5, 8,   # 1 Soma
	2, 8, 1, 1, 1, 6, 7, 5, 8,   # 2 Alucard
	1, 1, 0, 0, 0, 4, 3, 4, 8,   # 3 Jonathan
	1, 1, 0, 0, 0, 4, 4, 4, 8,   # 4 Julius
	1, 1, 0, 0, 0, 4, 4, 4, 8,   # 5 Richter
	6, 6, 6, 6, 6, 6, 6, 6, 6,   # 6 Shanoa
	7, 7, 3, 7, 7, 7, 7, 7, 7,   # 7 Charlotte
	5, 5, 5, 5, 5, 5, 5, 5, 5,   # 8 Yoko
	8, 8, 8, 8, 8, 6, 7, 5, 8,   # 9 Maria
]

const WAZA_VOICE := [0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1b]   # WAZA01..10 by index (sub-step 3 of state 0x24)
const WEAPON_FLAG_TABLE := [0x20, 0x40, 0x80, 0x100, 0x200, 0x400, 0x800, 0x1000, 0, 0x2000, 0x4000, 0x8000]   # 0x821ca1e4 (ItemDef.WEAPON_FLAG_TABLE)
const PLAYER_OWNER := 0x80000002      # 0x82533088: the builder starts from 0x80000000 | 2 for a player owner (attacks/art/README.md)

static var _rows: Array = []

## ids outside 1..9 (Simon 10, Fuma 11) give Aura Blast on either side (CONFIRMED).
static func pair_index(id_a: int, id_b: int) -> int:
	if id_a < 1 or id_a > 9 or id_b < 1 or id_b > 9:
		return AURA_BLAST
	return int(PAIR[(id_a - 1) * 9 + (id_b - 1)])

static func rows() -> Array:
	if _rows.is_empty():
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var f := FileAccess.open(dir.path_join("unionset_named.json"), FileAccess.READ)
		if f == null:   # a game-side json copy made before unionset joined the rebuild copy list: the root assets/json (godot/assets junction)
			f = FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../assets/json/unionset_named.json"), FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				_rows = data.get("records", [])
	return _rows

static func row(index: int) -> Dictionary:
	var all := rows()
	return all[index] if index >= 0 and index < all.size() else {}

static func field(index: int, key: String) -> float:
	return float(row(index).get(key, 0))

## o14 (60 in every row): both players need MP >= cost (0x8244fbc0); each pays it on his own console (state 0x24 Enter, local instance).
static func cost(index: int) -> float:
	return field(index, "o14")

## o1a x 1/59.94 s: the move's active time after the 0.3 s glide + 0.5 s wait (the +0x1e4 countdown).
static func duration(index: int) -> float:
	return field(index, "o1a") * TargetRehit.FRAME_S

## o18 x 1/59.94 s: the per-target re-hit time of every region the union object registers (0x82533c60).
static func rehit(index: int) -> float:
	return field(index, "o18") * TargetRehit.FRAME_S

## 0x82533088 for a player owner: 0x80000002 | element bits of o0c (0x821ca1e4) | 0x20000 when o08 < 0.
static func flags(index: int) -> int:
	var f := PLAYER_OWNER
	var e := int(field(index, "o0c"))
	for i in WEAPON_FLAG_TABLE.size():
		if e & (1 << i):
			f |= int(WEAPON_FLAG_TABLE[i])
	if field(index, "o08") < 0.0:
		f |= 0x20000
	return f

## 0x82533418: |o08| -> the object's knock speed (+0x18).
static func knock(index: int) -> float:
	return absf(field(index, "o08"))

## 0x82533878 category 9, player owner (CONFIRMED): d = o0e (no level term), x 2 on Hard (save +0xfc4), then d + (d / 64 + 0.25) x INT with
## INT = own INT, or (own INT + partner INT) x 0.5 when the partner handle (+0xa70 at creation) resolves to a live player.
static func power(index: int, own_int: float, partner_int := -1.0, hard := false) -> float:
	var d := field(index, "o0e")
	if hard:
		d *= 2.0
	var i := own_int if partner_int < 0.0 else (own_int + partner_int) * 0.5
	return d + (d / 64.0 + 0.25) * i

## The player's INT (0x824526d0): the spell kit's total INT (equipment included) when it has one, else the character's base INT.
static func int_of(p: Object) -> float:
	if p == null or not is_instance_valid(p):
		return 0.0
	var s = p.get("soul")
	if s != null and s.has_method("intel"):
		return float(s.intel())
	var d = p.get("def")
	return float(d.int_stat) if d != null else 5.0

## DLL vt+0x240 character id of a player (CharacterDef.char_id, Soma 1 .. Fuma 11).
static func char_id(p: Object) -> int:
	var d = p.get("def") if p != null else null
	return int(d.char_id) if d != null else 1
