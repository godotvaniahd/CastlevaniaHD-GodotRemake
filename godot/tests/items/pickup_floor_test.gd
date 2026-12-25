# Headless test: godot --headless --path godot --script res://tests/items/pickup_floor_test.gd
# Pickup class 0x82373940 read to the end (2026-12-25): the fall 0x82374718 and the small heart's wave 0x82374440 rest on the first floor of the probe 0x823c2d80, which
# counts jump-through floors and room objects; collect box from the look tables 0x821d7da4 / 0x821d7d94 (0x82374ed0); the chest's display pickup 0x82374960 flickers only
# between its rise and its fade.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

## A jump-through row at y 320 (cells of type 1), the solid floor at y 640.
func _grid() -> StageHit:
	var sh := StageHit.new()
	sh.w = 60
	sh.h = 60
	sh.data.resize(sh.w * sh.h * 2)
	for x in sh.w:
		sh.data[(20 * sh.w + x) * 2 + 1] = 1
		sh.data[(40 * sh.w + x) * 2 + 1] = 3
	return sh

func _pick(id: int, at: Vector2, flags := 0) -> Pickup:
	var p := Pickup.new()
	p.id = id
	p.flags = flags
	p.position = at
	p.hit = _grid()
	root.add_child(p)
	p.set_physics_process(false)
	return p

func _run(p: Pickup, frames: int) -> void:
	for i in frames:
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			p._physics_process(DT)

func _init() -> void:
	await th.setup()
	SePlayer.enabled = false
	for id: int in [1, 5, 0x2a, 51]:
		var p := _pick(id, Vector2(300, 250))
		_run(p, 90)
		th.check("pickup %d rests on the jump-through floor" % id, p.position.y >= 319.0 and p.position.y < 320.0 and p._state == 4, str(p.position))
		p.queue_free()
	var h := _pick(Pickup.HEART_SMALL, Vector2(300, 290))
	_run(h, 200)
	th.check("the small heart sways down onto it", h.position.y >= 319.0 and h.position.y < 320.0 and h._state == 4, str(h.position))
	h.queue_free()
	var low := _pick(1, Vector2(300, 400))
	_run(low, 120)
	th.check("below it: the solid floor", low.position.y >= 639.0 and low.position.y < 640.0, str(low.position))
	low.queue_free()
	var c := _pick(1, Vector2(100, 100))
	th.check_eq("coin box: x +-8, y -16 .. +6 about the sprite point (4 px above the feet)", c.pick_rect(), Rect2(92, 80, 16, 22))
	c.queue_free()
	var b := _pick(5, Vector2(100, 100))
	th.check_eq("money bag box", b.pick_rect(), Rect2(90, 85, 20, 16))
	b.queue_free()
	var big := _pick(0x2a, Vector2(100, 100))
	th.check_eq("large heart box", big.pick_rect(), Rect2(90, 79, 20, 24))
	big.queue_free()
	# display pickup: opaque while it rises (0.4 s), flickers 1 / 0.5, fades without flicker over the last 0.4 s
	var d := _pick(51, Vector2(300, 200), 8)
	var rise := true
	var seen := {}
	var fade: Array = []
	for i in 149:
		d._physics_process(DT)
		if d.done:
			break
		if d._t < 0.39:
			rise = rise and d.modulate.a == 1.0
		elif d._t > 0.42 and d._t < 2.08:
			seen[snappedf(d.modulate.a, 0.01)] = true
		elif d._t > 2.12:
			fade.append(d.modulate.a)
	var smooth := fade.size() > 10
	for i in range(1, fade.size()):
		smooth = smooth and fade[i] < fade[i - 1]
	th.check("display pickup: opaque while it rises", rise)
	th.check("then 1 / 0.5 every other frame", seen.size() == 2 and seen.has(1.0) and seen.has(0.5), str(seen.keys()))
	th.check("then a smooth fade", smooth, str(fade.size()))
	th.finish()
