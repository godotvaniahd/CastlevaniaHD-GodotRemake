# The flames over the Creature's fallen body: 0x8231a298 hands 0x8224f498 the rect (part + 30 f, part - 20, part - 10 f, part + 50) (f = facing); that starts a 0.8 s emitter of 30 at the
# rect's bottom centre, half as wide as the rect to each side, moving up at 1.25 x its height per second: a 40 px line that sweeps up over the whole body once.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for f: int in [1, -1]:
		var w := Node2D.new()
		root.add_child(w)
		var e := EnemyCreature.new()
		w.add_child(e)
		e.set_physics_process(false)
		var d := "res://assets/enemies/frank"
		e.setup(d, JSON.parse_string(FileAccess.get_file_as_string(d + "/enemy.json")), null, false)
		e.position = Vector2(500, 300)   # the feet; the part point is 45 px above
		e.facing = f
		e._chunk_flames()
		var b: FxBurst = null
		for c in w.get_children() + root.get_children():
			if c is FxBurst: b = c
		th.check("facing %d: one emitter" % f, b != null)
		if b == null: continue
		th.check("facing %d: starts at the bottom of the body, 10 px ahead" % f, b.position.is_equal_approx(Vector2(500 + 10 * f, 305)), str(b.position))
		th.check("facing %d: 20 px to each side" % f, is_equal_approx(b.box_half.x, 20.0), str(b.box_half))
		th.check("facing %d: rises 70 px in its 0.8 s" % f, is_equal_approx(b.drift.y, -87.5) and is_equal_approx(b.duration, 0.8), "%s %s" % [b.drift, b.duration])
		b.free()
		w.free()
	th.finish()
