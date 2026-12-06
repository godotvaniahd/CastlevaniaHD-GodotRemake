# Headless test: godot --headless --path godot --script res://tests/gimmicks/ceiling_test.gd   (docs/gimmicks/ceilingGuillotine.md fix list 1-6, ceilingEgypt / ceilingPocky fix lists)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 600.0


func _run(g: GimmickCeiling, secs: float) -> void:
	for i in int(secs / DT + 0.5):
		g.step(DT)

func _until(g: GimmickCeiling, st: int, limit: float) -> float:
	var t := 0.0
	while g.state != st and t < limit:
		g.step(DT)
		t += DT
	return t

func _synth(cls, mode: int, wait: float, md := 200.0):
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	var g = cls.new()
	g.stage = so
	g.x0 = 500.0
	g.top = 100.0
	g.flags = g._flags()
	g.ceiling_y = 60.0
	g.floor_y = 100.0 + md
	g.max_drop = md
	g.mode = mode
	g.wait = wait
	g.started = true   # built without _make: no stage-start hook, already started
	g.position = Vector2(500, 100)
	so.add_child(g)
	so.bones.append(g)
	g._load()
	return g

func _init() -> void:
	await th.setup()
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	# ---- 00_04 placement, Normal and Hard
	var hit := StageHit.load_bin("res://assets/stage00_04/stage00_04_hit.bin")
	p.hit = hit
	var want_w := {false: [0.6, 0.4, 0.5, 0.3, 0.6, 0.8], true: [0.3, 0.2, 0.1, 0.2, 0.3, 0.4]}
	var want_p := {false: [1.5, 1.2, 1.0], true: [1.0, 0.6, 0.5]}
	for hard in [false, true]:
		var so := StageObjects.new()
		so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
		root.add_child(so)
		so.setup(hit, "00_04", [p], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		var gg := []
		var eg := []
		var pk := []
		for c in so.get_children():
			if c is GimmickCeilingGuillotine: gg.append(c)
			elif c is GimmickCeilingEgypt: eg.append(c)
			elif c is GimmickCeilingPocky: pk.append(c)
		var tag := "Hard" if hard else "Normal"
		th.check("%s: 6 ceilingGuillotine / 7 ceilingEgypt / 3 ceilingPocky" % tag, gg.size() == 6 and eg.size() == 7 and pk.size() == 3, "%d %d %d" % [gg.size(), eg.size(), pk.size()])
		var ok := true
		for i in gg.size():
			ok = ok and gg[i].mode == 1 and absf(gg[i].wait - want_w[hard][i]) < 1e-5
		th.check("%s: guillotine timer waits p1 = %s" % [tag, str(want_w[hard])], ok and gg.size() == 6)
		ok = pk.size() == 3
		for i in pk.size():
			ok = ok and pk[i].mode == 1 and absf(pk[i].wait - want_p[hard][i]) < 1e-5
		th.check("%s: pocky timer waits p1 = %s" % [tag, str(want_p[hard])], ok)
		ok = eg.size() == 7
		for e in eg:
			ok = ok and e.mode == 0
		th.check("%s: egypt = message mode" % tag, ok)
		if eg.size() > 0:
			th.check("%s: egypt top = y + 32, max drop = floor - top > 0" % tag, eg[0].top == 2016.0 + 32.0 and eg[0].max_drop > 0.0, "D=%s" % eg[0].max_drop)
		if gg.size() > 0:
			th.check("%s: guillotine top = y + 40" % tag, gg[0].top == 2768.0 + 40.0, "D=%s ceil=%s floor=%s" % [gg[0].max_drop, gg[0].ceiling_y, gg[0].floor_y])
		if pk.size() > 0:
			th.check("%s: pocky top = y" % tag, pk[0].top == 1664.0, "D=%s" % pk[0].max_drop)
		var snap_ok := true
		for c in gg + eg + pk:   # fix 7: ceiling / floor = the exe snap helpers with limit 0
			var yy := int(c.top - c._top_offset())
			snap_ok = snap_ok and c.ceiling_y == float(so.snap_ceil(int(c.x0), yy, 0)) - 1.0 and c.floor_y == float(so.snap_floor(int(c.x0), yy + 16, 0))
		th.check("%s: every 00_04 ceiling uses snap_ceil(x, y, 0) - 1 / snap_floor(x, y + 16, 0)" % tag, snap_ok)
		so.queue_free()
	# ---- ceilingGuillotine cycle (synthetic, D = 200)
	var g: GimmickCeilingGuillotine = _synth(GimmickCeilingGuillotine, 1, 0.5)
	th.check("flags 0x30021, atk 10, strong knock, not breakable", g.flags == 0x30021 and g.atk == 10.0 and not g.has_method("take_player_hit") and not g.has_method("hurt_rect"))
	th.check("percent hit: 10 % of max HP", CvDamage.enemy_hits_player(g.atk, g.flags, 0.0, 0.0, 300.0, []) == 30.0)
	g.step(DT)
	th.check("state 0 -> 1 (load), harmful off", g.state == 1 and not g.harmful)
	g.step(DT)
	th.check("state 1 -> 2: region on, armed", g.state == 2 and g.harmful and g.region_on)
	th.check("box at rest: x +-9, y (top - 24 .. top + 4)", g.box == Rect2(491.0, 76.0, 18.0, 28.0), str(g.box))
	var rt := Rect2(495, 90, 8, 12)
	th.check("region active at rest (also at the top)", g.hits_rect(rt))
	var t := _until(g, 3, 2.0)
	th.check("first drop p1 s after arming (0.5 s)", absf(t - 0.5) < 0.01, "t=%.3f" % t)
	th.check("fall start SE 0x106 at (x, floor)", g.sounds.size() == 1 and g.sounds[0][0] == 0x106 and g.sounds[0][1] == Vector2(500, 300))
	t = _until(g, 4, 3.0)
	var fall_t := sqrt(2.0 * 200.0 / 800.0)
	th.check("fall time sqrt(2 D / 800) = %.3f s" % fall_t, absf(t - fall_t) < 0.01, "t=%.3f" % t)
	var impact := 800.0 * fall_t
	th.check("bounce speed = -0.5 x the impact speed", absf(g.speed + 0.5 * impact) < 3.0, "v=%.1f (impact %.1f)" % [g.speed, impact])
	th.check("first landing: SE 0x105 + dust 2 puffs (x -4 .. x +4, floor - 4)", g.sounds.size() == 2 and g.sounds[1][0] == 0x105 and g.dust_log.size() == 1 and g.dust_log[0][0] == 2 and g.dust_log[0][1] == Vector2(496, 296) and g.dust_log[0][2] == Vector2(504, 296))
	var minimum := g.drop
	for i in int(2.0 / DT):
		g.step(DT)
		minimum = minf(minimum, g.drop)
		if g.state == 5:
			break
	th.check("bounce height about D / 4 = 50 px", absf((200.0 - minimum) - 50.0) < 4.0, "h=%.1f" % (200.0 - minimum))
	th.check("second landing SE 0x105", g.sounds.size() == 3 and g.sounds[2][0] == 0x105 and g.drop == 200.0)
	th.check("box on the floor: bottom = top + D + 4", g.box.end.y == 100.0 + 200.0 + 4.0, str(g.box))
	t = _until(g, 6, 3.0)
	th.check("1.5 s on the floor", absf(t - 1.5) < 0.01, "t=%.3f" % t)
	g.message(true)   # lost message: during the rise the trigger stays set until the rise ends
	t = _until(g, 7, 5.0)
	th.check("rise D / 80 = 2.5 s", absf(t - 2.5) < 0.02, "t=%.3f" % t)
	th.check("trigger cleared at the end of the rise, drop 0", not g.trigger and g.drop == 0.0)
	t = _until(g, 2, 3.0)
	th.check("1.0 s top wait", absf(t - 1.0) < 0.01, "t=%.3f" % t)
	# trigger lost during the fall: a message mid fall is cleared at the end of the rise
	var m: GimmickCeilingGuillotine = _synth(GimmickCeilingGuillotine, 0, 0.0)
	_run(m, 0.01)
	_run(m, 1.0)
	th.check("message mode: never falls without a message", m.state == 2)
	m.message(false)
	_run(m, 0.05)
	th.check("0x20a byte 0 is ignored", m.state == 2 and not m.trigger)
	m.message(true)
	_run(m, 0.01)
	th.check("0x20a byte 1 (and 0x209) start the fall", m.state == 3)
	m.trigger = false
	m.message(null)
	th.check("0x209 = trigger", m.trigger)
	# hit and re-hit
	g.step(DT)
	g.drop = 100.0
	g._pose()
	var hb := g.box
	th.check("hits a player rect in the box", g.hits_rect(Rect2(hb.position + Vector2(4, 4), Vector2(8, 16))))
	g.on_player_hit()
	th.check("0.5 s re-hit", not g.hits_rect(Rect2(hb.position + Vector2(4, 4), Vector2(8, 16))))
	_run(g, 0.51)
	g.drop = 100.0
	g._pose()
	th.check("hits again after 0.5 s", g.hits_rect(Rect2(g.box.position + Vector2(4, 4), Vector2(8, 16))))
	# ---- ceilingEgypt
	var e: GimmickCeilingEgypt = _synth(GimmickCeilingEgypt, 0, 0.0)
	th.check("egypt flags 0x30081", e.flags == 0x30081 and e._top_offset() == 32.0)
	_run(e, 0.01)
	th.check("egypt box x +-48, y (top - 24 .. top + 4)", e.box == Rect2(452.0, 76.0, 96.0, 28.0), str(e.box))
	e.message(true)
	_run(e, 0.01)
	th.check("press drops it, SE 0x113", e.state == 3 and e.sounds[0][0] == 0x113)
	e.message(true)   # a press during the fall is lost (trigger already set, cleared at the end of the rise)
	_until(e, 4, 3.0)
	th.check("first landing: SE 0x112, dust 8 over x +-40 at floor - 4", e.sounds[1][0] == 0x112 and e.dust_log[0][0] == 8 and e.dust_log[0][1] == Vector2(460, 296) and e.dust_log[0][2] == Vector2(540, 296))
	_until(e, 7, 12.0)
	th.check("after the rise the trigger is cleared (the lost press does not re-fire)", not e.trigger and e.state == 7)
	e.message(true)   # during the 1 s top wait: fires right after re-arming
	_until(e, 2, 3.0)
	_run(e, 0.01)
	th.check("a press in the top wait drops it at once after re-arm", e.state == 3)
	# ---- ceilingPocky
	var k: GimmickCeilingPocky = _synth(GimmickCeilingPocky, 1, 1.5, 192.0)
	th.check("pocky flags 0x30081, top offset 0", k.flags == 0x30081 and k._top_offset() == 0.0)
	_run(k, 0.01)
	th.check("pocky box x +-8, y (ref - 64 .. ref)", k.box == Rect2(492.0, 36.0, 16.0, 64.0), str(k.box))
	th.check("anim flag on at arming", k.anim_play)
	var a0 := k.anim_t
	_run(k, 0.3)
	th.check("the anim advances at 60 ticks/s (0.3 s = 18 ticks)", absf(k.anim_t - a0 - 18.0) < 0.5 and k.frame_index() == 4, "t=%.1f f=%d" % [k.anim_t, k.frame_index()])
	t = _until(k, 3, 3.0)
	th.check("first drop after p1 = 1.5 s", absf((t + 0.3) - 1.5) < 0.02, "t=%.3f" % (t + 0.3))
	_until(k, 4, 3.0)
	th.check("first landing: SE 0x112 + dust 3 over x +-12", k.sounds[1][0] == 0x112 and k.dust_log[0][0] == 3 and k.dust_log[0][1] == Vector2(488, 288))
	_until(k, 5, 3.0)
	th.check("anim flag off at the second landing", not k.anim_play)
	var af := k.anim_t
	_run(k, 1.0)
	th.check("the frame holds on the floor", k.anim_t == af)
	_until(k, 6, 3.0)
	th.check("anim flag on again at the rise start", k.anim_play)
	th.finish()
