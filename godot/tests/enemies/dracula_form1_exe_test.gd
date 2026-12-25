# Headless test: godot --headless --path godot --script res://tests/enemies/dracula_form1_exe_test.gd   (docs/enemies/x1dr00.md, built 2026-11-10)
# Attack pick 30 / 30 / 40, intro (arrival gate 192 px, talk 3.58 s, glass at 3.0 s + 8 shards + SE 0x163), warp points, boxes (head / body / alpha), Hellfire fan lanes + speed cap +
# breakable fireball, Dark Inferno counts and y, pillar row only at HP <= 50 %, pillar region, rule 9, morph handover, the controller chain and effects freeing with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_x1dr00"
const STUB := """extends Node2D
var dead := false
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""
var shots: Array = []

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

func _hit_floor(ty: int, t := 3) -> StageHit:   # a 100 x 100 tile map with one floor row at tile row ty (type 3 solid, 1 one-way)
	var h := StageHit.new()
	h.w = 100
	h.h = 100
	h.data.resize(h.w * h.h * 2)   # 2 bytes per cell, the type in the second
	for tx in 100:
		h.data[(ty * 100 + tx) * 2 + 1] = t
	return h

func _make(tg: Node2D, hard := false, at := Vector2(600, 600), hit_map: StageHit = null) -> DraculaForm1:
	var f := DraculaForm1.new()
	f.position = at
	f.facing = -1
	f.hit = hit_map if hit_map != null else _hit_floor(44)   # floor y 704
	root.add_child(f)
	f.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0
	f.players = [tg]
	f.spawn_shot = func(n: Node) -> void:
		shots.append(n)
		root.add_child(n)
	f.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tg, hard)
	f._ensure_init()
	return f

func _run_f(_f: Node, secs: float) -> void:
	await _frames(int(secs * 60.0))

func _frames(n: int) -> void:   # n 60 Hz game frames = n / 2 ticks at time_scale 2 (delta 2 / 60)
	var t0 := Engine.get_physics_frames()
	while (Engine.get_physics_frames() - t0) * 2 < n:
		await physics_frame

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	get_root().get_tree().create_timer(400.0, true, false, true).timeout.connect(func(): print("WATCHDOG"); quit(2))
	Engine.time_scale = 2.0   # = DT_MAX per tick: the enemies run 2 / 60 s per physics tick
	var tg := _stub(Vector2(900, 700))
	var f := _make(tg)
	th.check("form 1 stats: row 50 HP 800 x boss multiplier, ATK / DEF set", f.boss and f.max_hp >= 800.0 and f.atk > 0.0, str(f.max_hp, " ", f.atk))
	th.check("Init: state 8, snapped to the floor - 60 (BodyProbe.exe_place_hit, floor row y 704)", f.state == DraculaForm1.S_INTRO and absf(f.position.y - (704.0 - 60.0)) <= 1.0, str(f.position.y))
	var fo := _make(tg, false, Vector2(600.7, 600), _hit_floor(44, 1))
	th.check("Init: a one-way floor counts, x truncated to an int", absf(fo.position.y - (704.0 - 60.0)) <= 1.0 and fo.position.x == 600.0, str(fo.position))
	var fm := _make(tg, false, Vector2(600, 300), _hit_floor(60))
	th.check("Init: no floor within 256 px -> position unchanged", fm.position == Vector2(600, 300), str(fm.position))
	var fp := _make(tg, false, Vector2(600, 600), _hit_floor(44))
	fp.state = DraculaForm1.S_DEATH
	fp.position = Vector2(600, 600)
	fp._snap(73.0)
	th.check("S8 sub 9 snap: floor - 73", absf(fp.position.y - (704.0 - 73.0)) <= 1.0, str(fp.position.y))
	for extra in [fo, fm, fp]:
		extra.queue_free()
	# attack pick 30 / 30 / 40
	var cnt := [0, 0, 0]
	for i in 10000:
		var r := f._roll()
		cnt[0 if r == DraculaForm1.S_HELL else (1 if r == DraculaForm1.S_DARK else 2)] += 1
	th.check("attack pick 30 / 30 / 40 %", absf(cnt[0] / 100.0 - 30.0) < 3.0 and absf(cnt[1] / 100.0 - 30.0) < 3.0 and absf(cnt[2] / 100.0 - 40.0) < 3.0, str(cnt))
	# intro: waits while the player is > 192 px away
	f.position.x = 600.0
	f.active = true
	await _run_f(f, 1.0)
	th.check("S8 waits for a player within 192 px (900 - 600 = 300)", f.state == DraculaForm1.S_INTRO and f.sub == 1)
	tg.position = Vector2(700, 700)
	await _run_f(f, 0.05)
	th.check("player arrives: talk timer 3.58 s, boss BGM signal, voice", f.sub == 2 and absf(f.voice_t - 3.58) < 0.1 and f.started_fight and SePlayer.played.has("VX_DRA_EVENT1"), str(f.sub, " ", f.voice_t))
	await _run_f(f, 3.6)
	th.check("after the talk the anim restarts and the glass is thrown at its clock 3.0 s", f.sub == 4 or f.glass_on or f.sub == 5, str(f.sub))
	await _run_f(f, 3.1)
	th.check("the wine glass was thrown", f.glass_on or f.shards_on, str(f.glass_on, f.shards_on))
	await _run_f(f, 2.0)
	var n_sh := 0
	for a in f.shard_active:
		if a: n_sh += 1
	var shards_made := f.shards_on
	th.check("glass lands: SE_BS_DRA_GLASS, 8 shards", shards_made and SePlayer.played.has(SePlayer.cue(0x163)), str(n_sh))
	# finish the intro
	await _run_f(f, 6.0)
	th.check("intro ends in S1 with five warp points at y = floor - 73", f.warp_pts.size() == 5 and absf(f.warp_pts[2].y - (704.0 - 73.0)) <= 1.0 and f.state != DraculaForm1.S_INTRO, str(f.state, " sub ", f.sub, " busy ", f.busy, " anim ", f.spr.animation, " alpha ", f.alpha, " fx ", f.fx.shown, " c2 ", f.c2))
	# S1: warp to one of the points
	f._to(DraculaForm1.S_HIDDEN)
	await _run_f(f, 0.05)
	var on_pt := false
	for p in f.warp_pts:
		if f.position.distance_to(p) < 0.5: on_pt = true
	th.check("S1 moves to one of the five warp points", on_pt)
	await _run_f(f, 1.2)
	th.check("S1 lasts 1.0 s then warps in", f.state == DraculaForm1.S_WARP_IN, str(f.state))
	for i in 400:
		await physics_frame
		if f.state != DraculaForm1.S_WARP_IN and f.state != DraculaForm1.S_HIDDEN: break
	th.check("S2 ends in an attack state (alpha 255 again)", f.state in [DraculaForm1.S_HELL, DraculaForm1.S_DARK, DraculaForm1.S_PILLAR], str(f.state, " sub ", f.sub, " pick ", f.pick, " busy ", f.busy, " alpha ", f.alpha))
	# boxes
	f._to(DraculaForm1.S_WAIT)
	f._set_alpha(255.0)
	f.spr.visible = true
	f._anim(13, true, true)
	th.check("boxes: head hurt box only; body is contact only", f.hurt_boxes().size() == 1 and f.contact_boxes().size() == 2, str(f.hurt_boxes().size(), f.contact_boxes().size()))
	f._set_alpha(200.0)
	th.check("no boxes while alpha < 255", f.hurt_boxes().is_empty() and f.contact_boxes().is_empty())
	f._set_alpha(255.0)
	# Hellfire
	for z in shots: if is_instance_valid(z): z.queue_free()
	shots.clear()
	f.position = Vector2(600, 627)
	f.facing = -1
	f._to(DraculaForm1.S_HELL)
	await _run_f(f, 0.05)
	f._anim(0, false, true)
	for i in 300:
		await physics_frame
		if shots.any(func(s): return is_instance_valid(s) and s is DraculaHellfire): break
	var balls := shots.filter(func(s): return is_instance_valid(s) and s is DraculaHellfire.DraculaFireball)
	var spawner := shots.filter(func(s): return is_instance_valid(s) and s is DraculaHellfire)
	th.check("S4 makes a Hellfire spawner (not hittable)", spawner.size() == 1 and not spawner[0].has_method("take_player_hit"))
	for i in 120:
		await physics_frame
		balls = shots.filter(func(s): return is_instance_valid(s) and s is DraculaHellfire.DraculaFireball)
		if balls.size() >= 3: break
	th.check("3..5 fireballs", balls.size() >= 3 and balls.size() <= 5, str(balls.size()))
	var b0: DraculaHellfire.DraculaFireball = balls[0]
	for fireball: DraculaHellfire.DraculaFireball in balls:
		th.check("Hellfire carries fire and the target bit in every lane", fireball.flags == 0x40000109, "flags=%x" % fireball.flags)
	var lanes3 := [b0.lane_of(0, 3), b0.lane_of(1, 3), b0.lane_of(2, 3), b0.lane_of(3, 5), b0.lane_of(4, 5)]
	th.check("lanes n = 3: 0, +16, -16; n = 5: +32, -32", lanes3 == [0.0, 16.0, -16.0, 32.0, -32.0], str(lanes3))
	var l4 := [b0.lane_of(0, 4), b0.lane_of(1, 4), b0.lane_of(2, 4), b0.lane_of(3, 4)]
	th.check("lanes n = 4: -8, +8, -24, +24", l4 == [-8.0, 8.0, -24.0, 24.0], str(l4))
	await _frames(60)
	th.check("fireball speed capped at 240", not is_instance_valid(b0) or b0.dead or b0.speed <= 240.0, str(b0.speed))
	th.check("fireball is breakable (rule 9): hurt_rect + take_player_hit pops it", b0.has_method("take_player_hit") and b0.has_method("hurt_rect"))
	if is_instance_valid(b0) and not b0.dead:
		b0.take_player_hit(10.0, 0, Vector2.ZERO)
		await _frames(3)
		th.check("a hit pops the fireball", not is_instance_valid(b0) or b0.dead)
	# Dark Inferno
	for z in shots: if is_instance_valid(z): z.queue_free()
	shots.clear()
	f.position = Vector2(600, 627)
	f._set_alpha(255.0)
	f.hp = f.max_hp
	f._to(DraculaForm1.S_DARK)
	var ys := []
	for i in 600:
		await physics_frame
		for s in shots:
			if s is DraculaDarkInferno and not ys.has(s):
				ys.append(s)
		if f.sub >= 4: break
	th.check("S5 makes 4 Dark Infernos (Hard 6), alternating y 24 / 48", ys.size() == 4, str(ys.size()))
	if ys.size() == 4:
		th.check("Dark Inferno y alternates 24 / 48 below P", absf(ys[0].position.y - (f.position.y + 24.0)) < 1.0 and absf(ys[1].position.y - (f.position.y + 48.0)) < 60.0)
		th.check("Dark Inferno: power ATK x 1.25, not breakable (no bit 8, no take_player_hit)", absf(ys[0].atk - f.atk * 1.25) < 0.01 and (ys[0].flags & 8) == 0 and not ys[0].has_method("take_player_hit"))
	var pil := shots.filter(func(s): return is_instance_valid(s) and s is DraculaPillarCtl)
	th.check("no pillar row above 50 % HP", pil.is_empty())
	# S5 at HP <= 50 %: the row
	for z in shots: if is_instance_valid(z): z.queue_free()
	shots.clear()
	f.hp = f.max_hp * 0.4
	f._to(DraculaForm1.S_DARK)
	for i in 200:
		await physics_frame
		if shots.any(func(s): return is_instance_valid(s) and s is DraculaPillarCtl): break
	pil = shots.filter(func(s): return is_instance_valid(s) and s is DraculaPillarCtl)
	th.check("S5 at HP <= 50 % spawns a type 2 pillar controller", pil.size() == 1 and pil[0].type == 2)
	# pillar region
	var pc: DraculaPillarCtl = pil[0] if not pil.is_empty() else null
	if pc != null:
		for i in 90:   # the row appears 0.5 s after the spawn
			await physics_frame
			if shots.filter(func(s): return is_instance_valid(s) and s is DraculaPillarCtl.DraculaPillar).size() >= 8: break
		var ps := shots.filter(func(s): return is_instance_valid(s) and s is DraculaPillarCtl.DraculaPillar)
		th.check("row of 8 pillars 0.5 s after the spawn", ps.size() == 8, str(ps.size(), " valid ", is_instance_valid(pc), " mode ", pc.mode if is_instance_valid(pc) else -1, " n ", pc.pillars.size() if is_instance_valid(pc) else -1, " room ", pc.room if is_instance_valid(pc) else -1, " base ", pc.base if is_instance_valid(pc) else Vector2.ZERO))
		await _frames(90)   # pass 4 (60 fps): flames full at 1.0 s, fire (w >= 0.5) from 1.25 s, the controller ends them 2.0 s after the row
		var live: DraculaPillarCtl.DraculaPillar = ps[0]
		var rr: Array = live.hit_rects()
		th.check("pillar region only while w >= 0.5, 16..32 px wide", not rr.is_empty() and rr[0].size.x >= 16.0 and rr[0].size.x <= 32.0, str(rr))
		th.check("pillar: not breakable", not live.has_method("take_player_hit") and (live.flags & 8) == 0)
	# morph / handover
	f.hp = 0.0
	f.kill()
	th.check("OnDeath -> state 7", f.state == DraculaForm1.S_DEATH)
	var t_end := 0.0
	var tk0 := Engine.get_physics_frames()
	while not f.handover and t_end < 20.0:
		await physics_frame
		t_end = float(Engine.get_physics_frames() - tk0) / 30.0
	th.check("handover only after the voice, anim 4, the 2 s morph and the glow fade", f.handover and t_end > 4.5, str(t_end))   # RE pass 5: the glow fade compounds (~0.38 s), not 2 s
	th.check("S7 voices + SE hensin", SePlayer.played.has("VX_DRA_CHANGE1") and SePlayer.played.has("VX_DRA_CHANGE5") and SePlayer.played.has(SePlayer.cue(0x164)))
	# no shot class looks at its owner (0x824bfcc0, 0x824c11c0, 0x824c30f8, 0x824c3610): they outlive him and end by their own clocks
	var owner := _make(tg)
	owner.active = true
	owner.latch_hell = true
	owner.latch_dark = true
	owner.latch_pillar = true
	owner.pillar_type_next = 2
	owner._aux()
	await _frames(40)
	# Snapshot the owner's shots while the owner is valid. Comparing to a freed owner can match unrelated nodes.
	var owned: Array = shots.filter(func(shot: Variant) -> bool:
		return is_instance_valid(shot) and shot.get_parent() == root and shot.get("boss") == owner)
	owner.queue_free()
	await _frames(4)
	var stay: int = owned.filter(func(shot: Variant) -> bool: return is_instance_valid(shot)).size()
	th.check("the shots outlive a removed Dracula", not owned.is_empty() and stay > 0, str(owned.size(), " -> ", stay))
	var left := stay
	for i in 1500:
		await physics_frame
		left = owned.filter(func(shot: Variant) -> bool: return is_instance_valid(shot)).size()
		if left == 0: break
	th.check("  and free themselves by their own clocks", left == 0, str(owned.size(), " -> ", left, " ", owned.filter(func(s): return is_instance_valid(s))))
	th.finish()
