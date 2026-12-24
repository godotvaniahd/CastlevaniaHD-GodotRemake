# Headless test: godot --headless --path godot --script res://tests/stage/mover_grid_test.gd
# The lookup grid of StageHit (M6/01) against a plain walk over every object, with the real objects of chapter 1, while they move: point tests, short and long rays.
extends SceneTree
var th := TestHarness.new(self)

func _solid(h: StageHit, p: Vector2) -> bool:
	for m in h.movers:
		if m.active() and m.solid_kind() and (m.contains(p) if m.has_method("contains") else m.rect().has_point(p)):
			return true
	return false

func _cross(h: StageHit, a: Vector2, b: Vector2, bits: int) -> bool:
	for m in h.movers:
		if not m.active() or ((3 if m.solid_kind() else 1) & bits) == 0:
			continue
		var r: Rect2 = m.rect()
		if r.has_point(a) or r.has_point(b): return true
		for e in [[r.position, Vector2(r.size.x, 0)], [r.position, Vector2(0, r.size.y)], [r.end, Vector2(-r.size.x, 0)], [r.end, Vector2(0, -r.size.y)]]:   # the edges as _movers_cross walks them
			if Geometry2D.segment_intersects_segment(a, b, e[0], e[0] + e[1]) != null: return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	create_timer(80.0).timeout.connect(func() -> void: th.check("watchdog", false); th.finish())
	GameInput.setup()
	await th.setup()
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_00", [{"char": 0, "color": 0}], 0)
	var h: StageHit = l.objs.hit
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := []
	var hits := 0
	for f in 90:
		await physics_frame
		for m in h.movers:
			var r: Rect2 = m.rect()
			for k in 6:
				var p := Vector2(int(r.position.x + rng.randf_range(-40.0, r.size.x + 40.0)), int(r.position.y + rng.randf_range(-40.0, r.size.y + 40.0)))
				var s := _solid(h, p)
				hits += int(s)
				if h.mover_solid(int(p.x), int(p.y)) != s: bad.append("point %s frame %d" % [p, f])
				var q := p + Vector2(int(rng.randf_range(-1.0, 1.0) * [8.0, 60.0, 700.0][k % 3]), int(rng.randf_range(-1.0, 1.0) * [8.0, 60.0, 700.0][k % 3]))
				for bits in [1, 2, 3]:
					if h._movers_cross(p, q, bits) != _cross(h, p, q, bits): bad.append("ray %s %s bits %d frame %d" % [p, q, bits, f])
	th.check("points and rays: the grid answers as the plain walk", bad.is_empty(), "%d wrong, %s" % [bad.size(), str(bad.slice(0, 3))])
	th.check("enough points were inside an object", hits > 1000, str(hits))
	host.queue_free()
	th.finish()
