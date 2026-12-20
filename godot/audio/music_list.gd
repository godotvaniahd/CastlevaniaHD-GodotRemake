# Music Settings song list (exe 0x82599a20, sound manager [0x8291d9d0] +0xc; docs/menus/sound-settings.md MN-sound-settings-6, CONFIRMED unless tagged):
# the 17 base cues in table order 0x82103e88 (display text 12/n), then the songs of each DLC package with music (data/sound/bgmNN_def.dat,
# rebuilt into res://assets/json/bgm_dlc.json by tools/decode_dlc_tables.mjs; two-digit package order confirmed on PS3, Xbox follows mount order). Each entry's id = the FNV-1 32 hash
# of its cue name (0x825bff28); the save's Music Settings slots hold that hash.
class_name MusicList extends RefCounted

const BASE := [["BGM_1_1", 49], ["BGM_1_2", 50], ["BGM_1_3", 192], ["BGM_1_B1", 56], ["BGM_1_B2", 57], ["BGM_2_1", 193], ["BGM_2_2", 52],
	["BGM_2_3", 53], ["BGM_2_B1", 58], ["BGM_2_B2", 59], ["BGM_3_1", 194], ["BGM_3_2", 54], ["BGM_3_3", 55], ["BGM_3_B1", 60],
	["BGM_3_B2", 61], ["BGM_3_B3", 62], ["BGM_3_B4", 196]]
const TEXT_CAT := 12
const DLC_PATH := "res://assets/json/bgm_dlc.json"
static var _entries: Array = []
static var _by_hash: Dictionary = {}

# FNV-1 32 (0x825bff28): h = 0x811c9dc5, per byte h = h x 0x01000193, then h ^= byte
static func fnv1(s: String) -> int:
	var h := 0x811c9dc5
	for b in s.to_ascii_buffer():
		h = (h * 0x01000193) & 0xffffffff
		h ^= b
	return h

# [{cue, name, hash}] in list order
static func entries() -> Array:
	if _entries.is_empty():
		for e in BASE:
			_add(e[0], GameText.get_text(TEXT_CAT, e[1], e[0]))
		if FileAccess.file_exists(DLC_PATH):
			var d = JSON.parse_string(FileAccess.get_file_as_string(DLC_PATH))
			if d is Dictionary:
				for r in d.get("records", []):
					_add(String(r.cue), String(r.name) if r.get("name") != null else String(r.cue))
	return _entries

static func _add(cue: String, name: String) -> void:
	var h := fnv1(cue)
	_by_hash[h] = _entries.size()
	_entries.append({"cue": cue, "name": name, "hash": h})

static func count() -> int:
	return entries().size()

static func index_of(h: int) -> int:   # 0x82599228; -1 when the hash is not a listed song
	entries()
	return int(_by_hash.get(h, -1))

static func cue_of(h: int) -> String:
	var i := index_of(h)
	return String(_entries[i].cue) if i >= 0 else ""
