# A soul equipped in the save's equip words must be the soul the button uses. The DLC soul records carry a per-package text number as `id` that repeats the
# base souls' numbers (13 = Astarte and R. Zombie), so the slot has to hold SomaSouls.key_of_item, not that number.
# godot --headless --path godot --script res://tests/characters/soma_dlc_soul_slot_test.gd
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var th := TestHarness.new(self)
	var s := SaveData.new_game()
	s.init_all_characters()
	var base := int(ItemCatalog.THRESHOLDS[ItemDef.KIND_SOUL - 1])
	var n := ItemCatalog.table(ItemDef.KIND_SOUL).size()
	var n_base := ItemCatalog.base_count(ItemDef.KIND_SOUL)
	var wrong := {true: [], false: []}   # DLC?
	var tried := {true: 0, false: 0}
	for i in n:
		var id := base + i
		var d := ItemDef.of(id)
		if d == null or d.item_name == "": continue
		s.set_count(id, 2)
		var m := DebugInventoryModel.for_save(s, 1)
		var slot := -1
		for k in [8, 12, 13]:
			if m.slot_refusal(id, k) == "": slot = k
		if slot < 0: continue
		m.unequip_slot(slot)
		if not m.equip_slot(id, slot): continue
		var souls := SomaSouls.new()
		DebugInventoryModel.for_save(s, 1).apply_to(souls)
		var held: int = souls.bullet[0] if slot == 8 else (souls.guardian if slot == 12 else souls.enchant)
		tried[i >= n_base] += 1
		if held == 0 or SomaSouls.row(held) != d.row: wrong[i >= n_base].append("%s -> %s" % [d.item_name, SomaSouls.row(held).get("name", "nothing")])
	th.check("%d base souls: the slot holds that soul" % tried[false], tried[false] > 45 and wrong[false].is_empty(), str(wrong[false]))
	th.check("%d DLC souls: the slot holds that soul" % tried[true], tried[true] > 30 and wrong[true].is_empty(), str(wrong[true]))
	th.finish()
