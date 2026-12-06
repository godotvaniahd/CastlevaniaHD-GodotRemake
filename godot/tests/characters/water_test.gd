# Headless test: godot --headless --path godot --script res://tests/characters/water_test.gd   (docs/roadmap/M1/76, docs/gimmicks/sluice.md "Water volumes")
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var water: GimmickSluiceWater = so.nodes_by_index[52]
	var lever: LeverSwitch = so.nodes_by_index[50]
	th.check("one water body registered", so.waters.size() == 1)
	th.check("pool A is full at start", water.is_water(Vector2(1200, 1420)) and water.is_water(Vector2(1300, 1560)))
	th.check("outside the pool is dry", not water.is_water(Vector2(1100, 1500)) and not water.is_water(Vector2(1200, 1400)) and not water.is_water(Vector2(1200, 1570)))
	th.check("lower room B is dry at start", not water.is_water(Vector2(1500, 1890)))
	for i in 30: await physics_frame   # Mermen spawned in water enter the swim state on the first walk think (frame 1); the set.dat point is the pivot, so both pool Mermen have the head under the surface
	var mermen := 0
	var swimming := 0
	for e in so.static_enemies:
		if e is EnemyMerman:
			mermen += 1
			if e.state == EnemyMerman.A_SWIM: swimming += 1
	th.check("6 mermen, the 2 spawned in the pool swim, 4 on the lower floor walk", mermen == 6 and swimming == 2, "m=%d s=%d" % [mermen, swimming])
	lever.message()
	for i in 27: await physics_frame
	th.check("draining", water.state == 2)
	for i in 150: await physics_frame
	th.check("mid drain: surface moved down", water.level < 0.7 and water.level > 0.0 and not water.is_water(Vector2(1200, 1450)) and water.is_water(Vector2(1200, 1560)), "lv=%.2f" % water.level)
	th.check("mid drain: B is filling", water.fill > 0.3 and water.is_water(Vector2(1500, 1900)) and not water.is_water(Vector2(1500, 1780)), "fill=%.2f" % water.fill)
	for i in 250: await physics_frame
	th.check("drained: A dry, B full", water.level == 0.0 and not water.is_water(Vector2(1200, 1560)) and water.fill == 1.0 and water.is_water(Vector2(1500, 1780)))
	th.check("room B floor line counts as water (Mermen stand on y 1904)", water.is_water(Vector2(1500, 1904)) and not water.is_water(Vector2(1500, 1905)))
	th.check("drained pool A has no water, even on its floor line", not water.is_water(Vector2(1200, 1568)))
	for i in 60: await physics_frame
	var in_b_swim := 0
	var in_a_walk := 0
	for e in so.static_enemies:
		if e is EnemyMerman and not e.removed:
			if e.position.x >= 1296 and e.position.y > 1700 and e.state == EnemyMerman.A_SWIM: in_b_swim += 1
			if e.position.y < 1700 and e.state != EnemyMerman.A_SWIM: in_a_walk += 1
	th.check("the 4 Mermen in the flooded room B swim", in_b_swim >= 4, str(in_b_swim))
	th.check("the 2 Mermen of drained pool A stop swimming (walk / fall)", in_a_walk == 2, str(in_a_walk))
	var floor_ok := true
	for e in so.static_enemies:
		if e is EnemyMerman and e.position.y > 1904.5: floor_ok = false
	th.check("swimmers never sink into the floor", floor_ok)
	th.finish()
