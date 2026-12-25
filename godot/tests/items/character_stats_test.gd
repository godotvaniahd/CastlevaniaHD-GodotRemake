# Headless: godot --headless --path godot --script res://tests/items/character_stats_test.gd
# suite-timeout: 120
# Every character fights with his own record, and weapons / skills grow (M8/06 WEP-0, 2, 3, 4, SPL-1): the stat block 0x8245d9a0 starts from the base row
# 0x8245ce90 of player_default.def / player_<name>.def; weapon ATK 0x8245d178 (skill levels, Badelaire by play time); use counters 0x8245d008 / 0x823ca6d8 of
# Yoko's spirits and Maria's beasts. Live values are read from the real stage scene.
extends SceneTree
const WANT := {1: [5, 5, 5, 5, 5], 2: [6, 5, 5, 5, 4], 3: [5, 3, 7, 4, 6], 6: [5, 6, 5, 6, 3], 7: [4, 7, 3, 6, 5], 4: [7, 7, 4, 4, 5], 5: [8, 5, 5, 5, 4],
	9: [5, 6, 2, 6, 8], 8: [4, 8, 4, 6, 5], 10: [7, 7, 5, 4, 4], 11: [7, 7, 4, 5, 4]}   # char id -> STR INT CON MND LCK (player_default.def, DLC defData)
var th := TestHarness.new(self)

func _init() -> void:
	call_deferred("_run")

func _stats(p: Player) -> Array:
	return [int(p.attack.strength), int(p.soul.int_total), int(p.con + p.con_bonus), int(p.mnd + p.mnd_bonus), int(p.lck + p.lck_bonus)]

func _run() -> void:
	SaveData.path = OS.get_cache_dir().path_join("rchd_character_stats_test/savedata.rchd")   # never the player's save
	SePlayer.enabled = false
	var naked := {}
	for s in 8: naked[s] = 0
	naked[13] = 0
	for ch in WANT:
		SaveData.set_current(SaveData.new_game())
		SaveData._booted = true
		SaveData.current().init_all_characters()
		SaveData.sel_char = ch
		var g := GrimoireStats.compute(SaveData.current(), ch, naked)
		th.check_eq("char %d: page without gear" % ch, [g.STR, g.INT, g.CON, g.MND, g.LCK], WANT[ch])
		var worn := GrimoireStats.compute(SaveData.current(), ch)
		var main: Node = load("res://main/main.tscn").instantiate()
		root.add_child(main)
		await physics_frame
		await physics_frame
		th.check_eq("char %d: live = page" % ch, _stats(main.player), [worn.STR, worn.INT, worn.CON, worn.MND, worn.LCK])
		th.check_eq("char %d: page ATK = the swing's" % ch, worn.ATK, int(main.player.attack.hand_power(0)))
		main.free()
	var s := SaveData.new_game()
	s.init_all_characters()
	# growth of the weapon ATK
	var vk := ItemDef.of(174)
	for id in range(1551, 1563):
		s.set_count(id, 0)
	th.check_near("Vampire Killer without subweapons: 3", _atk(s, 3, vk), 3.0)
	for id in range(1551, 1563):
		s.set_count(id, 1)
		s.set_subweapon_counter(3, id, 99999)
	th.check_near("Vampire Killer, all 12 at level 9: 60", _atk(s, 3, vk), 60.0)
	th.check_eq("... the page: 60 + (60 / 64 + 0.25) x 5 = 65", GrimoireStats.compute(s, 3, _with(naked, 174)).ATK, 65)
	var bad := ItemDef.of(ItemCatalog.THRESHOLDS[2] + 0x13)
	for row in [[0, 30.0], [3599, 30.0], [3600, 30.303], [36000, 33.0303], [360000, 60.0]]:
		var s2 := SaveData.new_game()
		s2.add_play_time(1, row[0])
		th.check_near("Badelaire after %d s: %.2f" % row, _atk(s2, 1, bad), row[1], 0.001)
	# Yoko's spirits: 16 hits = level 2, the staff grows with them
	var yo := SaveData.new_game()
	yo.init_all_characters()
	for id in [2161, 2162, 2163]:
		yo.set_count(id, 1)
	var p := Player.new()
	p.save = yo
	root.add_child(p)
	p.set_physics_process(false)
	var kit := CharacterRegistry.kit(8)
	p.def = kit.player_def()
	var ysp := YokoSpells.new()
	p.add_child(ysp)
	var world := Node2D.new()
	root.add_child(world)
	ysp.setup_yoko(p, world, p.def, null, yo)
	th.check_eq("Holy Flames, new: level 1", ysp.level_of(2161), 1)
	var shot := Node2D.new()
	shot.set_meta("skill_id", 2161)
	for i in 15:
		ysp._on_shot_hit(shot, null)
	th.check_eq("after 15 hits: level 1, counter 15", [ysp.level_of(2161), yo.use_counter(8, 2161)], [1, 15])
	ysp._on_shot_hit(shot, null)
	th.check_eq("the 16th hit: level 2, damage type 1", [ysp.level_of(2161), ysp.type_of(2161)], [2, 1])
	p.equip_stat = {0x0c: 1}
	ysp._on_shot_hit(shot, null)
	th.check_eq("a Master Ring counts double", yo.use_counter(8, 2161), 18)
	yo.add_use_points(8, 2161, 99999)
	var staff := ItemDef.of(YokoAttack.STAFF_ID)
	th.check_near("staff with 9 / 1 / 1: 1 + 59 x 11 / 27", _atk(yo, 8, staff), 1.0 + 59.0 * 11.0 / 27.0)
	yo.add_use_points(8, 2162, 99999)
	yo.add_use_points(8, 2163, 99999)
	var ya := YokoAttack.new()
	p.add_child(ya)
	ya.setup_yoko(p, null, p.def)
	th.check_near("staff swing, all at 9: 60 + (60 / 64 + 0.25) x 4 = 64.75", ya.power(), 64.75)
	for id in [2211, 2212, 2213, 2215]:
		yo.set_count(id, 1)
		yo.add_use_points(9, id, 99999)
	th.check_near("Maria's doves, four beasts at 9: 38", _atk(yo, 9, ItemDef.of(128)), 38.0)
	shot.free()
	p.free()
	th.finish()

func _atk(s: SaveData, ch: int, d: ItemDef) -> float:
	return WeaponGrowth.atk(s, ch, d.local_index(), float(d.row.get("o1c", 0)), float(d.row.get("o1e", 0)))

func _with(w: Dictionary, id: int) -> Dictionary:
	var out := w.duplicate()
	out[0] = id
	return out
