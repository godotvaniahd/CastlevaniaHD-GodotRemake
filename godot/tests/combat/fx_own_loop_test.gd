# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/combat/fx_own_loop_test.gd
# The effects share one picture table, but "loops" belongs to the single effect (exe: byte +0x1c of its own sprite, written by the start 0x823d1f10). Until 2026-12-28 the flag sat in the
# shared table: a one-shot spark ended the running flames of the same clip, and a flame made one-shot sparks stay for ever.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	await process_frame
	var h := Node2D.new()
	root.add_child(h)
	for clip in [5, 0x21, 0]:
		var flame := FxSprite.spawn(h, clip, Vector2.ZERO, true)
		var spark := FxSprite.spawn(h, clip, Vector2.ZERO, false)
		var flame2 := FxSprite.spawn(h, clip, Vector2.ZERO, true)
		var ticks := int(OpdLoader.clock_end_ticks(flame.sprite_frames, flame.animation))
		for i in ticks - 3: await physics_frame
		th.check("clip %d: the one-shot is still there before its end" % clip, is_instance_valid(spark))
		for i in 8: await physics_frame
		th.check("clip %d: the one-shot is gone after its %d ticks" % [clip, ticks], not is_instance_valid(spark))
		for i in ticks * 2: await physics_frame
		th.check("clip %d: both looping ones go on" % clip, is_instance_valid(flame) and is_instance_valid(flame2) and flame.is_playing() and flame2.is_playing())
		for c in h.get_children(): c.queue_free()
		await process_frame
	th.finish()
