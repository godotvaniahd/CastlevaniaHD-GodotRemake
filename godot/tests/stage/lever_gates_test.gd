# Headless test: godot --headless --path godot --script res://tests/stage/lever_gates_test.gd   (roadmap M4/01, V's report: "an invisible wall, the lever should open it")
# 00_01, the two-floor room at x 1584 .. 1711: four shutterV gates form an airlock. At rest upper left and lower right are open, upper right and lower left are shut;
# the upper lever swaps the left pair, the lower lever the right pair (their set.dat children).
extends SceneTree
var th := TestHarness.new(self)
const UPPER := 1860   # a row in the upper passage (floor 1888)
const LOWER := 1940   # a row in the lower passage (floor 1968)
const LEFT := 1590
const RIGHT := 1702

class Stand extends Node2D:
	func body_rect() -> Rect2: return Rect2(position, Vector2.ONE)

func _open(h: StageHit) -> Array:   # [upper left, upper right, lower left, lower right]
	return [not h.solid(LEFT, UPPER), not h.solid(RIGHT, UPPER), not h.solid(LEFT, LOWER), not h.solid(RIGHT, LOWER)]

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: th.check("watchdog", false); th.finish())
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00_01/stage00_01_hit.bin")
	var p := Stand.new()
	root.add_child(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_01", [p])
	so.set_physics_process(false)
	var levers := so.get_children().filter(func(c: Node) -> bool: return c is LeverSwitch and absf(c.position.x - 1648.0) < 1.0 and c.position.y > 1800.0)
	th.check_eq("two levers in the room", levers.size(), 2)
	hit.invalidate_movers()
	th.check_eq("at rest: upper left and lower right open", _open(hit), [true, false, false, true])
	var want := [[false, false, true, true], [false, true, true, false]]
	for i in 2:
		levers[i].stage_start()
		levers[i].message()   # 0x209, what the pull sends
		for k in 90:
			for m in so.movers:
				if m is GimmickShutter: m.update(1.0 / 60.0, [])
			levers[i]._physics_process(1.0 / 60.0)
		hit.invalidate_movers()
		th.check_eq("lever %d swaps its own pair" % (i + 1), _open(hit), want[i])
	var rails := so.movers.filter(func(m: Variant) -> bool: return m is GimmickShutter and m.type == 3 and (m.sx == 1584.0 or m.sx == 1696.0))
	th.check("the rails are pictures only and move with their gates", rails.size() == 2 and rails.all(func(r: GimmickShutter) -> bool: return not r.active() and r.tex_h == 192.0))
	th.finish()
