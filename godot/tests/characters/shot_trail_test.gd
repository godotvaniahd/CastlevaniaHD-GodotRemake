# Headless test: godot --headless --path godot --script res://tests/characters/shot_trail_test.gd
# Afterimages of player shots found by the 2026-12-25 trail audit: Qing Long 0x8253bc48 (0.3, 1.0, 0.02), Delta Spark 0x82502a10 (0.2, 1.0, 0.05).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(30.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _trails() -> Array:
	return root.get_children().filter(func(c): return c is AfterimageTrail and not c.is_queued_for_deletion())

func _go() -> void:
	SePlayer.enabled = false
	for side in [1, -1]:
		var q := MariaQingLong.new()
		q.setup_qing_long(side, 0, 1.0, Vector2(300, 300))
		root.add_child(q)
		q.set_physics_process(false)
		for i in 20:
			q.step(DT)
			await process_frame
		var tr := _trails()
		th.check("Qing Long: one trail (0.3, 1.0, 0.02) behind him", tr.size() == 1 and is_equal_approx(tr[0].life, 0.3) and is_equal_approx(tr[0].interval, 0.02) and tr[0].z_index < q.z_index and tr[0].shown, str(tr.size()))
		if tr.size() == 1:
			th.check("it follows him, mirrored like him", tr[0].samples.size() > 1 and tr[0].samples[-1].pos.distance_to(q.position) < 12.0 and tr[0].samples[-1].fh == q.spr.flip_h, str(tr[0].samples.size()))
		q.stop_and_fade()
		q.step(DT)
		th.check("no new samples once he stops", tr.is_empty() or not tr[0].shown)
		q.queue_free()
		await create_timer(0.5).timeout
		th.check("the trail frees itself", _trails().is_empty(), str(_trails().size()))
		var d: CharlotteDeltaSpark = CharlotteDeltaSpark.make_cast(side, 1.0, Vector2(300, 300), 0)[0]
		root.add_child(d)
		d.set_physics_process(false)
		for i in 12:
			d.step(DT)
			await process_frame
		tr = _trails()
		th.check("Delta Spark: one trail (0.2, 1.0, 0.05), alpha 0x40", tr.size() == 1 and is_equal_approx(tr[0].life, 0.2) and is_equal_approx(tr[0].interval, 0.05) and tr[0].colour.a8 == 0x40, str(tr.size()))
		if tr.size() == 1:
			th.check("it turns with the spark", tr[0].samples.size() > 1 and is_equal_approx(tr[0].samples[-1].rot, d.parts[0].spr.rotation))
		for i in 60:
			if is_instance_valid(d) and not d.dead: d.step(DT)
		th.check("gone with the spark", d.dead and _trails().is_empty(), str(_trails().size()))
		d.queue_free()
		await process_frame
	th.finish()
