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
	for facing in [1, -1]:
		_claimh(facing)
		_charges(facing)
		_laevatain(facing)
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

## Box function 0x82558098: the local points (18 f, -66) half 25 and (16 f, -23) half 15 of the sword's frame turned with the sword (sprite angle A, Godot -A).
func _claimh(f: int) -> void:
	var c := ClaimhSolaisArt.new()
	c.setup_art(f, Callable(), Vector2(200, 200))
	c.set_physics_process(false)
	root.add_child(c)
	var worst := 0.0
	var first := Vector2.ZERO
	var last := Vector2.ZERO
	for i in 29:
		c.step(DT)
		var r := c.hit_rects()
		var rot: float = c.part.pivot.rotation
		worst = maxf(worst, (r[0] as Rect2).get_center().distance_to(c.position + Vector2(18.0 * f, -66.0).rotated(rot)))
		worst = maxf(worst, (r[1] as Rect2).get_center().distance_to(c.position + Vector2(16.0 * f, -23.0).rotated(rot)))
		if i == 0: first = (r[0] as Rect2).get_center() - c.position
		last = (r[0] as Rect2).get_center() - c.position
	th.check("Claimh Solais facing %d: the hits lie on the drawn sword" % f, worst < 0.05, "off by %.1f px" % worst)
	th.check("Claimh Solais facing %d: sweeps from behind over the head to the front" % f, first.x * f < -50.0 and last.x * f > 50.0, "%s .. %s" % [first, last])
	c.free()

func _charges(f: int) -> void:
	# Rahab 0x8256fcb8: v = (sin(a + pi/2) s d, sin(a) d), a = +-18 deg: forward
	var got := []
	var o := ArtCharge.new()
	o.setup_art(f, Callable(), Vector2(200, 200), ArtCharge.RAHAB, func(n: Node2D) -> void: got.append(n))
	o.set_physics_process(false)
	o.free_with_owner = false
	root.add_child(o)
	for i in 8: o.step(DT)
	var ok := got.size() > 4
	for n in got:
		ok = ok and n.vel.x * f > 0.0 and absf(n.vel.y) <= absf(n.vel.x) * tan(0.3143)
	th.check("Rahab charge facing %d: the crystals fly forward, +-18 degrees" % f, ok, str(got.map(func(n): return n.vel)))
	for n in got: n.free()
	o.free()
	# Indra 0x825698c0: arcs forward within +-10 deg
	var host := Node2D.new()
	root.add_child(host)
	var d := ArtCharge.new()
	d.setup_art(f, Callable(), Vector2(200, 200), ArtCharge.INDRA, Callable())
	d.set_physics_process(false)
	d.free_with_owner = false
	host.add_child(d)
	d.step(DT)
	var arcs := host.get_children().filter(func(n): return n is ThunderDemonArc)
	ok = arcs.size() == 2
	for a in arcs:
		var v: Vector2 = a.to - a.from
		ok = ok and v.x * f > 40.0 and absf(v.y) < 9.0
	th.check("Indra charge facing %d: both arcs point forward" % f, ok, str(arcs.map(func(n): return n.to - n.from)))
	host.free()

func _laevatain(f: int) -> void:
	var got := []
	var o := LaevatainArt.new()
	o.setup_art(f, Callable(), Vector2(200, 200), func(n: Node2D) -> void: got.append(n))
	o.set_physics_process(false)
	root.add_child(o)
	for i in 16: o.step(DT)          # two rounds
	var c := Vector2(200.0 + 5.0 * f, 174.0)
	var worst := 0.0
	var turn := 0.0
	for j in 6:
		var a := TAU * j / 6.0
		var n: Node2D = got[6 + j]
		worst = maxf(worst, n.position.distance_to(c + Vector2(cos(a) * f, sin(a)) * 16.0))
		turn = maxf(turn, absf(wrapf(float(n.get("start_rot") if n.get("start_rot") != null else 99.0) - (PI / 2.0 + a) * f, -PI, PI)))
	th.check("Laevatain facing %d: ring of flames, the first in front" % f, got.size() == 12 and worst < 0.01, "n %d off %.1f" % [got.size(), worst])
	th.check("Laevatain facing %d: each flame turned with its place" % f, turn < 0.001, "off %.2f" % turn)
	for n in got: n.free()
	o.free()
