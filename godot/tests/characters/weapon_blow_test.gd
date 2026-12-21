## Hand regions retain the nonzero flag but suppress negative speeds.
extends SceneTree

func _init() -> void:
	var th: TestHarness = TestHarness.new(self)
	var attack: CharacterAttack = CharacterAttack.new()
	attack.set_hands(ItemDef.of(188), ItemDef.of(189))
	for hand: int in 2:
		attack._load_hand(hand)
		th.check_eq("Custos hand %d" % hand, [attack.hand_defs[hand].row.o0c, attack.flags & 0x20000, attack.knock_speed], [-300.0, 0x20000, 0.0])
	attack._apply_flags(SomaAttack.AXE_FLAGS_RAW, SomaAttack.AXE_KNOCKBACK)
	th.check_eq("start axe restores positive speed", attack.knock_speed, 200.0)
	attack.spr.free()
	attack.free()
	th.finish()
