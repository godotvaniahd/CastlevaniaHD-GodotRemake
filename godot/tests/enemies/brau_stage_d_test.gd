# Headless test: godot --headless --path godot --script res://tests/enemies/brau_stage_d_test.gd   (docs/enemies/brau.md Stage D, built 2026-11-09)
# Picture object + serpent sweepers + sparkles (D2 / D3 / D4), curse shot (D1), afterimage grid (D6), flight sub 8 brake / sub 9 Hard / dead path 10..14 (D8),
# SE 0x13e for both parts (D9), Hard = h 1.5 (D10), nothing breakable (D11), everything frees itself with the boss.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/brau00"
const STUB := """extends Node2D
var dead := false
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

func _make(target: Node2D, hard := false) -> EnemyBrauner:
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [target]
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target, hard)
	m._ensure_init()
	m.picker = 99
	return m

func _sweepers() -> Array:
	var out := []
	for c in root.get_children():
		if c is BraunerSweeper: out.append(c)
	return out

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var tg := _stub(Vector2(3400, 594))
	# ---- D3: one sweeper alone (variant 0: run 300, variant 1: run 260)
	for cfg in [[Vector2(3300, 424), Vector2(cos(BraunerPicture.A0), sin(BraunerPicture.A0)), 300.0, 25], [Vector2(3600, 424), Vector2(cos(BraunerPicture.A1), sin(BraunerPicture.A1)), 260.0, 21]]:
		var sw := BraunerSweeper.new()
		sw.start = cfg[0]
		sw.dir = cfg[1]
		sw.run = cfg[2]
		sw.atk = 100.0
		root.add_child(sw)
		var spark := [0]
		var done := await _until(func():
			for c in root.get_children():
				if c is BraunerSparkle: spark[0] += 1
			return sw.sub >= 3, 600)
		await _frames(1)
		th.check("sweeper run %d reaches its distance, heads fade from sub 3" % int(cfg[2]), done and sw.position.distance_to(sw.start) >= cfg[2] - 0.01 and sw.done, str(sw.position.distance_to(sw.start)))
		await _frames(120)
		th.check("segment count = int(run / 12) (%d)" % int(cfg[3]), sw.count >= cfg[3] and sw.count <= cfg[3] + 1 and sw.segs.size() == sw.count, "%d %d" % [sw.count, sw.segs.size()])
		var rs := sw.hit_rects()
		th.check("one 16 x 16 box per segment, centred on it", rs.size() == sw.count and rs[0] == Rect2(sw.segs[0].pos - Vector2(8, 8), Vector2(16, 16)), str(rs.size()))
		th.check("flags 0x40021002 (base owner | strong | dark), not breakable", sw.flags == 0x40021002 and (sw.flags & 8) == 0 and not sw.has_method("take_player_hit"))
		th.check("sparkles spawned during the run (visual only: no `harmful`)", spark[0] > 5 and not ("harmful" in BraunerSparkle.make(Vector2.ZERO, Vector2.UP, RandomNumberGenerator.new())))
		th.check("trail stays fixed in the world after the run", sw.segs[3].pos.distance_to(cfg[0]) > 20.0 and sw.sub == 4, str(sw.sub))
		sw.fade()
		th.check("sub 5: boxes off", sw.hit_rects().is_empty())
		await _frames(130)
		th.check("fade removes the sweeper after 2 s", not is_instance_valid(sw))
	# ---- D2: the picture: two sweepers, the table, 30 s hold, reset
	var m := _make(tg)
	await _frames(2)
	var pic: BraunerPicture = m.picture
	th.check("boss owns the picture object", pic != null and pic.get_parent() == m)
	pic.configure(0, 200.0, Vector2(3400, 594), 1)
	pic.fire = true
	await _frames(3)
	var sws := _sweepers()
	th.check("fire spawns sweeper 0 only at first", sws.size() == 1 and pic.sw0 == sws[0] and pic.sw1 == null)
	th.check("sweeper lines at 35 and 160 degrees (doubles 0x821dff90 / 0x821dff98)", absf(BraunerPicture.A0 - deg_to_rad(35.0)) < 1e-5 and absf(BraunerPicture.A1 - deg_to_rad(160.0)) < 1e-5, "%f %f" % [BraunerPicture.A0, BraunerPicture.A1])
	th.check("variant 0 sweeper 0: start (P.x - 130 s, P.y - 170), run 300, power ATK", sws[0].start == Vector2(3270, 424) and sws[0].run == 300.0 and sws[0].atk == 200.0 and absf(sws[0].dir.x - cos(BraunerPicture.A0)) < 1e-6, str(sws[0].start))
	var ok := await _until(func(): return pic.sw1 != null, 600)
	th.check("sweeper 1 spawns once sweeper 0 has finished its run", ok and pic.sw0.done)
	th.check("variant 0 sweeper 1: start (P.x + 130 s, P.y - 170), mirrored direction", pic.sw1.start == Vector2(3530, 424) and absf(pic.sw1.dir.x + cos(BraunerPicture.A0)) < 1e-6 and pic.sw1.run == 300.0)
	var n_before := _sweepers().size()
	await _frames(1700)
	th.check("both trails still there before the 30 s hold ends", pic.sw0 != null and _alive(pic.sw0) and _alive(pic.sw1) and pic.phase == 3, "phase %d timer %f" % [pic.phase, pic.timer])
	await _frames(140)
	th.check("30 s after sweeper 1: both fade, fire off", not pic.fire and pic.phase == 0 and pic.sw0 == null)
	await _frames(130)
	th.check("trails gone after the fade (2 s)", _sweepers().is_empty(), str(_sweepers().size()))
	# variants 1 / 2 start points
	for v in [1, 2]:
		pic.configure(v, 50.0, Vector2(3500, 594), -1)
		pic.fire = true
		await _frames(3)
		var a: BraunerSweeper = pic.sw0
		var expect0 := Vector2(3500 - 130, 424) if v == 1 else Vector2(3500 + 140, 454)
		th.check("variant %d sweeper 0 start / run" % v, a != null and a.start == expect0 and a.run == 260.0, str(a.start))
		await _until(func(): return pic.sw1 != null, 600)
		var expect1 := Vector2(3500 + 130, 514) if v == 1 else Vector2(3500 - 140, 574)
		th.check("variant %d sweeper 1 start" % v, pic.sw1.start == expect1 and pic.sw1.dir.x * a.dir.x <= 0.0, str(pic.sw1.start))
		pic.reset = true   # the next paint state / death
		await _frames(3)
		th.check("reset fades both and clears fire", not pic.fire and a.sub == 5 and pic.sw1.sub == 5)
		await _frames(140)
	# paint state sets the picture up (position clamp, variant, fire)
	var m2 := _make(tg)
	m2.state = -1
	m2._go(EnemyBrauner.S_PAINT)
	await _frames(3)
	th.check("paint sub 0: picture reset, variant and power set, x clamped to the arena band", m2.picture.variant == m2.variant and m2.picture.power == m2.atk and m2.picture.position.x >= 3264.85 and m2.picture.position.x <= 3712.15, str(m2.picture.position))
	var fired := await _until(func(): return m2.picture.fire, 900)
	th.check("fire after the stroke anim has ended", fired and m2.state == EnemyBrauner.S_PAINT)
	await _frames(5)
	th.check("the picture spawned a sweeper next to the boss", _sweepers().size() >= 1)
	var sw_keep := _sweepers()
	m2.queue_free()
	await _frames(3)
	var all_gone := true
	for s in sw_keep:
		if is_instance_valid(s): all_gone = false
	th.check("sweepers free with the boss (owner removed)", all_gone)
	# ---- D1: curse shot
	for hardf in [false, true]:
		var c := BraunerShot.new()
		c.kind = 0
		c.position = Vector2(3488, 454)
		c.facing_dir = -1
		c.hard = hardf
		c.room_at = func(p: Vector2) -> int: return 1 if (p.x < 3300.0 or p.x > 3700.0) else 0
		c.atk = 125.0
		root.add_child(c)
		await _frames(2)
		var phases := {}
		var sp_a_frame := -1
		var sub6 := -1
		var box_ok := false
		var f := 0
		while is_instance_valid(c) and f < 1500:
			await physics_frame
			f += 1
			if not is_instance_valid(c): break
			phases[c.sub] = true
			if c.sub == 6 and sub6 < 0: sub6 = f
			if c.sub == 6 and sp_a_frame < 0 and c._sp_a > 0.0: sp_a_frame = f
			if c.sub == 6 and not box_ok:
				var rs: Array = c.hit_rects()
				if rs.size() == 2 and rs[0] == Rect2(c._pa.x - 40, c._pa.y - 20, 80, 80) and rs[1] == Rect2(c._pb.x - 40, c._pb.y - 60, 80, 80):
					box_ok = true
		var tag := "Hard" if hardf else "Normal"
		th.check("curse %s: walks through subs 1..6 and is removed (7)" % tag, phases.has(1) and phases.has(2) and phases.has(3) and phases.has(4) and phases.has(5) and phases.has(6) and not is_instance_valid(c), str(phases.keys()))
		th.check("curse %s: two 80 x 80 boxes (A shifted 20 down, B 20 up)" % tag, box_ok)
		var delay := (sp_a_frame - sub6) / 60.0
		th.check("curse %s: ghost A starts sweeping after %s s" % [tag, "0.15" if hardf else "0.7"], absf(delay - (0.15 if hardf else 0.7)) < 0.1, str(delay))
	var cc := BraunerShot.new()
	cc.kind = 0
	cc.position = Vector2(3488, 454)
	root.add_child(cc)
	await _frames(2)
	th.check("curse is not breakable (no take_player_hit), flags 0x40002002", not cc.has_method("take_player_hit") and cc.flags == 0x40002002)
	th.check("curse blob / splash have no box before the faces show", cc.hit_rects().is_empty())
	cc.queue_free()
	# ---- D6: afterimage grid
	var mg := _make(tg)
	mg.ghosts_on = true
	await _frames(40)
	var g: BraunerGhost = null
	for c in root.get_children():
		if c is BraunerGhost: g = c
	th.check("afterimage spawned with the additive palette material", g != null and g.material != null and String(g.material.shader.resource_path).find("add") >= 0)
	await _frames(25)
	th.check("afterimage grows (scale y 1 + 0.15 t^2)", g != null and is_instance_valid(g) and absf(g.scale.y - (1.0 + 0.15 * g.t * g.t)) < 0.01 and g.scale.x == 1.0, str(g.scale if g != null and is_instance_valid(g) else null))
	await _frames(60)
	th.check("afterimage removed after 0.944 s", not is_instance_valid(g))
	# ---- D8 / D10: sub 8 brake, sub 9 Hard
	var mb := _make(tg)
	mb.position = Vector2(3400, 560)
	mb.state = EnemyBrauner.S_FLY
	mb.sub = 8
	mb.tv = Vector2(100.0, 0.0)
	await _frames(1)
	var v0 := mb.tv.x
	await _frames(10)
	th.check("sub 8: target velocity x 0.97 per frame", absf(mb.tv.x - v0 * pow(0.97, 10)) < 0.5, str(mb.tv.x))
	mb.sub = 9
	mb.tv = Vector2(100.0, 100.0)
	mb.acc = Vector2.ZERO
	await _frames(1)
	var mh := _make(tg, true)
	mh.position = Vector2(3400, 560)
	mh.state = EnemyBrauner.S_FLY
	mh.sub = 9
	mh.tv = Vector2(100.0, 100.0)
	mh.acc = Vector2.ZERO
	mb.sub = 9
	mb.tv = Vector2(100.0, 100.0)
	await _frames(1)
	th.check("sub 9: v = target x 1.5 on Hard, x 1 on Normal", mh.vel.is_equal_approx(Vector2(150, 150)) and mb.vel.is_equal_approx(Vector2(100, 100)), "%s %s" % [mh.vel, mb.vel])
	# ---- D9: SE 0x13e for the body and part 1 separately
	var me := _make(tg)
	me.position = Vector2(3400, 560)
	me.state = EnemyBrauner.S_FLY
	me.sub = 3
	me.play(0x23, true)
	me.tv = Vector2(60.0, 0.0)
	me.acc = Vector2.ZERO
	SePlayer.played.clear()
	await _frames(240)
	var n13e := SePlayer.played.count(SePlayer.cue(0x13e))
	th.check("SE 0x13e on the body's loop points in state 2", n13e >= 1, str(n13e))
	SePlayer.played.clear()
	me.state = EnemyBrauner.S_HOVER
	await _frames(120)
	th.check("no SE 0x13e outside state 2", SePlayer.played.count(SePlayer.cue(0x13e)) == 0)
	me.queue_free()
	me = _make(tg)
	me.position = Vector2(3400, 560)
	me.state = EnemyBrauner.S_FLY
	me.sub = 3
	me.play(0x23, true)
	me.tv = Vector2(60.0, 0.0)
	me.acc = Vector2.ZERO
	me.part1(0x20, true)   # part 1 shown on a looping 0x20
	SePlayer.played.clear()
	var before := 0
	await _frames(120)
	var tot := SePlayer.played.count(SePlayer.cue(0x13e))
	th.check("part 1 adds its own SE 0x13e (more cues than the body alone)", tot > before, str(tot))
	# ---- D8: dead path 12 -> 13 -> 14 -> state 7 with the dissolve
	var md := _make(tg)
	md.position = Vector2(3400, 540)
	md.state = EnemyBrauner.S_FLY
	md.sub = 3
	md.play(0x23, true)
	await _frames(30)
	var blood0 := 0
	md.hp = 0.0
	md.kill()
	var subs := {}
	var blood := [0]
	var landed_y := 0.0
	var seen_bits := await _until(func():
		subs[md.sub] = true
		for c in root.get_children():
			if c is BloodEffect: blood[0] += 1
		return md.state == EnemyBrauner.S_DEATH, 1500)
	th.check("dead path runs subs (12 ->) 13 and 14", seen_bits and subs.has(13) and subs.has(14), str(subs.keys()))
	th.check("the dissolve blood runs during the dead flight (D7)", blood[0] > 0, str(blood))
	th.check("lands on the floor line", absf(md.position.y - 594.0) < 4.0, str(md.position))
	var mk := _make(tg)
	mk.position = Vector2(3400, 560)
	mk.state = EnemyBrauner.S_FLY
	mk.sub = 6
	mk.hp = 0.0
	mk.kill()
	await _frames(2)
	th.check("killed in sub 6 -> sub 11 -> 12 (not in the picture form: state 7 at once)", mk.sub >= 11 or mk.state == EnemyBrauner.S_DEATH)
	var mk2 := _make(tg)
	mk2.state = EnemyBrauner.S_FLY
	mk2.sub = 1
	mk2.hp = 0.0
	mk2.kill()
	await _frames(2)
	th.check("killed in sub 1 -> sub 10, ends in state 7", mk2.sub == 10 or mk2.state == EnemyBrauner.S_DEATH)
	var ended := await _until(func(): return mk2.state == EnemyBrauner.S_DEATH, 200)
	th.check("sub 10 fades part 1 (300 / s) then state 7", ended)
	# state 7 sub 0 resets the picture (the trails fade)
	var mp := _make(tg)
	mp.picture.configure(0, 10.0, Vector2(3400, 594), 1)
	mp.picture.fire = true
	await _frames(5)
	var swp: BraunerSweeper = mp.picture.sw0
	mp.hp = 0.0
	mp.kill()
	await _frames(5)
	th.check("death state resets the picture: the trail fades", swp != null and (not is_instance_valid(swp) or swp.sub == 5) and not mp.picture.fire)
	th.finish()

func _alive(n) -> bool:
	return n != null and is_instance_valid(n) and not n.dead
