# Headless test: godot --headless --path godot --script res://tests/characters/shot_anim_lockstep_test.gd
# A player shot's sprite (Alucard Hellfire: hit boxes come from its sprite frame) is a StepSprite: its anim position equals the physics steps taken,
# at any hitch length, and the hit box read from the frame follows it. Render-only frames must not move it.
extends SceneTree
var th := TestHarness.new(self)
var hf: AlucardHellfire
var steps := 0

class StepCounter extends Node:
	var t: Object
	func _physics_process(_dt: float) -> void:
		t.steps += 1

func _ticks() -> float:
	var sf := hf.spr.sprite_frames
	var el := 0.0
	for i in hf.spr.frame:
		el += sf.get_frame_duration(hf.spr.animation, i)
	return el + hf.spr.frame_progress * sf.get_frame_duration(hf.spr.animation, hf.spr.frame)

func _loop_len() -> float:
	var sf := hf.spr.sprite_frames
	var n := 0.0
	for i in sf.get_frame_count(hf.spr.animation):
		n += sf.get_frame_duration(hf.spr.animation, i)
	return maxf(n - 1.0, 0.0)

func _init() -> void:
	await th.setup()
	var world := Node2D.new()
	root.add_child(world)
	var c := StepCounter.new()
	c.t = self
	root.add_child(c)
	hf = AlucardHellfire.new()
	hf.setup_spell(1, 5.0, Vector2(400, 300))
	world.add_child(hf)
	th.check("the shot sprite is a StepSprite", hf.spr is StepSprite)
	th.check("the shot sprite has frames", hf.spr.sprite_frames != null and hf.spr.is_playing())
	if hf.spr.sprite_frames == null:
		th.finish()
		return
	var len := _loop_len()
	await th.step(2)
	var base_ticks := _ticks()
	var base_steps := steps
	var looped := hf.spr.sprite_frames.get_animation_loop(hf.spr.animation)
	for hitch_ms in [0, 40, 100, 200, 500]:
		await th.step(3)
		OS.delay_msec(hitch_ms)
		for i in 6:
			await process_frame
			var raw := base_ticks + float(steps - base_steps) * OpdLoader.TICK_RATE / 60.0
			if looped:
				th.check_near("hitch %d: animation follows native clock" % hitch_ms, _ticks(), fposmod(raw, len), 0.02)
			elif raw < len:
				th.check_near("hitch %d: animation follows native clock" % hitch_ms, _ticks(), raw, 0.02)
	hf.started = true
	var want := HitCheck.frame_boxes(hf.spr.sprite_frames, hf.spr.animation, hf.spr.frame)
	var got := hf.hit_rects()
	if not want.is_empty():
		th.check_eq("hit box = the current frame's box", got.size(), want.size())
	c.set_physics_process(false)
	hf.set_physics_process(false)
	hf.spr.set_physics_process(false)
	var h := _ticks()
	var f := hf.spr.frame
	OS.delay_msec(100)
	await th.step_process(5)
	th.check_near("render-only frames do not move the anim", _ticks(), h, 0.0001)
	th.check_eq("render-only frames keep the frame", hf.spr.frame, f)
	th.finish()
