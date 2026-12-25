# Headless test: godot --headless --path godot --script res://tests/gimmicks/rock_test.gd   (docs/gimmicks/Rock.md fix list 1-8)
extends SceneTree
var th := TestHarness.new(self)


func _world() -> StageHit:   # 60 x 30 tiles, solid floor row 20 (y 320), solid side columns
	var h := StageHit.new()
	h.w = 60
	h.h = 30
	h.data.resize(60 * 30 * 2)
	for y in 30:
		for x in 60:
			h.data[(y * 60 + x) * 2 + 1] = 3 if (y >= 20 or x == 0 or x == 59) else 0
	return h

func _run(n: Node, secs: float, ticks := 60.0) -> void:
	for i in int(secs * ticks + 0.5):
		n.step(1.0 / ticks)

func _init() -> void:
	GameInput.setup()
	# ---- placements: Normal and Hard params of the real stage 00_04 ----
	var hit := StageHit.load_bin("res://assets/stage00_04/stage00_04_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	for hard in [false, true]:
		var so := StageObjects.new()
		so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
		root.add_child(so)
		so.setup(hit, "00_04", [p], hard)
		var rocks := []
		for o in so.get_children():
			if o is GimmickRock:
				rocks.append(o)
		th.check("%s: 5 Rock spawners" % ("Hard" if hard else "Normal"), rocks.size() == 5, str(rocks.size()))
		var r94: GimmickRock = so.nodes_by_index[94]
		var r95: GimmickRock = so.nodes_by_index[95]
		th.check("%s: #94 left, interval %.1f, endless" % ["Hard" if hard else "Normal", r94.interval], r94.dir == -1 and absf(r94.interval - (3.0 if hard else 5.0)) < 0.001 and r94.endless and r94.position == Vector2(1648, 2665))
		th.check("%s: #95 right, interval %.1f" % ["Hard" if hard else "Normal", r95.interval], r95.dir == 1 and absf(r95.interval - (5.0 if hard else 8.0)) < 0.001)
		for r in rocks:
			r.set_physics_process(false)
		# first boulder after one full interval, then every interval
		var before := so.get_child_count()
		_run(r94, r94.interval - 0.1)
		th.check("no boulder before the interval", r94.spawned == 0)
		_run(r94, 0.2)
		th.check("first boulder after one interval", r94.spawned == 1)
		_run(r94, r94.interval + 0.1)
		th.check("second after another interval, none capped", r94.spawned == 2)
		so.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame

	# ---- physics on a flat synthetic world ----
	var w := _world()
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	so.hit = w
	root.add_child(so)
	var b := RockBoulder.spawn(so, Vector2(300, 150), 1)
	b.set_physics_process(false)
	await process_frame
	th.check("not a player-attack target (rule 9)", not b.has_method("hurt_rect") and not b.has_method("take_player_hit"))
	th.check("is in the stage bones list", so.bones.has(b))
	_run(b, 0.05)
	th.check("appear: palette shift 5 for the first 0.1 s", b.spr.material != null and b.spr.material == b._mat_shift[5] and int(b.spr.material.get_shader_parameter("palette_offset")) == 5 and b.spr.material.get_shader_parameter("shift_all"))
	_run(b, 0.1)
	th.check("appear state 0 for 0.2 s, harmless", b.state == 0 and not b.harmful)
	th.check("appear: palette shift 6 for the second 0.1 s", b.spr.material == b._mat_shift[6])
	_run(b, 0.2)
	th.check("plain palette after the appear state", b.spr.material == b._mat_plain)
	th.check("then falls: state 1, harmful", b.state == 1 and b.harmful)
	var t := 0.0
	while b.state == 1 and t < 5.0:
		_run(b, 1.0 / 60.0)
		t += 1.0 / 60.0
	th.check("lands and rolls", b.state == 2 and not b.airborne, "t=%.2f y=%.1f" % [t, b.position.y])
	th.check("feet on the floor (y 320 - 21)", absf(b.position.y - 299.0) <= 1.5, str(b.position.y))
	th.check("landing SE 0x100 then roll SE 0x101", SePlayer.played.has(SePlayer.cue(0x100)) and SePlayer.played.has(SePlayer.cue(0x101)))
	var x0 := b.position.x
	th.check("roll SE handle kept while rolling (instance limit 1)", b.rolling_sound)
	_run(b, 1.0)
	th.check("rolls right on flat ground, 133.3 px/s^2", b.position.x > x0 + 40.0 and absf(b.speed - 133.333) < 4.0, "dx=%.1f v=%.1f" % [b.position.x - x0, b.speed])
	th.check("spin clockwise when rolling right", b.angle > 0.0)
	# the circle region hits players only: 10 % of max HP
	var rect := Rect2(b.position - Vector2(4, 8), Vector2(8, 16))
	th.check("region hits an overlapping player rect", b.hits_rect(rect))
	th.check("percent attack flags 0x30001, power 10", b.flags == 0x30001 and b.atk == 10.0 and CvDamage.enemy_hits_player(b.atk, b.flags, 0.0, 0.0, 300.0, []) == 30.0)
	th.check("re-hit 0.5 s, kept in the list of the player it hit (PlayerDamage)", b.player_rehit == 0.5)
	_run(b, 0.51)
	rect = Rect2(b.position - Vector2(4, 8), Vector2(8, 16))
	th.check("hits again after 0.5 s", b.hits_rect(rect))
	th.check("far player rect not hit", not b.hits_rect(Rect2(b.position + Vector2(60, 0), Vector2(8, 16))))
	# wall: 25.2 px ahead on the spawn side (column 59 = x 944)
	t = 0.0
	while b.state == 2 and t < 30.0:
		_run(b, 1.0 / 60.0)
		t += 1.0 / 60.0
	th.check("breaks at the right wall", b.state >= 3, "state=%d x=%.1f t=%.1f" % [b.state, b.position.x, t])
	th.check("broke ~25 px before the wall", b.position.x > 944.0 - 40.0 and b.position.x < 944.0 - 20.0, str(b.position.x))
	th.check("roll SE stopped at the break", not b.rolling_sound and b.roll_handle == null)
	th.check("SE 0xfe at the break", SePlayer.played.has(SePlayer.cue(0xfe)))
	_run(b, 0.05)
	th.check("pieces flying, no longer harmful", b.pieces != null and is_instance_valid(b.pieces) and not b.harmful)
	th.check("one piece per part of frame 10 (11 parts)", b.pieces.pieces.size() == 11, str(b.pieces.pieces.size()))
	_run(b.pieces, 6.0)
	await process_frame
	_run(b, 0.1)
	await process_frame
	await process_frame
	th.check("pieces freed, boulder removed", not is_instance_valid(b) and not so.bones.has(b))
	await process_frame

	# ---- left spawn, rolls left ----
	var bl := RockBoulder.spawn(so, Vector2(600, 150), -1)
	bl.set_physics_process(false)
	await process_frame
	_run(bl, 0.2 + 3.0)
	var xl := bl.position.x
	_run(bl, 1.0)
	th.check("left boulder rolls left", bl.state == 2 and bl.position.x < xl - 10.0, "dx=%.1f" % (bl.position.x - xl))
	th.check("spin counter-clockwise rolling left", bl.angle > 180.0 or bl.angle < 0.001)

	# ---- tile contact rules ----
	var bs := RockBoulder.spawn(so, Vector2(300, 150), 1)
	bs.set_physics_process(false)
	bs._contact(0x45)   # "/" floor slope, 45 deg: downhill left
	th.check("45 deg '/' slope: dir (-1, 1) normalised, factor 1.4", bs.dir.x < 0.0 and absf(bs.dir.y - absf(bs.dir.x)) < 0.001 and bs.factor == 1.4)
	bs._contact(0x41)   # "\" floor slope: downhill right
	th.check("'\\' slope: rolls right, even though it was left", bs.dir.x > 0.0 and bs.factor == 1.4)
	bs._contact(0x81)   # 1:2
	th.check("1:2 slope: factor 1.2, dir (2, 1)", bs.factor == 1.2 and absf(bs.dir.x - 2.0 * bs.dir.y) < 0.001)
	bs._contact(0xc1)   # 1:4
	th.check("1:4 slope: factor 1.1, dir (4, 1)", bs.factor == 1.1 and absf(bs.dir.x - 4.0 * bs.dir.y) < 0.001)
	bs._contact(0x03)
	th.check("flat tile keeps the sign the slope gave, factor 1", bs.dir == Vector2.RIGHT and bs.factor == 1.0)
	bs._contact(0x43)   # ceiling slope
	th.check("ceiling slope tile breaks the boulder", bs.state == 3)
	bs.queue_free()

	# ---- life: breaks (removed) after 25 s ----
	var bt := RockBoulder.spawn(so, Vector2(400, 150), -1)
	bt.set_physics_process(false)
	await process_frame
	bt.life = 24.9
	_run(bt, 0.2)
	th.check("removed after 25 s of life", bt.dead)

	# ---- spawner above the map (y -32): factor 1.0 fall ----
	var ba := RockBoulder.spawn(so, Vector2(300, -32), 1)
	ba.set_physics_process(false)
	await process_frame
	_run(ba, 0.2)
	_run(ba, 1.0)
	th.check("above y 42 the fall factor is 1.0 (133 px/s^2)", ba.factor == 1.0 and ba.state == 1 and ba.speed < 140.0, "v=%.1f f=%.1f" % [ba.speed, ba.factor])

	# ---- effects free with the stage ----
	var bp := RockBoulder.spawn(so, Vector2(300, 150), 1)
	bp.set_physics_process(false)
	await process_frame
	_run(bp, 0.2)
	bp._start_break()
	_run(bp, 0.05)
	var pcs := bp.pieces
	var cnt := so.get_child_count()
	so.queue_free()
	await process_frame
	await process_frame
	th.check("pieces freed with the stage", pcs == null or not is_instance_valid(pcs))
	# audit 2026-11-29 item 3: the rolling loop SE stops when the boulder is freed mid-roll
	SePlayer.enabled = true
	var so2 := StageObjects.new()
	so2.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so2)
	so2.setup(hit, "00_04", [p], false)
	var br := RockBoulder.spawn(so2, Vector2(300, 150), 1)
	br.set_physics_process(false)
	await process_frame
	_run(br, 1.0)
	var rh := AudioStreamPlayer2D.new()   # stand-in for the loop voice (no stream headless)
	root.add_child(rh)
	br.roll_handle = rh
	th.check("roll loop handle exists while rolling", is_instance_valid(rh))
	br.queue_free()
	await process_frame
	await process_frame
	th.check("roll loop SE stopped when the boulder is freed", not is_instance_valid(rh) or rh.is_queued_for_deletion())
	# ---- fix 12: SE 0x101 once per ground contact; fix 13: positional landing dust; fix 14: strong hit ----
	var lw := _world()   # a ledge: the floor of tiles x >= 20 is 4 rows lower (row 24)
	for y in range(20, 24):
		for x in range(20, 59):
			lw.data[(y * 60 + x) * 2 + 1] = 0
	var so3 := StageObjects.new()
	so3.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	so3.hit = lw
	root.add_child(so3)
	var bq := RockBoulder.spawn(so3, Vector2(200, 150), 1)
	bq.set_physics_process(false)
	await process_frame
	SePlayer.played.clear()
	var tq := 0.0
	while bq.state < 2 and tq < 5.0:
		_run(bq, 1.0 / 60.0)
		tq += 1.0 / 60.0
	_run(bq, 0.5)
	var roll_cue := SePlayer.cue(0x101)
	th.check("roll SE 0x101 once after the landing", SePlayer.played.count(roll_cue) == 1, str(SePlayer.played.count(roll_cue)))
	_run(bq, 0.5)
	th.check("rolling on flat ground does not replay SE 0x101", SePlayer.played.count(roll_cue) == 1 and bq.rolling_sound)
	tq = 0.0
	var was_air := false
	while tq < 6.0 and bq.state == 2:
		_run(bq, 1.0 / 60.0)
		tq += 1.0 / 60.0
		if bq.airborne:
			was_air = true
		elif was_air:
			break
	_run(bq, 0.5)
	th.check("rolled off the ledge and landed", was_air and bq.state == 2 and not bq.airborne, "state=%d" % bq.state)
	th.check("SE 0x101 once more after the ledge landing", SePlayer.played.count(roll_cue) == 2, str(SePlayer.played.count(roll_cue)))
	so3.queue_free()
	var host := Node2D.new()
	root.add_child(host)
	var d5 := PlayerDust.spawn_at(host, Vector2(100, 100), 5, 1.0)
	d5.set_physics_process(false)
	d5._physics_process(1.0 / 60.0)
	d5._physics_process(1.0 / 60.0)
	th.check("kind 5: two puffs with opposite drift signs", d5.puffs.size() == 2 and int(d5.puffs[0].flip) != int(d5.puffs[1].flip), str(d5.puffs.size()))
	var d0 := PlayerDust.spawn_at(host, Vector2(100, 100), 0, 1.0)
	d0.set_physics_process(false)
	d0._physics_process(1.0 / 60.0)
	d0._physics_process(1.0 / 60.0)
	var x0d: float = d0.puffs[0].x
	d0._physics_process(1.0 / 60.0)
	th.check("kind 0: one puff, dir0 +1 drifts left", d0.puffs.size() == 1 and float(d0.puffs[0].x) < x0d)
	var all_ok := true
	for pf in d5.puffs + d0.puffs:
		all_ok = all_ok and float(pf.scale) >= 1.2 and float(pf.scale) <= 1.5 and absf(float(pf.a0) - 0.7) < 0.001
	th.check("puff scale 1.2 .. 1.5, alpha 0.7", all_ok)
	for i in 80:
		d5._physics_process(1.0 / 60.0)
	await process_frame
	th.check("emitter frees itself after the anim length", not is_instance_valid(d5) or d5.is_queued_for_deletion())
	host.queue_free()
	var pd := Player.new()
	root.add_child(pd)
	pd.set_physics_process(false)
	var dmgr := PlayerDamage.new()
	pd.add_child(dmgr)
	dmgr.setup(pd, StageObjects.new())
	pd.damage = dmgr
	pd.on_ground = true
	pd.equip_stat.erase(0x13)
	th.check("boulder hit on a grounded player = strong hit type 5 / 6", dmgr.resolve_hit_type(pd.position.x + 40.0, false, false, 0x30001) in [5, 6])
	th.finish()
