# Headless test: godot --headless --path godot --script res://tests/formats/jnt_player_lockstep_test.gd
# JntPlayer (boss part anims) advances on the physics step with the clamped dt: the skeleton position (step + timer) must equal the number of
# physics steps taken, at any hitch length, and render frames alone must not move it.
extends SceneTree
var th := TestHarness.new(self)
var steps := 0

class StepCounter extends Node:
	var t: Object
	func _physics_process(_dt: float) -> void:
		t.steps += 1

func _init() -> void:
	await th.setup()
	var jp := JntPlayer.new()
	root.add_child(jp)
	var c := StepCounter.new()
	c.t = self
	root.add_child(c)
	jp.load_dir("res://assets/enemies/final00")
	jp.play(2, true)
	th.check("physics priority after logic", jp.process_physics_priority == 1000)
	var st: Array = jp.sk.anims[2].steps
	var total := 0.0
	for s in st:
		total += float(s.dur)
	th.check("anim has a loop to wrap", total > 2.0, "total %f" % total)
	await th.step(2)
	var base_ticks := _ticks(jp, st)
	var base_steps := steps
	for hitch_ms in [0, 40, 100, 200, 500, 1500]:
		await th.step(3)
		OS.delay_msec(hitch_ms)
		for i in 6:
			await process_frame
			var want := fposmod(base_ticks + float(steps - base_steps) * jp.speed, total)
			th.check_near("hitch %d: anim ticks = physics steps" % hitch_ms, _ticks(jp, st), want, 0.02)
	jp.set_physics_process(false)
	c.set_physics_process(false)
	var h := _ticks(jp, st)
	OS.delay_msec(100)
	await th.step_process(5)
	th.check_near("render-only frames do not move the anim", _ticks(jp, st), h, 0.0001)
	jp.position = Vector2(-9.75, 4.25)
	jp.anchor_off = Vector2(0.5, -0.75)
	jp.draw_shift = Vector2(1.0, -2.0)
	jp.flip = false
	th.check_eq("truncate sum toward zero", jp.to_global(jp._draw_point(1.75, -3.25)), Vector2(-6, -1))
	jp.flip = true
	th.check_eq("flip joint before truncation", jp.to_global(jp._draw_point(1.75, -3.25)), Vector2(-10, -1))
	th.finish()

func _ticks(jp: JntPlayer, st: Array) -> float:
	var el := 0.0
	for i in jp.step:
		el += float(st[i].dur)
	return el + jp.timer
