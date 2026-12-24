# Headless: godot --headless --path godot --script res://tests/enemies/white_dragon_detach_test.gd
# Regression (V 2026-11-02): after an attack the head must stay at the neck's tip (distance head <-> node 17 stays chain-like).
# RQ-wdrag-1: after a lunge the head glides back from the strike tip over 1 s, it does not jump.
extends SceneTree
var th := TestHarness.new(self)

var _step_max := 0.0   # largest head move in one frame of the 60 after a lunge
var _lunges := 0

func _run(facing: int) -> float:
	var target := Node2D.new()
	target.position = Vector2(500 + facing * 200, 260)
	root.add_child(target)
	var d := EnemyWhiteDragon.new()
	d.position = Vector2(500, 200)
	d.facing = facing
	d.is_solid = func(p: Vector2) -> bool: return p.x < 480.0 if facing > 0 else p.x > 520.0
	d.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(d)
	d.setup("res://assets/enemies/wdrag", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/wdrag/enemy.json")), target)
	await physics_frame
	await physics_frame
	var worst := 0.0
	var worst_f := 0
	var after := 0
	var was_frozen := false
	var last := d.head_world()
	for f in 2400:
		await physics_frame
		var now := d.head_world()
		if was_frozen and not d.frozen:
			after = 60
			_lunges += 1
		if after > 0:
			after -= 1
			_step_max = maxf(_step_max, now.distance_to(last))
		was_frozen = d.frozen
		last = now
		var gap := d.head_world().distance_to(d.world(17))
		if gap > worst:
			worst = gap
			worst_f = f
	print("facing ", facing, " worst head-node17 gap ", worst, " at frame ", worst_f)
	d.queue_free()
	target.queue_free()
	return worst

func _init() -> void:
	SePlayer.enabled = false
	for fc in [1, -1]:
		var w: float = await _run(fc)
		th.check("head stays on the neck, facing %d" % fc, w <= 40.0, "gap %s" % w)
	th.check("after a lunge the head moves less than 15 px per frame", _lunges > 0 and _step_max < 15.0, "%d lunges, worst %.1f px" % [_lunges, _step_max])
	th.finish()
