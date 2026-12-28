# Headless test: godot --headless --path godot --script res://tests/combat/step_sprite_test.gd
# StepSprite's short cut (the step stays inside the current frame) against the full walk PlayerBodyAnim.step: same frame and progress on every step, for even and
# odd frame times, rates, looping and not, and a frame / anim change from outside.
extends SceneTree
var th := TestHarness.new(self)

func _frames(durs: Array, loop: bool, fps: float) -> SpriteFrames:
	var sf := SpriteFrames.new()
	for n in [&"a", &"b"]:
		sf.add_animation(n)
		sf.set_animation_loop(n, loop)
		sf.set_animation_speed(n, fps)
		for d in durs:
			sf.add_frame(n, PlaceholderTexture2D.new(), d)
	return sf

func _init() -> void:
	await th.setup()
	var bad := []
	var short := 0
	for durs in [[3.0, 1.0, 7.0, 2.0], [100.0, 1.0], [4.0], [2.5, 3.5, 1.0], [5.0, 0.5], [1.0, 1.0, 1.0]]:
		for loop in [true, false]:
			for dt in [1.0 / 60.0, 1.0 / 144.0, 0.021]:
				for rate in [1.0, 1.5, 0.3]:
					var sf := _frames(durs, loop, 60.0)
					var s := StepSprite.new()
					s.sprite_frames = sf
					s.speed_scale = rate
					s.play(&"a")
					var r := AnimatedSprite2D.new()
					r.sprite_frames = sf
					r.speed_scale = rate
					var w := PlayerBodyAnim.new(r)
					w.play(&"a")
					for i in 400:
						if i == 150:   # jumped to another anim from outside
							s.play(&"b"); w.play(&"b")
						if i == 230:   # and to another frame
							s.set_frame_and_progress(0, 0.25); r.set_frame_and_progress(0, 0.25)
						var f0 := s.frame
						s._physics_process(dt)
						w.step(minf(dt, Player.DT_MAX))
						if s.frame == f0 and s._cd > 0.0: short += 1
						if s.frame != r.frame or absf(s.frame_progress - r.frame_progress) > 1e-5 or s.animation != r.animation:
							bad.append("%s loop %s dt %.4f x%.1f step %d: %d %.6f want %d %.6f" % [durs, loop, dt, rate, i, s.frame, s.frame_progress, r.frame, r.frame_progress])
							break
					s.free()
					r.free()
	th.check("same frame and progress as the full walk, every step", bad.is_empty(), str(bad.slice(0, 3)))
	th.check("the short cut was used", short > 5000, str(short))
	# a one-shot clip started again after its end runs from the first picture (0x8225cec0: an ended clip is no running one). The clock ends one tick before the last picture is over, so the
	# engine's play() did not count it as finished and left it standing on the last picture (2026-12-28: the sparkle of the book pedestal, Iron Maiden's blood, Puppet Master, Zombie)
	var again := StepSprite.new()
	again.sprite_frames = OpdLoader.load_object("res://assets/enemies/frank")
	again.sprite_frames.set_animation_loop("a001", false)
	root.add_child(again)
	again.set_physics_process(false)
	for turn in 3:
		again.play("a001")
		var shown := []
		for k in 300:
			again._physics_process(1.0 / 60.0)
			if shown.is_empty() or shown[-1] != again.frame: shown.append(again.frame)
		th.check_eq("one-shot, start %d: all pictures" % (turn + 1), shown, range(again.sprite_frames.get_frame_count("a001")))
	again.play("a001")
	for k in 30: again._physics_process(1.0 / 60.0)
	var held := again.frame
	again.pause()
	again.play("a001")
	again._physics_process(1.0 / 60.0)
	th.check("a paused clip goes on where it was", held > 0 and again.frame - held in [0, 1])
	again.free()
	th.finish()
