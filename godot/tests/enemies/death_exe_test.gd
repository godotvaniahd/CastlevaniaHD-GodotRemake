# Headless test: godot --headless --path godot --script res://tests/enemies/death_exe_test.gd   (docs/enemies/death.md, built 2026-11-09)
# Picker deck (n - 1 per cycle, 1.0 s retry), the 666 cap and the wake, home-room hit gate, S4 side point, S5 ground scythe pairs, the ground scythe's timeline, S8 slam range
# and the r 58 circle, the crescent life, S9 heading, box flags, rule 9 (what the player's attacks break), the death timeline and the effects freeing themselves with the boss.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_sgami00"
const STUB := """extends Node2D
var dead := false
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

const VOICE_STUB := """extends Node2D
signal sound_made(cue, pos)
var dead := false
var cues: Array = []
func _ready() -> void: sound_made.connect(func(c, _p): cues.append(c))
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""

# a target that records the voice cues it is made to say; `player` adds the `def` a Player has
func _voice_stub(player: bool) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = VOICE_STUB + ("var def := {\"key\": \"Soma\"}\n" if player else "")
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(650, 480)
	root.add_child(p)
	return p

var shots: Array = []

func _make(target: Node2D, hard := false, bounded := true) -> EnemyDeath:
	var m := EnemyDeath.new()
	m.position = Vector2(600, 400)
	m.facing = 1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 700.0
	m.players = [target]
	m.stage_size = Vector2(1200, 800)
	m.spawn_shot = func(n: Node) -> void:
		shots.append(n)
		root.add_child(n)
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target, hard)
	m._ensure_init()
	m.set_arena(Rect2(100, 150, 1000, 550))   # L, T, R = 1100, B = 700
	m.bounded = bounded
	m._pick_target()
	return m

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var tg := _stub(Vector2(650, 480))
	var m := _make(tg)
	await _frames(2)
	th.check("stats: HP 1999, ATK 42 (boss row 49), art faces LEFT (0x822c57d8: flip mode 2 when f = 1)", is_equal_approx(m.max_hp, 1999.0) and is_equal_approx(m.atk, 42.0) and m.art_dir == -1, "%s %s" % [m.max_hp, m.atk])
	# ---- picker deck: n - 1 attacks per cycle, deck[0] never used
	m._deal()
	th.check("deck: 5 values dealt, count n - 1 = 4 (Hard or HP <= 50 %: 6 / 5)", m.deck.size() == 5 and m.deck_n == 4)
	var first0: int = m.deck[0]
	var seen := []
	var tries := 0
	while seen.size() < 4 and tries < 4000:
		tries += 1
		m.state = EnemyDeath.S_FLY
		m.phase = 3
		m.ptimer = 2.0
		m.position = Vector2(600, 400)
		m.vel = Vector2.ZERO
		tg.position = Vector2(650, 480)   # in front, 80 px below, 50 px away
		m.facing = 1
		var before: int = m.deck_n
		m._try_attack()
		if m.state != EnemyDeath.S_FLY:
			seen.append(m.state)
			th.check("  attack %d consumed one deck slot" % seen.size(), m.deck_n == before - 1)
	var set := {}
	for s in seen: set[s] = true
	var deck_states := {}
	for i in range(1, 5): deck_states[[EnemyDeath.S_DANMAKU, EnemyDeath.S_PATIN, EnemyDeath.S_BOUREI, EnemyDeath.S_TATEGIRI, EnemyDeath.S_OOGAMA][m.deck[i]]] = true
	th.check("deck[0] is never played, deck[1..4] each once", seen.size() == 4 and set.size() == 4 and set.keys().all(func(k): return deck_states.has(k)), "%s deck %s" % [seen, m.deck])
	th.check("  deck[0] = %d absent" % first0, not set.has([EnemyDeath.S_DANMAKU, EnemyDeath.S_PATIN, EnemyDeath.S_BOUREI, EnemyDeath.S_TATEGIRI, EnemyDeath.S_OOGAMA][first0]))
	m.deck = [0, 1, 2, 3, 4]
	m.deck_n = 3   # next value = deck[3] = 3: needs |dx| < 128
	m.state = EnemyDeath.S_FLY
	m.phase = 3
	m.ptimer = 2.0
	m.position = Vector2(600, 400)
	tg.position = Vector2(740, 480)
	var rr := 0
	for i in 400:
		m.ptimer = 2.0
		m.state = EnemyDeath.S_FLY
		m._try_attack()
		if m.ptimer == 0.0: rr += 1
	th.check("refused attack gate: the timer restarts at 0 (next try 1.0 s later, not next frame)", rr > 0 and m.state == EnemyDeath.S_FLY and m.deck_n == 3)
	m.ptimer = 0.5
	var st0: int = m.deck_n
	m._try_attack()
	th.check("  a try within 1.0 s of the last is skipped", m.deck_n == st0 and m.state == EnemyDeath.S_FLY)
	# ---- 666 cap + wake
	var g := _make(tg, false, false)
	var hp0: float = g.init_hp
	g.hp = hp0 - 600.0
	g.receive_hit(150.0, 0)
	th.check("ghost phase: the crossing hit leaves exactly initial - 666 (1333 here)", is_equal_approx(g.hp, hp0 - 666.0), str(g.hp))
	var gd: float = g.ghost_dmg
	g.receive_hit(150.0, 0)
	th.check("  a later ghost hit takes 0 HP", is_equal_approx(g.hp, hp0 - 666.0) and is_equal_approx(g.ghost_dmg, gd))
	g.phase = 1
	g.state = EnemyDeath.S_FLY
	g._picker(0.016)
	th.check("  the next pick wakes him (state 14)", g.state == EnemyDeath.S_WAKE)
	var g2 := _make(tg, false, false)
	g2.receive_hit(10.0, 0x80000)
	th.check("flag 0x80000 sets the wake latch once; a second such hit is ignored", g2.wake and g2.receive_hit(10.0, 0x80000) == 0.0)
	g2.queue_free()
	g.queue_free()
	# ---- home room hit gate
	var h := _make(tg)
	h.room_at = func(p: Vector2) -> int: return 1 if p.x < 1000.0 else 2
	h.home_room = 1
	var outsider := _stub(Vector2(1500, 480))
	var insider := _stub(Vector2(500, 480))
	th.check("bounded: a hit from a player outside the home room is refused", not h.hittable_by(outsider) and h.hittable_by(insider))
	h.bounded = false
	th.check("  ghost phase: everyone can hit", h.hittable_by(outsider))
	h.queue_free()
	outsider.queue_free()
	insider.queue_free()
	# ---- S4 side point
	m.state = EnemyDeath.S_DANMAKU
	m.sub = 1
	m.position = Vector2(600, 400)
	m.facing = -1
	tg.position = Vector2(300, 480)   # in front (left)
	m._pick_target()
	m._s_danmaku(0.016)
	th.check("S4 facing left: side point = (min(x + 80, R - 80), B - 48)", m.store_pt.is_equal_approx(Vector2(680, 652)), str(m.store_pt))
	m.state = EnemyDeath.S_DANMAKU
	m.sub = 1
	m.facing = 1
	tg.position = Vector2(900, 480)
	m._s_danmaku(0.016)
	th.check("S4 facing right: side point = (max(x - 80, L + 64), B - 48)", m.store_pt.is_equal_approx(Vector2(520, 652)), str(m.store_pt))
	m.position = Vector2(1090, 400)
	m.state = EnemyDeath.S_DANMAKU
	m.sub = 1
	m.facing = -1
	tg.position = Vector2(300, 480)
	m._s_danmaku(0.016)
	th.check("  clamped at R - 80", is_equal_approx(m.store_pt.x, 1020.0), str(m.store_pt))
	# ---- S5 pairs
	shots.clear()
	m.store_pt = Vector2(600, 480)
	for n in 3: m._ground_pair(n)
	var okv := shots.size() == 6
	var delays := []
	for s in shots:
		delays.append(s.delay)
	var want := []
	for n in 3:
		for sg in [1.0, -1.0]:
			want.append(Vector2(600.0 + sg * (64.0 + 32.0 * n), 684.0 - (24.0 + 32.0 * n)))
	var pos_ok := true
	for i in 6:
		if not shots[i].position.is_equal_approx(want[i]): pos_ok = false
	th.check("S5: 6 ground scythes at (X +- (64 + 32 n), Y - (24 + 32 n)) (bounded Y = B - 16)", okv and pos_ok, str(shots.map(func(s): return s.position)))
	th.check("  delays 0 / 0.4 / 0.8 (x2), aim (Q.x, B - 16)", is_equal_approx(delays[0], 0.0) and is_equal_approx(delays[2], 0.4) and is_equal_approx(delays[4], 0.8) and shots[0].aim.is_equal_approx(Vector2(600, 684)), str(delays))
	th.check("  ground scythe is NOT breakable (rule 9) and flags 0x40000021", not shots[0].has_method("take_player_hit") and shots[0].flags == 0x40000021)
	for s in shots: s.queue_free()
	shots.clear()
	# ---- ground scythe sprite sense (P5-3): aimed right -> exe angle +pi/2 -> Godot rotation -pi/2
	var gr := DeathGroundScythe.new()
	gr.position = Vector2(300, 300)
	gr.aim = Vector2(900, 300)
	gr.boss = m
	gr.target = tg
	root.add_child(gr)
	await _frames(3)
	th.check("ground scythe aimed right has rotation -pi/2", is_instance_valid(gr) and absf(gr.part.rotation + PI / 2.0) < 0.01, str(gr.part.rotation if is_instance_valid(gr) else "-"))
	# RE pass 7: +0xc1 = 1 -> the frame box is registered as a quad turned with the sprite (a quarter turn swaps the box's width and height)
	if is_instance_valid(gr):
		gr.part.show_frame(22)   # kama2, the held frame with the blade box
	var gfb: Array = HitCheck.frame_boxes(gr.part.sprite_frames, gr.part.animation, gr.part.frame).map(func(fb) -> Rect2: return SpriteFlip.box(fb, gr.position, gr.flipped, 0.0)) if is_instance_valid(gr) else []
	var grr: Array = gr.hit_rects() if is_instance_valid(gr) else []
	var g_ok := gfb.size() > 0 and grr.size() == gfb.size() and absf(grr[0].size.x - gfb[0].size.y) < 0.01 and absf(grr[0].size.y - gfb[0].size.x) < 0.01
	th.check("  ground scythe box rotates with the sprite (quad, exact hits_rect)", g_ok and gr.hits_rect(grr[0].grow(-0.5)) and not gr.hits_rect(Rect2(gr.position + Vector2(500, 500), Vector2(4, 4))), "%s %s" % [gfb, grr])
	gr.queue_free()
	# RE pass 7: shared scythe spin: exe angle += w (unflipped), Godot rotation = -angle -> decreasing
	var sp := DeathScythe.make(2, Vector2(300, 300), Vector2.RIGHT, false, 10.0, m)
	root.add_child(sp)
	await _frames(90)
	th.check("  shared scythe (unflipped) spins counter-clockwise: rotation < 0", is_instance_valid(sp) and sp.part.rotation < 0.0, str(sp.part.rotation if is_instance_valid(sp) else "-"))
	if is_instance_valid(sp): sp.queue_free()
	# RE pass 7: wisp ribbon offsets 0x823d7ff0: half width 4, inner points (d_in + d_out) x 0.5 (not renormalised)
	var ro: Array = DeathFx.ribbon_offsets([Vector2(0, 0), Vector2(0, 10), Vector2(10, 10)])
	th.check("  wisp ribbon: end offsets 4 px, a right-angle joint 4 x 0.7071", absf(ro[1][0].length() - 4.0) < 0.001 and absf(ro[1][2].length() - 4.0) < 0.001 and absf(ro[1][1].length() - 4.0 * sqrt(0.5)) < 0.001 and ro[1][0].is_equal_approx(Vector2(-4, 0)), str(ro[1]))
	# ---- ground scythe timeline
	var gs := DeathGroundScythe.new()
	gs.position = Vector2(300, 300)
	gs.aim = Vector2(900, 300)
	gs.boss = m
	gs.target = tg
	root.add_child(gs)
	var f := 0
	var t3 := -1
	var t4 := -1
	var sp_max := 0.0
	while is_instance_valid(gs) and f < 900:
		await physics_frame
		f += 1
		if not is_instance_valid(gs): break
		if gs.state == 3 and t3 < 0: t3 = f
		if gs.state == 4 and t4 < 0: t4 = f
		sp_max = maxf(sp_max, gs.speed)
	th.check("ground scythe: waits 2.8 s after its appear anim, then speeds up (2 + 6 per 0.02 s, cap 512)", t3 > 0 and (t3 / 60.0) > 3.0 and (t3 / 60.0) < 3.8 and is_equal_approx(sp_max, 512.0), "t3 %.2f s max %s" % [t3 / 60.0, sp_max])
	th.check("  homing ends 5.0 s after it starts (state 4), then it is removed", t4 > 0 and absf((t4 - t3) / 60.0 - 5.0) < 0.1 and not is_instance_valid(gs), "t4-t3 %.2f" % ((t4 - t3) / 60.0))
	# 0x824ebd50: +0x190 is reset to 0 after each speed step (every 2nd update); past the angle limit the angle is limit + n x 0.00628 with n counted from
	# there (+0x194, 0x824ec054); the update that uses up the delay already homes (0x824ebe10)
	var g3 := DeathGroundScythe.new()
	g3.position = Vector2(300, 300)
	g3.aim = Vector2(900, 300)
	g3.boss = m
	var behind := Node2D.new()
	behind.position = Vector2(0, -60000)
	root.add_child(behind)
	g3.target = behind
	root.add_child(g3)
	g3.set_physics_process(false)
	g3._physics_process(1.0 / 60.0)
	g3.state = 3
	g3.speed = 2.0
	g3.delay = 0.02
	var a0: float = g3.angle
	for i in 2:
		g3._physics_process(1.0 / 60.0)
	th.check("ground scythe: homes in the update that ends the delay", absf(absf(g3.angle - a0) - 0.00942) < 0.0001, str(g3.angle - a0))
	for i in 28:
		g3._physics_process(1.0 / 60.0)
	th.check("ground scythe: 15 speed steps in 30 updates", absf(g3.speed - 92.0) < 0.01, str(g3.speed))
	# 0x824ec28c..0x824ec2a0: the trail object gets the sprite's angle; its ghosts take angle and flip byte like the sprite
	for fl in [false, true]:
		var gt := DeathGroundScythe.new()
		gt.position = Vector2(300, 300)
		gt.aim = Vector2(500, 420)
		gt.boss = m
		gt.flipped = fl
		gt.target = behind
		root.add_child(gt)
		gt.set_physics_process(false)
		gt._physics_process(1.0 / 60.0)
		gt.state = 2
		gt.t = 3.0
		for i in 3:
			gt._physics_process(1.0 / 60.0)
		var last: Dictionary = gt.trail.samples[-1] if gt.trail != null and not gt.trail.samples.is_empty() else {}
		th.check("ground scythe trail (flip %s): turned like the sprite" % fl, not last.is_empty() and absf(wrapf(float(last.rot) - gt.part.rotation, -PI, PI)) < 0.001, "%s against %s" % [last.get("rot"), gt.part.rotation])
		if fl:
			var ok: bool = gt.trail != null and gt.trail.has_method("mirrored_xf")
			var p := Vector2(12, 5)   # a point of the art, right of the origin
			var rot_w: float = gt.part.rotation
			th.check("  a mirrored ghost is turned too, after the mirroring", ok and ((gt.trail.call("mirrored_xf", Vector2(40, 30), rot_w, 0.0) as Transform2D) * p).distance_to(Vector2(40, 30) + Vector2(-12, 5).rotated(rot_w)) < 0.001)
			th.check("  unturned with a pivot: as before", ok and ((gt.trail.call("mirrored_xf", Vector2(40, 30), 0.0, 7.0) as Transform2D) * p).distance_to(Vector2(42, 35)) < 0.001)
		gt.queue_free()
	g3.angle = 2.195
	g3.side = 1
	g3.home_t = 0.5
	var past := []
	for i in 3:
		g3._physics_process(1.0 / 60.0)
		past.append(snappedf(g3.angle, 0.0001))
	th.check("ground scythe: past the limit the angle creeps on, no jump", past.size() == 3 and absf(past[0] - 2.2054) < 0.0003 and absf(past[1] - 2.2117) < 0.0003 and absf(past[2] - 2.2180) < 0.0003, str(past))
	g3.queue_free()
	behind.queue_free()
	# ---- S8 slam
	m.queue_free()
	await _frames(1)
	m = _make(tg)
	await _frames(2)
	tg.position = Vector2(700, 640)
	m.position = Vector2(600, 600)
	m.facing = 1
	m.state = EnemyDeath.S_OOGAMA
	m.sub = 5
	m.vel = Vector2(100, 0)
	m.store_pt = Vector2(700, 600)   # 100 px away: charge continues
	m._s_oogama(0.016)
	th.check("S8 charge: no slam while |Q.x - x| >= 54; v.x += 240 dt", m.sub == 5 and not m.slam_on and m.vel.x > 100.0, "sub %d v %s" % [m.sub, m.vel])
	m.store_pt = Vector2(640, 600)   # 40 px: slam
	m._s_oogama(0.016)
	th.check("S8 slam within 54 px: sub 6, slam region on, crescent made", m.sub == 6 and m.slam_on and m.slam_pt.is_equal_approx(m.position))
	var cre = null
	for c in root.get_children():
		if c is DeathCrescent: cre = c
	th.check("  crescent object exists, no box (N/A)", cre != null and not cre.has_method("hit_rects"))
	var rect := Rect2(m.slam_pt + Vector2(40, -24), Vector2(8, 39))
	var dmg_on := m.contact_damage(Rect2(m.slam_pt + Vector2(50, -40), Vector2(8, 39)), 0.0, 0.0, 100.0)
	m.slam_on = false
	var dmg_off := m.contact_damage(Rect2(m.slam_pt + Vector2(50, -40), Vector2(8, 39)), 0.0, 0.0, 100.0)
	th.check("slam circle r 58 hurts only while sub 6 (region flag 0x40000021)", dmg_on > 0.0 and dmg_off == 0.0, "%s %s" % [dmg_on, dmg_off])
	var f0 := 0
	while is_instance_valid(cre) and f0 < 40:
		await physics_frame
		f0 += 1
	th.check("crescent lives 0.18 s (11 frames)", not is_instance_valid(cre) and f0 >= 10 and f0 <= 13, str(f0))
	# ---- S9 heading
	shots.clear()
	m.position = Vector2(300, 600)
	m.counter = 0
	m._sweep_scythe(true)
	var sc: DeathScythe = shots[0]
	var mid := (m._L() + m._R()) * 0.5
	var a := 2.0 * mid - 300.0
	var want_h := Vector2(a - 300.0, (m._B() - 24.0) - 600.0).normalized()
	th.check("S9 going right, x < M: aims at (M + x - (L + 64), B - 24) (first half mirror rule)", sc.heading.is_equal_approx(want_h) or sc.heading.is_equal_approx(Vector2(mid + 300.0 - (m._L() + 64.0) - 300.0, (m._B() - 24.0) - 600.0).normalized()), str(sc.heading))
	th.check("  kind 4 scythe: breakable YES (take_player_hit), flags 0x40000029, power ATK x 0.75", sc.kind == 4 and sc.has_method("take_player_hit") and sc.flags == 0x40000029 and is_equal_approx(sc.atk, m.atk * 0.75))
	# ---- shared scythe: breakable, passes walls, timeline
	var s2 := DeathScythe.make(2, Vector2(300, 300), Vector2.RIGHT, false, 30.0, m)
	root.add_child(s2)
	await _frames(40)
	th.check("shared scythe: appear anim over -> harmful, hurt rect exists", s2.state >= 1 and s2.hurt_rect().size.x > 0.0)
	var hr := s2.hurt_rect()
	s2.take_player_hit(10.0, 0, Vector2.ZERO)
	th.check("  a player hit pops it (rule 9)", s2.dead)
	await _frames(2)
	var s3 := DeathScythe.make(2, Vector2(300, 300), Vector2.RIGHT, false, 30.0, m)
	root.add_child(s3)
	var fr := 0
	var tw := -1
	var tf2 := -1
	while is_instance_valid(s3) and fr < 1100:
		await physics_frame
		fr += 1
		if is_instance_valid(s3):
			if s3.state == 2 and tw < 0: tw = fr
			if s3.state == 3 and tf2 < 0: tf2 = fr
	th.check("  kind 2: waits 1.0 s spinning, flies 10 s at 96 px/s, then vanishes", tw > 0 and tf2 > 0 and absf((tf2 - tw) / 60.0 - 10.0) < 0.2 and not is_instance_valid(s3), "wait->fly at %.2f s, fly %.2f s" % [tw / 60.0, (tf2 - tw) / 60.0])
	# ---- ghost
	var gh := DeathGhost.new()
	gh.centre = Vector2(500, 300)
	gh.angle = 0.0
	gh.boss = m
	root.add_child(gh)
	await _frames(40)
	th.check("ghost: no hit region during the fade-in, none breakable", gh.hit_rects().is_empty() and not gh.has_method("take_player_hit"))
	await _frames(110)
	th.check("  orbit (state 2): four quads, flags 0x40001001", gh.state == 2 and gh.hit_rects().size() == 4 and gh.flags == 0x40001001, "state %d" % gh.state)
	th.check("  skull stays at its Load offset (a0 = 0: straight above), full scale", gh.skull.position.is_equal_approx(Vector2(500, 252)) and is_equal_approx(gh.skull_scale, 1.0), str(gh.skull.position))
	var q0: PackedVector2Array = gh.hit_rects()[0].pts
	var phi0: float = gh.angle + PI + gh.tail * 0.5   # side 0: the quads start half a ribbon on
	th.check("  hit quads on (-cos phi, sin phi) from a + pi + tail / 2", q0[0].distance_to(gh.centre + Vector2(-cos(phi0), sin(phi0)) * q0[0].distance_to(gh.centre)) < 0.01)
	# P5: ribbon UV per side, state-3 row factor (0x823d46c8 / 0x821d4808, 0x824adc38)
	th.check("  ribbon side 0: row 0 v = 1, row 8 v = 0, inner u 0 / outer u 1", gh.row_v(0) == 1.0 and gh.row_v(8) == 0.0 and gh.row_u(false) == 0.0 and gh.row_u(true) == 1.0)
	gh.side = true
	th.check("  ribbon side 1: row 0 v = 0, inner u = 1, outer u = 0", gh.row_v(0) == 0.0 and gh.row_u(false) == 1.0 and gh.row_u(true) == 0.0)
	gh.side = false
	var qa0 := gh.quad_alpha(4)
	gh.state = 3
	gh.t = 0.75
	th.check("  state 3 at t = 0.75 s: quad alpha is half (x 0.5, truncated)", absi(gh.quad_alpha(4) - qa0 / 2) <= 1 and gh.quad_alpha(4) < qa0, "%d -> %d" % [qa0, gh.quad_alpha(4)])
	gh.t = 1.5
	th.check("  state 3 end: quad alpha 0", gh.quad_alpha(4) == 0)
	gh.state = 2
	gh.t = 0.0
	await _frames(100)
	th.check("  skull faded out and hidden after 3 s", not gh.skull.visible, str(gh.clock))
	gh.queue_free()
	# ---- boxes
	m.set_arena(Rect2(100, 150, 1000, 550))
	m.active = false   # no Think: the frames below are set by hand
	m.position = Vector2(600, 400)
	m.facing = 1
	m.contact_on = true
	m.slam_on = false
	m.spr.play("a000")
	m.spr.frame = 2
	var bs: Array = m.boxes()
	var b0: Rect2 = bs[0]
	var b1: Rect2 = bs[1]
	var pr0 := Rect2(b0.position + b0.size * 0.5 - Vector2(2, 2), Vector2(4, 4))
	var d0 := m.contact_damage(pr0, 0.0, 0.0, 100.0)
	var cf0: int = m._cf
	var pr1 := Rect2(b1.position + b1.size * 0.5 - Vector2(1, 1), Vector2(2, 2))
	var d1 := m.contact_damage(pr1, 0.0, 0.0, 100.0)
	th.check("boxes: 2+ boxes -> box 0 = 0x40001009 (hurt + dark contact), box 1 = 0x40000021 (blade)", d0 > 0.0 and cf0 == 0x40001009 and d1 > 0.0 and m._cf == 0x40000021 and m.hurt_boxes().size() == 1, "%x %x" % [cf0, m._cf])
	m.spr.play(m.ensure_frame_anim(99))
	await _frames(1)
	var one: Array = m.boxes()
	var pr2 := Rect2(one[0].position + one[0].size * 0.5 - Vector2(2, 2), Vector2(4, 4))
	m.contact_damage(pr2, 0.0, 0.0, 100.0)
	th.check("  1-box frame -> 0x40001029", one.size() == 1 and m._cf == 0x40001029, "%x" % m._cf)
	m.contact_on = false
	m.spr.play("a000")
	m.spr.frame = 2
	th.check("  ghost phase (+0x1d0 = 0): still hittable, no contact damage", m.hurt_boxes().size() == 1 and m.contact_damage(pr0, 0.0, 0.0, 100.0) == 0.0)
	m.contact_on = true
	m.active = true
	# ---- death timeline
	m.queue_free()
	await _frames(1)
	m = _make(tg)
	await _frames(3)
	m.position = Vector2(600, 400)
	m.hp = 1.0
	m.kill()
	var df := 0
	var dis_at := -1
	var scy_hidden := -1
	var finished_at := -1
	var th_rot := 0.0
	var mir_ok := false
	while not m.removed and df < 1100:
		await physics_frame
		df += 1
		if df == 20: th_rot = m.f_scythe.rotation
		if dis_at > 0 and df == dis_at + 3: mir_ok = m.fx.dis_mirror and m.fx.wisp_flip and m.fx.wisps.size() > 0
		if m.sub == 4 and dis_at < 0: dis_at = df
		if m.finished and finished_at < 0: finished_at = df
	th.check("death: ~13 s from the kill (2 s + landing, 1 s cross-fade, 5 s dissolve, 5 s scythe fade)", m.removed and df / 60.0 > 12.9 and df / 60.0 < 14.5, "%.2f s" % (df / 60.0))
	th.check("  thrown scythe facing right (f = 1): exe angle > 0 (counter-clockwise) -> Godot rotation < 0", th_rot < 0.0, str(th_rot))
	th.check("  facing right: dissolve image mirrored and wisp u swapped (flip mode 2)", mir_ok)
	th.check("  boss clear byte +0x1d3 set after the 5 s dissolve", finished_at > 0 and absf((finished_at - dis_at) / 60.0 - 5.0) < 0.2, "%.2f s" % ((finished_at - dis_at) / 60.0))
	# ---- PS3-death-1: the killer's FINISH voice, once, only for a player
	var vp := _voice_stub(true)
	var vm := _make(vp)
	await _frames(2)
	vm.kill()
	await _frames(8)
	th.check("PS3-death-1: one FINISH1 / FINISH2 voice (0x10 / 0x11) at the death", vp.cues.size() == 1 and vp.cues[0] in ["VX_SOM_FINISH1", "VX_SOM_FINISH2"], str(vp.cues))
	var np := _voice_stub(false)
	var nm := _make(np)
	await _frames(2)
	nm.kill()
	await _frames(8)
	th.check("PS3-death-1: no voice when the target is no player", np.cues.is_empty(), str(np.cues))
	# ---- RE pass 3
	var r3 := _make(tg)
	await _frames(2)
	r3.active = false
	r3.vel = Vector2(50, 0)
	r3.state = EnemyDeath.S_TURN
	r3.sub = 0
	r3.t = 0.0
	r3.saved_v = r3.vel
	r3._s_turn(0.016)
	r3._s_turn(0.016)
	th.check("S3 holds v (no ease over the turn)", r3.vel.is_equal_approx(Vector2(50, 0)))
	r3.position = Vector2(600, 900)
	r3.vel = Vector2(0, 50)
	r3.state = EnemyDeath.S_FLY
	r3._limit(0.016)
	th.check("clamp: bounded y <= B - 24 = 676, the axis velocity is lost", is_equal_approx(r3.position.y, 676.0) and r3.vel.y == 0.0, str(r3.position))
	r3.vel = Vector2(500, -500)
	r3._limit(0.0)
	th.check("  cap 160 per axis (240 in S8, none in S7)", r3.vel.is_equal_approx(Vector2(160, -160)))
	r3.state = EnemyDeath.S_OOGAMA
	r3.vel = Vector2(500, 0)
	r3._limit(0.0)
	th.check("  S8 cap 240", is_equal_approx(r3.vel.x, 240.0))
	r3.state = EnemyDeath.S_TATEGIRI
	r3.vel = Vector2(500, 0)
	r3._limit(0.0)
	th.check("  S7 no cap", is_equal_approx(r3.vel.x, 500.0))
	r3.state = EnemyDeath.S_FLY
	r3.position = Vector2(600, 400)
	r3.facing = 1
	r3.vel = Vector2.ZERO
	tg.position = Vector2(200, 480)
	r3.wander = Vector2.ZERO
	r3._pick_target()
	r3._steer(0.016)
	th.check("steering: aim left of him with f = right -> state 3 (turn) at once", r3.state == EnemyDeath.S_TURN and r3.wander.x < 0.0, "wander %s" % r3.wander)
	r3.state = EnemyDeath.S_FLY
	r3.facing = -1
	r3.fvec = Vector2.LEFT
	r3.vel = Vector2.ZERO
	r3.wander = Vector2.ZERO
	tg.position = Vector2(900, 480)
	r3._steer(0.016)
	th.check("  the wander x is negated when the target is left of him (far side)", r3.wander.x < 0.0 or r3.state == EnemyDeath.S_TURN)
	var ys_ok := true
	r3.facing = 1
	r3.position = Vector2(600, 400)
	shots.clear()
	for i in 60:
		r3._stream_scythe()
	for sc2 in shots:
		var dy: float = sc2.position.y - 400.0
		if dy > 0.0 or dy < -48.0: ys_ok = false
	th.check("S4 / S12 kind-2 spawn y = -rand(0, 48)", ys_ok and shots.size() == 60)
	for sc2 in shots: sc2.queue_free()
	r3.position = Vector2(600, 400)
	r3.store_pt = Vector2.ZERO
	r3.state = EnemyDeath.S_REPOS
	r3.sub = 0
	tg.position = Vector2(650, 480)
	r3._s_repos(0.016)
	th.check("S13: Q is one of M + (+-200, +-200) kept inside 200 < x < W - 200, 200 < y < H - 200", r3.sub == 2 and r3.store_pt.x > 200.0 and r3.store_pt.x < 1000.0 and r3.store_pt.y > 200.0 and r3.store_pt.y < 600.0, str(r3.store_pt))
	r3.state = EnemyDeath.S_WAKE
	r3.sub = 0
	r3.home_pt = Vector2(700, 300)
	r3._s_wake(0.016)
	th.check("S14: Q = home - (48, 48)", r3.store_pt.is_equal_approx(Vector2(652, 252)) and r3.sub == 1)
	r3.position = Vector2(652, 260)
	r3.vel = Vector2.ZERO
	r3.facing = 1
	r3.bounded = false
	for i in 140:
		r3._s_wake(0.016)
		if r3.state != EnemyDeath.S_WAKE: break
	th.check("  ends bounded = 1, contact on, phase 0 timer 0, state 1", r3.bounded and r3.contact_on and r3.state == EnemyDeath.S_FLY and r3.phase == 0 and r3.vel == Vector2.ZERO)
	r3.contact_on = true
	r3.state = EnemyDeath.S_GHOST
	r3.sub = 0
	r3._s_ghost(0.016)
	r3._s_ghost(0.25)
	th.check("S11: alpha timer starts at 0 (blinks in), contact off, caps at 0.5", r3.ghost_alpha_t > 0.2 and not r3.contact_on)
	r3._s_ghost(1.0)
	th.check("  alpha = timer capped at 0.5", is_equal_approx(r3.modulate.a, 0.5))
	var gp := DeathGhost.new()
	gp.centre = Vector2.ZERO
	th.check("ghost angle 0 is straight above, clockwise on screen", gp._pt(0.0, 48.0).is_equal_approx(Vector2(0, -48)) and gp._pt(PI / 2.0, 48.0).is_equal_approx(Vector2(48, 0)))
	gp.free()
	r3.queue_free()
	# ---- no class of his shots looks at the owner (updates 0x824f0360, 0x824ebd50, 0x824ad6b0): they outlive him and end by their own clocks
	var m2 := _make(tg)
	await _frames(2)
	shots.clear()
	m2._make_scythe(2, Vector2(300, 300), Vector2.RIGHT, false)
	m2._make_scythe(3, Vector2(300, 300), Vector2.RIGHT, false, 0.5, tg, 0.5)
	m2.store_pt = Vector2(600, 480)
	m2._ground_pair(0)
	m2._trio()
	var cre2 := DeathCrescent.make(Vector2(500, 500), true)
	root.add_child(cre2)
	m2.fx.add_wisp(Vector2(0, 0), 1.0, 0.1)
	await _frames(3)
	var n_alive := shots.filter(func(s): return is_instance_valid(s)).size()
	m2.queue_free()
	await _frames(20)
	var stay := shots.filter(func(s): return is_instance_valid(s)).size()
	th.check("owner removed: his shots fly on", n_alive >= 6 and stay == n_alive, "%d -> %d" % [n_alive, stay])
	var left := stay
	for i in 1500:
		await physics_frame
		left = shots.filter(func(s): return is_instance_valid(s)).size()
		if left == 0: break
	th.check("  and all free themselves by their own clocks, crescent and wisps too", left == 0 and not is_instance_valid(cre2), "%d -> %d %s" % [n_alive, left, shots.filter(func(s): return is_instance_valid(s)).map(func(s): return s.get_script().resource_path.get_file())])
	await _tile_checks()
	await _raw_checks_2026_12_27()
	th.finish()

