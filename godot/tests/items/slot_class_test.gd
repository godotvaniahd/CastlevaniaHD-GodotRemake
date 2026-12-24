# Slot class of an item 0x823c96c8 and slot acceptance 0x8245a328 (docs/EQUIP_RULES.md 3): what the Grimoire lists and lets a character wear in B (8..11) and RB (12).
# Kinds 5 / 7 / 8 / 10 -> 8; glyph 9: local 4 (Magnes) -> 12, else 8; beast 11: local 3 (Xuan Wu) -> 12, else 8; martial art 12: local 2 and 10 -> 12, else none; personal skill 15 -> 12.
# Independent check: the start equipment of player_default.def / the DLC player_*.def obeys the same rule.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var s := SaveData.new_game()
	SaveData.set_current(s)
	s.init_all_characters()
	for c in ItemCatalog.START_CHARACTERS:
		var key: String = ItemCatalog.START_CHARACTERS[c][0]
		var m := DebugInventoryModel.for_save(s, c)
		for slot in range(8, 13):
			var id: int = ItemCatalog.START_EQUIPMENT[key].get(slot, 0)
			if id == 0: continue
			if ItemCatalog.kind(id) == 15:   # personal skills: class 12, but the character mask 0x823c98b0 returns 0 for kind 15: never in a list (their RB slot is switched off anyway)
				th.check("%s: personal skill %d is class 12, not in the list" % [key, id], DebugInventoryModel.slot_class(ItemDef.of(id)) == 12 and not id in m.candidates(slot))
				continue
			th.check("%s: start item %d is in the list of slot %d" % [key, id, slot], id in m.candidates(slot), m.slot_refusal(id, slot))
			var other := 12 if slot < 12 else 8
			th.check("%s: start item %d is not allowed in slot %d" % [key, id, other], m.slot_refusal(id, other) != "")
			th.check("%s: slot %d taken off" % [key, slot], m.unequip_slot(slot) and s.equip(c, slot) == 0)
			th.check("%s: slot %d put back on" % [key, slot], m.equip_slot(id, slot) and s.equip(c, slot) == id, "%s, holds %d" % [m.refusal, s.equip(c, slot)])
	# Shanoa: an owned glyph (Vol Fulgur ...) from the list to Up + B; the model reads the save back the same
	var glyph := ItemCatalog.THRESHOLDS[8] + 6
	s.acquire(glyph, 1)
	var sm := DebugInventoryModel.for_save(s, 6)
	th.check("Shanoa: a found glyph goes to Up + B", glyph in sm.candidates(9) and sm.equip_slot(glyph, 9) and s.equip(6, 9) == glyph, sm.refusal)
	th.check("Shanoa: one copy cannot sit on a second button", not sm.equip_slot(glyph, 11) and s.equip(6, 11) == 0 and s.equip(6, 9) == glyph)
	s.acquire(glyph, 1)
	th.check("Shanoa: a second copy can", sm.equip_slot(glyph, 11) and s.equip(6, 11) == glyph and s.equip(6, 9) == glyph)
	th.check("Shanoa: reloaded from the save", DebugInventoryModel.for_save(s, 6).word(11) == glyph)
	# martial arts other than 2 and 10 fit no slot
	var art := ItemCatalog.THRESHOLDS[11] + 3
	s.acquire(art, 1)
	th.check("Jonathan: another martial art fits neither B nor RB", DebugInventoryModel.for_save(s, 3).slot_refusal(art, 12) != "" and DebugInventoryModel.for_save(s, 3).slot_refusal(art, 8) != "")
	th.finish()
