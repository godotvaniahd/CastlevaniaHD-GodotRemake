# Character init 0x82224dd0: first pass (start equipment, once per save) and second pass (every call). Expected values are read from the exe:
# - count of Bare Knuckles (172) := 2 on every call (byte 0x494 = 1000 + 172: & 0xf | 0x20);
# - a slot whose item is not owned any more: slot bit set (record +0x28) -> 0x822248a8 (172 in the hands, else 0); bit clear -> the start item of the slot again (0x82224c80);
# - slot 14: the carried count is cut to the owned count.
# Callers: colour confirm, new game 0x82479490, main menu init 0x8243dd10 (every character of the player table).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var s := SaveData.new_game()
	th.check("new game: two Bare Knuckles", s.count(172) == 2, "%d" % s.count(172))
	th.check("new game: Soma's start slots stay", s.equip(1, 0) == 56 and s.equip(1, 1) == 56 and s.equip(1, 3) == 753 and s.equip(1, 8) == 1674)
	# Soma (0x7fff) loses his axe, coat and soul: hands -> 172, the others empty, nothing is given back
	s.set_count(56, 0); s.set_count(753, 0); s.set_count(1674, 0)
	s.init_character(1, ItemCatalog.START_EQUIPMENT["Soma"])
	th.check("Soma, items gone: hands 172 / 172, body and B empty", [s.equip(1, 0), s.equip(1, 1), s.equip(1, 3), s.equip(1, 8)] == [172, 172, 0, 0], str([s.equip(1, 0), s.equip(1, 1), s.equip(1, 3), s.equip(1, 8)]))
	th.check("Soma, items gone: not given back", s.count(56) == 0 and s.count(753) == 0 and s.count(1674) == 0)
	# Jonathan (0x4ffc): the hands and slot 12 have no empty value: the start item comes back; the body empties
	s.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
	th.check("Jonathan's start slots", s.equip(3, 0) == 174 and s.equip(3, 3) == 712 and s.equip(3, 12) == 2231 and s.count(174) == 1)
	s.set_count(174, 0); s.set_count(712, 0); s.set_count(2231, 0)
	s.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
	th.check("Jonathan, items gone: whip and RB skill given back", s.equip(3, 0) == 174 and s.count(174) == 1 and s.equip(3, 12) == 2231 and s.count(2231) >= 1, "%d x%d, %d x%d" % [s.equip(3, 0), s.count(174), s.equip(3, 12), s.count(2231)])
	th.check("Jonathan, items gone: body armour slot empty", s.equip(3, 3) == 0 and s.count(712) == 0, str(s.equip(3, 3)))
	# owned items are left alone
	s.acquire(753, 1); s.set_equip(1, 3, 753)
	s.init_character(1, ItemCatalog.START_EQUIPMENT["Soma"])
	th.check("an owned item stays equipped", s.equip(1, 3) == 753 and s.count(753) == 1)
	# slot 14: carried count <= owned count
	var potion := 0
	for id in range(2300, 2400):
		if ItemCatalog.kind(id) == 13 and SaveData.cap(id) == 9: potion = id; break
	s.set_count(potion, 5); s.set_equip(1, 14, potion); s.set_use_count(1, 5)
	s.set_count(potion, 2)
	s.init_character(1, ItemCatalog.START_EQUIPMENT["Soma"])
	th.check("carried use items cut to the owned count", s.equip(1, 14) == potion and s.use_count(1) == 2, "%d" % s.use_count(1))
	# the slot bits are the ones of the character records
	for id in ItemCatalog.START_CHARACTERS:
		var d: CharacterDef = CharacterRegistry.kit(id).player_def()
		th.check("%s: slot bits of the record" % ItemCatalog.START_CHARACTERS[id][0], ItemCatalog.START_CHARACTERS[id][1] == d.slot_bits, "%x %x" % [ItemCatalog.START_CHARACTERS[id][1], d.slot_bits])
	# main menu init: every character is made ready
	SaveData.current().reset()
	var m: Node = load("res://ui/screens/main_menu.gd").new()
	root.add_child(m)
	await process_frame
	var c := SaveData.current()
	for id in ItemCatalog.START_CHARACTERS:
		var eq: Dictionary = ItemCatalog.START_EQUIPMENT[ItemCatalog.START_CHARACTERS[id][0]]
		th.check("main menu: %s has the start equipment" % ItemCatalog.START_CHARACTERS[id][0], c.char_initialized(id) and eq.keys().all(func(k: int) -> bool: return c.equip(id, k) == eq[k] and c.count(eq[k]) > 0))
	m.queue_free()
	th.finish()
