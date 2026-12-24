# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/debug/debug_inventory_test.gd   (docs/DEBUG_INVENTORY.md)
extends SceneTree
const Model := preload("res://debug/debug_inventory_model.gd")
var th := TestHarness.new(self)

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"   # worktree without generated assets (main checkout)
	var souls := SomaSouls.new()
	var m := Model.for_soma()
	# start (save start equipment, SaveData.init_character): Axe once (two-handed, both hands), Tailcoat, Skeleton (soulset 38) on B; two Bare Knuckles are always owned (0x82224dd0)
	th.check("start bag = Soma start equipment", m.bag == [56, 172, 172, 753, 1674], str(m.bag))
	m.apply_to(souls)
	th.check("start soul slot B = soulset 38", souls.bullet[SomaSouls.SLOT_B] == SomaSouls.STARTING_BULLET and souls.bullet[1] == 0 and souls.enchant == 0, str(souls.bullet))
	th.check("start soul, Axe and Tailcoat are equipped", m.is_equipped(1674) and m.equipped.get(3, 0) == 56 and m.equipped.get(102, 0) == 753)
	# add: identified kinds accepted, empty / negative / kind 16 refused
	th.check("add weapon 56", m.add(56) and m.count(56) == 2)
	th.check("add dark magic 1852", m.add(1852) and m.bag.has(1852))
	th.check("add refuses 0, -5, 8331 (kind 16)", not m.add(0) and not m.add(-5) and not m.add(8331) and m.count(0) == 0)
	# equip a weapon: one per kind, the last one replaces
	th.check("equip weapon 56", m.unequip(56) and m.equip(56) and m.equipped[3] == 56 and m.is_equipped(56))
	th.check("equip same weapon again refused", not m.equip(56))
	th.check("equip item not in bag refused", not m.equip(9999) and not m.equipped.has(4))
	# soul kind 6: enchant row goes to the enchant slot
	var enchant_id := _find_soul(22, 0)
	th.check("found an enchant soul", enchant_id > 0, str(enchant_id))
	m.add(enchant_id)
	th.check("equip enchant soul -> enchant slot", m.equip(enchant_id) and m.enchant == enchant_id)
	m.apply_to(souls)
	th.check("enchant reaches SomaSouls as soulset id", souls.enchant == int(ItemCatalog.row(enchant_id).id))
	# bullet souls: explicit slots 1..3 (Up, Side, Down); Enter (slot -1) = B; an explicit slot replaces what is there
	var bullets := _find_souls(21, 1674)
	for i in 4:
		m.add(bullets[i])
	th.check("equip bullet soul 1 -> slot 1", m.equip(bullets[0], 1) and m.bullet[1] == bullets[0], m.refusal)
	th.check("equip bullet soul 2 -> slot 2", m.equip(bullets[1], 2) and m.bullet[2] == bullets[1], m.refusal)
	th.check("equip bullet soul 3 -> slot 3", m.equip(bullets[2], 3) and m.bullet[3] == bullets[2], m.refusal)
	th.check("explicit slot replaces", m.equip(bullets[3], 1) and m.bullet[1] == bullets[3] and not m.is_equipped(bullets[0]))
	m.unequip(enchant_id)
	th.check("enchant soul refused in a bullet slot", not m.equip(enchant_id, 2) and m.refusal != "", m.refusal)
	m.apply_to(souls)
	th.check("bullet slots reach SomaSouls", souls.bullet[1] == int(ItemCatalog.row(bullets[3]).id) and souls.bullet_count() == 4, str(souls.bullet))
	# remove: a second copy keeps the equip, the last copy takes it off
	# weapon 56 has 2 copies: the equip stays until the last copy goes
	th.check("remove copy 1 of 2 keeps weapon 56 equipped", m.remove(56) and m.count(56) == 1 and m.equipped[3] == 56)
	th.check("remove last copy unequips weapon 56", m.remove(56) and m.count(56) == 0 and not m.equipped.has(3))
	th.check("remove soul in slot clears the slot", m.remove(1674) and m.bullet[0] == 0)
	th.check("remove refuses an item not in the bag", not m.remove(1674) and not m.remove(9999))
	m.apply_to(souls)
	th.check("cleared slot is empty in SomaSouls", souls.bullet[0] == 0 and souls.bullet_count() == 3, str(souls.bullet))
	th.check("unequip returns false when not equipped", not m.unequip(1852))
	# named rows and effects: the soul row carries a desc, unnamed kinds have no row
	th.check("row name Skeleton", ItemCatalog.row(1674).get("name", "") == "Skeleton")
	th.check("kind 15 has no name", not ItemCatalog.row(8321).has("name"))
	th.check("kind 2 add refused (count cap 0, 0x823c9800), no row", not m.add(45) and ItemCatalog.row(45).is_empty())
	# menu state (no viewport): open pauses the tree, Tab + Enter on the catalog adds a row, Esc closes
	DebugInventory.model = null
	var menu := DebugInventory.create(souls)
	root.add_child(menu)
	await process_frame   # the node joins the tree on the next frame
	menu._set_open(true)
	th.check("menu opens and pauses the tree", menu.open and menu.bg.visible and paused)
	var bag_before: int = DebugInventory.model.bag.size()
	menu._menu_key(KEY_TAB)
	menu._menu_key(KEY_ENTER)
	th.check("catalog Enter adds one copy", DebugInventory.model.bag.size() == bag_before + 1 and menu.text.text.contains("DEBUG INVENTORY"))
	menu._menu_key(KEY_ESCAPE)
	th.check("Esc closes and unpauses", not menu.open and not paused and not menu.bg.visible)
	# F4 closing must not un-pause while the F8 pause is on (audit 2026-11-28)
	var dt := DebugTime.create()
	root.add_child(dt)
	await process_frame
	dt.toggle_pause()
	menu._set_open(true)
	menu._set_open(false)
	th.check("F4 close keeps the F8 pause", paused and dt.paused)
	dt.toggle_pause()
	th.check("F8 resumes after F4 closed", not paused)
	dt.queue_free()
	await process_frame
	# Armour: one per guard class; accessories take two slots; a use item equips into its one kind slot
	var m2 := Model.for_soma()
	var coat := 753   # Tailcoat, class 2 (body) in the start loadout
	var boots := ItemCatalog.THRESHOLDS[3] + _named_index(4, "Winged Boots")   # guard 551 + index
	var ring_a := ItemCatalog.THRESHOLDS[3] + _named_index(4, "Sage Ring")
	var ring_b := ItemCatalog.THRESHOLDS[3] + _named_index(4, "Chaos Ring")
	var ring_c := ItemCatalog.THRESHOLDS[3] + _named_index(4, "Tough Ring")
	m2.add(boots); m2.add(ring_a); m2.add(ring_b); m2.add(ring_c)
	th.check("tailcoat starts in its body slot", m2.equipped.get(102, 0) == coat and not m2.equip(coat))
	th.check("boots equip into the legs slot (class 4)", m2.equip(boots) and m2.equipped.has(104))
	th.check("first accessory -> 105", m2.equip(ring_a) and m2.equipped.get(105, 0) == ring_a)
	th.check("second accessory -> 106", m2.equip(ring_b) and m2.equipped.get(106, 0) == ring_b)
	th.check("third accessory replaces 105", m2.equip(ring_c) and m2.equipped.get(105, 0) == ring_c and m2.equipped.get(106, 0) == ring_b)
	var fold := EquipStats.fold(m2.equipped_defs())
	th.check("worn fold: speed 50, MP regen 2 (Chaos), flinch 30 (Tough)", fold["stat"].get(1, 0) == 50 and fold["stat"].get(6, 0) == 2 and fold["stat"].get(0x17, 0) == 30, str(fold["stat"]))
	# a use item: kind 13 is one slot; a second use item replaces it
	var potion := 2321
	var remedy := 2326
	m2.add(potion); m2.add(remedy)
	th.check("use item equips into kind 13 slot", m2.equip(potion) and m2.equipped.get(13, 0) == potion)
	th.check("second use item replaces it", m2.equip(remedy) and m2.equipped.get(13, 0) == remedy and not m2.is_equipped(potion))
	th.check("use item stats: Remedy is cure only", ItemDef.of(remedy).use_type() == 3)
	th.finish()

# First soul of soulset o30 == type, skipping ids in skip (global ids = 1651 + table index).
# Local index of the named row of a kind's table (0 when missing).
static func _named_index(k: int, name: String) -> int:
	var t := ItemCatalog.table(k)
	for i in t.size():
		if str(t[i].get("name", "")) == name:
			return i
	return 0

static func _find_soul(type: int, skip: int) -> int:
	var t := ItemCatalog.table(6)
	for i in t.size():
		if int(t[i].get("o30", 0)) == type and 1651 + i != skip:
			return 1651 + i
	return 0

static func _find_souls(type: int, skip: int) -> Array:
	var out := []
	var t := ItemCatalog.table(6)
	for i in t.size():
		if int(t[i].get("o30", 0)) == type and 1651 + i != skip:
			out.append(1651 + i)
	return out
