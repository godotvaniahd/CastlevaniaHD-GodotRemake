# Headless test: godot --headless --path godot --script res://tests/characters/charlotte_spells_free_test.gd
# M2/22 Charlotte step 12: every spell object (ids 1861..1886: the 23 spells + the 3 DLC ones) cast at level 1 facing right and level 9 facing left, frees itself when the
# caster (player + spell host) is removed mid-flight: nothing is left in the world after 70 s, and the cast made at least one node (Heal makes its zone).
# suite-timeout: 900   (about 9 min alone: the Demonseed / Dark Inferno cases wait for the 60 s shot age)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

func _left(world: Node) -> Array:
	return world.get_children()

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	SePlayer.enabled = false
	Engine.max_physics_steps_per_frame = 64   # fixed 1 / 60 s ticks, just more of them per rendered frame: the test runs about 16 x faster than real time
	Engine.time_scale = 16.0
	var ids: Array = range(1861, 1887)
	if OS.get_cmdline_user_args().size() > 0:   # optional: -- 1880 1865 (ids to run)
		ids = []
		for a in OS.get_cmdline_user_args():
			ids.append(int(a))
	for id in ids:
		print("spell ", id)
		await _one(id, 1, 1)    # level 1 facing right, level 9 facing left (real-time cost: the 60 s shot age cases dominate)
		await _one(id, 9, -1)
	th.finish()

func _one(id: int, lvl: int, facing: int) -> void:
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
	p.facing = facing
	world.add_child(p)
	var save := SaveData.new()
	CharacterRegistry.kit(7).build(p, null, save)
	await physics_frame
	await physics_frame
	var spells := p.soul as CharlotteSpells
	spells.world = world
	save.set_count(id, lvl)
	spells.spells = [id, 0, 0, 0]
	p.mp = 200.0; p.max_mp = 200.0
	var n0 := world.get_child_count()
	var ok := spells.request(CharacterSpells.SLOT_B)
	var tag := "%d L%d f%d" % [id, lvl, facing]
	th.check_eq(tag + " cast accepted", ok, true)
	var made := 0
	for i in 40:
		await physics_frame
		made = maxi(made, world.get_child_count() - n0)   # a short-lived shot (Raging Fire) can be gone again at frame 40
	th.check_eq(tag + " made nodes", made > 0 or id == CharlotteShot.HEAL, true)
	p.queue_free()   # the caster goes away mid-flight
	var left := -1
	for i in 4200:
		await physics_frame
		if _left(world).is_empty():
			left = i
			break
	if left < 0:
		th.fail(str(tag), str(": leftovers after 70 s: ") + str(_left(world).map(func(c): return c.get_class() + ":" + str(c.get_script().resource_path.get_file() if c.get_script() else ""))))
	world.queue_free()
	await process_frame
