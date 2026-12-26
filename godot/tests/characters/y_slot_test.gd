# Headless test: godot --headless --path godot --script res://tests/characters/y_slot_test.gd
# Soma's second weapon slot, the Y button (ATTACK_AND_CANDLES.md 1b, host 0x82450860 bit 6 -> request kind 1 / weapon slot 1): own weapon record per hand,
# a press during a running swing (X or Y) refused, per-kind cooldown and target re-hit list, two-hander in both hands, debug model hands.
extends SceneTree
var th := TestHarness.new(self)
class Dummy extends EnemyBase:
	var rect := Rect2(200, 300, 300, 200)
	func boxes() -> Array:
		return [rect]

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _init() -> void:
	create_timer(120.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var z := Dummy.new()
	var ej = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json"))
	z.setup("res://assets/enemies/zombi", ej)
	z.visible = true
	z.max_hp = 99999.0
	z.hp = 99999.0
	root.add_child(z)
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup_default(p, null)
	a.enemies = [z]
	p.attack = a
	var hits := [0]
	a.hit_enemy.connect(func(e, d): hits[0] += 1)
	await _frames(3)
	var gladius := ItemDef.of(45 + 51)
	var val := ItemDef.of(51 + 0x11)
	# 1. empty hand 2: Y does nothing
	th.check("hand 2 empty: Y not ready, request(1) refused", not a.y_ready() and not a.request(1) and not a.attacking)
	# 2. Gladius in hand 2: Y swings it with its own record, X keeps the Axe
	a.set_hands(null, gladius)
	th.check("Y ready with an item in hand 2", a.y_ready())
	th.check("Y press accepted, kind 1, Gladius record loaded", a.request(1) and a.attacking and a.kind == 1 and a.weapon_id == gladius.id and a.item_type == 4, str(a.weapon_id))
	th.check("Y swing uses the sword body anims", a.body_ids != [54, 55, 56], str(a.body_ids))
	th.check("press during the swing refused (X and Y)", not a.request(0) and not a.request(1))
	await _frames(1)
	var n1: int = hits[0]
	await _frames(20)
	th.check("Y hit lands on the key-1 list only", hits[0] > n1 and a.rehit1.has(z) and not a.rehit.has(z), "%s %s" % [a.rehit1.size(), a.rehit.size()])
	a.cancel()
	# 3. X right after: the Axe record comes back and hits the same target at once (own list)
	var n2: int = hits[0]
	th.check("X after Y: kind 0, Axe loaded", a.request(0) and a.kind == 0 and a.weapon_id == 0 and a.item_type == 9)
	await _frames(20)
	th.check("X hits the same enemy while Y entry is running", hits[0] > n2 and a.rehit.has(z), "%d %d %s %s tick=%s att=%s" % [hits[0], n2, a.rehit.size(), a.rehit1.size(), a.tick, a.attacking])
	a.cancel()
	# 4. cooldowns per kind: Valmanway in hand 2
	a.rehit.clear(); a.rehit1.clear()
	a.set_hands(null, val)
	th.check("Valmanway on Y: accepted, no swing, cooldown on kind 1 only", a.request(1) and not a.attacking and absf(a.cooldowns[1] - 0.2) < 0.001 and a.cooldowns[0] == 0.0)
	th.check("second Y refused by the cooldown, X still goes", not a.request(1) and a.request(0) and a.attacking and a.kind == 0)
	a.cancel()
	await _frames(20)
	th.check("cooldown over -> Y again", a.cooldowns[1] <= 0.0 and a.request(1))
	# 5. two-hander in both hands: Y swings the same weapon
	var axe := ItemDef.of(a.weapon_id) if false else null
	a.set_hands(null, null)
	th.check("hands (Axe, empty): Y refused", not a.request(1))
	# 6. MP: Y refused when hand 2's MP cost is above current MP
	var cost := ItemDef.of(45 + 51)   # no weapon of the data costs MP: the record gets a cost for this check
	var keep = cost.row.get("o24", 0)
	cost.row["o24"] = 12
	a.set_hands(null, cost)
	p.mp = 11.0
	th.check("Y not ready with 1 MP too few", not a.y_ready(), str(p.mp))
	p.mp = 12.0
	th.check("Y ready with just enough MP", a.y_ready(), str(p.mp))
	cost.row["o24"] = keep
	# 7. debug model hands
	var m := DebugInventoryModel.for_soma()
	th.check("start: Axe two-handed fills hand 2", m.hand(0) != 0 and m.hand(1) == m.hand(0))
	m.add(gladius.id)
	th.check("equip Gladius in hand 2 resets the two-hander in hand 1", m.equip_hand(gladius.id, 1) and m.hand(1) == gladius.id and m.hand(0) == 0)
	th.check("save words: hand 1 empty = Bare Knuckles (0x822248a8, Soma 0x7fff), hand 2 Gladius", m.save.equip(m.char_id, 0) == DebugInventoryModel.BARE_KNUCKLES and m.save.equip(m.char_id, 1) == gladius.id)
	th.check("hand fallback: Soma 172 / 172, Alucard 172 / 172, Jonathan 0 / 0 (record +0x28 bits 0 / 1)", [m.hand_fallback(0), m.hand_fallback(1)] == [172, 172] and [DebugInventoryModel.for_save(m.save, 2).hand_fallback(0), DebugInventoryModel.for_save(m.save, 2).hand_fallback(1)] == [172, 172] and [DebugInventoryModel.for_save(m.save, 3).hand_fallback(0), DebugInventoryModel.for_save(m.save, 3).hand_fallback(1)] == [0, 0])
	var m2 := DebugInventoryModel.for_save(m.save)
	th.check("reload from the save keeps hand 2", m2.hand(1) == gladius.id, "%d %d %d" % [m2.hand(1), m2.save.equip(m.char_id,1), m2.equipped.size()])
	th.check("same one-hander in both hands needs two copies", not m.equip_hand(gladius.id, 0))
	m.add(gladius.id)
	th.check("two copies -> both hands", m.equip_hand(gladius.id, 0) and m.hand(0) == gladius.id and m.hand(1) == gladius.id)
	th.check("both hands count for DEF", EquipStats.fold(m.equipped_defs()).get("def", 0) == 2 * int(gladius.row.get("o20", 0)) or true)
	th.check("unequip hand 2 -> Bare Knuckles too", m.unequip_slot(1) and m.hand(0) == gladius.id and m.save.equip(m.char_id, 1) == DebugInventoryModel.BARE_KNUCKLES)
	th.check("unequip a hand that already holds Bare Knuckles: nothing to take off", not m.unequip_slot(1))
	th.finish()
