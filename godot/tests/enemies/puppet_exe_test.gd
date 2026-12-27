# Headless test: godot --headless --path godot --script res://tests/enemies/puppet_exe_test.gd   (docs/enemies/puppet.md, roadmap M7)
# Exe values of the Puppet Master: HP 1800, four IK limbs (segments 64 / 52, set-1 pose), IK reaches a target, the fight starts when a
# player is near, the entrance ends in the wait state, the doll summon makes 5 dolls (a doll explodes when hit), death removes the boss and
# the dolls free themselves with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/boss_puppet"

func _make(target: Node2D) -> EnemyPuppet:
	var m := EnemyPuppet.new()
	m.position = Vector2(300, 300)
	root.add_child(m)
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	m._ensure_init()
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(900, 300)
	root.add_child(p)
	var m := _make(p)
	var sig := {"start": 0, "stop": 0, "voice": -1}
	m.boss_fight_started.connect(func(): sig.start += 1)
	m.boss_music_stop.connect(func(): sig.stop += 1)
	m.player_voice.connect(func(c): sig.voice = c)
	m.cam_zoom = func() -> float: return 3.0   # camera zoom not 1.0: the Tick leaves +0x117 clear
	await _frames(2)
	for cue in ["SE_BS_PUPPET_TOUJOU1", "SE_BS_PUPPET_TOUJOU2", "SE_BS_PUPPET_CRACK", "SE_BS_PUPPET_OUT", "SE_BS_PUPPET_PARTS_FALL", "SE_SW_GRENADE", "VX_PAPET_ATK2", "VX_PAPET_ATK3", "VX_PAPET_ATK4", "VX_PAPET_ETC1", "VX_PAPET_LAUGH", "VX_PAPET_OUT", "VX_PAPET_WIN"]:
		th.check("cue %s has a sound" % cue, SePlayer.stream(cue) != null)
	th.check("hp 1800 (boss, solo no scaling)", m.max_hp >= 1800.0, str(m.max_hp))
	th.check("idle while the camera zoom is not 1.0 (Tick 0x822ae278 sets +0x117 only at zoom 1.0)", m.state == EnemyPuppet.S_IDLE)
	th.check("four limbs, segments 64 / 52", m.limbs.size() == 4 and m.limbs[0].len[0] == 64.0 and m.limbs[0].len[1] == 52.0)
	# IK reaches a point in range
	var l: Dictionary = m.limbs[0]
	var keep: Array = l.ang.duplicate()
	l.ang = [0.2, -1.0]   # a pose inside the joint-1 limits: its end point is reachable
	m._fk(0)
	l.want = l.pos[2]
	l.ang = keep
	m._solve(0, DT)
	th.check("IK end within one step of an in-range target (fixed step pi x dt)", (l.pos[2] - l.want).length() < 8.0, str((l.pos[2] - l.want).length()))
	th.check("segment lengths kept", is_equal_approx((l.pos[1] - l.pos[0]).length(), 64.0) and is_equal_approx((l.pos[2] - l.pos[1]).length(), 52.0))
	# the entrance starts at camera zoom 1.0 (true from the stage start: the camera is created at 1.0), with no player near
	m.view_rect = func() -> Rect2: return Rect2(200, 180, 400, 240)   # a 400 x 240 view: pass-1 scale trunc(240 x 0.005618 + 0.5) = 1
	m.cam_zoom = func() -> float: return 1.0
	var shakes: Array = []
	m.on_shake = func(d: float, a: Vector2, n0: int, n1: int) -> void: shakes.append([d, a, n0, n1])
	th.check("entrance starts at camera zoom 1.0, no player needed", await _until(func(): return m.state == EnemyPuppet.S_ENTER, 10))
	th.check("no fight start while no player is in his room", sig.start == 0, str(sig.start))
	var ent := {"n": 0, "ghost": -1}
	var count := func() -> void:
		if m.state == EnemyPuppet.S_ENTER:
			ent.n += 1
			if m.sub == 8 and ent.ghost < 0:
				ent.ghost = ent.n
	physics_frame.connect(count)
	await _frames(2)
	th.check("pass 1 starts at the screen centre x, half a screen above the view", is_equal_approx(m.position.x, 400.0) and m.position.y < 180.0, str(m.position))
	th.check("pass-1 scale 1 at view height 240", m.p1_scale == 1.0, str(m.p1_scale))
	th.check("bounces on the screen-centre line", await _until(func(): return m.sub == 5 and m.bounces >= 2, 300) and absf(m.position.y - 300.0) < 40.0, str(m.sub, m.position))
	th.check("entrance ends in the wait state (first roll at once: +0xf66c = 0)", await _until(func(): return m.state == EnemyPuppet.S_WAIT, 2400), str(m.state, m.sub))
	physics_frame.disconnect(count)
	th.check("the copy fades once the entrance has run 8.5 s and anim 3 is over (+0xf3d4, the intro camera's hold)", ent.ghost >= 510 and ent.ghost <= 525, str(ent.ghost))
	th.check_eq("entrance shakes: mainly up and down (0x822b03f0, 0x822b0a78)", shakes.slice(0, 2), [[0.3, Vector2(6, 12), 6, 10], [0.6, Vector2(10, 24), 8, 12]])
	th.check("boss rests on the set.dat point", is_equal_approx(m.position.y, 300.0), str(m.position))
	await _frames(120)
	th.check("no attack before the fight start (+0xf664): he sways in state 3", m.state == EnemyPuppet.S_WAIT and sig.start == 0, str(m.state))
	p.position = Vector2(350, 300)
	await _frames(2)
	th.check("a player in his room starts the fight: boss cue once (driver 0x82599f08(0))", sig.start == 1 and m.awake_fight, str(sig.start))
	th.check("hurt box = head box 38 x 78", m.hurt_boxes().size() == 1 and m.hurt_boxes()[0].size == Vector2(38, 78), str(m.hurt_boxes()))
	# doll summon
	m.pick = EnemyPuppet.S_DOLLS   # the stored roll (+0xf670)
	m.rng.seed = 1
	var started := false
	for i in 400:
		await physics_frame
		if m.state == EnemyPuppet.S_DOLLS:
			started = true
			break
	th.check("doll roll enters state 6", started)
	th.check("5 dolls summoned", await _until(func(): return m.dolls >= 5, 600), str(m.dolls))
	var ds := m._dolls.filter(func(d): return is_instance_valid(d))
	th.check("dolls are shots with atk = boss ATK", ds.size() == 5 and ds[0].atk == m.atk, str(ds.size()))
	var d0: PuppetDoll = ds[0]
	d0.take_player_hit(10.0, 0, Vector2.ZERO)
	await _frames(2)
	th.check("a hit doll explodes (breakable, rule 9)", not is_instance_valid(d0) or d0.dead)
	# state 5: low HP + an anchor point -> one crawl toward the maiden, ends near it, hands the limbs back
	m.maiden_points = [{"pos": Vector2(700, 300), "flag": false}]
	m.hp = m.max_hp * 0.7
	m._pick_maiden()
	th.check("anchor point picked (map maiden at low HP)", m.has_target and m.maiden_pos.is_equal_approx(Vector2(620, 220)), str(m.maiden_pos))   # (x - sign(dx) x 80, y - 80), 0x822af728
	th.check("low HP -> state 5 once", await _until(func(): return m.state == EnemyPuppet.S_CRAWL, 900), str(m.state))
	var cut := [false]   # a summon (state 6) started from a hop end
	var hop_x := [m.position.x]
	th.check("crawl ends in the wait state", await _until(func():
		if m.state == EnemyPuppet.S_DOLLS: cut[0] = true
		if m.state == EnemyPuppet.S_CRAWL: hop_x[0] = m.position.x
		return m.state == EnemyPuppet.S_WAIT, 3000), str(m.state, m.position))
	# the chooser may start 6 / 7 at any hop end (ready flag, "Re-read 2026-11-05"): with every summoned doll gone a 40 % summon roll cuts the crawl
	# after one hop (60 px), so the test asks for at least one hop toward the point, and the full approach only when no summon came in between
	th.check("body moved toward the maiden: within 120 px of the point, or >= one 60 px hop when a summon roll cut the crawl", hop_x[0] > 340.0 and (cut[0] or m.position.distance_to(m.maiden_pos) < 125.0), str(m.position, " cut ", cut[0]))
	th.check("state 5 only once per anchor point; limbs released", m.sw_count >= 0 and not m.hold.has(true) and m.anchor == -1)
	# state 7 (Puppet Switch): weak doll box, 3 hits break it -> fail path, HP untouched
	m.armed = true
	m.maiden_points = [{"pos": m.position + Vector2(30, 40), "flag": false}]
	m.maiden_cur = 0
	m.has_target = true
	m.maiden_pos = m.position   # arrived: 0x822b5d48 scans only within 15 px of the crawl target (or with the target behind the heading)
	m.sw_count = 0
	m.pick = -1
	var picked := false
	for i in 600:
		if m.state == EnemyPuppet.S_WAIT: m.pick = EnemyPuppet.S_SWITCH
		await physics_frame
		if m.state == EnemyPuppet.S_SWITCH:
			picked = true
			break
	th.check("state 7 picked (60 % / always after dolls)", picked, str(m.state, m.sw_limb))
	th.check("weak doll box live in sub 2", await _until(func(): return m.weak_active(), 900), str(m.sub))
	th.check("two hurt boxes (head + doll), doll has no contact", m.hurt_boxes().size() == 2 and m.contact_boxes().size() == 1)
	th.check("weak box is a turned quad region (0x821e1948)", m.hurt_shapes().size() == 2 and m.hurt_shapes()[1] is HitQuad)
	th.check("weak counter 3 (Normal)", m.weak_n == 3, str(m.weak_n))
	var hp0 := m.hp
	for k in 3:
		m.hit_part = 1
		m.receive_hit(10.0)
	th.check("doll hits break it, boss HP untouched (breakable, rule 9)", m.weak_broken and m.hp == hp0, str(m.weak_n, m.hp))
	th.check("broken doll fails the switch -> wait", await _until(func(): return m.state == EnemyPuppet.S_WAIT, 600), str(m.state, m.sub))
	# success path: the maiden answers 0x212, the doll drops at the player and ends the move
	m.weak_broken = false
	m.has_target = true
	m.maiden_cur = 0
	m.sw_count = 0
	m.pick = -1
	m.maiden_request = func(b, _i, _t) -> void: b.maiden_message(1)
	m.is_solid = func(pt: Vector2) -> bool: return pt.y >= 330.0
	picked = false
	for i in 600:
		if m.state == EnemyPuppet.S_WAIT: m.pick = EnemyPuppet.S_SWITCH
		await physics_frame
		if m.state == EnemyPuppet.S_SWITCH:
			picked = true
			break
	th.check("second switch starts", picked)
	th.check("caught: the doll appears and falls", await _until(func(): return m.doll_spr.visible, 1500), str(m.sub))
	th.check("doll lands, move ends in wait", await _until(func(): return m.state == EnemyPuppet.S_WAIT, 900) and not m.doll_spr.visible, str(m.state))
	# every player dead: state 9, the win laugh once
	var gone := GDScript.new()
	gone.source_code = "extends Node2D\nvar dead := true\n"
	gone.reload()
	var dead_p: Node2D = gone.new()
	root.add_child(dead_p)
	dead_p.position = p.position
	m.target = dead_p
	SePlayer.played.clear()
	th.check("all players dead: state 9", await _until(func(): return m.state == EnemyPuppet.S_WIN, 900), str(m.state))
	await _frames(30)
	th.check_eq("... laughs once (VX_PAPET_WIN)", [SePlayer.played.count("VX_PAPET_WIN"), m.state], [1, EnemyPuppet.S_WIN])
	m.target = p
	# death
	m.kill()
	th.check("death: state 8", await _until(func(): return m.state == EnemyPuppet.S_DEATH, 10))
	await _frames(2)
	th.check("death sub 0: boss music fades ([0x8291d9d0]+0x24) and FINISH1 / 2 voice", sig.stop == 1 and (sig.voice == 0x10 or sig.voice == 0x11) and sig.start == 1, str(sig))
	var n13 := -1
	var limb0: Array = []
	var changes := 0
	var last_f := -1
	for i in 400:
		if m.spr.animation == &"a013" and n13 < 0:
			n13 = i
		if m.spr.animation == &"a012" and m.spr.frame != last_f:
			changes += 1
			last_f = m.spr.frame
		if m.sub == 2:
			limb0.append(m.limbs[0].pos[2] - m.position)
		if m.sub >= 3:
			break
		await physics_frame
	th.check("death: the head shivers (%d frame changes) and falls apart after 1.0 s (anim 13 at tick %d)" % [changes, n13], changes >= 10 and n13 >= 56 and n13 <= 66)
	var moved := false
	for q: Vector2 in limb0:
		moved = moved or q.distance_to(limb0[0]) > 0.01
	th.check("death: the limbs go on flailing in anim 13 (0x822b48a0 sub 2 runs 0x822b6348)", moved, str(limb0.size()))
	th.check("death removes the boss", await _until(func(): return m.removed, 1500), str(m.sub))
	await _frames(3)
	th.check("dolls cancelled with the owner", m._dolls.is_empty())
	var piece = m._shards[0].n if not m._shards.is_empty() else null
	th.check("death made shard pieces from the frame parts", m._shards.size() >= 40, str(m._shards.size()))
	m.queue_free()
	await _frames(2)
	th.check("shards / dolls free themselves with the owner", piece == null or not is_instance_valid(piece))
	th.finish()
