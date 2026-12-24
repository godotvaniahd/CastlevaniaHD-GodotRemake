# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/item_catalog_test.gd   (docs/ITEM_CATALOG.md)
extends SceneTree
const Cat := preload("res://items/item_catalog.gd")
var th := TestHarness.new(self)

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/useset_named.json")):
		Cat.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"   # worktree without generated assets (main checkout)
	# kind boundaries: kind i starts at THRESHOLDS[i-1]; the id just below belongs to kind i-1
	var t: Array = Cat.THRESHOLDS
	var ok := Cat.kind(0) == 0 and Cat.kind(-1) == -1 and Cat.kind(100000) == 16
	for i in t.size():
		ok = ok and Cat.kind(t[i]) == i + 1 and Cat.kind(t[i] - 1) == i
	th.check("kind boundaries (16 thresholds)", ok)
	th.check("kind 3 weapon 51..550", Cat.kind(51) == 3 and Cat.kind(550) == 3 and Cat.kind(551) == 4)
	th.check("kind 12 martial 2221..2320", Cat.kind(2221) == 12 and Cat.kind(2320) == 12 and Cat.kind(2321) == 13)
	th.check("kind 15 personal 8321..8330", Cat.kind(8321) == 15 and Cat.kind(8330) == 15 and Cat.kind(8331) == 16)
	# local index = id - previous threshold
	th.check("local index", Cat.local_index(51) == 0 and Cat.local_index(174) == 123 and Cat.local_index(2065) == 4 and Cat.local_index(8322) == 1)
	# unidentified kinds stay unknown: no table, no row
	var unknown := {1: 5, 2: 45, 16: 9000}
	var unk_ok := true
	for k in unknown:
		unk_ok = unk_ok and not Cat.is_identified(k) and Cat.table(k).is_empty() and Cat.row(unknown[k]).is_empty()
		unk_ok = unk_ok and Cat.kind(unknown[k]) == k
	th.check("Yoko spirit rows (kind 10) and Maria beast rows (kind 11) have names, past the end empty", Cat.is_identified(10) and Cat.row(2161).get("name", "") == "Holy Flames" and Cat.row(2163).get("name", "") == "Holy Lightning" and Cat.row(2170).is_empty() and Cat.is_identified(11) and Cat.row(2211).get("name", "") == "Qing Long")
	th.check("kinds 1,2,16 unidentified; 13 = use items, 14 = specialset (Bell 7323)", unk_ok and Cat.is_identified(13) and Cat.row(2321).get("name", "") == "High Potion" and Cat.is_identified(14) and Cat.row(7323).get("name", "") == "Bell")
	th.check("kind 13 use items 2321..7320", Cat.kind(2321) == 13 and Cat.kind(7320) == 13 and Cat.kind(7321) == 14)
	th.check("id 0 (empty slot) has no row", Cat.kind(0) == 0 and Cat.row(0).is_empty())
	# a sample row per identified kind (name from the named table; start-equipment ids cross-checked against DATA_TABLES.md)
	var samples := {3: [56, "Axe"], 4: [753, "Tailcoat"], 5: [1551, "Knife"], 6: [1674, "Skeleton"], 7: [1852, "Summon Spirit"],
		8: [1869, "Fireball"], 9: [2065, "Magnes"], 12: [2231, "Guard"]}
	for k in samples:
		var id: int = samples[k][0]
		var r := Cat.row(id)
		th.check("kind %d sample %d = %s" % [k, id, samples[k][1]], Cat.kind(id) == k and r.get("name", "") == samples[k][1], str(r.get("name", "")))
	var ps := Cat.row(8321)
	th.check("kind 15 personal skill row 0 (no name table)", Cat.kind(8321) == 15 and ps.has("o02") and ps.get("o02", 0) == 211, str(ps))
	# every id in the start-equipment list resolves (empty slots excluded)
	var eq_ok := true
	var n := 0
	for who in Cat.START_EQUIPMENT:
		for slot in Cat.START_EQUIPMENT[who]:
			var id: int = Cat.START_EQUIPMENT[who][slot]
			n += 1
			var r := Cat.row(id)
			var named_ok := r.has("name") or Cat.kind(id) == 15
			eq_ok = eq_ok and Cat.is_identified(Cat.kind(id)) and not r.is_empty() and named_ok
			if not eq_ok: print("  unresolved ", who, " slot ", slot, " id ", id)
	th.check("start equipment resolves (%d ids)" % n, eq_ok and n == 55)   # 22 base + Julius 4 (M2/15) + Richter 4 (M2/16) + Simon 6 (M2/19) + Fuma 6 + Shanoa 4 + Charlotte 4 + Yoko 6 + Maria 8 (kinds 10 / 11 identified 2026-10-31)
	th.finish()