# Raw code 2026-12-27: the toss 0x822c3198 has one caller, the picker's phase 3 (0x822bc360, states 0..2); the ghost trio 0x822be840 decays over 1.0 s; the sweep
# 0x822c01f8 starts an anim (4) only when the corner lies behind him.
func _raw_checks_2026_12_27() -> void:
	var tg := _stub(Vector2(650, 480))
	var m := _make(tg)
	await _frames(2)
	m.set_physics_process(false)
	var tosses := func(st: int, ph: int) -> int:
		for s in shots:
			if is_instance_valid(s): s.queue_free()
		shots.clear()
		m.state = st
		m.sub = 3 if st == EnemyDeath.S_TATEGIRI else 1
		m.phase = ph
		m.t = 0.0
		m.ptimer = 0.0
		m.toss_t = 5.0
		m.position = Vector2(600, 400)
		m._think(1.0 / 60.0)
		return shots.filter(func(s): return s is DeathScythe and s.kind == 3).size()
	th.check("homing toss: flying in phase 3 -> thrown", tosses.call(EnemyDeath.S_FLY, 3) == 1)
	th.check("  not during the vertical slash (state 7)", tosses.call(EnemyDeath.S_TATEGIRI, 3) == 0)
	m.bounded = false
	th.check("  not in the ghost phase (state 11)", tosses.call(EnemyDeath.S_GHOST, 2) == 0)
	m.bounded = true
	m.state = EnemyDeath.S_BOUREI
	m.sub = 1
	m.t = 0.0
	m.saved_v = Vector2(100, 0)
	for i in 30:
		m._s_bourei(1.0 / 60.0)
	th.check("S6: half the speed is left after 0.5 s (decay 1.0 s)", absf(m.vel.x - 50.0) < 2.0, str(m.vel))
	m.sub = 0
	m.position.y = m._B() - 121.0
	m.saved_v = Vector2(0, 30)
	m.vel = m.saved_v
	m._s_bourei(1.0 / 60.0)
	th.check("S6 sub 0: y + vy dt above B - 120 -> the saved vy is dropped", m.saved_v.y == 0.0, str(m.saved_v))
	m.state = EnemyDeath.S_SWEEP
	m.sub = 0
	m.position = Vector2(900, 400)
	m.facing = 1
	m._anim(1, true, true)
	m._s_sweep(1.0 / 60.0)
	th.check("S9 sub 0: corner in front -> the flight anim goes on", m.spr.animation == &"a001" and m.sub == 1, str(m.spr.animation))
	m.queue_free()

