# BURIED-1: the enemies of 00_02 that stand on breakable flesh blocks. The set.dat loader 0x82594d80 makes every object first (cellController Init 0x82388330 -> factory
# 0x82377770 -> cell Init 0x82383c18 writes tile 3 at once), then the zones, then the enemies; their first-frame drop (0x82240cb0) runs in their first update, so its ray sees the blocks.
# Expected feet = the block's top edge from set.dat (the controller's y), not a value of the port.
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(120.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for hard in [false, true]:
		await _stage(hard)
	_lift()
	th.finish()

func _stage(hard: bool) -> void:
	var hit := StageHit.load_bin("res://assets/stage00_02/stage00_02_hit.bin")
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_02", [], hard)
	var tag := "hard" if hard else "normal"
	# [class, set.dat x, floor y = the y of the cellController under it]
	for w in [["axe_am", 2704, 928], ["axe_am", 2578, 928], ["axe_am", 1888, 1664], ["axe_am", 1758, 1664], ["minoHD", 2800, 1408]]:
		var found: EnemyBase = null
		for e in so.static_enemies:
			if is_instance_valid(e) and e.get_meta("set_name", "") == w[0] and absf(e.position.x - w[1]) < 40.0 and absf(e.position.y - w[2]) < 160.0:
				found = e
		if found == null:
			if not hard: th.check("%s %s at x %d exists" % [tag, w[0], w[1]], false)
			continue
		th.check("%s %s at x %d stands on the block: y %.1f, floor %d" % [tag, w[0], w[1], found.position.y, w[2]], absf(found.position.y - w[2]) <= 1.0)
	for e in so.static_enemies:
		var n := String(e.get_meta("set_name", ""))
		if is_instance_valid(e) and n != "eye" and StageObjects.EXE_DROP.has(n):
			th.check("%s %s at %s is not inside solid ground" % [tag, n, e.position], hit.tile_px(int(e.position.x), int(e.position.y) - 12) != 3)
	so.queue_free()
	await process_frame

func _lift() -> void:   # 0x82240cb0: y = hit y - P + floor probe 0x823c2d80, and that probe stops once its sum is below -16
	var hit := StageHit.new()
	hit.w = 4; hit.h = 20
	hit.data.resize(160)
	hit.data.fill(0)
	for ty in range(4, 16): hit.set_type(1, ty, 3)
	th.check("from above: on the top row (%.1f)" % BodyProbe.exe_drop(hit, Vector2(24, 40), 0.0), BodyProbe.exe_drop(hit, Vector2(24, 40), 0.0) == 64.0)
	th.check("inside, y 160: lifted 1 + 16 px only (%.1f)" % BodyProbe.exe_drop(hit, Vector2(24, 160), 0.0), BodyProbe.exe_drop(hit, Vector2(24, 160), 0.0) == 144.0)
