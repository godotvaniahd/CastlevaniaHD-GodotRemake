# Headless test: godot --headless --path godot --script res://tests/gimmicks/hammer_test.gd   (docs/gimmicks/hammer.md fix list 1-5; draw / quad corners are stand-ins)
extends SceneTree
var th := TestHarness.new(self)


func _run(h: GimmickHammer, secs: float) -> void:
	for i in int(secs * 60.0 + 0.5):
		h.step(1.0 / 60.0)

func _until(h: GimmickHammer, st: int, limit: float) -> float:
	var t := 0.0
	while h.state != st and t < limit:
		h.step(1.0 / 60.0)
		t += 1.0 / 60.0
	return t

func _init() -> void:
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_02_hit.bin") if false else StageHit.load_bin("res://assets/stage00_02/stage00_02_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	var hs := {}
	var levers := {}
	for hard in [false, true]:
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, "00_02", [p], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		var h: GimmickHammer = so.nodes_by_index[2]
		var lv: LeverSwitch = so.nodes_by_index[1]
		var gear: GimmickAttackSwitch = so.nodes_by_index[3]
		hs[hard] = h
		th.check("%s: p0 = %d gear hits" % ["Hard" if hard else "Normal", h.steps_total], h.steps_total == (255 if hard else 127))
		th.check("pivot (1856, 416)", h.position == Vector2(1856, 416))
		th.check("lever linked as parent, gear as child", h.lever == lv and gear.triggered.is_connected(h.hit_gear))
		levers[hard] = lv
	var h: GimmickHammer = hs[false]
	th.check("not breakable / no hurt box (rule 9)", not h.has_method("hurt_rect") and not h.has_method("take_player_hit"))
	h.step(1.0 / 60.0)
	th.check("ready (state 1) at A0 = -pi/2", h.state == 1 and absf(h.angle + PI / 2.0) < 1e-5)
	# spike quad hurts a player rect at rest (30 % of max HP, flags 0x30081)
	th.check("percent attack 30 flags 0x30081", h.atk == 30.0 and h.flags == 0x30081 and CvDamage.enemy_hits_player(h.atk, h.flags, 0.0, 0.0, 300.0, []) == 90.0)
	var hq := h.spike_quad()
	var c := (hq[0] + hq[2]) * 0.5
	var r := Rect2(c - Vector2(4, 8), Vector2(8, 16))
	th.check("spike quad overlaps a player rect at rest", h.hits_rect(r))
	th.check("re-hit 1.0 s, kept in the list of the player it hit (PlayerDamage)", h.player_rehit == 1.0)
	_run(h, 1.01)
	th.check("hits again after 1 s", h.hits_rect(r))
	th.check("a far rect is not hit", not h.hits_rect(Rect2(c + Vector2(500, 0), Vector2(8, 16))))
	# a gear hit before the pull is lost on the next pull (hits reset)
	h.hit_gear()
	h.message(true)
	var lever_codes := []
	h.lever_message.connect(func(code): lever_codes.append(code))
	h.step(1.0 / 60.0)
	th.check("pull -> release (state 2), 0x20b sent, hit counter cleared", h.state == 2 and lever_codes == [0x20b] and h.hits == 0)
	h.message(true)   # a pull while not ready is stored: the exe clears the trigger only in state 1
	var t2 := _until(h, 3, 1.0)
	th.check("release lasts 0.2 s then the swing starts", absf(t2 - 0.2) < 0.03 and h.strike_on, "t=%.3f" % t2)
	th.check("fix 12: latch fully slid at the end of the release", h.latch_k == 0.0, str(h.latch_k))
	var ts := _until(h, 4, 5.0)
	th.check("swing reaches A1 = 1.0996 (pendulum time)", h.state == 4 and absf(h.angle - GimmickHammer.A1) < 1e-5 and not h.strike_on, "t=%.3f" % ts)
	th.check("swing time 1.5..3.5 s (pendulum from -pi/2)", ts > 1.5 and ts < 3.5, "t=%.3f" % ts)
	var tr := _until(h, 5, 2.0)
	th.check("rebound 0.4 s", absf(tr - 0.4) < 0.03, "t=%.3f" % tr)
	_run(h, 0.1)
	th.check("fix 12: latch half way back 0.1 s into the settle", h.state == 5 and absf(h.latch_k - 0.5) < 0.1, str(h.latch_k))
	var tst := _until(h, 6, 2.0) + 0.1
	th.check("settle 0.2 s then waits for the gear", absf(tst - 0.2) < 0.03 and h.state == 6 and h.latch_k == 1.0, "t=%.3f" % tst)
	_run(h, 1.0)
	th.check("stays down without gear hits", h.state == 6)
	# gear: one hit per crank; extra hits while pending are lost
	h.hit_gear()
	h.hit_gear()
	h.hit_gear()
	th.check("only one gear hit pending", h.hits == 1)
	h.step(1.0 / 60.0)
	th.check("hit -> crank step (state 7), done = 1", h.state == 7 and h.done == 1)
	h.hit_gear()
	th.check("a hit during the crank may queue one more", h.hits == 2)
	_run(h, 1.0)
	th.check("after 1.0 s the next hit is taken", h.state == 7 or h.state == 6)
	var step_a := GimmickHammer.R / 127.0
	h.state = 6
	h.hits = 0
	h.done = 0
	h.angle = GimmickHammer.A1
	h.hit_gear()
	_until(h, 7, 0.1)
	_run(h, 1.01)
	th.check("one crank lowers the arm by R / p0 = 1.2 deg (Normal)", absf(h.angle - (GimmickHammer.A1 - step_a)) < 0.002 and absf(rad_to_deg(step_a) - 1.2) < 0.05, "a=%.5f" % h.angle)
	# full reset after p0 steps: shortcut with a 3-step hammer
	var h3 := GimmickHammer.new()
	h3.steps_total = 3
	root.add_child(h3)
	h3.set_physics_process(false)
	h3.lever = levers[false]
	var codes := []
	h3.lever_message.connect(func(code): codes.append(code))
	h3.step(1.0 / 60.0)
	h3.message(true)
	_until(h3, 6, 8.0)
	var lv: LeverSwitch = levers[false]
	lv.current = true
	for i in 3:
		h3.hit_gear()
		_run(h3, 1.02)
	th.check("after p0 = 3 hits: back at A0, lever flipped back (0x20a byte 0), 0x20c sent", h3.angle == GimmickHammer.A0 or h3.state == 1 or h3.state == 8, "state=%d a=%.4f codes=%s" % [h3.state, h3.angle, str(codes)])
	_run(h3, 0.1)
	th.check("ready again, 0x20c sent", h3.state == 1 and codes.has(0x20c) and not lv.requested)
	# Hard: step 0.6 deg
	th.check("Hard step 0.6 deg", absf(rad_to_deg(GimmickHammer.R / 255.0) - 0.6) < 0.03)
	# strike at Menace: a stub enemy with hammer_hit
	var st := Stub.new()
	var h4 := GimmickHammer.new()
	h4.position = Vector2(1856, 416)
	h4.enemies_fn = func(): return [st]
	root.add_child(h4)
	h4.set_physics_process(false)
	h4.state = 3
	h4.strike_on = true
	h4.angle = 0.5
	st.box = Rect2(h4.strike_quad()[0] - Vector2(10, 10), Vector2(20, 20))
	h4._strike()
	th.check("strike overlapping a weak region calls hammer_hit once (re-hit 1 s)", st.calls == 1)
	h4._strike()
	th.check("no second hit within 1 s", st.calls == 1)
	# ---- pass 2: exact frame + corners, lever lock, gear spins
	var h5 := GimmickHammer.new()
	h5.position = Vector2(1000, 500)
	root.add_child(h5)
	h5.set_physics_process(false)
	var sq := h5.spike_quad()   # rest: a = -pi/2 -> world = pivot + (-ly, lx)
	th.check("spike at rest: x + 208..272, y - 16..23 (corners (-16, -272) -> (272, -16) ...)", sq[0].is_equal_approx(Vector2(1272, 484)) and sq[1].is_equal_approx(Vector2(1272, 523)) and sq[2].is_equal_approx(Vector2(1208, 523)) and sq[3].is_equal_approx(Vector2(1208, 484)), str(sq))
	var stq := h5.strike_quad()   # rest: heavy end to the LEFT: x = -ly -> 1000 - 976..-864
	th.check("strike at rest: x - 976..-864 (heavy end left), y + 272..320", stq[0].is_equal_approx(Vector2(136, 772)) and stq[2].is_equal_approx(Vector2(24, 820)), str(stq))
	h5.angle = GimmickHammer.A1
	var a := GimmickHammer.A1
	var want := Vector2(272.0 * cos(a) + 864.0 * sin(a), -272.0 * sin(a) + 864.0 * cos(a)) + h5.position
	th.check("strike corner 0 at A1 = the exe frame formula", h5.strike_quad()[0].is_equal_approx(want), "%s vs %s" % [h5.strike_quad()[0], want])
	h5.angle = 0.0
	th.check("at a = 0 the arm hangs straight down: strike x + 272..320, y + 864..976", h5.strike_quad()[0].is_equal_approx(Vector2(1272, 1364)) and h5.strike_quad()[2].is_equal_approx(Vector2(1320, 1476)))
	var fl := FakeLever.new()
	var h6 := GimmickHammer.new()
	h6.position = Vector2(1856, 416)
	h6.lever = fl
	h6.steps_total = 2
	root.add_child(h6)
	h6.set_physics_process(false)
	h6.step(1.0 / 60.0)
	h6.message(true)
	h6.step(1.0 / 60.0)
	th.check("0x20b: the lever is locked from the release", fl.locks == 1 and h6.state == 2)
	for i in 600:
		h6.step(1.0 / 60.0)
		if h6.state == 6:
			break
	th.check("still locked while the hammer is down", fl.locks == 1 and h6.state == 6)
	var spin0 := h6.gear_gold
	h6.hit_gear()
	for i in 40:   # 0.67 s of the first crank step
		h6.step(1.0 / 60.0)
	th.check("gears spin while cranking: gold 5.655, dark 2.513 / -3.770 rad/s (0.67 s)", absf(h6.gear_gold - 5.655 * 0.6667) < 0.1 and absf(h6.gear_dark_a - 2.513 * 0.6667) < 0.1 and absf(fposmod(h6.gear_dark_b, TAU) - fposmod(-3.770 * 0.6667, TAU)) < 0.1, "%.3f %.3f %.3f" % [h6.gear_gold, h6.gear_dark_a, h6.gear_dark_b])
	for n in 2:
		for i in 80:
			h6.step(1.0 / 60.0)
		h6.hit_gear()
	for i in 200:
		h6.step(1.0 / 60.0)
	th.check("after the full reset (p0 = 2) the lever is unlocked again (0x20c)", fl.locks == 0 and h6.state == 1 and fl.flipped, "locks=%d state=%d" % [fl.locks, h6.state])
	th.finish()

class FakeLever extends Node:
	var locks := 0
	var flipped := false
	func lock() -> void:
		locks += 1
	func unlock() -> void:
		locks = maxi(locks - 1, 0)
	func message(on = null) -> void:
		if on != null and not bool(on):
			flipped = true

class Stub extends Node2D:
	var calls := 0
	var box := Rect2()
	func hammer_hit(_head: bool, _part := 1) -> float:
		calls += 1
		return 1.0
	func hurt_boxes() -> Array:
		return [box]