# BT-7 (5): the S8 sparks and the thrown scythe landing read the tile type (one-way floors count)
func _sparks() -> int:
	var n := 0
	for c in root.get_children():
		if c is RibbonSpark:
			n += 1
	return n

func _tile_map(cell_x: int, cell_y: int, t: int) -> StageHit:
	var h := StageHit.new()
	h.w = 200
	h.h = 100
	h.data.resize(h.w * h.h * 2)
	if t != 0:
		h.data[(cell_y * h.w + cell_x) * 2 + 1] = t
	return h

func _spark_run(m: EnemyDeath, t: int) -> int:
	m.hit = _tile_map(600 >> 4, 448 >> 4, t)
	m.position = Vector2(600, 400)
	m.facing = 1
	m.state = EnemyDeath.S_OOGAMA
	m.sub = 5
	m.store_pt = Vector2(900, 400)
	m.vel = Vector2(1, 0)
	var n0: int = _sparks()
	m._s_oogama(1.0 / 60.0)
	return _sparks() - n0

func _scythe_lands(m: EnemyDeath, t: int) -> bool:
	m.hit = _tile_map(600 >> 4, 487 >> 4, t)
	m.position = Vector2(600, 400)
	m.facing = 1
	m._late._start_thrown()
	m.th_off = Vector2(0, 40)
	m._late._thrown_update(EnemyDeath.THROWN_STEP)
	return m.th_landed

