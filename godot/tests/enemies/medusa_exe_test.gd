# Headless test: godot --headless --path godot --script res://tests/enemies/medusa_exe_test.gd   (docs/enemies/medusa.md checklist 2026-11-02)
# Head: own speed 60..100, hidden -> wait (delay) -> appear (facing to the far side, anim 1, alpha 0) -> fly (speed ramp x0.7, vertical weave limits +-2 /
# +-0.08, fade-in 100/s, boxes from alpha 127.5, fade-out 600/s past the far edge -> hidden again), stone variant (param), death (hp 1, effects, gone),
# reset; zone: asleep until the player is in the rect (the heads run from the stage load with a zero rect), delays frand(0.5, 2) x index, respawn timers, spawn limit arithmetic, 00_07 / 00_08 pools.
extends SceneTree
var th := TestHarness.new(self)

const DT := 1.0 / 60.0

func _mk(root: Node, param := 0, zr := Rect2(0, 0, 400, 100)) -> EnemyMedusaHead:
	var e := EnemyMedusaHead.new()
	root.add_child(e)
	e.setup("res://assets/enemies/medusa", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/medusa/enemy.json")), null)
	e.param = param
	e.zone = zr
	return e

func _init() -> void:
	SePlayer.enabled = false
	var root := Node2D.new()
	get_root().add_child(root)
	var e := _mk(root)
	th.check("own max speed 60..100", e.max_speed >= 60.0 and e.max_speed <= 100.0, str(e.max_speed))
	th.check("pivot (8, 16), mirror about the pivot, art faces left, layer 5", e.origin_shift == Vector2(-8, -16) and e._pivot_x() == 0.0 and e.art_dir == -1 and e.z_index == DrawOrder.FRONT)
	e._physics_process(DT)   # first update: Init + state 0 -> 1
	th.check("state 0 puts the head on a zone edge, int y in the zone, state 1", e.state == 1 and (e.position.x == 0.0 or e.position.x == 400.0) and e.position.y >= 0.0 and e.position.y < 100.0 and e.position.y == floorf(e.position.y), "%s state %d" % [e.position, e.state])
	th.check("hidden while waiting", not e.visible or e.alpha_v == 0.0)
	e.delay = 0.5
	var n := 0
	while e.state == 1 and n < 100:
		e._physics_process(DT)
		n += 1
	th.check("wait lasts delay (0.5 s = 30 updates)", n >= 29 and n <= 31 and e.state == 2, str(n))
	var edge_x := e.position.x
	e._physics_process(DT)
	th.check("appear: state 3, facing toward the far side (edge x0 -> right), anim 1", e.state == 3 and e.facing == (1 if edge_x < 200.0 else -1) and e.spr.animation == &"a001", "facing %d anim %s" % [e.facing, e.spr.animation])
	th.check("alpha 0 at appear, box off", e.alpha_v == 0.0 and e.boxes().is_empty())
	th.check("weave accel 0.03..0.70 per frame^2 (frand(3, 70) x 0.01)", absf(e.accel) >= 0.03 - 1e-6 and absf(e.accel) <= 0.70 + 1e-6, str(e.accel))
	# fly
	e.accel = 0.5
	e.vy = 0.0
	e._physics_process(DT)
	th.check("speed ramp: max x dt x 0.7 per update", absf(e.ramp - e.max_speed * DT * 0.7) < 1e-4, "%f" % e.ramp)
	th.check_eq("rising loop survives a mid-cycle descent", e.spr.animation, &"a001")
	for i in 19:
		e.spr._physics_process(DT)
	e._physics_process(DT)
	th.check_eq("before the native wrap", e.spr.animation, &"a001")
	e.spr._physics_process(DT)
	e._physics_process(DT)
	th.check_eq("wrap samples downward speed", e.spr.animation, &"a000")
	for i in 100:
		e._physics_process(DT)
	th.check("speed reaches the head's max", absf(e.ramp - e.max_speed) < 1e-3)
	# vertical weave bounded: accel flips to -0.08 above 2, +0.08 below -2
	var lo := 0.0
	var hi := 0.0
	e.vy = 0.0
	e.accel = 0.5
	e.zone = Rect2(-100000, 0, 200000, 100)   # keep it flying for the weave check
	for i in 1200:
		e._physics_process(DT)
		if e.state != 3:
			break
		lo = minf(lo, e.vy)
		hi = maxf(hi, e.vy)
		if e.vy >= 2.0 or e.vy < -2.0:
			th.check("accel is +-0.08 once the limit was crossed", absf(absf(e.accel) - 0.08) < 1e-6 or absf(e.accel) == 0.5, str(e.accel))
	th.check("vy stays within about +-2.1 px per frame after the first flip", hi < 2.7 and lo > -2.7, "%f %f" % [lo, hi])
	th.check("fade-in finished (100 per second, 2.55 s)", e.faded_in or e.state == 0)
	# fade-in timing and box threshold
	var f := _mk(root)
	f.delay = 0.0
	f._physics_process(DT)
	f._physics_process(DT)
	f._physics_process(DT)   # appear
	f._physics_process(DT)
	var steps := 1
	while f.alpha_v < 127.5 and steps < 300:
		_check_boxless(f)
		f._physics_process(DT)
		steps += 1
	th.check("box registered from alpha 127.5 (1.275 s)", f.alpha_v >= 127.5 and not f.boxes().is_empty() and steps >= 75 and steps <= 80, "%d steps alpha %f" % [steps, f.alpha_v])
	th.check("body box = the OPD frame box 8 x 8 at (4, 12) about the pivot (8, 16)", f.boxes()[0].size == Vector2(8, 8) and absf(f.boxes()[0].get_center().x - (f.position.x - 8.0 + 8.0)) <= 8.0)
	# fade out past the far edge
	var g := _mk(root, 2, Rect2(0, 0, 400, 100))
	g.delay = 0.0
	for i in 4:
		g._physics_process(DT)
	g.position.x = 100.0
	g.facing = 1
	while not g.faded_in:
		g._physics_process(DT)
	var before := g.alpha_v
	g.position.x = 401.0
	g.facing = 1
	g.vel.x = 50.0
	g._physics_process(DT)
	th.check("past the far edge the alpha drops 600 per second", absf(before - g.alpha_v - 600.0 * DT) < 0.01, "%f -> %f" % [before, g.alpha_v])
	var k := 0
	while g.state == 3 and k < 200:
		g.position.x = 401.0
		g._physics_process(DT)
		k += 1
	th.check("back to the hidden state at alpha 0, delay 0", g.state == 0 and g.alpha_v == 0.0 and g.delay == 0.0 and not g.visible, "state %d" % g.state)
	# variant
	g.state = 0
	g.param = 2
	g._physics_process(DT)
	th.check("param 2 = stone variant, hit flags 0x40008009", g.stone and g.contact_flags() == 0x40008009)
	var stones := 0
	for i in 400:
		g.param = 1
		g.state = 0
		g._physics_process(DT)
		if g.stone:
			stones += 1
	th.check("param 1 = stone on a 1 in 2 roll", stones > 140 and stones < 260, str(stones))
	g.param = 0
	g.state = 0
	g._physics_process(DT)
	th.check("param 0 = plain, flags 0x40000009", not g.stone and g.contact_flags() == 0x40000009)
	# death
	var d := _mk(root)
	d.delay = 0.0
	for i in 200:
		d._physics_process(DT)
	var kids := root.get_child_count()
	d.kill()
	th.check("OnDeath: state 4", d.state == 4 and d.dead_flag)
	d._physics_process(DT)
	th.check("state 4 -> 5 with effects (spark + burst emitter)", d.state == 5 and root.get_child_count() >= kids + 2, "%d -> %d" % [kids, root.get_child_count()])
	d._physics_process(DT)
	th.check("state 5: hidden, removed raised", d.removed and not d.visible)
	d.position = Vector2(50, 50)
	d.reset()
	th.check("reset: state 1, shown (alpha 0), dead flag cleared, not removed", d.state == 1 and d.visible and not d.removed and not d.dead_flag and d.alpha_v == 0.0 and not d.faded_in)
	# zone
	var zroot := Node2D.new()
	get_root().add_child(zroot)
	var pl := Node2D.new()
	zroot.add_child(pl)
	pl.position = Vector2(-1000, 0)
	var zd := {"x0": 100, "y0": 100, "x1": 500, "y1": 300, "pool": 3, "spawnLimit": 5, "mode": 0, "b10": 0, "enemyParam": 0, "name": "medusa"}
	var heads := []
	for i in 3:
		heads.append(_mk(zroot, 0, Rect2()))
	th.check("head depth adds the object term twice in sibling order", is_equal_approx(heads[2].part_depth - heads[0].part_depth, 0.004) and heads[2].get_index() > heads[0].get_index())
	var mz := MedusaZone.add_to(zroot, zd, heads, [pl], false)
	for i in 30:
		await physics_frame
	th.check("zone asleep while the player is outside; the heads are active with the zero rect (stage-load activation 0x8224ce60)", not mz.active and heads.all(func(h): return h.active and h.zone == Rect2()))
	pl.position = Vector2(500, 300)
	await physics_frame
	await physics_frame
	th.check("inclusive rect wakes it (corner)", mz.active)
	th.check("wake: rect handed over, heads placed at an edge facing the far side (0x822c6c00)", heads.all(func(h): return h.zone == mz.rect and (h.position.x == mz.rect.position.x or h.position.x == mz.rect.end.x or h.state >= 2)))
	th.check("delay = frand(0.5, 2) x index", heads[0].delay == 0.0 and heads[1].delay >= 0.5 and heads[1].delay <= 2.0 and heads[2].delay >= 1.0 and heads[2].delay <= 4.0, "%f %f %f" % [heads[0].delay, heads[1].delay, heads[2].delay])
	# respawn: kill head 0 once it is out
	for i in 200:
		await physics_frame
	var h0: EnemyMedusaHead = heads[0]
	var wait_until := 0
	h0.kill()
	for i in 10:
		await physics_frame
	th.check("dead head: removed", h0.removed)
	var t := 0
	while h0.removed and t < 400:
		await physics_frame
		t += 1
	th.check("respawns after frand(0.5, 2) s (+ 2 updates)", not h0.removed and t >= 15 and t <= 130 and h0.state >= 1, "%d updates, state %d" % [t, h0.state])
	th.check("count 3 + 1", mz.count == 4, str(mz.count))
	# limit arithmetic: limit 5, count 4 -> one more respawn pushes count to 5 (still <= limit); the next pushes it to 6 > 5: that one still resets, then done
	for r in 3:
		var hh: EnemyMedusaHead = heads[1 + (r % 2)]
		hh.kill()
		for i in 10:
			await physics_frame
		t = 0
		while hh.removed and t < 400:
			await physics_frame
			t += 1
	th.check("limit 5 with pool 3 = 3 respawns (limit - pool + 1), then the zone is done", mz.done and mz.count == 6, "count %d done %s" % [mz.count, mz.done])
	var hx: EnemyMedusaHead = heads[0]
	hx.kill()
	for i in 400:
		await physics_frame
	th.check("after done a dead head stays dead", hx.removed)
	# real stages
	StageObjects.EMPTY_STAGES = []
	for st in ["00_07", "00_08"]:
		var hit := StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [st, st])
		var p := Player.new()
		p.hit = hit
		get_root().add_child(p)
		p.set_physics_process(false)
		p.set_process(false)
		p.set_process_input(false)
		var so := StageObjects.new()
		get_root().add_child(so)
		so.setup(hit, st, [p])
		await physics_frame
		var hs := so.all_enemies().filter(func(x): return x is EnemyMedusaHead)
		var want := 12 if st == "00_07" else 16
		th.check("%s: %d heads in 2 zones (pool 6 / 8)" % [st, want], hs.size() == want, str(hs.size()))
		th.check("%s: params %d" % [st, 1 if st == "00_07" else 2], hs.all(func(x): return x.param == (1 if st == "00_07" else 2)))
	_check_fly_sound(root)
	th.finish()

# RQ-medusa-1: SE 0x9c plays once per appearance (2.2 s, no loop); the handle is freed by the fade-out, so the next appearance plays it again.
func _check_fly_sound(root: Node) -> void:
	SePlayer.enabled = true
	SePlayer.played.clear()
	var cue := SePlayer.cue(EnemyMedusaHead.SE_FLY)
	var e := _mk(root, 0, Rect2(-100000, 0, 200000, 100))
	e.state = 2
	for i in 600:
		e._physics_process(DT)
	var s: AudioStream = e.se_loop.stream if e.se_loop != null else null
	th.check("the fly sound does not loop", s != null and s.get("loop") == false, str(s))
	th.check_eq("one start in 10 s of one appearance", SePlayer.played.count(cue), 1)
	e._se_stop()
	e.state = 2
	for i in 5:
		e._physics_process(DT)
	th.check_eq("a new appearance starts it again", SePlayer.played.count(cue), 2)
	e.queue_free()
	SePlayer.enabled = false

func _check_boxless(f: EnemyMedusaHead) -> void:
	if not f.boxes().is_empty() and f.alpha_v < 127.5:
		th.check("no box under alpha 127.5", false)
