# Headless test: godot --headless --path godot --script res://tests/characters/attack_layer_test.gd
# Draw layer of the player attack objects (exe shot base 0x82481d60: layer 3, depth 24934 / 25000 + for the subweapons; 0x82485f88(obj, 5) = the front layer).
# They pass in front of props at depth 20000 (chandelier, bell, crates) and, on layer 5, in front of every shot. Spells are cast through the caster, as in play.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const FRONT_SPELLS := [1861, 1862, 1863, 1864, 1865, 1866, 1867, 1868, 1869, 1870, 1871, 1872, 1873, 1874, 1875, 1876, 1877, 1878, 1879, 1880, 1881, 1882, 1883]
## Script -> lowest z its objects may have
const WANT := {"charlotte_delta_spark": 30, "charlotte_demonseed": 30, "charlotte_featherblades": 30, "charlotte_flame_shot": 30, "charlotte_ice_fang": 30,
	"charlotte_ice_needle": 30, "charlotte_poison_spores": 30, "charlotte_raging_fire": 30, "charlotte_sickle_moon": 30, "charlotte_summon_shot": 30,
	"charlotte_thunderbolt": 30, "charlotte_energy_flow": 30, "charlotte_nightmare": 5, "charlotte_deathscythe": 5, "charlotte_acid_bubbles": -1000, "charlotte_heal": 6}

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	SePlayer.enabled = false
	var props := DrawOrder.layer_depth(3, 20000.0)
	var g := ShanoaGlyphShot.new()
	for e in [[ShanoaGlyphShot.IGNIS, DrawOrder.FRONT], [ShanoaGlyphShot.GRANDO, DrawOrder.EFFECT_ORTHO], [ShanoaGlyphShot.FULGUR, DrawOrder.FRONT], [ShanoaGlyphShot.NITESCO, DrawOrder.FRONT]]:
		g.setup_glyph(e[0], 1, 10.0, Vector2.ZERO)
		th.check("glyph %d layer" % e[0], g.z_index == e[1], str(g.z_index))
	g.free()
	th.check("Valmanway slash and nunchaku: layer 5 (0x8258f3f0, 0x82588400)", ["weapon_slash", "weapon_nunchaku"].all(func(n: String) -> bool: return FileAccess.get_file_as_string("res://characters/common/weapons/%s.gd" % n).contains("z_index = DrawOrder.FRONT")))
	var k := BelmontKnife.new()
	root.add_child(k)
	await process_frame
	th.check("subweapon in front of crates and chandeliers", k.z_index == DrawOrder.EFFECT_ORTHO and k.z_index > props, str(k.z_index))
	th.check("  its trail one step under it (0x8252b7e8: depth - 65.536)", k.trail != null and k.trail.z_index == DrawOrder.SHOT, str(k.trail.z_index if k.trail != null else -1))
	k.queue_free()
	var host := Node2D.new()
	root.add_child(host)
	var art := WeaponArtPart.new()
	art.play_frame(host, WeaponArtPart.COM, "com00", 0, 1)
	th.check("weapon art parts: layer 5", art.pivot.z_index == DrawOrder.FRONT)
	host.queue_free()
	var sp := BelmontHolyWaterSplash.spawn(root, Vector2(100, 100))
	await process_frame
	var m := sp.spr.material as ShaderMaterial
	var plain := OpdLoader.make_material(BelmontHolyWaterSplash.DIR)
	th.check("holy water splash is additive (0x8252aedc)", m == null or m.shader != plain.shader)
	var seen := {}
	for id in FRONT_SPELLS:   # every spell in its own world, side by side
		_one(id, seen)
	for i in 300:
		if _done == FRONT_SPELLS.size():
			break
		await process_frame
	for n in WANT:
		th.check("%s: z %s" % [n, str(seen.get(n, "not seen"))], seen.has(n) and seen[n] >= int(WANT[n]))
	th.check("Acidic Bubbles: depth 1.1 = behind every character (0x824ab7b8)", seen.get("charlotte_acid_bubbles") == DrawOrder.ENEMY_BACK, str(seen.get("charlotte_acid_bubbles")))
	var flights := []
	for type in [0, 1, 4]:   # +0x3ac > 1 and timer > duration (0x824fdcc0): two loops of the ball anim (19 / 59.94 s each)
		var tb := CharlotteThunderbolt.make(1, 10.0, Vector2(300, 200), type)
		tb.set_physics_process(false)
		root.add_child(tb)
		var n := 0
		for q in 120:
			tb.step(1.0 / 60.0)
			n += 1 if tb.state == 3 else 0
		flights.append(n / 60.0)
		tb.free()
	th.check("Thunderbolt flight: 0.63 s at levels 1 and 2, its duration from level 3 on", absf(flights[0] - 0.64) < 0.03 and absf(flights[1] - 0.64) < 0.03 and absf(flights[2] - 0.9) < 0.03, str(flights))
	var puff := CharlotteFlameShot.Trail.make(true, Vector2.ZERO, 0.0, DrawOrder.FRONT)
	var fire := CharlotteFlameShot.Trail.make(false, Vector2.ZERO, 0.0, DrawOrder.FRONT)
	th.check("Flame Shot trail: smoke behind the flame (depth - 0.001, 0x824cb960), sparks in front (0x824cbc50)", puff.z_index < DrawOrder.FRONT and fire.z_index > DrawOrder.FRONT, "%d %d" % [puff.z_index, fire.z_index])
	puff.free()
	fire.free()
	var wf_host := Node2D.new()
	root.add_child(wf_host)
	var wf := DaybreakShot.new()
	wf.setup_shot(DaybreakShot.FIRE, 1, Vector2(100, 100), Callable())
	wf_host.add_child(wf)
	wf.set_physics_process(false)
	wf._puff()
	var puffs := wf_host.get_children().filter(func(c: Node) -> bool: return c is ArtSparkle)
	th.check("Daybreak witch fire: its puffs are additive (+0x5b = 1, 0x825605e4)", puffs.size() == 1 and puffs[0].additive)
	wf_host.queue_free()
	var neb := WeaponNebula.new()
	neb.set_physics_process(false)
	root.add_child(neb)
	th.check("Nebula chain: depth 25000 (0x82586500)", neb.z_index == DrawOrder.EFFECT_ORTHO, str(neb.z_index))
	neb.queue_free()
	th.finish()

var _done := 0

func _one(id: int, seen: Dictionary) -> void:
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/charlotte/charlotte.tres")
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	world.add_child(p)
	var save := SaveData.new()
	CharacterRegistry.kit(7).build(p, null, save)
	await physics_frame
	await physics_frame
	var spells := p.soul as CharlotteSpells
	spells.world = world
	save.set_count(id, 5)
	spells.spells = [id, 0, 0, 0]
	p.mp = 200.0; p.max_mp = 200.0
	spells.request(CharacterSpells.SLOT_B)
	for i in 60:
		await physics_frame
		for c in world.get_children():
			var s: Script = c.get_script()
			if s == null or not (c is Node2D):
				continue
			var n := s.resource_path.get_file().get_basename()
			if WANT.has(n) and c.z_index != 0:
				seen[n] = mini(int(seen.get(n, 1000)), c.z_index)
	world.queue_free()
	_done += 1
