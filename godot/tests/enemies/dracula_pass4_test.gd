# Headless: godot --headless --path godot --script res://tests/enemies/dracula_pass4_test.gd
# Dracula RE pass 4 Godot fix lists (docs/enemies/x1dr00.md / x1dr01.md): warp-mask quads, pillar draw data + flames, boss stat floats (Hard x2 per form), cast fireball anim 13,
# second boss track BGM_3_B3, fireball power = ATK, effects free themselves.
extends SceneTree
var th := TestHarness.new(self)
var shots: Array = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# ---- warp mask quads (fix list item 1)
	var fx := DraculaFx.new()
	root.add_child(fx)
	fx.start(Vector2(100, 200))
	fx.update(0.1, 0.1, 0.016)
	var q: Dictionary = fx.quad_data(fx.r_hw[1], fx.r_h[1], fx.r_a, 1.0)
	th.check("R quad: point, top inner, top outer, bottom outer", q.pts[0] == Vector2(100, 200) and q.pts[1].x == 100.0 and q.pts[1].y < 200.0 and q.pts[2].x > 100.0 and q.pts[2].y == q.pts[1].y and q.pts[3] == Vector2(q.pts[2].x, 200.0), str(q.pts))
	th.check("R quad UVs (1,1) (1,0) (0,0) (0,1)", q.uvs == PackedVector2Array([Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1)]))
	th.check("R quad vertex alphas 0xff / 0x80 / 0 / 0", absf(q.cols[0].a - 1.0) < 0.01 and absf(q.cols[1].a - 128.0 / 255.0) < 0.01 and q.cols[2].a == 0.0 and q.cols[3].a == 0.0)
	th.check("R_0 opens to the left, R_1 to the right", fx.r_hw[0] < 0.0 and fx.r_hw[1] > 0.0)
	th.check("R: normal alpha blend (no additive material), layer FRONT", fx.material == null and fx.z_index == DrawOrder.FRONT)
	fx.update(0.5, 0.3, 0.016)
	th.check("N bands: two, with the es10_01 x warp_mask shader, layer FRONT", fx.bands.size() == 2 and fx.bands[0].material is ShaderMaterial and fx.z_index + fx.bands[1].z_index == DrawOrder.FRONT and fx.n_on)
	th.check("N_0 / N_1 mask v end 1 / 0", fx.bands[0].material.get_shader_parameter("ve") == 1.0 and fx.bands[1].material.get_shader_parameter("ve") == 0.0)
	await physics_frame

	# ---- pillar: column width, tiles, flames, fire SE timing, extra delay (items 2 / 3)
	var boss := Node2D.new()
	root.add_child(boss)
	var solid := func(p: Vector2) -> bool: return p.y >= 700.0 or p.y <= 100.0
	var d := DraculaPillarCtl.DraculaPillar.new()
	d.boss = boss
	d.base_pt = Vector2(200, 690)
	d.is_solid = solid
	d.atk = 65.0
	root.add_child(d)
	d.start()
	d._physics_process(0.016)   # state 1: ceiling ray + flames
	th.check("ceiling found, three flames, delays 0 / 0.5 / 0.5", d.has_ceiling and d.flames.size() == 3 and d.flames[0].delay == 0.0 and d.flames[1].delay == 0.5 and d.flames[2].delay == 0.5, str(d.flames.size()))
	th.check("flame points at the base and +-8 px", d.flames[0].pt.x == d.base_pt.x and d.flames[1].pt.x == d.base_pt.x + 8.0 and d.flames[2].pt.x == d.base_pt.x - 8.0)
	var ceil_h := d.base_pt.y - d.top.y
	th.check("column tiles = ceil(height / 128)", d.column_tiles() == int(ceil(ceil_h / 128.0)), str(d.column_tiles(), " h ", ceil_h))
	d._physics_process(0.016)   # state 2: flame 0 on + warning
	th.check("flame 0 on at once, flames 1 / 2 still off", d.flames[0].on and not d.flames[1].on and not d.flames[2].on)
	var warn_before := SePlayer.played.size()
	var t := 0.0
	var fired_at := -1.0
	var f1_on := -1.0
	while t < 2.0 and fired_at < 0.0:
		d._physics_process(0.01)
		t += 0.01
		if f1_on < 0.0 and d.flames[1].on:
			f1_on = t
		if d.state >= 4:
			fired_at = t
	th.check("flames 1 / 2 switch on after 0.5 s", absf(f1_on - 0.5) < 0.03, str(f1_on))
	th.check("fire (state 4) when flame 2 is full: 1.0 s", absf(fired_at - 1.0) < 0.05, str(fired_at))
	d.w = 0.5
	th.check("column width 24 px at w = 0.5, 48 px at w = 1", d.column_width() == 24.0)
	d.w = 1.0
	th.check("column width 48 px at w = 1, region 32 px", d.column_width() == 48.0 and d.hit_rects()[0].size.x == 32.0)
	th.check("pillar not breakable", not d.has_method("take_player_hit") and (d.flags & 8) == 0)
	# extra delay (+0x1e4, DRA3 short pillars 0.5 s) delays the fire
	var e := DraculaPillarCtl.DraculaPillar.new()
	e.boss = boss
	e.base_pt = Vector2(300, 690)
	e.is_solid = solid
	e.extra_delay = 0.5
	root.add_child(e)
	e.start()
	t = 0.0
	var fe := -1.0
	while t < 3.0 and fe < 0.0:
		e._physics_process(0.01)
		t += 0.01
		if e.state >= 4:
			fe = t
	th.check("extra delay 0.5 s: fire at 1.5 s", absf(fe - 1.5) < 0.06, str(fe))
	# pillar with no ceiling: no column (has_ceiling false), flames still run
	var nc := DraculaPillarCtl.DraculaPillar.new()
	nc.boss = boss
	nc.base_pt = Vector2(400, 690)
	nc.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0
	root.add_child(nc)
	nc.start()
	nc._physics_process(0.016)
	th.check("no ceiling within 1024 px: no column", not nc.has_ceiling)
	# the pillar does not look at its owner (0x824c11c0)
	var nflames := d.flames.filter(func(f): return is_instance_valid(f.node)).size()
	boss.set("removed", true)
	boss.set_meta("x", 1)
	boss.free()
	d._physics_process(0.016)
	await physics_frame
	await physics_frame
	th.check("pillar and its flames outlive the owner", is_instance_valid(d) and nflames == 3, str(nflames))
	for i in 1100:   # 15 s of fire
		if not is_instance_valid(d) or d.is_queued_for_deletion(): break
		d._physics_process(1.0 / 60.0)
	await physics_frame
	th.check("  and it frees itself by its own clock", not is_instance_valid(d))

	# ---- boss stat floats (item 4): Hard 00_08 = 2 / 2 / 2 per form
	var forms := [[DraculaForm1, "res://assets/enemies/boss_x1dr00", 800.0, 52.0, 2.0], [DraculaForm2, "res://assets/enemies/boss_x1dr01", 1500.0, 58.0, 9.0], [DraculaForm3, "res://assets/enemies/boss_dra3", 1200.0, 64.0, 6.0]]
	var so := StageObjects.new()
	so.data = StageObjects.load_data("00_08", true)
	so.hard = true
	th.check("00_08 Hard boss floats 2 / 2 / 2", so.boss_stat_floats() == [2.0, 2.0, 2.0], str(so.boss_stat_floats()))
	so.data = StageObjects.load_data("00_08")
	so.hard = false
	th.check("00_08 Normal boss floats 1 / 1 / 1", so.boss_stat_floats() == [1.0, 1.0, 1.0])
	for r in forms:
		var f: EnemyBase = r[0].new()
		f.stat_f = [2.0, 2.0, 2.0]
		root.add_child(f)
		f.setup(r[1], JSON.parse_string(FileAccess.get_file_as_string(r[1] + "/enemy.json")), null, true)
		th.check("%s Hard stats x2: HP %s ATK %s DEF %s" % [r[0].get_global_name(), f.max_hp, f.atk, f.def], f.max_hp == r[2] * 2.0 and f.atk == r[3] * 2.0 and f.def == r[4] * 2.0)
		var n: EnemyBase = r[0].new()
		root.add_child(n)
		n.setup(r[1], JSON.parse_string(FileAccess.get_file_as_string(r[1] + "/enemy.json")), null, false)
		th.check("%s Normal stats unchanged: HP %s ATK %s" % [r[0].get_global_name(), n.max_hp, n.atk], n.max_hp == r[2] and n.atk == r[3])
		f.queue_free()
		n.queue_free()

	# ---- Hellfire fireball power = the form's ATK (item 5)
	var f1 := DraculaForm1.new()
	f1.stat_f = [2.0, 2.0, 2.0]
	f1.position = Vector2(320, 630)
	root.add_child(f1)
	f1.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0
	f1.spawn_shot = func(n: Node) -> void:
		shots.append(n)
		root.add_child(n)
	f1.setup("res://assets/enemies/boss_x1dr00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/boss_x1dr00/enemy.json")), null, true)
	f1._ensure_init()
	f1.active = true
	f1.latch_hell = true
	f1._aux()
	var hs := shots.filter(func(s): return s is DraculaHellfire)
	th.check("Hellfire spawner power = ATK (104 on Hard)", not hs.is_empty() and hs[0].atk == f1.atk and f1.atk == 104.0, str(hs[0].atk if not hs.is_empty() else -1))
	hs[0].fire()
	var fbs := shots.filter(func(s): return s is DraculaHellfire.DraculaFireball)
	th.check("Hellfire fireballs carry the spawner's power (ATK)", not fbs.is_empty() and fbs[0].atk == f1.atk, str(fbs.size()))
	f1.queue_free()
	for s in shots:
		if is_instance_valid(s): s.queue_free()
	shots.clear()

	# ---- form 2 cast fireball: anim 13, additive (x1dr01 fix list item 1)
	var cf := DraculaCastFireball.new()
	cf.kind = 2
	root.add_child(cf)
	th.check("cast fireball plays p_x1dr01 anim 13 looped", cf.spr != null and cf.spr.animation == "a013" and cf.spr.sprite_frames.get_animation_loop("a013"), str(cf.spr.animation if cf.spr else ""))
	th.check("cast fireball additive material", cf.spr.material == DraculaFx.mat2_add())
	cf.queue_free()

	# ---- second boss track (item 2)
	th.check("stage_bgm.json 00_08 extra = BGM_3_B3", StageBgm.cue_slot("00_08", 1) == "BGM_3_B3", StageBgm.cue_slot("00_08", 1))
	th.check("slot 1 falls back to the boss cue where there is no extra (00_07)", StageBgm.cue_slot("00_07", 1) == StageBgm.cue("00_07", true))
	th.check("slots -1 / 0 unchanged", StageBgm.cue_slot("00_08", -1) == "BGM_3_3" and StageBgm.cue_slot("00_08", 0) == "BGM_3_B2")
	var b := BgmPlayer.create("00_08")
	root.add_child(b)
	b.play_stage()
	var f2 := Node.new()
	f2.add_user_signal("boss_music_extra")
	root.add_child(f2)
	b.watch([f2])
	f2.emit_signal("boss_music_extra")
	th.check("form 2 morph signal -> BGM slot 1 = BGM_3_B3", b.slot == 1 and b.cue_name == "BGM_3_B3", b.cue_name)
	b.queue_free()
	f2.queue_free()
	await physics_frame
	th.finish()
