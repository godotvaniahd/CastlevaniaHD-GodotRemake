# Headless test: godot --headless --path godot --script res://tests/enemies/eye_test.gd   (docs/roadmap/M1/17)
extends SceneTree
var th := TestHarness.new(self)

func _make(param: int, target: Node2D) -> EnemyEye:
	var e := EnemyEye.new()
	e.param = param
	e.position = Vector2(200, 200)
	root.add_child(e)
	e.setup("res://assets/enemies/eye", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/eye/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(1000, 200)   # far away
	root.add_child(target)
	var e := _make(0, target)
	th.check("EnemyParam HP 8", e.max_hp == 8.0, str(e.max_hp))
	for i in 30: await physics_frame
	th.check("param 0 dormant while player far", e.state == EnemyEye.S_DORMANT and e.vel == Vector2.ZERO, "state=%d" % e.state)
	target.position = e.position + Vector2(140, -100)
	for i in 200: await physics_frame
	th.check("wakes inside +-150 box -> chase", e.state == EnemyEye.S_CHASE, "state=%d" % e.state)
	var lo := 999.0
	var hi := 0.0
	for i in 240:
		await physics_frame
		lo = minf(lo, e.spd); hi = maxf(hi, e.spd)
	th.check("chase speed band 40..60", lo >= 38.0 and hi <= 62.0, "%.1f..%.1f" % [lo, hi])
	var d0 := e.position.distance_to(target.position)
	th.check("chase closes in", d0 < 172.0, str(d0))

	var w := _make(2, Node2D.new())
	for i in 600: await physics_frame
	th.check("param 2 wanders", w.state == EnemyEye.S_WANDER, "state=%d" % w.state)
	th.check("wandering: the pupil rests in the centre (no pupil routine in 0x822ccccc)", w.pupil != null and w.pupil.position == Vector2.ZERO, str(w.pupil.position))
	th.check("wander stays near home (pull-back past 150 px is only 0.5 x speed)", w.position.distance_to(w.spawn_pos) < 300.0, str(w.position.distance_to(w.spawn_pos)))
	# 0x822ce5b0: farther than 150 px from home -> vel = dir x speed + normalize(home - part) x 0.5 x speed x dt x 60
	w.position = w.spawn_pos + Vector2(400, 0)
	w.dirv = Vector2(0, 1)
	w.vel = Vector2(0, 30)
	w.t = 0.0
	w._wander(1.0 / 60.0)
	th.check("wander pull-back term toward home past 150 px", w.vel.x < -14.0 and w.vel.x > -16.0, str(w.vel))
	# tail (vt+0xb4 0x822cddf8): ball at the centre, entries integer, tip = part 0 at e[7], lengths 16 12 12 10 9 4 x amp / 16
	w.amp = 16.0
	w.phase = -PI * 0.5   # joint 1: a = 0, then phi += 0.872665 - 0.434783 = 0.437882; joint 2: a = pi / 3 sin(0.437882) = 0.4449
	w._tail(1.0 / 60.0)
	var a2 := PI / 3.0 * sin(-PI * 0.5 + 0.872665 - 0.434783 + PI * 0.5)
	var e2 := Vector2(float(int(sin(a2) * 16.0)), float(int(cos(a2) * 16.0)))
	th.check("tail: ball at the centre, first segment = (sin a, cos a) x 16 truncated", w.ball.position == Vector2.ZERO and w._entry(2) == e2 and e2 == Vector2(6, 14), "%s %s %s" % [w.ball.position, w._entry(2), e2])
	# tip angle: seven joints, a = pi / 3 sin(phi + pi / 2), phi += 0.872665 - 0.434783 cos(a); then 1.7 a + 3 pi / 2 (doubles 0x821dfa08 / 0x821dfa10), counter-clockwise
	w.phase = 0.4
	w._tail(1.0 / 60.0)
	var phi7 := 0.4
	var a7 := 0.0
	for r in 7:
		a7 = PI / 3.0 * cos(phi7)
		phi7 += 0.872665 - 0.434783 * cos(a7)
	th.check("tail tip angle 1.7 a + 3 pi / 2", absf(angle_difference(w.tail[0].rotation, -(1.7 * a7 + 1.5 * PI))) < 1e-4, "%f a %f" % [w.tail[0].rotation, a7])
	var ints := true
	for i in 8:
		var en: Vector2 = w._entry(i)
		if en.x != floorf(en.x) or en.y != floorf(en.y): ints = false
	th.check("tail: tip part 0 at e[7], entries integer", ints and w.tail[0].position == w._entry(7), str(w._entry(7)))
	th.check("one box only (body +-5), no tail boxes", w.boxes().size() == 1 and w.boxes()[0].size == Vector2(10, 10))

	var h := _make(0, Node2D.new())
	for i in 5: await physics_frame
	h.receive_hit(1.0)
	for i in 120: await physics_frame
	th.check("hit wakes a dormant eye", h.state == EnemyEye.S_CHASE, "state=%d" % h.state)
	h.kill()
	for i in 20: await physics_frame
	th.check("death: segments vanish over time", h.state == EnemyEye.S_DEATH and h._hidden_segs > 0 and h._hidden_segs < 6, "segs=%d" % h._hidden_segs)
	for i in 30: await physics_frame
	th.check("death done after 35 frames", h.removed and not h.visible, "state=%d" % h.state)
	# exe structure (docs/enemies/eye.md): frame parts 14, 13, 12, 12, 11, 11 + ball 15 + pupil 16, body drawn last (in front)
	th.check("tail parts are 6 (frames 14 13 12 12 11 11 tip -> base), ball and pupil exist", h.tail.size() == 6 and h.ball != null and h.pupil != null)
	th.check("body sprite is the last child (drawn in front of the parts)", h.get_child(h.get_child_count() - 1) == h.spr)
	# wake box: target body middle inside +-150 AND the same room id
	var tw := Node2D.new()
	root.add_child(tw)
	var w2 := _make(0, tw)
	w2.position = Vector2(500, 500)
	tw.position = Vector2(650, 350)
	th.check("wake box edge (150, -150) inclusive", w2._in_wake_box())
	tw.position = Vector2(651, 350)
	th.check("wake box: 151 px outside", not w2._in_wake_box())
	tw.position = Vector2(600, 500)
	w2.room_at = func(p: Vector2) -> int: return 0 if p.x < 550.0 else 1
	th.check("wake box: other room id at the target: no wake", not w2._in_wake_box())
	w2.room_at = func(_p: Vector2) -> int: return 3
	th.check("wake box: same room id: wakes", w2._in_wake_box())
	# chase acceleration axes keep their sign when the eye is level with the target
	w2.acc_v = Vector2(0.8, -0.8)
	tw.position = Vector2(w2.position.x, w2.position.y)
	w2.spd = 50.0
	w2.dirv = Vector2(1, 0)
	w2._chase(1.0 / 60.0)
	th.check("level with the target: accel stays (+0.8, -0.8)", w2.acc_v == Vector2(0.8, -0.8), str(w2.acc_v))
	# effects free themselves: nothing of the death bursts is left 6 s after the kill
	var fx := 0
	for i in 400:
		await physics_frame
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is FxBurst:
			fx += 1
	th.check("death bursts (FxSprite / FxBlob / FxBurst) free themselves", fx == 0, str(fx))
	# blink (Think 2 / 3): flag clear + the anim reached its end -> hold (play mode 0); flag set -> play mode 1, flag cleared
	var b := _make(2, Node2D.new())
	await physics_frame
	b.blink = false
	b._wrapped = true
	b._blink()
	var held := b.spr.speed_scale == 0.0 or b.blink
	b.blink = true
	b._wrapped = false
	b._blink()
	th.check("blink: hold at the anim end, a set flag replays it once", held and b.spr.speed_scale == 1.0 and not b.blink)
	# param 1 wake (0x82240348(this, 1, 0)): no floor within the 16 px scan below the point
	var p1 := _make(1, Node2D.new())
	p1.is_solid = func(q: Vector2) -> bool: return q.y >= p1.position.y + 7.0
	th.check("param 1: floor below -> no wake", not p1._no_floor_below())
	p1.is_solid = func(_q: Vector2) -> bool: return false
	th.check("param 1: floor gone -> wake test true", p1._no_floor_below())
	th.finish()
