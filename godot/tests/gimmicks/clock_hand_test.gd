# Headless test: godot --headless --path godot --script res://tests/gimmicks/clock_hand_test.gd   (docs/gimmicks/clockHand.md fix list 1-5; the time is injected)
extends SceneTree
var th := TestHarness.new(self)


func _clock(h: int, m: int) -> GimmickClockHand:
	GimmickClockHand.time_override = {"hour": h, "minute": m}
	var so := StageObjects.new()
	root.add_child(so)
	so.hit = StageHit.new()
	so.hit.w = 10
	so.hit.h = 10
	so.hit.data.resize(200)
	var c := GimmickClockHand.add_to(so, {"x": 834, "y": 464, "params": []})
	c.set_meta("so", so)
	return c

func _init() -> void:
	await th.setup()
	var rp := Player.new()
	root.add_child(rp)
	rp.set_physics_process(false)
	GimmickClockHand.time_override = {"hour": 3, "minute": 0}
	var hit := StageHit.load_bin("res://assets/stage00_07/stage00_07_hit.bin")
	rp.hit = hit
	for hard in [false, true]:
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, "00_07", [rp], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		var cs := []
		for c in so.get_children():
			if c is GimmickClockHand:
				cs.append(c)
		th.check("00_07 %s: 2 clock faces at (834, 464) / (3138, 464)" % ("Hard" if hard else "Normal"), cs.size() == 2 and cs[0].position == Vector2(834, 464) and cs[1].position == Vector2(3138, 464), str(cs.size()))
		th.check("at 03:00 both hour hands are platforms, in the movers list", cs.size() == 2 and cs.all(func(c): return c.hour_platform and not c.min_platform) and so.movers.size() >= 2)
		so.queue_free()
	var c := _clock(12, 15)
	th.check("12:15 minute angle 90 deg, hour angle 2 pi (15 / 600) = 9 deg", absf(rad_to_deg(c.a_min) - 90.0) < 1e-4 and absf(rad_to_deg(c.a_hour) - 9.0) < 0.01, "%.3f %.3f" % [rad_to_deg(c.a_min), rad_to_deg(c.a_hour)])
	th.check("12:15 minute platform (10..20) pointing right, no hour platform (hour 0)", c.min_platform and not c.hour_platform)
	var hit2: StageHit = (c.get_meta("so") as StageObjects).hit
	th.check("the quad is a one-way floor at row 462 (pivot - 2) for x 834..930", hit2.oneway_floor(834, 462) and hit2.oneway_floor(900, 462) and hit2.oneway_floor(930, 462) and not hit2.oneway_floor(900, 464) and not hit2.oneway_floor(940, 462))
	th.check("not breakable, no hurt", not c.has_method("take_player_hit") and not c.harmful)
	c = _clock(3, 0)
	th.check("03:00 hour platform, hour angle 90 deg, 56 px long", c.hour_platform and not c.min_platform and absf(rad_to_deg(c.a_hour) - 90.0) < 0.01 and c.oneway_y(834 + 56) == 462 and c.oneway_y(834 + 58) == -1)
	c = _clock(12, 30)
	th.check("12:30 no platform: not a mover", not c.min_platform and not c.hour_platform and not c.active())
	c = _clock(14, 45)
	th.check("14:45 (hour 2, minute 45): both platforms", c.hour_platform and c.min_platform and c.hour == 2)
	c = _clock(15, 20)
	th.check("15:20: both hands on the right: only the minute hand (0x823bea88)", c.hour == 3 and c.min_platform and not c.hour_platform)
	c = _clock(9, 9)
	th.check("09:09: hour 9 platform, minute 9 not", c.hour_platform and not c.min_platform)
	c = _clock(11, 51)
	th.check("11:51 / 12:09: ranges 10..20 and 40..50 end at 50 / start at 10", not c.min_platform and not _clock(1, 9).min_platform and _clock(1, 10).min_platform and _clock(1, 50).min_platform)
	c = _clock(12, 10)
	var qm := c.quad(false)
	var okq := qm[0].is_equal_approx(Vector2(834, 464) + Vector2(-2 * cos(PI / 3) + 96 * sin(PI / 3), -2 * sin(PI / 3) - 96 * cos(PI / 3))) and qm[1].is_equal_approx(Vector2(834, 464) + Vector2(-2 * cos(PI / 3), -2 * sin(PI / 3))) and qm[2].is_equal_approx(Vector2(834, 464) + Vector2(2 * cos(PI / 3), 2 * sin(PI / 3)))
	th.check("12:10 quad corners P1 (-2, -96), P2 (-2, 0), P3 (2, 0) rotated by +60 deg about the pivot (y down)", okq, str(qm))
	var tip_y := 464.0 - 80.0 * tan(deg_to_rad(30.0)) - 2.0 / cos(deg_to_rad(30.0))
	th.check("12:10 the minute strip rises to the right (a = 60 deg): row at x + 83 = y - 48", absf(float(c.oneway_y(834 + 80)) - (tip_y - 0.5)) <= 1.5, "row=%d tip=%.2f" % [c.oneway_y(834 + 80), tip_y])
	c = _clock(12, 40)
	th.check("12:40: minute 240 deg, the strip falls to the left", c.min_platform and c.oneway_y(834 - 80) > 464, "row=%d" % c.oneway_y(834 - 80))
	GimmickClockHand.time_override = {}
	var n := GimmickClockHand.now()
	th.check("without an override the local system time is read", n.has("hour") and n.has("minute"))
	th.finish()
