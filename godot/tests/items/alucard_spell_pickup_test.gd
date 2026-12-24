# Headless test: godot --headless --path godot --script res://tests/items/alucard_spell_pickup_test.gd
# Roadmap M2/06: end to end, how Alucard gets a spell and casts it: a dark magic pickup (kind 7, e.g. the Summon Spirit of the boss chest pool or a dropped
# Hellfire) is stored by the generic collect handler (0x82460f40 -> acquire +1), equipped on a B slot with the Grimoire rules (mask o2a:o2c bit 1, bullet
# slots 8..11), and cast from that slot. A second copy raises the spell level (0x823ca6d8 kind 7 = copies, cap 9). The hidden-spot specials (kind 14,
# 7326 / 7328) are only marked as seen: no exe code turns them into a spell, and the equip rules refuse kind 14 (CHARACTERS.md "How Alucard gets spells").
extends SceneTree
const FLOOR := 480
var th := TestHarness.new(self)

class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		return power

func _init() -> void:
	GameInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var save := SaveData.new_game()
	save.init_character(2, ItemCatalog.START_EQUIPMENT["Alucard"])   # first time Alucard: start gear (Summon Spirit level 1)
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 80; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	p.set("save", save)
	world.add_child(p)
	# 1. pickups: a dropped Hellfire (1853) goes through the generic collect (Pickup.apply = acquire +1), the hidden-spot special Hellfire (7328) is used on touch
	Pickup.apply(p, 1853)
	Pickup.apply(p, 7328)
	th.check("Hellfire pickup stored (1 copy)", save.count(1853) == 1, str(save.count(1853)))
	th.check("special 7328 (kind 14) used on touch: seen, never stored (0x82460f40 with message byte 1)", save.count(7328) == 0 and save.seen(7328))
	# 2. Grimoire equip rules (same model the Grimoire uses): the dark magic goes on Up+B (word 9), the special is refused
	var m := DebugInventoryModel.for_save(save, 2)
	th.check("Hellfire can be equipped on Up+B", m.equip_slot(1853, 9), m.refusal)
	var refused := not m.equip_slot(7328, 10)
	th.check("special 7328 cannot be equipped", refused, m.refusal)
	th.check("save word 9 holds Hellfire", save.equip(2, 9) == 1853, str(save.equip(2, 9)))
	# 3. cast from that slot
	var atk := AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	var sp := AlucardSpells.new()
	p.add_child(sp)
	sp.setup_alucard(p, world, p.def, atk, save)
	var d := Dummy.new()
	d.position = Vector2(600, FLOOR)
	world.add_child(d)
	sp.enemies = [d]
	p.soul = sp
	await physics_frame
	th.check("AlucardSpells sees Hellfire on Up+B", sp.spells[1] == 1853, str(sp.spells))
	th.check("Hellfire level 1 (one copy)", sp.level_of(1853) == 1)
	p.mp = 100.0
	p.facing = 1
	sp.script_b = 0
	th.check("Up+B cast accepted", sp.request(SomaSouls.SLOT_UP))
	await th.wait_for(func(): return not sp.shots.is_empty(), 60)
	th.check("three flames cast", sp.shots.size() == 3, str(sp.shots.size()))
	# 4. level and mastery: a second Hellfire copy = level 2; mastery = (start Summon Spirit 1 + Hellfire 2) / 45
	Pickup.apply(p, 1853)
	th.check("second copy = level 2", sp.level_of(1853) == 2)
	var mast := (save.count(1852) + 2) / 45.0
	th.check("mastery = levels / 45", absf(sp.mastery() - mast) < 0.0001, "%.4f vs %.4f" % [sp.mastery(), mast])
	var dmg := 8.0 + (48.0 - 8.0) * 0.125 * 1.0 * mast
	dmg += (dmg / 64.0 + 0.25) * sp.intel()
	th.check("Hellfire damage at level 2", absf(sp.spell_damage(1853) - dmg) < 0.001, "%.3f vs %.3f" % [sp.spell_damage(1853), dmg])
	th.finish()
