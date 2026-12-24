# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/equip_stats_apply_test.gd
# Equipment stats applied to Soma (roadmap M1/73): walk speed (Winged 50 / Heavy -20 via P.184 + P.188), slide (Slick), back-dash
# (Moonwalkers), Feather Gear damage x0.8 and strong flag, MP regen (t 6 / t 8), and the F4 menu sync. docs/EQUIPMENT_EFFECTS.md 3-4.
extends SceneTree
var th := TestHarness.new(self)

static func _guard_named(n: String) -> int:
	var t := ItemCatalog.table(4)
	for i in t.size():
		if str(t[i].get("name", "")) == n:
			return 551 + i
	return 0

func _fold(names: Array) -> Dictionary:
	var defs := []
	for n in names:
		defs.append(ItemDef.of(_guard_named(n)))
	return EquipStats.fold(defs)

func _mk() -> Player:
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	return p

# Walks right for 60 frames (1 s) and returns the x distance.
func _walk_1s(p: Player) -> float:
	p.script_in = Vector3(1, 0, 0)
	var x0 := p.fx
	for i in 60: await physics_frame
	p.script_in = Vector3.ZERO
	return p.fx - x0

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/useset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"   # worktree without generated assets (main checkout)
	await process_frame

	# --- Walk speed: 90 x (1 + 0.01 x (run max + Heavy Armor min)) ---
	var p := _mk()
	await physics_frame
	th.check("no armour: walk 90", absf(p.walk_speed() - 90.0) < 0.0001)
	p.apply_equip(_fold(["Chain Mail", "Wingtips"]))
	th.check_eq("slash resist adds worn guards", p.elem_resist()[0], 15)
	p.apply_equip(_fold(["Berserker Mail"]))
	th.check_eq("slash vulnerability stays signed", p.elem_resist()[0], -50)
	p.apply_equip(_fold(["Winged Boots"]))
	th.check("Winged Boots: walk 135", absf(p.walk_speed() - 135.0) < 0.0001, str(p.walk_speed()))
	var d := await _walk_1s(p)
	th.check("Winged Boots: 1 s walk covers 135 px", absf(d - 135.0) < 2.0, "d=%s" % d)
	p.apply_equip(_fold(["Heavy Armor"]))
	th.check("Heavy Armor: walk 72", absf(p.walk_speed() - 72.0) < 0.0001, str(p.walk_speed()))
	d = await _walk_1s(p)
	th.check("Heavy Armor: 1 s walk covers 72 px", absf(d - 72.0) < 2.0, "d=%s" % d)
	p.apply_equip(_fold(["Winged Boots", "Heavy Armor"]))
	th.check("Winged + Heavy: walk 117 (90 x 1.30)", absf(p.walk_speed() - 117.0) < 0.0001, str(p.walk_speed()))
	p.apply_equip({})
	th.check("empty fold: walk back to 90", absf(p.walk_speed() - 90.0) < 0.0001)
	p.queue_free()

	# --- Slide: 3 x 90 x (1 + 0.01 x Slick Boots 10) = 297 px/s (base 270) ---
	p = _mk()
	await physics_frame
	p.apply_equip(_fold(["Slick Boots"]))
	p.script_in = Vector3(0, 1, 1)   # jump + down on solid floor = slide (state 0xa)
	await physics_frame
	p.script_in = Vector3.ZERO
	th.check("slide starts", p.slide_t >= 0.0)
	th.check("Slick Boots: slide 297 px/s", absf(p.slide_vx - 297.0) < 0.01, str(p.slide_vx))
	p.queue_free()
	p = _mk()
	await physics_frame
	p.script_in = Vector3(0, 1, 1)
	await physics_frame
	p.script_in = Vector3.ZERO
	th.check("no boots: slide 270 px/s", absf(p.slide_vx - 270.0) < 0.01, str(p.slide_vx))
	p.queue_free()

	# --- Back-dash: vx -3 x 90 x (1 + 0.01 x Moonwalkers 20) = 324, brake 9 x 90 x 1.2 = 972 (one 60 Hz step: 16.2 px/s) ---
	p = _mk()
	await physics_frame
	p.apply_equip(_fold(["Moonwalkers"]))
	p.script_dash = true
	await physics_frame
	p.script_dash = false
	th.check("Moonwalkers: back-dash speed after one step 307.8", absf(absf(p.dash_vx) - 307.8) < 0.05, str(p.dash_vx))
	p.queue_free()
	p = _mk()
	await physics_frame
	p.script_dash = true
	await physics_frame
	p.script_dash = false
	th.check("no boots: back-dash speed after one step 256.5", absf(absf(p.dash_vx) - 256.5) < 0.05, str(p.dash_vx))
	p.queue_free()

	# --- Feather Gear: damage taken x0.8, strong hit flag (hit type 5/6 on the ground) ---
	p = _mk()
	await physics_frame
	var pd := PlayerDamage.new()
	pd.setup(p, null)
	p.hp = 300.0
	pd.take_hit(100.0, p.position.x + 40.0)   # enemy to the right: hit type 1 without Feather
	th.check("no Feather: 100 damage", absf(p.hp - 200.0) < 0.001, str(p.hp))
	th.check("no Feather: flinch type 1 (not strong)", pd.hit_type == 1, str(pd.hit_type))
	p.queue_free()
	p = _mk()
	await physics_frame
	p.apply_equip(_fold(["Feather Gear"]))
	pd = PlayerDamage.new()
	pd.setup(p, null)
	p.hp = 300.0
	pd.take_hit(100.0, p.position.x + 40.0)
	th.check("Feather Gear (-20): 100 damage -> 80", absf(p.hp - 220.0) < 0.001, str(p.hp))
	th.check("Feather Gear: strong hit type 5 on the ground", pd.hit_type == 5, str(pd.hit_type))
	p.queue_free()

	# --- MP regen: 1.0 + 0.2 x t6 (Sage 1 + Chaos 2 = 0.6) standing; t 8 adds 1/3 x value while moving ---
	p = _mk()
	await physics_frame
	p.apply_equip(_fold(["Sage Ring", "Chaos Ring"]))
	p.mp = 50.0
	for i in 60: await physics_frame
	th.check("Sage + Chaos: MP regen 1.6 /s", absf(p.mp - 51.6) < 0.05, str(p.mp))
	p.apply_equip({"stat": {8: 3}, "bonus": {}})   # walking bonus 3/3 = 1.0 /s (no item in the data has t 8)
	p.mp = 50.0
	p.script_in = Vector3(1, 0, 0)
	for i in 60: await physics_frame
	p.script_in = Vector3.ZERO
	th.check("t 8 while walking: MP regen 2.0 /s", absf(p.mp - 52.0) < 0.1, str(p.mp))
	p.queue_free()

	# --- Astral Ring (t 0x0f): the cost comes out of HP (floor 1), MP is kept ---
	p = _mk()
	await physics_frame
	p.apply_equip(_fold(["Astral Ring"]))
	p.hp = 100.0; p.mp = 80.0
	p.spend_mp(50.0)
	th.check("Astral Ring: cost paid from HP", absf(p.hp - 50.0) < 0.001 and absf(p.mp - 80.0) < 0.001, "hp=%s mp=%s" % [p.hp, p.mp])
	p.apply_equip({})
	th.check("Astral Ring off: flag cleared", not p.astral_ring)
	p.queue_free()

	# --- F4 menu sync: worn boots reach the player (DebugInventory._sync_equip) ---
	p = _mk()
	await physics_frame
	var m := DebugInventoryModel.for_soma()
	DebugInventory.model = m
	var boots := _guard_named("Winged Boots")
	m.add(boots)
	th.check("boots equip in the menu model", m.equip(boots))
	var inv := DebugInventory.new()
	inv.player = p
	inv._sync_equip()
	th.check("menu sync: Winged Boots worn -> walk 135", absf(p.walk_speed() - 135.0) < 0.0001, str(p.walk_speed()))
	m.unequip(boots)
	inv._sync_equip()
	th.check("menu sync: unequipped -> walk 90", absf(p.walk_speed() - 90.0) < 0.0001, str(p.walk_speed()))
	DebugInventory.model = null
	inv.free()
	p.queue_free()

	th.finish()
