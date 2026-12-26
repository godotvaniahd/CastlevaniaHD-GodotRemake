# Weapon ATK of a weaponset row for a character (0x8245d178), used by the swing and by every page that shows ATK (GrimoireStats, 0x8245d9a0):
#   min + (max - min) x sum(level) / (9 n) over the character's own skill list (0x8245d320; base record +0x314 / +0x316 / +0x31c), capped at max;
#   row 0x13 Badelaire: min + (max - min) x 0.010101 x whole hours of this character's play time instead (99 h = max).
# Only 12 rows have max > min: Confodere, Badelaire, Doves, Belnades Staff, Book of Binding, both Vampire Killers, Lapiste, Pneuma, the two Custos, Pulse Blade.
class_name WeaponGrowth extends RefCounted
const BADELAIRE := 0x13
const PER_HOUR := 0.010101        # 0x821dfc54
const MAX_LEVEL := 9
static var _ids := {}             # char id -> its skill list

## Global item ids of the character's skill list: player_default.def for the base characters, the DLC player_<name>.def (dlc_characters.json) for the others.
static func skill_ids(char_id: int) -> Array:
	if _ids.has(char_id):
		return _ids[char_id]
	var out: Array = []
	var d: CharacterDef = CharacterRegistry.kit(char_id).player_def() if CharacterRegistry.has(char_id) else null
	if d != null:
		var base = _json("player_default.json")
		if base != null:
			for c in base.chars:
				if str(c.name) == d.key:
					out = c.ids.map(func(i): return int(i))
		var dlc = _json("dlc_characters.json") if out.is_empty() else null
		if dlc != null:
			for c in dlc.characters:
				var dd = c.get("defData", null)
				if dd != null and int(dd.get("charId", 0)) == char_id:
					for e in dd.get("skillIds", []):
						out.append(int(e.id))
	_ids[char_id] = out
	return out

# A decoded table from the json folder, else from the repo's assets/json (the packaged copy holds only the tables the game reads at run time).
static func _json(file: String) -> Variant:
	var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
	for d in [dir, ProjectSettings.globalize_path("res://").path_join("../assets/json")]:
		var path: String = d.path_join(file)
		if FileAccess.file_exists(path):
			return JSON.parse_string(FileAccess.get_file_as_string(path))
	return null

## sum(level, at most 9 each) / (9 n), 0 without a save or a list.
static func share(save: SaveData, char_id: int) -> float:
	var ids := skill_ids(char_id)
	if save == null or ids.is_empty():
		return 0.0
	var sum := 0
	for id in ids:
		sum += mini(save.skill_level(char_id, id), MAX_LEVEL)
	return float(sum) / (ids.size() * MAX_LEVEL)

static func atk(save: SaveData, char_id: int, row: int, lo: float, hi: float) -> float:
	if hi <= lo or save == null:
		return lo
	var k := PER_HOUR * float(save.play_time(char_id) / 3600) if row == BADELAIRE else share(save, char_id)
	return minf(lo + (hi - lo) * k, hi)
