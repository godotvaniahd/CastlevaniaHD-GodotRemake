# Headless test: godot --headless --path godot --script res://tests/enemies/sniper_exe_test.gd   (docs/enemies/amala.md, checklist 2026-11-02)
# Pivot placement (57, 72), turn state 6 (flip at count 10, only on a finished hover pass), drift model, death puffs that free themselves.
extends SceneTree
var th := TestHarness.new(self)

func _fx_count() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is FxBurst:
			n += 1
	return n

func _make(param: int, target: Node2D) -> EnemySniper:
	var e := EnemySniper.new()
	e.param = param
	e.position = Vector2(200, 200)
	e.on_sound = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup("res://assets/enemies/amala", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/amala/enemy.json")), target)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, 200)
	root.add_child(target)
	var e := _make(1, target)
	await physics_frame
	await physics_frame
	th.check("art hangs from the pivot (57, 72)", e.origin_shift == Vector2(-57, -72))
	# hand it to the approach with the player on the other side: the next finished hover pass starts the turn (state 6)
	e._go(EnemySniper.S_APPROACH)
	e.play(0, true)
	e.facing = 1
	target.position = e.position + Vector2(-60, 0)
	var guard := 0
	while e.state == EnemySniper.S_APPROACH and guard < 200:
		await physics_frame
		guard += 1
	th.check("facing the wrong side: state 6 starts on a finished pass", e.state == EnemySniper.S_AIM, "state=%d after %d" % [e.state, guard])
	var f0 := e.facing
	var tilt_max := 0.0
	guard = 0
	while e.state == EnemySniper.S_AIM and guard < 100:
		await physics_frame
		tilt_max = maxf(tilt_max, absf(e.spr.rotation))
		guard += 1
	th.check("turn takes ~20 frames, tilts up to 45 deg, flips the sprite", guard >= 18 and guard <= 26 and tilt_max > deg_to_rad(40.0) and e.facing == -f0, "frames %d tilt %.1f facing %d -> %d" % [guard, rad_to_deg(tilt_max), f0, e.facing])
	th.check("turn ends with ~2 deg tilt left (5 x 19 - 93)", absf(rad_to_deg(e.spr.rotation)) < 4.0 and absf(rad_to_deg(e.spr.rotation)) > 0.5, "%.2f" % rad_to_deg(e.spr.rotation))
	# drift (param 1) = direction x 25 px/s
	var d := _make(1, target)
	d.dat_facing = -1   # set.dat facing left = the unmirrored art: no turn entry from state 4
	d.position = Vector2(600, 200)
	d.spawn_pos = d.position
	await physics_frame
	d._go(EnemySniper.S_DRIFT)
	for i in 30: await physics_frame
	th.check("drift: |v| = 25 px/s", absf(d.vel.length() - 25.0) < 0.5, str(d.vel.length()))
	# state 4 turn entry (0x822ef4a0): set.dat facing right (+0x78 > 0) against the unmirrored body -> state 6 on a finished pass, once
	var tq := _make(1, target)
	tq.position = Vector2(900, 200)
	tq.spawn_pos = tq.position
	await physics_frame
	th.check("Init mirrors nothing: body starts facing the art side", tq.facing == tq.art_dir, str(tq.facing))
	tq.dat_facing = 1
	tq._go(EnemySniper.S_DRIFT)
	tq.play(0, true)
	var turned := false
	for i in 400:
		await physics_frame
		if tq.state == EnemySniper.S_AIM: turned = true
		if turned and tq.state == EnemySniper.S_DRIFT: break
	th.check("drift turns once toward the set.dat facing, then drifts on", turned and tq.state == EnemySniper.S_DRIFT and tq.facing != tq.art_dir, "state=%d facing=%d" % [tq.state, tq.facing])
	var again := false
	for i in 200:
		await physics_frame
		if tq.state == EnemySniper.S_AIM: again = true
	th.check("no second turn once it faces the set.dat side", not again)
	tq.queue_free()
	# cloth 0x822f1128: a still sniper's scarf hangs down, segment = 9 + g_i / 0.8333 at rest (g_i = 3 / (10 - i) + 0.5)
	var c := _make(0, target)
	c.position = Vector2(300, 400)
	await physics_frame
	c.state = 10   # unused case 10: the common tail only
	c.cloth_on = true
	await physics_frame   # +0xf7ff clear: every node sits on the previous one (as in state 3)
	c.cloth_sim = true
	for i in 240: await physics_frame
	var hang_ok := true
	var info := ""
	for i in range(1, 10):
		var seg: Vector2 = c.node_pos[i] - c.node_pos[i - 1]
		var want := 9.0 + (3.0 / (10 - i) + 0.5) / 0.8333333
		info += "%.1f/%.1f " % [seg.length(), want]
		if absf(seg.length() - want) > 0.8 or seg.y < 8.0: hang_ok = false
	th.check("scarf hangs straight down, rest segments 10 .. 13.2 px", hang_ok, info)
	th.check("node 0 = part 0", c.node_pos[0] == c.position)
	th.check("ribbon drawn behind the body (frame 64, depth -65.536)", c.ribbon.visible and c.ribbon.z_index < 0 and c.ribbon.tex != null)
	# moving: the far branch pulls a node at +0xf808 x 1.2 px per update
	c.speed = 0.6
	c.position += Vector2(60, 0)
	await physics_frame
	var lag: float = (c.node_pos[5] - c.node_pos[4]).length()
	th.check("a node left behind (> 9.8 px) follows at speed x 1.2 per update", lag > 9.8, "%.1f" % lag)
	# death: the scarf burns from the tail (slot 9 at t >= 1 + 1/15 s) to node 0 (t >= 1 + 10/15 s)
	c.kill()
	for i in 58: await physics_frame
	th.check("scarf not burning before 1 s", not c.node_burnt.slice(0, 10).has(true))
	for i in 10: await physics_frame
	th.check("tail node burns first", c.node_burnt[9] and not c.node_burnt[0])
	for i in 50: await physics_frame
	th.check("whole scarf burnt by ~1.67 s", not c.node_burnt.slice(0, 10).has(false))
	# star burst parts (driver 0x822ed590 state 9): second wings (anim 4) + afterimage in sub 2, glow (anim 6 / frame 56) fades in, pops in sub 3
	var b := _make(0, target)
	b.position = Vector2(500, 400)
	b.spawn_shot = func(x: Node) -> void: root.add_child(x)
	await physics_frame
	b._go(EnemySniper.S_SPIN)
	for i in 30: await physics_frame
	th.check("burst: second wing pair + afterimage + glow shown", b.burst_wings.visible and b.trail.shown and b.glow_front.visible and b.glow_back.visible and b.glow_front.scale.x > 0.5)
	while b.state == EnemySniper.S_SPIN and b.sub == 2: await physics_frame
	th.check("burst release: wings hidden, recording stopped, the ghosts stay until they expire", not b.burst_wings.visible and not b.trail.shown and b.trail.samples.size() > 0, str(b.trail.samples.size()))
	for i in 8: await physics_frame
	th.check("glow pops (scale up, colour 255 - sum 16 n) and hides", not b.glow_front.visible and not b.glow_back.visible)
	b.queue_free()
	# death: puffs every 0.1 s + SE; everything frees itself
	var before := _fx_count()
	e.kill()
	var seen := 0
	for i in 150:
		await physics_frame
		seen = maxi(seen, _fx_count() - before)
	th.check("death puffs spawn (0.1 s timer, flame blobs + p_com00 effects)", seen >= 8, str(seen))
	for i in 600: await physics_frame
	th.check("ghost of the death: removed, hidden", e.removed or not e.visible)
	th.check("all effects freed 10 s after the death", _fx_count() == 0, str(_fx_count()))
	await _gate_checks()
	th.finish()

# BT-7 (4): the shot gate is one tile read at the archer's point
func _gate_checks() -> void:
	var tg := Node2D.new()
	tg.position = Vector2(100, 280)   # goal = (200, 200) = the archer's own point: parked
	root.add_child(tg)
	var empty: int = await _park_state(tg, 0)
	th.check("gate: parked in an empty cell -> shoots after the timer", empty == EnemySniper.S_SHOOT, str(empty))
	var wall: int = await _park_state(tg, 1)
	th.check("gate: parked in a type 1 cell -> never S_SHOOT", wall == EnemySniper.S_APPROACH, str(wall))
	await physics_frame

func _park_state(tg: Node2D, cell_type: int) -> int:
	var e := _make(0, tg)
	await physics_frame
	e.set_physics_process(false)
	e.hit = StageHit.new()
	e.hit.w = 40
	e.hit.h = 40
	e.hit.data.resize(40 * 40 * 2)
	e.hit.data[((200 >> 4) * 40 + (200 >> 4)) * 2 + 1] = cell_type
	e.position = Vector2(200, 200)
	e.goal = e.position
	e._go(EnemySniper.S_APPROACH)
	e.park_t = 10.0
	e.shoot_after = 0.5
	for i in 6:
		e._physics_process(1.0 / 60.0)
		e.park_t = 10.0
	var st := e.state
	e.queue_free()
	return st
