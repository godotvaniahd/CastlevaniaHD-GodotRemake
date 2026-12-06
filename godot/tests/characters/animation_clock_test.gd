extends SceneTree
var th := TestHarness.new(self)

func _sprite(looped: bool, durations: Array) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	var f := SpriteFrames.new()
	f.add_animation("clock")
	f.set_animation_speed("clock", OpdLoader.TICK_RATE)
	f.set_animation_loop("clock", looped)
	var texture := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for duration in durations: f.add_frame("clock", texture, float(duration))
	s.sprite_frames = f
	return s

func _ticks(s: AnimatedSprite2D) -> float:
	var t := 0.0
	for i in s.frame: t += s.sprite_frames.get_frame_duration(s.animation, i)
	return t + s.frame_progress * s.sprite_frames.get_frame_duration(s.animation, s.frame)

func _init() -> void:
	th.check_near("port OPD rate is 60 Hz", OpdLoader.TICK_RATE, 60.0, 0.000001)
	var s := _sprite(false, [2, 3, 4])
	var body := PlayerBodyAnim.new(s)
	body.play("clock")
	for i in 7: body.step(1.0 / 60.0)
	th.check("9 authored ticks: still running before tick 8", body.playing)
	body.step(1.0 / 60.0)
	th.check("9 authored ticks: finishes at tick 8", not body.playing)
	th.check_near("clock clamps to total minus one", _ticks(s), 8.0, 0.00001)
	th.check_eq("endpoint is within the final authored step", s.frame, 2)
	th.check_near("last step shortened by one tick, not removed", s.frame_progress, 0.75, 0.00001)
	body.step(1.0)
	th.check_near("finished clock remains held", _ticks(s), 8.0, 0.00001)
	s.free()
	s = _sprite(true, [2, 3, 4]); body = PlayerBodyAnim.new(s); body.play("clock")
	for i in 8: body.step(1.0 / 60.0)
	th.check("loop remains playing", body.playing)
	th.check_near("loop wraps at tick 8 rather than tick 9", _ticks(s), 0.0, 0.00001)
	s.free()
	s = _sprite(false, [100]); body = PlayerBodyAnim.new(s); body.play("clock")
	body.step(1.0 / 60.0)
	th.check_near("60 Hz physics advances one OPD tick", _ticks(s), 1.0, 0.00001)
	s.speed_scale = 2.0; body.step(1.0 / 60.0)
	th.check_near("animation speed scales native clock", _ticks(s), 3.0, 0.00001)
	s.speed_scale = 0.0; body.step(1.0)
	th.check_near("paused clock stays held", _ticks(s), 3.0, 0.00001)
	s.free()
	s = _sprite(false, [1]); body = PlayerBodyAnim.new(s); body.play("clock")
	body.step(1.0 / 60.0)
	th.check("one-tick clip has zero endpoint", not body.playing)
	th.check_near("zero endpoint remains finite", _ticks(s), 0.0, 0.00001)
	s.free()
	th.finish()
