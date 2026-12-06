extends SceneTree
var th := TestHarness.new(self)

class ClockShot extends BelmontShot:
	func set_frame(_name: String, n: int) -> void:
		frame = n

func _init() -> void:
	GameInput.setup(); GameInput.menu_mode = 1; SePlayer.enabled = false
	await process_frame
	# A true state timer must not depend on a placeholder or authored animation length.
	for authored_ticks in [1.0, 10000.0]:
		var p := Node2D.new()
		var hymn := MariaSpells.new()
		hymn.player = p
		hymn._start_cast(); hymn.hymn_cast = true; hymn.cast_ticks = authored_ticks
		for frame in 283: hymn._cast_step(1.0 / 60.0)
		th.check("Hymn still active at 4.7167 seconds, animation length %s" % authored_ticks, hymn.casting)
		hymn._cast_step(1.0 / 60.0)
		th.check("Hymn ends on first update past 4.727 seconds, animation length %s" % authored_ticks, not hymn.casting)
		hymn.free(); p.free()
	var shot := ClockShot.new()
	shot._steps = [{"frame": 0, "dur": 2}, {"frame": 1, "dur": 3}, {"frame": 2, "dur": 4}]
	shot._anim_step(8.0 / 60.0, false)
	th.check("manual projectile animation uses native endpoint", shot.anim_done)
	th.check_near("manual projectile clock stops at tick 8 of 9", shot._tick, 8.0, 0.00001)
	th.check_eq("manual projectile endpoint selects final frame", shot.frame, 2)
	shot._tick = 0.0; shot._step = 0; shot.anim_done = false
	shot._anim_step(8.0 / 60.0, true)
	th.check("manual projectile loop remains active", not shot.anim_done)
	th.check_near("manual projectile loops at total minus one", shot._tick, 0.0, 0.00001)
	shot.spr.free()
	shot.free()
	var archer := SomaSoulSniper.new()
	archer.setup_soul(1, 1, 5.0)
	root.add_child(archer); archer.set_physics_process(false); archer.state = 2
	for frame in 80: archer.step(1.0 / 60.0)
	th.check("Sniper does not release at animation tick 80", not archer.fired)
	archer.step(1.0 / 60.0)
	th.check("Sniper releases at animation tick 81", archer.fired)
	if archer.last_arrow != null: archer.last_arrow.queue_free()
	archer.queue_free(); await process_frame
	th.finish()
