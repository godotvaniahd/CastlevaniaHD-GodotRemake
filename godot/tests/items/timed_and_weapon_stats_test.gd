# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/timed_and_weapon_stats_test.gd
# Roadmap M1/73 ITEM-2, 7, 8, 9, 11 and M9/01 PSY-1: weapon stat bonuses, day / night stones, timed food stats, timer order, Blessed Ankh, money roll.
extends SceneTree
var th := TestHarness.new(self)

func _use(local: int) -> ItemDef:   # use items are local index 0.. of kind 13; Philosopher's Stone 2383 = local 62
	return ItemDef.of(2321 + local)

func _weapon(name: String) -> int:
	for id in range(1, 3000):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.item_name == name:
			return id
	return 0

func _stone(t: int) -> ItemDef:
	for id in range(1, 3000):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_GUARD and d.guard_effect_type() == t:
			return d
	return null

func _food(p: Player) -> UseItem:
	for c in p.get_children():
		if c is UseItem and not c.is_queued_for_deletion():
			return c
	return null

func _run(u: UseItem, seconds: float) -> void:
	for i in int(roundf(seconds * 60.0)):
		if not u.is_queued_for_deletion():
			u._physics_process(1.0 / 60.0)

func _init() -> void:
	GameInput.setup()
	var save := SaveData.new_game()
	SaveData.set_current(save)
	# --- PSY-1
	var dur := _weapon("Durandal")
	var burt := _weapon("Burtgang")
	var geib := _weapon("Geiborg")
	th.check("weapon rows found", dur != 0 and burt != 0 and geib != 0, "%d %d %d" % [dur, burt, geib])
	var plain := GrimoireStats.compute(save, 1, {0: 0, 1: 0})
	var s := GrimoireStats.compute(save, 1, {0: dur, 1: dur})
	th.check("Durandal in both hands: INT 10, HP +3 once", s.INT == 10 and s.HP - plain.HP == 3, "%d %d" % [s.INT, s.HP - plain.HP])
	th.check("Burtgang CON 10", GrimoireStats.compute(save, 1, {0: burt, 1: 0}).CON == 10)
	th.check("two Burtgangs CON 15", GrimoireStats.compute(save, 1, {0: burt, 1: burt}).CON == 15)
	th.check("Geiborg max MP 110", GrimoireStats.compute(save, 1, {0: geib, 1: 0}).MP == 110)
	# --- ITEM-2
	var sun := _stone(EquipStats.DAY_T)
	var moon := _stone(EquipStats.NIGHT_T)
	var got := []
	for h in [5, 6, 17, 18]:
		got.append([int(EquipStats.fold([sun], h).bonus.LCK), int(EquipStats.fold([moon], h).bonus.STR)])
	th.check("Sunstone 6..17 h, Moonstone the rest", got == [[0, 2], [2, 0], [2, 0], [0, 2]], str(got))
	# --- live player
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var atk := SomaAttack.new()
	p.add_child(atk)
	atk.setup_default(p, so)
	p.attack = atk
	var soul := SomaSoulAttack.new()
	p.add_child(soul)
	soul.setup(p, so, [], atk)
	soul.souls.save = save
	p.soul = soul
	DebugInventory.model = null
	var menu := DebugInventory.create(soul.souls, p)
	root.add_child(menu)
	# --- ITEM-7
	var int0 := soul.intel()
	var lck0 := p.lck_bonus
	UseItem.apply_effect(p, _use(20))   # Licorice
	var a := _food(p)
	th.check("Licorice INT +3, LCK -3", is_equal_approx(soul.intel(), int0 + 3.0) and is_equal_approx(p.lck_bonus, lck0 - 3.0), "%s %s" % [soul.intel() - int0, p.lck_bonus - lck0])
	menu._sync_equip()
	th.check("an equipment change keeps them", is_equal_approx(soul.intel(), int0 + 3.0) and is_equal_approx(p.lck_bonus, lck0 - 3.0))
	UseItem.apply_effect(p, _use(15))   # Plain Donut INT +2
	th.check("a second food adds up", is_equal_approx(soul.intel(), int0 + 5.0))
	_run(a, 299.9)
	th.check("still there before 300 s", is_equal_approx(soul.intel(), int0 + 5.0))
	_run(a, 0.2)
	th.check("only the first ends at 300 s", is_equal_approx(soul.intel(), int0 + 2.0) and is_equal_approx(p.lck_bonus, lck0))
	menu._sync_equip()
	th.check("a rebuild after the end does not bring it back", is_equal_approx(soul.intel(), int0 + 2.0))
	_run(_food(p), 301.0)
	th.check("back to the start values", is_equal_approx(soul.intel(), int0))
	# --- ITEM-8
	p.mp = 0.0
	UseItem.apply_effect(p, _use(52))   # Milk: 2 MP every 3 s for 30 s
	_run(_food(p), 31.0)
	th.check("Milk gives 9 ticks = 18 MP", is_equal_approx(p.mp, 18.0), str(p.mp))
	p.mp = 0.0
	UseItem.apply_effect(p, _use(52))
	var m := _food(p)
	m._physics_process(3.5)
	m._physics_process(2.5)
	th.check("the remainder is kept", is_equal_approx(p.mp, 4.0), str(p.mp))
	m._physics_process(7.0)
	th.check("one tick per update", is_equal_approx(p.mp, 6.0), str(p.mp))
	UseItem.apply_effect(p, _use(20))
	p.hp = 0.0
	for c in p.get_children():
		if c is UseItem and not c.is_queued_for_deletion():
			c._physics_process(1.0 / 60.0)
	p.hp = 100.0
	th.check("death clears every entry", _food(p) == null and is_equal_approx(soul.intel(), int0) and is_equal_approx(p.lck_bonus, lck0))
	# --- ITEM-9
	p.equip_stat = {0x25: 30}
	var res := []
	for i in [0, 25, 15]:   # High Potion, Kiwi, Plain Donut
		p.hp = 1.0
		p.mp = 0.0
		UseItem.apply_effect(p, _use(i))
		res.append([int(p.hp) - 1, int(p.mp)])
	th.check("Ankh 30: High Potion 78 HP, Kiwi 40 MP, Plain Donut 39 / 39", res == [[78, 0], [0, 40], [39, 39]], str(res))
	# --- ITEM-11
	var r1 := RandomNumberGenerator.new()
	var r2 := RandomNumberGenerator.new()
	r1.seed = 7
	r2.seed = 7
	var same := true
	for i in 200:
		same = same and Pickup.roll(0, false, 0, 0, r1) == ((r2.randi() >> 4) & 0xff) % 3 + 1
	th.check("money roll uses bits 4..11", same)
	th.finish()
