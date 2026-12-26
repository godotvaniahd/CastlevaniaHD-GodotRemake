# Global item id -> kind -> named row (docs/DATA_TABLES.md section 4, docs/ITEM_CATALOG.md).
#   var row := ItemCatalog.row(1674)      # soul 23 "Skeleton" from soulset_named.json
#   ItemCatalog.kind(56)                  # 3 (weapon)
# Tables are read from the decoded assets/json (same folder as the chest loader). Set json_dir to override.
class_name ItemCatalog

# kind i covers [THRESHOLDS[i-1], THRESHOLDS[i]); kind 0 is the empty slot (id 0), kind 16 starts at 8331.
const THRESHOLDS := [1, 41, 51, 551, 1551, 1651, 1851, 1861, 2061, 2161, 2211, 2221, 2321, 7321, 8321, 8331]
# Identified kinds -> table file (without .json). Kind 14 = specialset (hidden-spot items, DLC_IDS.md). Kinds 1, 2, 16 are not identified and have no table. Kind 10 = spiritset (Yoko), kind 11 = beast4set (Maria): INFERRED from the row counts and the id lists (DLC_CHARACTERS.md), so Grimoire / equipment lists show their names.
# Kind 13 = use items (useset, 62 rows; USE_ITEM_EFFECTS.md "Global id", DLC_IDS.md section 2).
const KIND_TABLES := {
	3: "weaponset_named", 4: "guardset_named", 5: "subweaponset_named", 6: "soulset_named", 7: "darkmagicset_named", 14: "specialset_named",
	8: "learningset_named", 9: "glyphset_named", 10: "spiritset_named", 11: "beast4set_named", 12: "martialartsset_named", 13: "useset_named", 15: "personalskillset",
}
const KIND_NAMES := {3: "weapon", 4: "guard", 5: "subweapon", 6: "soul", 7: "dark magic", 8: "learning", 9: "glyph", 10: "spirit", 11: "beast", 12: "martial art", 13: "use item", 14: "special", 15: "personal skill"}
# Start equipment per character: slot -> global item id (non-zero slots only). Source: player_default.def record,
# 15 x u32 at record+0x2c (the raw record starts 0x68 before the name field that tools/decode_tables.mjs reports).
# Not exported by decode_tables.mjs yet (docs/ITEM_CATALOG.md, open items), so the values are copied here.
const START_EQUIPMENT := {
	"Soma": {0: 56, 1: 56, 3: 753, 8: 1674},
	"Alucard": {0: 98, 1: 172, 3: 747, 8: 1852, 12: 8321},
	"Jonathan": {0: 174, 3: 712, 8: 1551, 12: 2231},
	"Julius": {0: 174, 3: 712, 8: 1551, 12: 8323},   # DLC player_julius.def (DLC_CHARACTERS.md): RB = personal skill 2 (Swing Whip)
	"Richter": {0: 174, 3: 712, 8: 1551, 12: 2223},   # DLC player_richter.def (DLC_CHARACTERS.md)
	"Simon": {0: 194, 3: 714, 8: 1556, 9: 1552, 10: 1554, 11: 1553},   # DLC player_simon.def (DLC_CHARACTERS.md)
	"Fuma": {0: 195, 3: 728, 8: 1568, 9: 1570, 10: 1568, 11: 1569},   # DLC player_fuma.def (DLC_CHARACTERS.md): Pulse Blade, Samurai Plate, War Drum / Throwing Star / War Drum / Hexplosives
	"Shanoa": {0: 66, 1: 66, 3: 747, 8: 2061, 12: 2065},
	"Charlotte": {0: 173, 3: 747, 8: 1869, 12: 8322},
	"Yoko": {0: 164, 3: 747, 8: 2161, 9: 2163, 10: 2161, 11: 2162},   # DLC player_yoko.def (DLC_CHARACTERS.md): Belnades Staff, Casual Clothes, Holy Flames / Holy Lightning / Holy Flames / Blue Splash
	"Maria": {0: 128, 3: 747, 8: 2215, 9: 2212, 10: 2211, 11: 2213, 12: 2214},   # DLC player_maria.def (DLC_CHARACTERS.md, MARIA.md 5): Doves, Casual Clothes, Hymn / Zhu Que / Qing Long / Bai Hu, RB Xuan Wu
	"AxeArmor": {},
}

# Character id -> [START_EQUIPMENT key, slot bits (record +0x28 -> +0x2c8 + slot)]: every record of the player table except the Axe Armor (16: no items, no bits). Bit k set = slot k may be
# empty (0x822248a8); clear = a lost item is replaced by the start item. The same bits as CharacterDef.slot_bits, here without loading the characters (character_init_test compares them).
const START_CHARACTERS := {
	1: ["Soma", 0x7fff], 2: ["Alucard", 0x4fff], 3: ["Jonathan", 0x4ffc], 4: ["Julius", 0x4ffc], 5: ["Richter", 0x4ffc], 6: ["Shanoa", 0x4fff],
	7: ["Charlotte", 0x4ffc], 8: ["Yoko", 0x4ffc], 9: ["Maria", 0x4ffc], 10: ["Simon", 0x4ffc], 11: ["Fuma", 0x4ffc],
}

