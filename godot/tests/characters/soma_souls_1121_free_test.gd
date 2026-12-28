# Headless test: godot --headless --path godot --script res://tests/characters/soma_souls_1121_free_test.gd
# M2/22 step 12 (Soma souls, 2026-11-21): every object the new soul casts make (SO-S1..S14 shared Charlotte / Alucard objects, SO-E1..E6, SO-D1 / D2) frees itself once the caster
# (player + soul host) is removed mid-flight: cast at level 1 facing right and level 9 facing left, the caster leaves after 0.5 s, and nothing may be left in the world after 70 s.
# suite-timeout: 600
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
	var locals: Array = SomaSoulCharlotte.LOCALS.duplicate()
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
	# Persephone (RB guardian)
	for k in 2:
		var st2 := Stub.new()
		st2.position = Vector2(x, 400)
		x += 40.0
		st2.facing = 1 if k == 0 else -1
		world.add_child(st2)
		var so := SomaSouls.new()
		so.absorbed[_key(0x29)] = 1 if k == 0 else 9
		so.equip_guardian(_key(0x29))
		var g := SomaGuardian.new()
		st2.add_child(g)   # the driver lives under the player, as in the game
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
	var left := world.get_children().filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion())
	for n in left:
		th.fail("left in the world after", str(snappedf(t, 0.1)) + str(" s: ") + str(n) + str(" ") + str(n.get_script().resource_path if n.get_script() != null else ""))
	th.finish()
