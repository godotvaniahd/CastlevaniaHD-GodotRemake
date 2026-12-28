class_name PlayerBodyAnim extends RefCounted
## The player's body animation, advanced on the physics step (the same fixed step that ticks the weapon / attack objects) instead of the
## engine's render-time AnimatedSprite2D advance. The exe advances every object, body anim included, once per game frame with one dt; the
## engine advance used the render delta, so a hitch (or a capped physics catch-up) left the body behind or ahead of the weapon swing.
## The AnimatedSprite2D stays the frame store (frames, offsets, frame_changed, speed_scale as the rate); it is kept paused and this class
## walks it. `speed_scale` keeps its meaning (0 holds, 1.5 = faster). A non-looping anim holds at the native clock endpoint, total ticks minus one.

const EPS := 0.001     # ticks: the sprite keeps the position inside a step as a float32 share, so a step of 11, 12, 19 .. ticks came out a hair short of its end and lasted one update too long

var spr: AnimatedSprite2D
var _pending := false
var _pending_anim: StringName
var _pending_frame := 0
var _pending_progress := 0.0
var playing := false   # the walk is running (the engine's own play flag stays false: the sprite is paused)
var completed := false # 823d3330 returns0 at both a nonloop endpoint and a loop wrap.
var own_loop := -1     # the sprite's own loop byte +0x1c: 1 loops, 0 plays once; -1 = as the frame table says (a table of its own)
var backwards := false # the part play mode +0x4c = 2 (0x823d3330): the clock runs down instead of up

func _init(s: AnimatedSprite2D) -> void:
	spr = s

## Starts anim `n`; the anim already running keeps its frame (AnimatedSprite2D.play semantics).
func play(n: StringName) -> void:
	_pending = false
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
	_pending = false
	_advance(dt, true)

func _advance(dt: float, publish: bool) -> void:
	completed = false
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
	var step_t := dt * sf.get_animation_speed(anim) * spr.speed_scale
	var end := OpdLoader.clock_end_ticks(sf, anim)
	if backwards:
		_advance_back(sf, anim, clock - step_t, end, publish)
		return
	clock += step_t
	if clock >= end - EPS:
		completed = true
		if (own_loop == 1) if own_loop >= 0 else sf.get_animation_loop(anim):
			# Native clock subtracts its period once per update, rather than replaying
			# frame transitions. dt is clamped by the host before this call.
			clock = maxf(clock - end, 0.0) if end > 0.0 else 0.0
		else:
			clock = end
			playing = false
	_publish(sf, anim, clock, publish)

# Play mode 2 (0x823d3330): t -= speed dt; while t > 0 keep going, else a looping clock wraps (t += length), a non-looping one holds at 0 and finishes.
func _advance_back(sf: SpriteFrames, anim: StringName, clock: float, end: float, publish: bool) -> void:
	if clock <= 0.0:
		completed = true
		if (own_loop == 1) if own_loop >= 0 else sf.get_animation_loop(anim):
			clock = clock + end if end > 0.0 else 0.0
		else:
			clock = 0.0
			playing = false
	_publish(sf, anim, clock, publish)

## The start of a mode 2 clip (0x823d1f10 with start time 0): the clock stands at the end, total - 1 tick.
func to_end(n: StringName) -> void:
	_publish(spr.sprite_frames, n, OpdLoader.clock_end_ticks(spr.sprite_frames, n), true)

# The frame / progress the clock (ticks) falls on, shown now or kept pending.
func _publish(sf: SpriteFrames, anim: StringName, clock: float, publish: bool) -> void:
	var last := sf.get_frame_count(anim) - 1
	var frame := last
	var prog := 1.0
	for i in last + 1:
		var duration := sf.get_frame_duration(anim, i)
		if clock < duration - EPS or i == last:
			frame = i
			prog = clampf(clock / duration, 0.0, 1.0) if duration > 0.0 else 0.0
			break
		clock = maxf(clock - duration, 0.0)
	if publish:
		spr.set_frame_and_progress(frame, prog)
	else:
		_pending_frame = frame
		_pending_progress = prog

# The host draws the current frame first (0x823d31c8), then advances its clock
# (0x823d3330) and dispatches completion. Keep that advanced clock separate from
# the displayed sprite until the next update, rather than drawing one tick ahead.
func begin_frame() -> void:
	if _pending and spr.animation == _pending_anim:
		spr.set_frame_and_progress(_pending_frame, _pending_progress)
	_pending = false

func discard_pending() -> void:
	_pending = false

func end_frame(dt: float) -> void:
	_pending_anim = spr.animation
	_pending_frame = spr.frame
	_pending_progress = spr.frame_progress
	_advance(dt, false)
	_pending = true