# DLC rows (docs/DLC_IDS.md): kinds with a <table>_dlc_named.json next to the base table (tools/rebuild_assets.mjs step 5e).
# Row i of a DLC file has "local" = H + i (file header word 0x0c), so global id = kind base + local; the rows follow the base rows in table(k).
const DLC_TABLES := {
	3: "weaponset_dlc_named", 4: "guardset_dlc_named", 5: "subweaponset_dlc_named", 6: "soulset_dlc_named", 8: "learningset_dlc_named",
	9: "glyphset_dlc_named", 13: "useset_dlc_named", 14: "specialset_dlc_named",
}

static var json_dir := ""   # default: <godot project>/../assets/json
static var _tables := {}    # kind (or named_records file) -> records Array (cache)
static var _base_counts := {}   # kind -> number of base rows (the DLC rows start there)

# Kind of a global item id, or -1 for a negative id. Unidentified kinds are returned as their number.
static func kind(id: int) -> int:
	if id < 0:
		return -1
	for i in THRESHOLDS.size():
		if id < THRESHOLDS[i]:
			return i
	return THRESHOLDS.size()

static func is_identified(k: int) -> bool:
	return KIND_TABLES.has(k)

# Index into the kind's table (0-based, same as the record position), or -1 if the kind has no table.
static func local_index(id: int) -> int:
	var k := kind(id)
	if not is_identified(k):
		return -1
	return id - THRESHOLDS[k - 1]

# Named row for a global item id: a Dictionary of the table record (name, desc, o00.. columns), or {} when the
# kind is not identified or the index is past the end of the table.
static func row(id: int) -> Dictionary:
	var k := kind(id)
	if not is_identified(k):
		return {}
	var records := table(k)
	var i := local_index(id)
	if i < 0 or i >= records.size():
		return {}
	return records[i]

# Records of an identified kind's table ([] when the kind is unknown or the file is missing).
static func table(k: int) -> Array:
	if not is_identified(k):
		return []
	if not _tables.has(k):
		var data = _read_json(KIND_TABLES[k])
		var records: Array = data.get("records", []) if data is Dictionary else []
		_base_counts[k] = records.size()
		_tables[k] = _with_dlc(k, records)
	return _tables[k]

# Records of a table file that belongs to no item kind (unionset), cached beside the kind tables. An empty result is not kept (read again next time).
static func named_records(file: String) -> Array:
	if not _tables.has(file):
		var dir := json_dir if json_dir != "" else default_json_dir()
		var f := FileAccess.open(dir.path_join(file + ".json"), FileAccess.READ)
		if f == null:   # a game-side json copy made before the file joined the rebuild copy list: the root assets/json (godot/assets junction)
			f = FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../assets/json").path_join(file + ".json"), FileAccess.READ)
		if f == null:
			return []
		var data: Variant = JSON.parse_string(f.get_as_text())
		var records: Array = data.get("records", []) if data is Dictionary else []
		if records.is_empty():
			return records
		_tables[file] = records
	return _tables[file]

# Rows of the base table of a kind; DLC rows follow at this index.
static func base_count(k: int) -> int:
	table(k)
	return int(_base_counts.get(k, 0))

# True when the global id is a DLC row (DLC_IDS.md: local index >= base row count of its kind).
static func is_dlc(id: int) -> bool:
	var k := kind(id)
	return DLC_TABLES.has(k) and local_index(id) >= base_count(k)

# Base records plus the DLC rows at their "local" index; a gap (package not extracted) stays an empty row, so row() returns {} for it.
static func _with_dlc(k: int, base: Array) -> Array:
	if not DLC_TABLES.has(k):
		return base
	var dir := json_dir if json_dir != "" else default_json_dir()
	var p := dir.path_join(DLC_TABLES[k] + ".json")
	if not FileAccess.file_exists(p):
		return base
	var data = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (data is Dictionary):
		return base
	var out := base.duplicate()
	for r in data.get("records", []):
		var i := int(r.get("local", -1))
		if i < base.size():
			push_warning("ItemCatalog: DLC row local %d overlaps the base table of kind %d" % [i, k])
			continue
		while out.size() <= i:
			out.append({})
		out[i] = r
	return out

# Packaged build: res://assets/json (copied by tools/rebuild_assets.mjs step 2b). Dev checkout without that copy: <repo>/assets/json.
static func default_json_dir() -> String:
	if FileAccess.file_exists("res://assets/json/weaponset_named.json"):
		return "res://assets/json"
	return ProjectSettings.globalize_path("res://").path_join("../assets/json")

static func _read_json(file: String) -> Variant:
	var dir := json_dir if json_dir != "" else default_json_dir()
	var p := dir.path_join(file + ".json")
	if not FileAccess.file_exists(p):
		push_warning("ItemCatalog: missing " + p)
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(p))
