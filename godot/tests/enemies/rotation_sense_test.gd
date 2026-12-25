# Headless test: godot --headless --path godot --script res://tests/enemies/rotation_sense_test.gd
# Part angles of the game are counter-clockwise (0x823d69e0, FACTS "Sprite angle handedness"): Godot's rotation = -angle.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(20.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _go() -> void:
	for side in [1, -1]:
		var n := "right" if side > 0 else "left"
		# Axe Knight's axe 0x82499240: thrown right angle -= 0.3 per frame = clockwise
		var ax := EnemyAxe.new()
		root.add_child(ax)
		ax.launch(side, 1)
		ax.set_physics_process(false)
		for i in 3: ax._physics_process(DT)
		th.check("axe thrown %s turns %s" % [n, "clockwise" if side > 0 else "counter-clockwise"], ax.spr != null and signf(ax.spr.rotation) == side, str(ax.spr.rotation if ax.spr else null))
		ax.queue_free()
		# Harpy's knife 0x824d7a60: +0.5 per frame flying right, the bounce -31.4 / s to the right
		var k := EnemyHarpyKnife.make(Vector2.ZERO, Vector2(side, 1), 1.0)
		root.add_child(k)
		k.set_physics_process(false)
		k._physics_process(DT)
		var r0 := k.rotation
		k._physics_process(DT)
		th.check("knife flying %s turns %s" % [n, "counter-clockwise" if side > 0 else "clockwise"], is_equal_approx(k.rotation - r0, -0.5 * side), str(k.rotation - r0))
		k._bounce(side)
		r0 = k.rotation
		k._physics_process(DT)
		th.check("knife bouncing off %s turns %s" % [n, "clockwise" if side > 0 else "counter-clockwise"], signf(k.rotation - r0) == side, str(k.rotation - r0))
		k.queue_free()
		# Harpy 0x822d3590 state 5: angle -= v d (sub 3), then + 0.3 d per frame (sub 4); death (t - 0.5) d 2
		var h := EnemyHarpy.new()
		root.add_child(h)
		h.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), null)
		h.set_physics_process(false)
		h.facing = side
		h.tilt = -0.4 * side
		if h.has_method("_show_tilt"): h.call("_show_tilt")
		else: h.rotation = h.tilt   # before the fix
		th.check("Harpy facing %s leans %s before the throw" % [n, "clockwise" if side > 0 else "counter-clockwise"], signf(h.rotation) == side, str(h.rotation))
		h.queue_free()
	th.finish()
