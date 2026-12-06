class_name PlayerBodyAnim extends RefCounted
## The player's body animation, advanced on the physics step (the same fixed step that ticks the weapon / attack objects) instead of the
## engine's render-time AnimatedSprite2D advance. The exe advances every object, body anim included, once per game frame with one dt; the
## engine advance used the render delta, so a hitch (or a capped physics catch-up) left the body behind or ahead of the weapon swing.
## The AnimatedSprite2D stays the frame store (frames, offsets, frame_changed, speed_scale as the rate); it is kept paused and this class
## walks it. `speed_scale` keeps its meaning (0 holds, 1.5 = faster). A non-looping anim holds at the native clock endpoint, total ticks minus one.

var spr: AnimatedSprite2D
var playing := false   # the walk is running (the engine's own play flag stays false: the sprite is paused)

func _init(s: AnimatedSprite2D) -> void:
	spr = s

## Starts anim `n`; the anim already running keeps its frame (AnimatedSprite2D.play semantics).
func play(n: StringName) -> void:
	var stopped_same := not playing and spr.animation == n
	if not (playing and spr.animation == n):
		spr.play(n)
	#823d1f10 forward restart starts at zero. The native endpoint is
	#before Godot considers the clip finished, so play() alone resumes it.
	if stopped_same: spr.set_frame_and_progress(0, 0.0)
	spr.pause()
	playing = true

## One game frame of `dt` seconds.
func step(dt: float) -> void:
	var sf := spr.sprite_frames
	if not playing or sf == null or not sf.has_animation(spr.animation) or spr.speed_scale <= 0.0:
		return
	var anim := spr.animation
	var last := sf.get_frame_count(anim) - 1
	if last < 0:
		return
	var clock := 0.0
	for i in spr.frame:
		clock += sf.get_frame_duration(anim, i)
	clock += sf.get_frame_duration(anim, spr.frame) * spr.frame_progress
	clock += dt * sf.get_animation_speed(anim) * spr.speed_scale
	var end := OpdLoader.clock_end_ticks(sf, anim)
	if clock >= end:
		if sf.get_animation_loop(anim):
			# Native clock subtracts its period once per update, rather than replaying
			# frame transitions. dt is clamped by the host before this call.
			clock = maxf(clock - end, 0.0) if end > 0.0 else 0.0
		else:
			clock = end
			playing = false
	var frame := last
	var prog := 1.0
	for i in last + 1:
		var duration := sf.get_frame_duration(anim, i)
		if clock < duration or i == last:
			frame = i
			prog = clampf(clock / duration, 0.0, 1.0) if duration > 0.0 else 0.0
			break
		clock -= duration
	spr.set_frame_and_progress(frame, prog)
