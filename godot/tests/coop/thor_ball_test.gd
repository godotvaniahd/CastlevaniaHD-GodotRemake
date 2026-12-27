# Headless test: godot --headless --path godot --script res://tests/coop/thor_ball_test.gd
# Thor's Hammer (0x8254b470, docs/enemies/DRA3.md): its ball of lightning grows with the delay (0x8254be40), the bolts end at a jump-through floor's cell (line probe 0x823c37d0 mode 3).
extends SceneTree
var th := TestHarness.new(self)

class Caster extends Node2D:
	var hit: StageHit = null

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var sh := StageHit.new()
	sh.w = 100
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = 1
			if x == 0 or x == 99:
				sh.data[(y * sh.w + x) * 2 + 1] = 3
	sh.data[(20 * sh.w + 60) * 2 + 1] = 1   # a thin ledge at x 960, y 320
	var c := Caster.new()
	c.hit = sh
	root.add_child(c)
	var t := DraculaThor.new()
	t.boss = c
	t.is_solid = sh.point
	t.delay = 1.0
	t.position = Vector2(400, 328)
	root.add_child(t)
	var sizes: Array = []
	for i in 80:
		await physics_frame
		sizes.append(t.get("ball_size") if "ball_size" in t else 0.0)
	th.check("the ball grows to full size over the delay", sizes[10] > 0.05 and sizes[10] < 0.25 and sizes[35] > 0.45 and sizes[35] < 0.65 and absf(sizes[75] - 1.0) < 0.03, "%s %s %s" % [sizes[10], sizes[35], sizes[75]])
	th.check("with its two pictures", "_ball" in t and t._ball.size() == 2 and not t._ball.has(null))
	th.check("four bolts", t.bolts.size() == 4)
	if t.bolts.size() == 4:
		th.check("the middle bolt ends at the ledge", t.bolts[0].hit_wall and t.bolts[0].end_pt.x >= 960.0 and t.bolts[0].end_pt.x < 976.0, str(t.bolts[0].end_pt))
		th.check("one that circles 32 px off runs to the wall", t.bolts.slice(1).any(func(b): return b.end_pt.x > 1500.0))
	# 0x8254b7f0: the bolts stop the hammer's sound (handle +0x1bc) if it still plays
	SePlayer.enabled = true
	SePlayer.play_loop(0xf1)   # makes the host
	for k0 in 3: await process_frame
	var ts := DraculaThor.new()
	ts.position = Vector2(500, 300)
	root.add_child(ts)
	ts.set_physics_process(false)
	ts.delay = 0.05
	ts._physics_process(0.016)
	var hs: Variant = ts.get("hammer_snd")
	var was: bool = hs != null and hs.playing
	for k1 in 6: ts._physics_process(0.016)
	th.check("Thor: the hammer's sound ends when the bolts start", was and ts.fired and (not is_instance_valid(hs) or hs.is_queued_for_deletion()))
	SePlayer.stop_loops()
	SePlayer.enabled = false
	ts.queue_free()
	# 0x8254fd68 / 0x8254fb60: the Thunder Cross keeps its looping cue 0x1c9 as a handle (+0x198) until it is removed
	SePlayer.enabled = true
	var tc := UnionThunderCross.new()
	tc.position = Vector2(500, 300)
	tc.set_physics_process(false)
	root.add_child(tc)
	tc.set_physics_process(false)
	var th1: Variant = tc.get("cast_snd")
	var ran: bool = th1 != null and bool(th1.stream.loop)
	tc.free()
	th.check("Thunder Cross: its sound loops until the object is gone", ran and (not is_instance_valid(th1) or th1.is_queued_for_deletion()))
	SePlayer.stop_loops()
	SePlayer.enabled = false
	th.finish()
