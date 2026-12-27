# Headless: godot --headless --path godot --script res://tests/characters/art_motion_test.gd
# Weapon arts beside the raw routines: Agni's flame ring (update 0x82554ad8, boxes 0x82554f00; 0x822d2870 is a sine), Daybreak's units while they fade
# (0x8255ac80 / 0x8255c698) and Gungner's beam in its first update (0x825621e8). Expected values are worked out here.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	SePlayer.enabled = false
	create_timer(40.0).timeout.connect(func() -> void: quit(1))
	await process_frame
	for facing in [1, -1]:
		_agni(facing)
	_daybreak()
	_gungner()
	th.finish()

func _agni(f: int) -> void:
	var o := AgniFlameArt.new()
	o.setup_art(f, Callable(), Vector2(200, 200))
	o.set_physics_process(false)
	root.add_child(o)
	var c := Vector2(200.0 + 5.0 * f, 174.0)
	var worst := 0.0
	var turn := 0.0
	for n in 24:
		o.step(DT)
		var k := clampf(2.0 * DT * n, 0.0, 1.0)      # the time before the step
		var r := 48.0 * (1.0 - k) + 6.0 * k
		var boxes := o.hit_rects()
		for i in 6:
			var a := TAU * i / 6.0 + 2.0943952 * DT * (n + 1)
			var p := a - PI / 4.0 * (1.0 - k)
			var want := c + Vector2(cos(a) * f, sin(a)) * r - Vector2(cos(p) * f, sin(p)) * 8.0
			worst = maxf(worst, (boxes[i] as Rect2).get_center().distance_to(want))
			turn = maxf(turn, absf(wrapf(o.parts[i].pivot.rotation - p * f, -PI, PI)))
	th.check("Agni facing %d: six boxes at the flames' heads" % f, worst < 0.05, "off by %.2f px" % worst)
	th.check("Agni facing %d: the flames turn with the ring, mirrored facing right" % f, turn < 0.001 and o.parts[0].sprite.flip_h == (f > 0), "off by %.3f rad" % turn)
	th.check("Agni facing %d: the glow brightens to alpha 221 while the ring closes" % f, o.get("glow_alpha") != null and absf(float(o.get("glow_alpha")) - 221.0 * 2.0 * DT * 23) < 1.0, str(o.get("glow_alpha")))
	o.free()

func _daybreak() -> void:
	var u := DaybreakSoldier.new()
	u.setup_unit(1, Vector2(200, 200), 0, 0, Callable())
	u.set_physics_process(false)
	root.add_child(u)
	for i in 6: u.step(DT)
	u._end()
	var at := u.position
	for i in 12: u.step(DT)
	th.check("Daybreak unit: stays where it ended while it fades", u.position.distance_to(at) < 0.01, "%s from %s" % [u.position, at])
	u.free()

func _gungner() -> void:
	var g := GungnerArt.new()
	g.setup_art(1, Callable(), Vector2(200, 200))
	g.set_physics_process(false)
	root.add_child(g)
	var first := -1.0
	var second := -1.0
	for i in 40:
		g.step(DT)
		if g.beam_on:
			if first < 0.0: first = g.length
			else:
				second = g.length
				break
	th.check("Gungner: the beam grows from 0 (both length slots start at 0)", first == 0.0 and second > 1000.0, "first %.1f second %.1f" % [first, second])
	g.free()
