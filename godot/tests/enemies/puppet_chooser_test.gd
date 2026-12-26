# Headless test: godot --headless --path godot --script res://tests/enemies/puppet_chooser_test.gd   (docs/enemies/puppet.md "Re-read 2026-11-05")
# The attack chooser 0x822af728 and the limb machinery as read from the exe: the rolled state (+0xf670) is retried every frame (no re-roll gap),
# the doll counter +0xf67c is the number of summoned dolls still alive, the anchor push, the limb pick (target y - 16, 15 px / heading gate),
# ONE CCD sweep per rope per update, the hand sway after a crawl hop, the doll homing turn (0x824baaf0).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/boss_puppet"

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(2000, 300)
	root.add_child(p)
	var m := EnemyPuppet.new()
	m.position = Vector2(300, 300)
	root.add_child(m)
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), p)
	m._ensure_init()
	await _frames(2)
	# ready, armed, fight on, in the wait state (no entrance)
	m.awake_fight = true
	m.stage_start()   # vt+0x54: +0x117 (the entrance is skipped)
	m._enter(EnemyPuppet.S_WAIT)
	m.rdy = true
	m.armed = false
	# 1. anchor point push: (x - sign(x - body x) x 80, y - 80); the raw point stays the limb-pick input
	m.maiden_points = [{"pos": Vector2(700, 300), "flag": true}]
	m.maiden_cur = -1
	m._pick_maiden()
	th.check("anchor right of the body: push 80 px toward the body, 80 px up", m.maiden_pos.is_equal_approx(Vector2(620, 220)), str(m.maiden_pos))
	m.maiden_points = [{"pos": Vector2(100, 300), "flag": true}]
	m.maiden_cur = -1
	m._pick_maiden()
	th.check("anchor left of the body: (180, 220)", m.maiden_pos.is_equal_approx(Vector2(180, 220)), str(m.maiden_pos))
	# 2. the state 7 pick persists until a limb is in reach (joint 0 of limb 0 = (320, 268))
	m.maiden_points = [{"pos": Vector2(900, 300), "flag": true}]
	m.maiden_cur = 0
	m.has_target = true
	m.maiden_pos = m.position
	m.crawl_dir = Vector2.ZERO
	m.sw_count = 0
	m.pick = EnemyPuppet.S_SWITCH
	await _frames(30)
	th.check("no limb in reach: the pick stays 7, nothing starts, no re-roll", m.state == EnemyPuppet.S_WAIT and m.pick == EnemyPuppet.S_SWITCH, str(m.state, m.pick))
	m.maiden_points = [{"pos": Vector2(330, 316), "flag": true}]   # (330, 300) is 10 px right and 32 px below joint 0 of limb 0: 33 px
	await _frames(2)
	th.check("the pick starts the frame a limb is in reach (target y - 16)", m.state == EnemyPuppet.S_SWITCH and m.sw_limb >= 0 and m.pick == -1, str(m.state, m.sw_limb))
	# the heading gate: moving toward a far crawl target blocks the scan
	m._enter(EnemyPuppet.S_WAIT)
	m.rdy = true
	m.crawl_dir = Vector2.RIGHT
	m.maiden_pos = m.position + Vector2(200, 0)
	th.check("0x822b5d48: target ahead and > 15 px away -> -1", m._limb_pick(Vector2(330, 316)) == -1)
	m.maiden_pos = m.position + Vector2(10, 0)
	th.check("0x822b5d48: within 15 px -> scans", m._limb_pick(Vector2(330, 316)) >= 0)
	m.crawl_dir = Vector2.ZERO
	# 3. the live doll counter
	var ds: Array = []
	for i in 5:
		var d := PuppetDoll.make(DIR, Vector2(100 + i, 100), p, 1.0)
		root.add_child(d)
		ds.append(d)
	m._s6_dolls = ds.duplicate()
	m.dolls = 5
	await _frames(2)
	th.check("5 live dolls: the counter stays 5", m.dolls == 5, str(m.dolls))
	for i in 3:
		ds[i].explode()
	await _frames(3)
	th.check("3 exploded: the counter follows the live handles (2)", m.dolls == 2, str(m.dolls))
	ds[3].explode()
	ds[4].explode()
	await _frames(3)
	th.check("all gone: counter 0 (the 40 % summon roll is possible again)", m.dolls == 0, str(m.dolls))
	# 4. one CCD sweep per update: a far target is approached at <= pi x dt per joint, not reached at once
	var l: Dictionary = m.limbs[0]
	m._enter(EnemyPuppet.S_WAIT)
	var keep: Array = l.ang.duplicate()
	l.ang = [0.2, -1.0]   # a pose inside the joint-1 limits: its end point is reachable
	m._fk(0)
	l.want = l.pos[2]
	l.ang = keep
	m._fk(0)
	l.from = l.want
	l.to = l.want
	l.et = 1.0
	l.edur = 1.0
	l.wait = 100.0
	var before: float = (l.pos[2] - l.want).length()
	await _frames(1)
	var after: float = (l.pos[2] - l.want).length()
	th.check("one sweep per frame: the hand is still far from a far target", after > 10.0 and after < before, str(before, " -> ", after))
	await _frames(240)
	th.check("and gets there within a few seconds", (l.pos[2] - l.want).length() < 6.0, str((l.pos[2] - l.want).length()))
	# 5. hand sway: sin(5 phase) x amplitude, amplitude falls 0.1208 per second
	m.sw_limb = -1
	m.sw_amp = [0.5, 0.0, 0.0, 0.0]
	m.sw_ph = [PI / 5.0, 0.0, 0.0, 0.0]
	await _frames(6)
	var want_ang: float = sin(fposmod(m.sw_ph[0] * 5.0, TAU)) * (m.sw_amp[0] + 0.1208305 * DT)
	th.check("hand angle = sin(5 phase) x amplitude", absf(m.hand_ang[0] - want_ang) < 0.01, str(m.hand_ang[0], " ", want_ang))
	th.check("amplitude decays 0.1208 / s", absf(m.sw_amp[0] - (0.5 - 0.1208305 * (m.sw_ph[0] - PI / 5.0))) < 0.01 and m.sw_ph[0] > PI / 5.0, str(m.sw_amp[0], " ", m.sw_ph[0]))
	# 5b. hand anim 4: start time argument of 0x8225cec0, 0x822b6798 puts a hand back on anim 4 ONCE (no loop)
	var hl: float = m._hand4_len()
	m._hand4(1, false, 0.6 * hl)
	th.check("anim 4 restarted at 0.6 x its length", absf(m._hand4_time(1) - 0.6 * hl) < 0.05, str(m._hand4_time(1), " ", hl))
	m.arms[2][2].play("a006")
	m._hand_poll()
	th.check("0x822b6798: a hand on another anim gets anim 4 once", m.arms[2][2].animation == &"a004" and not m.hand_loop[2], str(m.arms[2][2].animation))
	# 6. doll homing: the turn is angle(dir, 0.2 dir + 0.8 to-target) x dt / T
	var dd := PuppetDoll.new()
	var nd := dd._turn(Vector2.RIGHT, Vector2.DOWN, 0.3, DT)
	var a := atan2(0.8, 0.2) * DT / 0.3
	th.check("doll turn blend", nd.is_equal_approx(Vector2.RIGHT.rotated(a)), str(nd, " ", Vector2.RIGHT.rotated(a)))
	# 7. every effect frees itself (emitters by duration, particles by anim / life), owner or not
	var fxp := Node2D.new()
	root.add_child(fxp)
	PuppetFx.puff(fxp, Vector2(10, 10))
	PuppetFx.doll_fire(fxp, Vector2(20, 10))
	PuppetFx.death_burst(fxp, Vector2(30, 10))
	PuppetFx.shard_smoke(fxp, Vector2(40, 10))
	var sp := PuppetFx.sparkles(fxp, Vector2(50, 10))
	await _frames(20)
	th.check("effects are alive after 20 frames", fxp.get_child_count() > 0, str(fxp.get_child_count()))
	await _frames(420)
	th.check("puff / doll fire / death fire + smoke / shard smoke / sparkles free themselves", fxp.get_child_count() == 0 and not is_instance_valid(sp), str(fxp.get_child_count()))
	m.queue_free()
	await _frames(2)
	# the owner removed with live dolls: they explode, and the fire is really added (the tree is busy inside _exit_tree)
	var stage := Node2D.new()
	root.add_child(stage)
	var boss := EnemyPuppet.new()
	stage.add_child(boss)
	boss.set_physics_process(false)
	var live := PuppetDoll.make(DIR, Vector2(100, 100), p, 1.0)
	stage.add_child(live)
	boss._dolls = [live]
	stage.remove_child(boss)
	await process_frame
	await process_frame
	th.check("removed boss: the doll is gone and burns", not is_instance_valid(live) and stage.get_child_count() > 0, str(stage.get_child_count()))
	boss.free()
	stage.queue_free()
	th.finish()
