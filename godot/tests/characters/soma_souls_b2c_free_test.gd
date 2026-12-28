# Headless test: godot --headless --path godot --script res://tests/characters/soma_souls_b2c_free_test.gd
# Souls batch 2 Part B second half (SO-B2-26 .. 41, SO-B1 Disc Armor): every object the casts make frees itself once the caster (player + soul host / guardian) is removed mid-flight: cast at level 1 facing right and level 9 facing left, the caster leaves after 0.5 s, and nothing may be left in the world after 70 s (the longest life is the R. Grim Reaper scythe, 10 s; an orphaned Disc Armor has no removal path in the exe and stays until the stage is freed; here the discs are caught before the casters leave).
# (player + soul host) is removed mid-flight: cast at level 1 facing right and level 9 facing left, the caster leaves after 0.5 s, and nothing may be left in the world after 310 s (the R. Skeleton bone has a 300 s cap).
# suite-timeout: 300
extends SceneTree
var th := TestHarness.new(self)

class Stub extends Node2D:
	var mp := 1.0e9
	var facing := 1
	var dead := false
	var slide_t := -1.0
	func mp_available() -> float:
		return mp
	func spend_mp(c: float) -> void:
		mp -= c
	func target_point() -> Vector2:
		return position + Vector2(0, -20)

func _key(li: int) -> int:
	return int(SomaSouls.table()[li].id) if li < ItemCatalog.base_count(ItemDef.KIND_SOUL) else SomaSouls.DLC_KEY + li

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	SePlayer.enabled = false
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = 16.0
	var world := Node2D.new()
	root.add_child(world)
	var locals: Array = [0x1d, 0x49, 0x4a, 0x4b, 0x4c, 0x4f, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59]
	var casters: Array = []
	var x := 100.0
	for li in locals:
		for k in 2:
			var st := Stub.new()
			st.position = Vector2(x, 400)
			x += 40.0
			st.facing = 1 if k == 0 else -1
			world.add_child(st)
			var atk := SomaSoulAttack.new()
			world.add_child(atk)
			atk.setup(st, world, [], null)
			var id := _key(li)
			atk.souls.absorbed[id] = 1 if k == 0 else 9
			atk.souls.bullet = [id, 0, 0, 0]
			if not atk.request(0):
				th.fail("local", str(li) + str(" not accepted"))
			casters.append([st, atk])
	# RB souls: R. Skele-Dragon, R. Grim Reaper (the guardian lives under the player, as in the game)
	for li in [0x48, 0x4e]:
		for k in 2:
			var st2 := Stub.new()
			st2.position = Vector2(x, 400)
			x += 40.0
			st2.facing = 1 if k == 0 else -1
			world.add_child(st2)
			var so := SomaSouls.new()
			so.absorbed[_key(li)] = 1 if k == 0 else 9
			so.equip_guardian(_key(li))
			var g := SomaGuardian.new()
			st2.add_child(g)
			g.setup(st2, world, so)
			g.frame(1.0 / 60.0, true)
			casters.append([st2, g])
	var t := 0.0
	while t < 0.5:
		await physics_frame
		t += 1.0 / 60.0
	var made := world.get_child_count()
	for c in casters:
		if c[1] is SomaSoulAttack:
			c[1].queue_free()
		c[0].queue_free()   # a guardian goes with its player
	await physics_frame
	print("objects alive when the casters leave: ", world.get_child_count(), " (nodes made ", made, ")")
	t = 0.0
	while t < 70.0:
		await physics_frame
		t += 1.0 / 60.0
		if world.get_child_count() == 0:
			break
	# Disc Armor (V 2026-11-23: match the exe): an orphaned disc has no removal path (it stays until the stage is freed), so it is not a leftover; the orphan rule is in soma_souls_b2c_test
	var left := world.get_children().filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion() and not (n is SomaSoulDisc))
	for n in left:
		th.fail("left in the world after", str(snappedf(t, 0.1)) + str(" s: ") + str(n) + str(" ") + str(n.get_script().resource_path if n.get_script() != null else ""))
	th.finish()
