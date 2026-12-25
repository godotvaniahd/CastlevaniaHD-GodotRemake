# The first-frame drop table (StageObjects.EXE_DROP / EXE_RAY_DY) against the foot probe each class registers in its Init (0x82243ac0 / 0x82243b90), and the exact
# landing row of 0x82240cb0: the floor probe 0x823c2d80 returns -1 - (row in the cell), so the probe point P goes on the pixel ABOVE the first solid row.
# suite-timeout: 300
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(280.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var hit := StageHit.new()
	hit.w = 4; hit.h = 20
	hit.data.resize(160)
	hit.data.fill(0)
	for ty in range(4, 16): hit.set_type(1, ty, 3)
	# P = 7 below the origin (box bottom 8): P on row 63 (floor row 64) -> origin 56; a miss moves the origin 100 - P
	th.check_eq("P on the pixel above the floor row", BodyProbe.exe_drop(hit, Vector2(24, 20), 8.0) + 7.0, 63.0)
	th.check_eq("a miss: y + 100 - P", BodyProbe.exe_drop(hit, Vector2(40, 20), 8.0), 113.0)
	var d := EnemyDllBase.new()   # DLC enemies: probe = terrain.feet[0]
	d.hit = hit
	d.terrain.register_rect(-4, -20, 4, 8)
	d.position = Vector2(24, 20)
	d._first_drop()
	th.check_eq("DLC base: feet[0] on the pixel above the floor row", d.position.y + d.terrain.feet[0].y, 63.0)
	d.free()
	var seen := {}
	for st in ["00_01", "00_02", "00_03", "00_04", "00_05", "00_07"]:
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [st, st]), st, [], true)
		for e in so.static_enemies.duplicate():
			if not is_instance_valid(e):
				continue
			var n := String(e.get_meta("set_name", ""))
			if seen.has(n) or not StageObjects.EXE_DROP.has(n) or (StageObjects.EXE_NO_DROP_PARAM.has(n) and int(e.get("param")) == StageObjects.EXE_NO_DROP_PARAM[n]):
				continue
			e.active = true
			for k in 3:
				await physics_frame
			if not is_instance_valid(e):
				continue
			var own: Variant = e.get("terrain")
			var t: EnemyTerrain = e.exe_terrain if e.exe_terrain != null else own
			if t == null or t.feet[0] == Vector2.ZERO and t.n_feet == 0:
				continue
			var pt: float = e.exe_pt.y if e.exe_terrain != null else (e._pt().y - e.position.y if e.has_method("_pt") else (e.body().y - e.position.y if e is EnemyCaveTroll else 0.0))
			seen[n] = true
			th.check_eq("%s: drop = probe + 1" % n, StageObjects.EXE_DROP[n], pt + t.feet[0].y + 1.0)
			th.check_eq("%s: the ray starts at the exe point" % n, StageObjects.EXE_RAY_DY.get(n, 0.0), pt)
		so.queue_free()
		await process_frame
	print("classes: %s" % [seen.keys()])
	th.check("classes compared: %d" % seen.size(), seen.size() >= 22)
	th.finish()
