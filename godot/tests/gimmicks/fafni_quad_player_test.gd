# Gergoth's floor after his stomp (docs/gimmicks/fafniFloor.md): two slanted quads (record 0x821e1948). A player on them stands on the slanted surface, walks over the
# notch and is never pushed sideways: with the bounding rects he was pushed into the rock beside the floor and stayed there (chaos_run, Survival, seed 9307).
# godot --headless --path godot --script res://tests/gimmicks/fafni_quad_player_test.gd
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var th := TestHarness.new(self)
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_00", [{"char": 1, "color": 0}], 0, false)
	var so: StageObjects = l.objs
	var p: Player = so.players[0]
	for i in 240: await physics_frame
	for e in so.all_enemies(): if is_instance_valid(e): e.process_mode = Node.PROCESS_MODE_DISABLED
	var floors := so.get_children().filter(func(c: Node) -> bool: return c is GimmickFafniFloor)
	floors.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.position.y < b.position.y)
	var f: GimmickFafniFloor = floors[0]
	var left := f.position.x
	var right := float(f.tx1 * 16)
	var y0 := f.position.y
	var impact := Vector2(roundf((left + right) * 0.5), y0)
	p.damage.stage_over = true
	f.message(1, impact)
	th.check("the stomp leaves two quads", f.quads.size() == 2)
	for start: Vector2 in [Vector2(left + 14, y0 - 2), Vector2(right - 14, y0 - 2), Vector2(impact.x - 60, y0 - 2)]:
		p.fx = start.x; p.fy = start.y; p.position = start.floor()
		var in_rock := 0
		var off := 0.0
		var span := [INF, -INF]
		for k in 4:
			var dir: String = (["left", "right", "right", "left"] if start.x < impact.x else ["right", "left", "left", "right"])[k]
			Input.action_press(dir)
			for i in 100:
				await physics_frame
				if so.hit.tile_px(int(p.position.x), int(p.position.y) - 8) == 3: in_rock += 1
				span = [minf(span[0], p.position.x), maxf(span[1], p.position.x)]
				if p.on_ground and i > 30:
					for q: GimmickFafniFloor.Quad in f.quads:
						if p.position.x > q.pts[0].x + 12 and p.position.x < q.pts[1].x - 28: off = maxf(off, absf(p.position.y - q.top_y(p.position.x)))
			Input.action_release(dir)
		th.check("from x %d: never inside the rock" % int(start.x), in_rock == 0, "%d frames, ends at %s" % [in_rock, p.position])
		th.check("from x %d: walks from end to end" % int(start.x), span[1] - span[0] > (right - left) * 0.6, "%.0f .. %.0f of %.0f .. %.0f" % [span[0], span[1], left, right])
		th.check("from x %d: his feet are on the slanted surface" % int(start.x), off <= 4.0, "%.1f px off" % off)
	th.finish()
