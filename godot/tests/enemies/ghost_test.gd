# Headless test: godot --headless --path godot --script res://tests/enemies/ghost_test.gd   (docs/roadmap/M1/16)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(300, 100)
	root.add_child(target)
	var g := EnemyGhost.new()
	g.position = Vector2(100, 100)
	root.add_child(g)
	g.setup("res://assets/enemies/sf_bor", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sf_bor/enemy.json")), target)
	await physics_frame
	await physics_frame
	th.check("fades in from 0", g.modulate.a < 0.05, str(g.modulate.a))
	th.check("a faint ghost can be hit in a 10 px box and does no harm (0x40000008)", g.hurt_boxes().size() == 1 and g.hurt_boxes()[0].size == Vector2(10, 10) and g.contact_boxes().is_empty())
	for i in 260: await physics_frame
	th.check("opaque after 255 frames", g.modulate.a >= 0.99, str(g.modulate.a))
	th.check("far player: no chase", g.state == EnemyGhost.S_FADE, "state=%d" % g.state)
	th.check("fade drift stays around home, not toward the far player (V 2026-10-30)", g.position.distance_to(Vector2(100, 100)) < 120.0, str(g.position))
	target.position = g.position + Vector2(60 * g.facing, 0)   # in front: it notices nobody behind it
	for i in 5: await physics_frame
	th.check("near player (box 100): chase", g.state == EnemyGhost.S_CHASE, "state=%d" % g.state)
	var maxv := 0.0
	for i in 300:
		await physics_frame
		maxv = maxf(maxv, g.vel.length())
	th.check("speed <= 2*s near the player", maxv <= 40.01, str(maxv))
	th.finish()
