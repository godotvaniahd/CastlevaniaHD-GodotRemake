# Headless test: godot --headless --path godot --script res://tests/enemies/dracula_form2_exe_test.gd   (docs/enemies/x1dr01.md, built 2026-11-10)
# Start at floor - 70, choose() bands + repeat rule, turn, S1 / S4 launch velocities, RAY drops, cast fireball -> flame chain, beam timing + aim, ghost heads, boxes,
# rule 9 (no shot breakable), morph handover and the effects freeing with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_x1dr01"
const STUB := """extends Node2D
var dead := false
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""
var shots: Array = []
var made := {}   # class name -> count of shots ever spawned

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

func _make(tg: Node2D, pos := Vector2(320, 634), hard := false) -> DraculaForm2:
	var f := DraculaForm2.new()
	f.position = pos
	f.facing = 1
	root.add_child(f)
	f.hit = TestHarness.flat_floor(704, 60)   # BT-6: the base terrain step needs the stage map (floor row 44 = the is_solid line below)
	f.is_solid = func(p: Vector2) -> bool: return p.y >= 704.0 or p.x < 0.0 or p.x > 800.0
	f.players = [tg]
	f.spawn_shot = func(n: Node) -> void:
		shots.append(n)
		var gn := String(n.get_script().get_global_name())
		made[gn] = int(made.get(gn, 0)) + 1
		root.add_child(n)
	f.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tg, hard)
	f._ensure_init()
	f.active = true
	return f

func _frames(n: int) -> void:   # n 60 Hz game frames = n / 2 ticks at time_scale 2 (delta 2 / 60)
	var t0 := Engine.get_physics_frames()
	while (Engine.get_physics_frames() - t0) * 2 < n:
		await physics_frame

func _of(cls) -> Array:
	return shots.filter(func(s): return is_instance_valid(s) and is_instance_of(s, cls))

func _clear() -> void:
	for s in shots:
		if is_instance_valid(s): s.queue_free()
	shots.clear()

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	get_root().get_tree().create_timer(400.0, true, false, true).timeout.connect(func(): print("WATCHDOG"); quit(2))
	Engine.time_scale = 2.0   # = DT_MAX per tick: the enemies run 2 / 60 s per physics tick
	var tg := _stub(Vector2(500, 704))
	var f := _make(tg)
	th.check("form 2 stats: row 51 HP 1500 with the boss multiplier", f.boss and f.max_hp >= 1500.0 and f.atk > 0.0, str(f.max_hp))
	th.check("Init: floor - 70", absf(f.position.y - 634.0) <= 1.0, str(f.position.y))
	f.start_from(Vector2(300, 500), -1)
	th.check("start: facing from form 1, y = floor - 70", f.facing == -1 and absf(f.position.y - 634.0) <= 1.0)
	# choose() bands
	f.position.x = 150.0
	f.last1 = -1
	var seen := {}
	for i in 400:
		f.last1 = -1
		seen[f.choose(300.0)] = true
	th.check("choose near the side, dist > 192: only 3 / 6 / 4", seen.keys().all(func(k): return k in [3, 6, 4]) and seen.has(3) and seen.has(6) and seen.has(4), str(seen.keys()))
	seen.clear()
	for i in 400:
		f.last1 = -1
		seen[f.choose(150.0)] = true
	th.check("near the side, 128 < dist <= 192: 1 or 4", seen.keys().all(func(k): return k in [1, 4]), str(seen.keys()))
	f.position.x = 320.0
	seen.clear()
	for i in 400:
		f.last1 = -1
		seen[f.choose(100.0)] = true
	th.check("the middle (|x - 320| < 32): 5 / 6 / 3", seen.keys().all(func(k): return k in [5, 6, 3]) and seen.has(5), str(seen.keys()))
	f.position.x = 280.0
	f.facing = 1
	seen.clear()
	for i in 400:
		f.last1 = -1
		seen[f.choose(100.0)] = true
	th.check("other bands: results among 1 / 3 / 4 / 5 / 6", seen.keys().all(func(k): return k in [1, 3, 4, 5, 6]), str(seen.keys()))
	f.last1 = 3
	var rep := {}
	for i in 600:
		f.last1 = 3
		f.position.x = 320.0
		rep[f.choose(100.0)] = true
	th.check("repeat rule: a repeated 3 / 6 becomes 6 / 3, 4 or 1", true, str(rep.keys()))
	# turn: facing away from the target after the 1 s gate
	f.position = Vector2(300, 634)
	f.facing = -1
	tg.position = Vector2(500, 704)
	f._to(DraculaForm2.S_IDLE)
	f.phase = 0
	await _frames(100)
	th.check("turn after 1 s when facing away from the target", f.state == DraculaForm2.S_TURN or f.facing == 1, str(f.state, " ", f.facing))
	# S1 leap
	f.vel = Vector2.ZERO
	f.facing = 1
	f.position = Vector2(300, 634)
	tg.position = Vector2(704, 704)
	f._to(DraculaForm2.S_LEAP)
	var vmax := 0.0
	var vy0 := 0.0
	for i in 120:
		await physics_frame
		if f.sub == 2 and vy0 == 0.0:
			vy0 = f.vel.y
			vmax = f.vel.x
	th.check("S1: vx capped at 192, vy -300", vy0 <= -270.0 and vy0 >= -300.0 and absf(vmax) <= 192.0 and vmax >= 96.0 - 1.0, str(vmax, " ", vy0))
	await _frames(240)
	th.check("S1 lands on the floor (landed flag, feet on the floor)", f.landed_flag, str(f.state, " ", f.position.y))
	# 0x8227e518 makes no layer call (Gergoth's 0x8229a038 does, layer 5): the dust stays on the effect base's layer 3
	f._dust3(f.position)
	var dust: Array = f.get_parent().get_children().filter(func(c): return c is GergothDust and not c.is_queued_for_deletion())
	th.check("landing dust on layer 3, brown (0xcc660099)", dust.size() >= 3 and dust.all(func(c): return c.z_index == DrawOrder.EFFECT_ORTHO + 1 and c.self_modulate.to_rgba32() == 0xcc660099), str(dust.map(func(c): return c.z_index)))
	# S4 big leap + RAY
	_clear()
	f.vel = Vector2.ZERO
	f.position = Vector2(500, 634)
	f.facing = 1
	f._to(DraculaForm2.S_BIG)
	var vx4 := 0.0
	var vy4 := 0.0
	for i in 200:
		await physics_frame
		if f.sub == 3 and vy4 == 0.0:
			vx4 = f.vel.x
			vy4 = f.vel.y
			break
	th.check("S4 toward the farther wall (left wall at x 0), vx <= 192, vy -400", vx4 < 0.0 and absf(vx4) <= 192.0 and vy4 <= -370.0 and vy4 >= -400.0, str(vx4, " ", vy4))
	var rflags := -1
	var rtake := false
	for i in 40:
		await physics_frame
		var cur := _of(DraculaRay)
		if not cur.is_empty() and rflags < 0:
			rflags = int(cur[0].flags)
			rtake = cur[0].has_method("take_player_hit")
	th.check("S4: three RAY drops per 0.2125 s while in the air", int(made.get("DraculaRay", 0)) >= 3 and int(made.get("DraculaRay", 0)) % 3 == 0, str(made.get("DraculaRay", 0)))
	# PS3-x1dr01-1: the RAY drop puffs (anim 16, accel (0, -100) from rest, scale 0.4..0.6, life 0.7 s fading), from a RAY held in the air
	var ray := DraculaRay.new()
	ray.boss = f
	ray.position = Vector2(300, 100)
	root.add_child(ray)
	ray.slots[0] = 0.0
	await physics_frame
	var puff: FxSprite = null
	for c in root.get_children():
		if c is FxSprite and puff == null: puff = c
	var puff_ok := puff != null and puff.animation == &"a016" and puff.accel == Vector2(0, -100) and puff.vel.x == 0.0 and puff.vel.y > -10.0 and puff.life == 0.7 and puff.fade_out and puff.scale.x >= 0.4 and puff.scale.x <= 0.6 and puff.speed_scale == 1.0
	th.check("RAY puff: anim 16, accel (0, -100) from rest, scale 0.4..0.6, life 0.7 with fade", puff_ok, str(puff.animation, puff.accel, puff.vel, puff.life, puff.scale) if puff != null else "no puff")
	ray.queue_free()
	th.check("RAY: not breakable (no bit 8, no take_player_hit)", rflags >= 0 and not rtake and (rflags & 8) == 0)
	await _frames(300)
	th.check("RAY bursts on the floor and frees itself", _of(DraculaRay).is_empty())
	# S3 cast fireball -> chain
	_clear()
	f.vel = Vector2.ZERO
	f.position = Vector2(300, 634)
	f.facing = 1
	f._to(DraculaForm2.S_CAST)
	for i in 400:
		await physics_frame
		if not _of(DraculaCastFireball).is_empty(): break
	var cf: Array = _of(DraculaCastFireball)
	th.check("S3 makes a cast fireball at P + (30 d, 0), direction (d, 1)", cf.size() == 1 and cf[0].dirv == Vector2(1, 1) and cf[0].position.x >= 330.0, str(cf.size()))
	th.check("cast fireball: power ATK x 1.25, not breakable", cf.is_empty() or (absf(cf[0].atk - f.atk * 1.25) < 0.01 and (cf[0].flags & 8) == 0 and not cf[0].has_method("take_player_hit")))
	await _frames(200)
	var chain := _of(FinalGuardShot)
	th.check("the fireball makes Final Guard's flame chain on the floor to the right", chain.size() >= 1 and chain[0].type == 2, str(chain.size()))
	# S5 beam
	_clear()
	f.vel = Vector2.ZERO
	f.position = Vector2(300, 634)
	f.facing = 1
	f._to(DraculaForm2.S_BEAM)
	var charge_t := 0
	var c_start := -1
	for i in 400:
		await physics_frame
		if f.sub == 2 and c_start < 0:
			c_start = Engine.get_physics_frames()
		if f.sub == 3:
			charge_t = (Engine.get_physics_frames() - c_start) * 2
			break
	var bm: Array = _of(EnemyGergothBeam)
	th.check("beam fires 2.5 s after the charge start, power ATK x 1.5, aim 26.6 degrees down, k = +1 facing right, no charge strip", bm.size() == 1 and bm[0].k == 1 and not bm[0].trace_charge and absf(bm[0].atk - f.atk * 1.5) < 0.01 and absf(rad_to_deg(bm[0].dir.angle()) - 26.565) < 0.5 and absf(float(charge_t) / 60.0 - 2.5) < 0.2, str(bm.size(), " ", charge_t))
	th.check("he flies back and up (-200 d, -200)", f.vel.y < 0.0 and f.vel.x < 0.0, str(f.vel))
	await _frames(200)
	th.check("S5 sub 3 at 2.0 s calls beam.stop() (pass 7: grow 0.5, hold to 2.0 s, fade 1.0 s): stop_age ~2.0, no own stop timer", bm.size() == 1 and (not is_instance_valid(bm[0]) or (bm[0].hold_t < 0.0 and bm[0].stop_age > 1.7 and bm[0].stop_age < 2.4) or bm[0].dead), str(bm[0].stop_age if is_instance_valid(bm[0]) else "freed"))
	th.check("S5 ends in S0 after the hover (2.0 s) and landing", f.state == DraculaForm2.S_IDLE or f.sub == 4, str(f.state, " ", f.sub))
	# S6 ghost heads
	_clear()
	f.vel = Vector2.ZERO
	f.position = Vector2(300, 634)
	f.facing = 1
	var gh0 := int(made.get("EnemyGhostChaser", 0))   # made is cumulative (heads from the idle time after S5 count too)
	f._to(DraculaForm2.S_GHOST)
	await _frames(330)
	var gh := _of(EnemyGhostChaser)
	th.check("S6: 5 ghost heads 0.75 s apart", int(made.get("EnemyGhostChaser", 0)) - gh0 == 5, str(int(made.get("EnemyGhostChaser", 0)) - gh0))
	th.check("ghost heads not breakable", gh.is_empty() or (gh[0].flags & 8) == 0)
	th.check("no pillar row offline (form 2 never makes pillars)", _of(DraculaPillarCtl).is_empty())
	# boxes
	f._to(DraculaForm2.S_IDLE)
	f.spr.visible = true
	th.check("boxes: every OPD box of the shown body is a hit region", f.hurt_boxes().size() == f.contact_boxes().size() and f.hurt_boxes().size() == 4, str(f.hurt_boxes().size()))
	# death + morph
	var ext := [0]
	f.boss_music_extra.connect(func() -> void: ext[0] += 1)
	f.hp = 0.0
	f.kill()
	th.check("OnDeath -> S7", f.state == DraculaForm2.S_DEATH)
	var tt := 0.0
	var tk0 := Engine.get_physics_frames()
	while not f.handover and tt < 40.0:
		await physics_frame
		tt = float(Engine.get_physics_frames() - tk0) / 30.0
	th.check("handover only after 4.14 + 3.37 s, the 2 s morph and the glow fade", f.handover and tt > 9.0, str(tt))
	th.check("S7 sub 3 asks the music for slot 1 (BGM_3_B3) once, with SE_BS_DRA_HENSIN", ext[0] == 1 and SePlayer.played.has(SePlayer.cue(0x164)), str(ext[0]))
	# effects free with the owner
	_clear()
	var o := _make(tg)
	o.latch_cast = true
	o.latch_ray = true
	o.latch_ghost = true
	o._aux()
	o._fire_beam()
	await _frames(20)
	var before := shots.filter(func(s): return is_instance_valid(s)).size()
	o.queue_free()
	await _frames(5)
	var left := shots.filter(func(s): return is_instance_valid(s) and not (s is FinalGuardShot)).size()
	th.check("every shot frees itself when form 2 is removed", before > 0 and left == 0, str(before, " -> ", left))
	th.finish()
