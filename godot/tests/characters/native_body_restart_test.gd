# TU2 823d31c8/823d1f10: a new forward playback starts at zero;
# unchanged logical requests are filtered by Player before this API is called.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var s := AnimatedSprite2D.new()
	var sf := SpriteFrames.new()
	sf.add_animation("clip"); sf.set_animation_speed("clip", 60)
	sf.set_animation_loop("clip", false)
	for duration in [2.0, 3.0, 4.0]: sf.add_frame("clip", null, duration)
	s.sprite_frames = sf
	var clock := PlayerBodyAnim.new(s)
	clock.play("clip"); clock.step(8.0 / 60.0)
	th.check("native end stops before Godot full-length completion", not clock.playing and s.frame == 2 and s.frame_progress < 1.0)
	clock.play("clip")
	th.check("explicit replay of stopped shared artwork starts at zero", clock.playing and s.frame == 0 and is_zero_approx(s.frame_progress))
	clock.step(1.0 / 60.0)
	var progress := s.frame_progress
	clock.play("clip")
	th.check("playing same artwork retains its clock", s.frame == 0 and is_equal_approx(s.frame_progress, progress))
	clock.step(1.0 / 60.0)
	th.check("replayed clock advances normally", s.frame == 1)
	s.free(); th.finish()
