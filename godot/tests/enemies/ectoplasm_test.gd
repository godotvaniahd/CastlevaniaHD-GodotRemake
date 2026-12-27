# Headless test: godot --headless --path godot --script res://tests/enemies/ectoplasm_test.gd   (docs/enemies/fu_he.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

func _fx_count() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxBurst or c is FxBlob or c is FxSprite:
			n += 1
	return n

func _fx_kinds() -> Dictionary:
	var k := {"burst": 0, "blob": 0, "spark": 0}
	for c in root.get_children():
		if c is FxBurst: k.burst += 1
		elif c is FxBlob: k.blob += 1
		elif c is FxSprite: k.spark += 1
	return k

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(600, 300)
	root.add_child(target)
	var e := EnemyEctoplasm.new()
	e.position = Vector2(400, 300)
	root.add_child(e)
	e.setup("res://assets/enemies/fu_he", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fu_he/enemy.json")), target)
	var max_d := 0.0
	var max_v := 0.0
	var min_v := INF
	e._ensure_init()
	th.check("state 0: dir = (set.dat facing x, 0)", e.dir == Vector2(e.set_facing, 0), str(e.dir))
	th.check("art never mirrored (Init 0x822cfc88 never calls the part flip vt+0x70): facing stays art_dir", e.facing == e.art_dir, str(e.facing))
	var e2 := EnemyEctoplasm.new()
	e2.position = Vector2(100, 300)
	e2.facing = -1
	root.add_child(e2)
	e2.setup("res://assets/enemies/fu_he", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fu_he/enemy.json")), target)
	e2._ensure_init()
	th.check("set.dat facing -1: first drift direction (-1, 0), art not mirrored", e2.dir == Vector2(-1, 0) and e2.facing == e2.art_dir, "%s %d" % [e2.dir, e2.facing])
	e2.queue_free()
	th.check("layer 5 (FRONT): drawn in front of the players", e.z_index == DrawOrder.FRONT, str(e.z_index))
	var hb: Array = e.hurt_boxes()
	th.check("hit box = the body frame box around the pivot (20, 19): x -8..9, y -16..16 (vt+0x9c 0x822d24c0)", hb.size() == 1 and hb[0] == Rect2(e.position + Vector2(-8, -16), Vector2(17, 32)) and e.contact_boxes().size() == 1, str(hb))
	th.check("five wisp parts, frames 19..23, behind the body", e.wisps.size() == 5 and e.get_child(0) == e._wisp_layer, str(e.wisps.size()))
	await physics_frame
	await physics_frame
	var wisp_seen := 0
	var wisp_above := true
	var wisp_rise := true
	var flick := false
	var max_scale := 0.0
	var prev_vis := {}
	var prev_y := {}
	for i in 600:
		await physics_frame
		for w in e.wisps:
			if w.st == 1:
				if w.spr.visible: wisp_seen += 1
				if w.n == 1 and w.pos.y > e.position.y + 2.0: wisp_above = false   # spawn y = body y + 12 sin(a + 3), a in 0..180 deg: -12 .. +1.7 px
				if prev_y.has(w) and w.n > 1 and w.pos.y >= prev_y[w]: wisp_rise = false
				if prev_vis.has(w) and w.n > 1 and prev_vis[w] == w.spr.visible: pass
				elif prev_vis.has(w) and w.n > 1: flick = true
				max_scale = maxf(max_scale, w.scale)
				prev_y[w] = w.pos.y
				prev_vis[w] = w.spr.visible
			else:
				prev_y.erase(w)
				prev_vis.erase(w)
		max_d = maxf(max_d, e.position.distance_to(e.home))
		max_v = maxf(max_v, e.vel.length())
		min_v = minf(min_v, e.vel.length())
	th.check("wanders at a constant 10 px/s near home", e.state == EnemyEctoplasm.S_WANDER and absf(max_v - 10.0) < 0.01 and absf(min_v - 10.0) < 0.01 and max_d < 120.0, "v=%f..%f d=%f" % [min_v, max_v, max_d])
	th.check("wisps spawn at the head and rise (vel.y -0.5..-1.8 px per frame)", wisp_seen > 100 and wisp_above and wisp_rise, "seen %d above %s rise %s" % [wisp_seen, wisp_above, wisp_rise])
	th.check("wisps flicker (drawn every other frame) and shrink from scale 1", flick and max_scale <= 1.0 and max_scale > 0.95, str(max_scale))
	var w0 = e.wisps[0]
	w0.st = 1; w0.age = 0.0; w0.fade = 0.0; w0.n = 0
	var life := 0
	while w0.st == 1 and life < 200:
		e._wisps(1.0 / 60.0, 1.0)
		life += 1
	th.check("a wisp lives 11..35 frames (fade from age > rand(10, 30), 4000 / s)", life >= 11 and life <= 35, str(life))
	e.zoom_fit = func() -> Vector2: return Vector2(1.0, 2.0)
	th.check("LOD: 2 wisps at full-screen zoom", e._wisp_count() == 2)
	e.zoom_fit = func() -> Vector2: return Vector2(2.0, 0.5)
	target.position = e.position + Vector2(900, 0)
	th.check("LOD: no new wisps past 800 px at zoom 2 (1400 at zoom 1)", e._wisp_count() == 0)
	e.zoom_fit = func() -> Vector2: return Vector2(1.0, 0.5)
	th.check("LOD: 5 wisps within 1400 px at zoom 1", e._wisp_count() == 5)
	e.zoom_fit = Callable()
	target.position = Vector2(600, 300)
	# outside the spawn room the pull toward home is 0.01 stronger per axis
	e.room_at = func(p: Vector2) -> int: return 0 if p.x < 300.0 else 1
	e.home_room = 0
	e.dir = Vector2(1, 0)
	e.position = e.home + Vector2(50, 50)
	e._wander(1.0 / 60.0)
	th.check("out of the room: dir turns toward home", e.dir.x < 1.0 and e.dir.y < 0.0, str(e.dir))
	e.room_at = Callable()
	e.position = e.home
	e.receive_hit(1.0)
	th.check("hit: wobble on, goal = player position", e.wobble and e.goal == target.position)
	var scaled := false
	for i in 30:
		await physics_frame
		if absf(e.spr.scale.y - 1.0) > 0.05 and e.spr.scale.x == 1.0: scaled = true
	th.check("wobble scales the body's height only (0x822402e0 = part vt+0x58)", scaled)
	for i in 30: await physics_frame
	th.check("after 49 frames: lunge", e.state == EnemyEctoplasm.S_LUNGE, str(e.state))
	var closest := 1e9
	var max_speed := 0.0
	var sub2_end_x := INF
	var sub1_end_dy := INF
	var prev_sub := 0
	for i in 1200:
		await physics_frame
		if prev_sub == 1 and e.sub == 2: sub1_end_dy = absf(e.ctrl.y - e.goal.y)
		if prev_sub == 2 and e.sub == 3: sub2_end_x = absf(e.position.x - e.goal.x)   # tested after this frame's step
		prev_sub = e.sub
		closest = minf(closest, e.position.distance_to(e.goal))
		max_speed = maxf(max_speed, e.speed)
		if e.state == EnemyEctoplasm.S_WANDER: break
	th.check("spiral ends with its point within 50 px of the goal's y", sub1_end_dy < 50.0, str(sub1_end_dy))
	th.check("dash ends within 3 px of the goal's x", sub2_end_x <= 3.0, str(sub2_end_x))
	th.check("spirals in and passes the goal", closest < 10.0, str(closest))
	th.check("speed ramps to about 4 px / frame", max_speed < 4.06 and max_speed > 3.9, str(max_speed))
	th.check("brakes back to wandering, speed kept", e.state == EnemyEctoplasm.S_WANDER and e.speed > 0.9 and e.speed <= 1.0, str(e.speed))
	# spiral start angle (sub 0): angle of (body - goal)
	e.state = EnemyEctoplasm.S_LUNGE
	e.sub = 0
	e.goal = e.position + Vector2(-30, 40)
	e._lunge(1.0)
	var n0 := (e.goal - e.position).normalized()
	th.check("spiral starts at the body's angle, 140 px out", Vector2(cos(e.ang), sin(e.ang)).distance_to(-n0) < 1e-4 and e.ctrl.distance_to(e.goal - n0 * 140.0) < 1e-3, "%f %s" % [e.ang, e.ctrl])
	e.state = EnemyEctoplasm.S_WANDER
	e.sub = 0
	e.receive_hit(9999.0)
	th.check("death state 4", e.state == EnemyEctoplasm.S_DEAD)
	var y0 := e.position.y
	await physics_frame
	await physics_frame
	var k := _fx_kinds()
	th.check("death: spark and flame-blob emitters", k.spark >= 1 and k.blob >= 2 and k.burst >= 2, str(k))
	var lay_ok := true
	for c in root.get_children():
		if c is FxBlob: lay_ok = lay_ok and c.z_index == DrawOrder.EFFECT_ORTHO
		elif c is FxSprite: lay_ok = lay_ok and c.z_index == DrawOrder.EFFECT_ORTHO
	th.check("effect layers: the emitters 0x822cff10 / 0x822d21a8 give both layer 3, depth 65535 (0x8222b508): behind the body (layer 5)", lay_ok)
	var dvx := false
	for i in 58:
		await physics_frame
		for w in e.wisps:
			if w.st == 1 and absf(w.vel.x) > 0.5: dvx = true
	th.check("death: sinks (y + 3 t^2 per frame)", e.position.y > y0 + 40.0, str(e.position.y - y0))
	th.check("death: shrinks (x = scale, y = scale - 0.5 sin(25 t)) and narrows the wisp spread", e.spr.scale.x < 0.9 and e.spread < 81.0 and e.spr.modulate.a < 0.6, "%s %f %f" % [e.spr.scale, e.spread, e.spr.modulate.a])
	th.check("death: wisps jitter (vel.x rand(-5, 5))", dvx)
	for i in 80: await physics_frame
	th.check("faded out after 128 frames", e.removed and not e.visible)
	th.check("effects still running", _fx_count() > 0, str(_fx_count()))
	e.queue_free()
	for i in 300: await physics_frame
	th.check("the effects free themselves after the Ectoplasm is gone", _fx_count() == 0, str(_fx_kinds()))
	th.finish()
