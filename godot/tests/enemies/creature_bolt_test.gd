# Headless test: godot --headless --path godot --script res://tests/enemies/creature_bolt_test.gd
# The Creature's electric bolt, launched state 0x824ce5b0 / draw 0x824cde18 / boxes 0x824ce188 (docs/enemies/frank.md "Bolt").
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(30.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _bolt(side: int, solid: Callable) -> EnemyCreatureBolt:
	var b := EnemyCreatureBolt.make(Vector2(400, 200), side, 10.0)
	b.is_solid = solid
	root.add_child(b)
	b.set_physics_process(false)
	return b

func _go() -> void:
	var floor := func(q: Vector2) -> bool: return q.y >= 280.0
	for side in [1, -1]:
		var b := _bolt(side, floor)
		b.step(DT)
		th.check("held: nothing drawn, no box (the ball belongs to the raised hand's picture)", b.hit_rects().is_empty() and _shown(b) == 0, str(_shown(b)))
		b.launch()
		b.step(DT)
		th.check("head on the floor, 10 deg ahead of the hand (0x824cd9e8)", absf(b.head.y - 79.0) <= 1.0 and absf(b.head.x - 16.0 * side) <= 1.0, str(b.head))
		var x0: float = b.head.x
		for i in 59: b.step(DT)
		th.check("starts at rest, 30 px/s^2: 15 px in the first second", absf((b.head.x - x0) * side - 15.0) < 1.0, str(b.head.x - x0))
		var strands: Array = b.get("strands")
		th.check("two strands: hand -> elbow at 0.7 x -> head, 1 + int(len x 0.02) pieces each way", strands.size() == 2 and strands[0].size() == 1 + 1 + int(absf(b.head.x) * 0.7 * 0.02) + 1 + int(Vector2(b.head.x * 0.3, b.head.y).length() * 0.02), str(strands.size()))
		if strands.size() == 2:
			th.check("strand ends: the hand and the head", strands[0][0] == Vector2.ZERO and strands[0][-1].distance_to(b.head) < 1.5, str(strands[0][-1]))
			var got := NetVisuals.new().replay_state(b)
			th.check("a guest gets the points, the head and the state", ["strands", "head", "launched", "ending"].all(func(k): return got.has(k)) and not got.has("_drift"), str(got.keys()))
		var r := b.hit_rects()
		th.check("three boxes: hand-elbow +-20, elbow-middle, middle-head", r.size() == 3 and r[0].size.y == 40.0 and r.any(func(q): return q.has_point(b.position + b.head + Vector2(5 * side, -1))), str(r))
		for i in 125: b.step(DT)
		th.check("ends after 3 s, at once out of sight", b.ending and b.hit_rects().is_empty() and _shown(b) == 0)
		for i in 13: b.step(DT)
		th.check("removed 0.2 s later", b.dead)
		b.queue_free()
	var w := _bolt(1, func(q: Vector2) -> bool: return q.y >= 280.0 and q.x < 420.0)
	w.launch()
	for i in 90: w.step(DT)
	th.check("a ledge 5 px ahead ends it", w.ending, str(w.head))
	w.queue_free()
	th.finish()

func _shown(b: Node) -> int:
	var n := 0
	for c in b.get_children():
		if c is CanvasItem and c.visible: n += 1
	return n
