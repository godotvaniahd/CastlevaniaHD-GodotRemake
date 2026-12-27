# Mimic 0x82335ab0, state 3 (0x82335df8): the path test also runs in the update that turns a hop into a charge: with a wall right ahead it brakes at once.
# godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/mimic_hop_test.gd
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var res := []
	for wall in [false, true]:
		var g := StageHit.new()
		g.w = 60; g.h = 40
		g.data = PackedByteArray(); g.data.resize(60 * 40 * 2)
		for i in 60: g.set_type(i, 19, 3)
		if wall:
			for i in 19: g.set_type(13, i, 3)
		var tp := Node2D.new()
		tp.position = Vector2(300, 290)
		var c := EnemyMimic.new()
		c.position = Vector2(200, 303)
		c.hit = g
		root.add_child(c)
		c.setup("res://assets/enemies/mimi00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/mimi00/enemy.json")), tp)
		c.set_physics_process(false)
		c.facing = 1
		c.state = EnemyMimic.S_HOP
		c._anim(2, false)
		c._wrapped = true
		c._think(1.0 / 60.0)
		res.append(c.state)
		c.free()
		tp.free()
	th.check_eq("hop end, player near: charge, or brake with a wall ahead", res, [EnemyMimic.S_CHARGE, EnemyMimic.S_BRAKE])
	th.finish()
