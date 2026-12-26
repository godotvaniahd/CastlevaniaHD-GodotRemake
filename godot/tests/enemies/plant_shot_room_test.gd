# Headless: godot --headless --path godot --script res://tests/enemies/plant_shot_room_test.gd
# Man-eating Plant shots (docs/enemies/syoku.md "Shots"): flying into another room is no contact by itself (read 2026-12-25: 0x824823a0 asks the check
# 0x82482ac0 only for a tile or a room object at the probe point, and both classes leave +0x15e at 0), so the ball and the Demonseed fly on until a tile.
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:
	var root := Node2D.new()
	get_root().add_child(root)
	var wall := func(p: Vector2) -> bool: return p.x >= 300.0
	for free in [true, false]:
		var b := EnemySeedBall.make(Vector2(190, 100), 1, 80.0, 10.0)
		if not free:
			b.is_solid = wall
		root.add_child(b)
		var hit_x := INF
		for i in 120:
			b._physics_process(1.0 / 60.0)
			if b.hits >= 1 or b.dead:
				hit_x = b.position.x
				break
		if free:
			th.check("seed ball: 2 s across the room border without a tile, no contact", hit_x == INF and b.position.x > 325.0, "x %.1f hits %d" % [b.position.x, b.hits])
		else:
			th.check("seed ball: bounces at the wall", hit_x > 280.0 and hit_x < 302.0 and not b.dead, "x %.1f" % hit_x)
		b.queue_free()
	for free in [true, false]:
		var s: EnemyDemonseed = CharlotteDemonseed.make_cast(1, 10.0, Vector2(158, 106), 0, EnemyDemonseed)[0]
		var holder := Node2D.new()   # outside the scene tree: the test drives step() itself
		holder.add_child(s)
		s._ready()
		s.is_solid = Callable() if free else wall
		s.position = Vector2(195, 100)
		s.vel = Vector2(60, 0)
		var burst := INF
		for i in 180:
			s.vel = Vector2(60, 0)
			s.step(1.0 / 60.0)
			if s.dead:
				burst = s.position.x
				break
		if free:
			th.check("Demonseed: 180 px without a tile, no burst", burst == INF, "x %.1f" % s.position.x)
		else:
			th.check("Demonseed: bursts at the wall", burst > 280.0 and burst < 312.0, "x %.1f" % burst)
		holder.free()
	th.finish()
