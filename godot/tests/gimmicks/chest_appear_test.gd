# Headless test: godot --headless --path godot --script res://tests/gimmicks/chest_appear_test.gd
# treasureBox fix 9 / 10 (docs/gimmicks/treasureBox.md "Appear ring + glint flag read"): glint wait 0.5 s in Full Screen else 3.0 s (every frame), boss-chest appear ring
# (two spawners, 6 children, radius 100 -> 10 over 2.6 s, angular speed 2 spin / 2.6 -> 0), burst emitter, rings removed at the landing and with the chest.
extends SceneTree
var th := TestHarness.new(self)


func _chest(so: Node, type: int, x := 200, y := 100) -> GimmickChest:
	return GimmickChest.add_to(so, {"x": x, "y": y, "mode": 0, "fields": {"type": type, "p1": 0, "p2": -1, "p3": -1, "pairs": []}})

func _init() -> void:
	GameInput.setup()
	var so := StageObjects.new()
	root.add_child(so)
	so.players = []
	await physics_frame
	# --- glint wait
	var c := _chest(so, 0)
	c.fit_override = false
	th.check("glint wait 3.0 s without Full Screen", c.glint_wait() == 3.0)
	c.step(2.9)
	th.check("not yet at 2.9 s", not c.glint_palette)
	c.fit_override = true
	th.check("Full Screen: wait 0.5 s, re-evaluated every frame", c.glint_wait() == 0.5)
	c.step(0.01)
	th.check("t 2.91 >= 0.5: the glint starts at once when the flag turns on", c.glint_palette)
	var c2 := _chest(so, 0, 300, 100)
	c2.fit_override = true
	c2.step(0.49)
	th.check("Full Screen: no glint at 0.49 s", not c2.glint_palette)
	c2.step(0.02)
	th.check("Full Screen: glint at 0.51 s", c2.glint_palette)
	var c3 := _chest(so, 0, 400, 100)   # one update at a time: 3 with the glint palette, then every other one, over on the 12th
	c3.fit_override = false
	while not c3.glint_palette:
		c3.step(1.0 / 60.0)
	var pal := "1"
	for i in 14:
		c3.step(1.0 / 60.0)
		pal += str(int(c3.glint_palette))
	th.check_eq("glint per update: 1 1 1, then on / off every update, off from update 12", pal, "111010101010000")
	# --- ring
	var b := _chest(so, GimmickChest.BOSS, 200, 100)
	b.fall_target = 132.0
	b.appear()
	th.check("appear: two ring spawners and the burst emitter", b.rings.size() == 2 and b.burst != null)
	var r0: ChestAppearRing = b.rings[0]
	var r1: ChestAppearRing = b.rings[1]
	var ctr := Vector2(200, 84)
	th.check("ring centre (x, y - 16), spins +-5.65487", r0.centre == ctr and r1.centre == ctr and absf(r0.spin - 5.65487) < 1e-5 and absf(r1.spin + 5.65487) < 1e-5)
	th.check("6 children each with a sprite and trail", r0.sprites.size() == 6 and r0.trails.size() == 6)
	th.check("t = 0: radius 100, child i at angle i x 2 pi / 6", absf(r0.child_pos(0, 0.0).distance_to(ctr) - 100.0) < 1e-3 and r0.child_pos(0, 0.0).is_equal_approx(ctr + Vector2(100, 0)) and r0.child_pos(3, 0.0).is_equal_approx(ctr + Vector2(-100, 0)))
	th.check("t = 1.3: radius 55 (linear)", absf(r0.child_pos(0, 1.3).distance_to(ctr) - 55.0) < 1e-3)
	th.check("t = 2.6: radius 10, one spin (1.8 pi) swept", absf(r0.child_pos(0, 2.6).distance_to(ctr) - 10.0) < 1e-3 and absf(r0.child_angle(0, 2.6) - fposmod(5.65487, TAU)) < 1e-3, str(r0.child_angle(0, 2.6)))
	th.check("angular speed 2 spin / life at the start: angle(0.01) - angle(0) = 0.0435 rad", absf((r0.child_angle(0, 0.01) - r0.child_angle(0, 0.0)) - 2.0 * 5.65487 / 2.6 * (0.01 - 0.01 * 0.01 / 5.2)) < 1e-4)
	th.check("the second ring is the mirror image", absf((r1.child_angle(1, 1.0) - r1.child_angle(1, 0.0)) + (r0.child_angle(1, 1.0) - r0.child_angle(1, 0.0))) < 1e-5)
	r0.step(1.3)
	th.check("stepping 1.3 s: trail has points, sprite at the child", r0.trails[0].size() == 1 and r0.trails[0][0].is_equal_approx(r0.child_pos(0, 1.3)) and (r0.sprites[0] == null or r0.sprites[0].position.is_equal_approx(r0.child_pos(0, 1.3))))
	for i in 80:
		r0.step(0.01)
	th.check("history keeps every point (81), newest first; the drawn strip is capped at 50", r0.trails[0].size() == 81 and r0.strip(0).size() == 50 and r0.trails[0][0].is_equal_approx(r0.child_pos(0, r0.age)) and r0.strip(0)[0] == r0.trails[0][0])
	var big: Array = []
	for k in 149:
		big.append(Vector2(k, 0))
	r0.trails[0] = big
	r0.step(0.001)
	r0.step(0.001)
	th.check("history capped at 150 (the oldest dropped)", r0.trails[0].size() == 150 and r0.trails[0][149] == Vector2(147, 0))
	var c0 := ChestAppearRing.strip_color(0, 50)
	var c1 := ChestAppearRing.strip_color(49, 50)
	th.check("strip colours: vertex 0 = 0xff9900ff (opaque orange), last = 0xff330080 (dark red, alpha 0x80)", c0.is_equal_approx(Color8(0xff, 0x99, 0x00, 0xff)) and c1.is_equal_approx(Color8(0xff, 0x33, 0x00, 0x80)))
	var cm := ChestAppearRing.strip_color(1, 3)
	var cb1 := ChestAppearRing.strip_color(1, 50)
	th.check("fix 14: byte lerp truncates: vertex 1 of 50 = (255, 150, 0, 252)", cb1.r8 == 255 and cb1.g8 == 150 and cb1.b8 == 0 and cb1.a8 == 252, str([cb1.r8, cb1.g8, cb1.b8, cb1.a8]))
	th.check("per-byte lerp midpoint", absf(cm.g8 - (0x99 + 0x33) / 2.0) <= 1.0 and absf(cm.a8 - (0xff + 0x80) / 2.0) <= 1.0)
	th.check("burst: radius 8, duration = fall time + 2 s, count trunc(duration x 20)", b.burst.radius == 8.0 and absf(b.burst.duration - (sqrt(0.32) + 2.0)) < 1e-4 and b.burst.count == int((sqrt(0.32) + 2.0) * 20.0), "%s %s" % [b.burst.duration, b.burst.count])
	# landing removes them
	b.step(2.0)
	b.step(1.0)
	th.check("landed: rings and burst removed", b.state == GimmickChest.S_CLOSED and b.rings.is_empty() and b.burst == null)
	await physics_frame
	th.check("ring nodes freed after the landing", not is_instance_valid(r0) and not is_instance_valid(r1))
	# freed with the chest
	var b2 := _chest(so, GimmickChest.BOSS, 500, 0)
	b2.fall_target = 800.0
	b2.appear()
	var ra: ChestAppearRing = b2.rings[0]
	b2.free()
	await physics_frame
	await physics_frame
	th.check("ring freed when the chest is freed", not is_instance_valid(ra))
	# ring ends itself after its life
	var rr := ChestAppearRing.spawn(so, Vector2(10, 10), 5.65487)
	rr.step(2.7)
	await physics_frame
	th.check("ring ends after 2.6 s", not is_instance_valid(rr))
	th.finish()
