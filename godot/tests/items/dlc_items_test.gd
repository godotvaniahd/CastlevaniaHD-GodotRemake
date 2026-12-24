# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/dlc_items_test.gd
# DLC item rows (docs/DLC_IDS.md, DLC_TABLES.md): ids, names, kinds, no collision with base rows, not sold in the shop (roadmap M1/73 "DLC rows").
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/useset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	if not FileAccess.file_exists(ItemCatalog.default_json_dir().path_join("weaponset_dlc_named.json")) and ItemCatalog.json_dir == "":
		print("SKIP no DLC item json (run tools/rebuild_assets.mjs --dlc-only)")
		quit(0)
		return
	# Known rows (DLC_IDS.md section 6): id -> [name, kind]
	var known := {
		186: ["Alucard Sword +1", 3], 195: ["Pulse Blade", 3], 194: ["Vampire Killer", 3], 782: ["Simon's Cloak", 4], 800: ["Bishamon Raiment", 4],
		1563: ["Javelin", 5], 1570: ["Throwing Star", 5], 1704: ["Fish Head", 6], 1740: ["Chimyriad", 6], 1884: ["R. Fireball", 8],
		2066: ["Globus", 9], 2383: ["Philosopher's Stone", 13], 2384: ["R. Meat Strip", 13], 7330: ["", 14], 7331: ["R. Moai", 14], 7332: ["Facade Card", 14],
	}
	for id in known:
		var d := ItemDef.of(id)
		th.check("id %d = %s" % [id, known[id][0]], d != null and d.item_name == known[id][0] and d.kind == known[id][1] and ItemCatalog.is_dlc(id), str(d.item_name if d else null))
	# Counts per kind (DLC_IDS.md): weapons 186-195, armour 782-800, subweapons 1563-1570, souls 1704-1740
	var counts := {3: [135, 10], 4: [231, 19], 5: [12, 8], 6: [53, 37], 8: [23, 3], 9: [5, 3], 13: [62, 2], 14: [9, 3]}
	for k in counts:
		var t := ItemCatalog.table(k)
		th.check("kind %d: %d base + %d DLC rows, all named" % [k, counts[k][0], counts[k][1]], ItemCatalog.base_count(k) == counts[k][0] and t.size() == counts[k][0] + counts[k][1] and _all_named(t, counts[k][0]))
	# Base ids unchanged and not DLC
	th.check("base rows unchanged: 56 Axe, 753 Tailcoat, 1674 Skeleton", ItemDef.of(56).item_name == "Axe" and not ItemCatalog.is_dlc(56) and not ItemCatalog.is_dlc(753) and not ItemCatalog.is_dlc(1674))
	# Typed fields on DLC rows
	var sw := ItemDef.of(186)
	th.check("Alucard Sword +1: attack 60, Alucard yes, Soma no", sw.weapon_attack() == 60 and sw.can_equip(2) and not sw.can_equip(1))
	var imp := ItemDef.of(783)
	th.check("Impervious Helm: head (class 1), effect type 28 value 80", imp.guard_class() == 1 and imp.guard_effect_type() == 28 and imp.guard_effect_value() == 80)
	var fish := ItemDef.of(1704)
	th.check("Fish Head: bullet soul", fish.is_bullet_soul())
	th.check("Gaibon (1708): guardian soul", ItemDef.of(1708).soul_type() == ItemDef.SOUL_GUARDIAN)
	# Not in the shop: price 0 and shop field 0 in the data, so the buy lists hold no DLC id
	var leak := 0
	for t in 7:
		for id in Shop.tab_ids(t):
			if ItemCatalog.is_dlc(id) and Shop.shop_field(id) != 0:
				leak += 1
	th.check("no DLC row has a shop field", leak == 0)
	var s := SaveData.new()
	for c in range(1, SaveData.CHARS + 1):
		for t in 7:
			for id in Shop.buy_ids(s, c, t):
				if ItemCatalog.is_dlc(id):
					leak += 1
	th.check("no DLC id in any buy list", leak == 0)
	th.finish()

func _all_named(t: Array, from: int) -> bool:
	for i in range(from, t.size()):
		if str(t[i].get("name", "")) == "":
			return false
	return true