# State 10 read side by side 2026-12-27: 0x822c3ad0 moves the scythe two half steps per update, asks for the floor between them and always does the second one;
# at the landing its part goes to render layer 3 (vt+0xb0(3)), all others stay on 5; 0x822c0aa8 sets the wisp stop byte before it runs 0x822c4368;
# wisps depth 25001, dissolve (frame 7 part) 25003.
func _death_state_2026_12_27(m: EnemyDeath) -> void:
	# Init 0x822baee0: body part vt+0xac(0.05, 1, 2) = the palette roll of sprite +0x8e..+0x98 (0x823d42b0): bank 2 (the red lining) turns one entry every 0.05 s
	var bm: ShaderMaterial = m.spr.material
	var rolls := []
	m.state = EnemyDeath.S_FLY
	m.roll_t = 0.0
	m.roll_n = 0
	for i in 50:
		m._roll(1.0 / 60.0)
		rolls.append(int(bm.get_shader_parameter("roll_n")))
	th.check("cloak: palette bank 2 rolls one entry every 3 updates, 16 in a round", int(bm.get_shader_parameter("roll_bank")) == 2 and rolls[1] == 0 and rolls[2] == 1 and rolls[5] == 2 and rolls[47] == 0 and rolls[44] == 15, str(rolls))
	th.check("  the body alone", (m.parts[0].material as ShaderMaterial) != bm and (m.f_die.material as ShaderMaterial) != bm)
	for row in range(28, 34):
		var h := StageHit.new()
		h.w = 200
		h.h = 100
		h.data.resize(h.w * h.h * 2)
		for x in h.w: h.data[(row * h.w + x) * 2 + 1] = 3
		m.hit = h
		m.position = Vector2(600, 400)
		m.facing = 1
		m._late._start_thrown()
		var off := Vector2(-18, -24)
		var w := Vector2(-0.3, -1.0).normalized() * 2.0
		var c := 0.0
		var landed := false
		for i in 300:
			c += 1.0 / 59.94
			var st := w + Vector2(0.0, 0.5 * 9.80665 * c * c)
			off += st
			if st.y > 0.0 and off.y > 0.0 and int(400.0 + off.y + 48.0) >> 4 >= row: landed = true
			off += st
			m._late._thrown_update(EnemyDeath.THROWN_STEP + 0.000001)
			if landed: break
		th.check("thrown scythe, floor row %d: lands with the second half step done" % row, landed and m.th_landed and m.th_off.distance_to(off) < 0.05, "%s / %s" % [m.th_off, off])
	th.check("  the lying scythe is on layer 3, his other parts on 5", DrawOrder.effective_z(m.f_scythe) == DrawOrder.EFFECT_ORTHO and DrawOrder.effective_z(m.f_die) >= DrawOrder.FRONT, str(DrawOrder.effective_z(m.f_scythe)))
	m._late._start_thrown()
	th.check("  thrown again: in front of him", DrawOrder.effective_z(m.f_scythe) == DrawOrder.FRONT + 4, str(DrawOrder.effective_z(m.f_scythe)))
	m.state = EnemyDeath.S_DEATH
	m.sub = 4
	m.t = 1.999
	m.wisp_stop = false
	m.wisp_cd = -1.0
	m.fx.wisps.clear()
	m._late._s_death(1.0 / 60.0)
	th.check("no wisp in the update that passes 2 s", m.wisp_stop and m.fx.wisps.is_empty(), str(m.fx.wisps.size()))
	th.check("the wisps lie behind the dissolving body", DrawOrder.effective_z(m.fx.wisp_layer) < DrawOrder.effective_z(m.f_die2) and DrawOrder.effective_z(m.fx) >= DrawOrder.effective_z(m.f_die))

func _tile_checks() -> void:
	var tg := _stub(Vector2(650, 480))
	var m := _make(tg)
	await _frames(2)
	m.is_solid = func(_p: Vector2) -> bool: return false
	var first: int = root.get_child_count()
	th.check("S8 sparks: over a type 0x01 (one-way) cell -> sparks", _spark_run(m, 0x01) > 0)
	for index: int in range(first, root.get_child_count()):
		var spark: RibbonSpark = root.get_child(index) as RibbonSpark
		if spark != null:
			var before: Vector2 = spark.vel
			spark._physics_process(1.0 / 60.0)
			th.check("S8 spark draws in front with gravity", spark.z_index == DrawOrder.FRONT
				and spark.vel.is_equal_approx(before + Vector2(0, 5000.0 / 60.0)))
	th.check("S8 sparks: over an empty cell -> none", _spark_run(m, 0) == 0)
	th.check("thrown scythe lands in a one-way cell", _scythe_lands(m, 0x01))
	th.check("thrown scythe: empty cell -> still flying", not _scythe_lands(m, 0))
	_death_state_2026_12_27(m)
	m.queue_free()
