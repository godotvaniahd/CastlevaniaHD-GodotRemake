# Headless test: godot --headless --path godot --script res://tests/enemies/dullahan_test.gd   (docs/enemies/dula00.md, roadmap M4/03)
extends SceneTree
var th := TestHarness.new(self)
var shots: Array = []
const FLOOR := 304.0   # a row boundary: the base collision lands on the StageHit floor (BT-6d)

func _world() -> StageHit:
	var h := StageHit.new()
	h.w = 200
	h.h = (int(FLOOR) >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in range(int(FLOOR) >> 4, h.h):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _make(target: Node2D, at: Vector2) -> EnemyDullahan:
	var m := EnemyDullahan.new()
	m.position = at
	m.facing = -1
	m.hit = _world()
	m.is_solid = m.hit.point
	m.on_se = func(_id: int, _p: Vector2) -> void: pass
	m.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")), target)
	return m

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(900, FLOOR)
	root.add_child(p)
	var m := _make(p, Vector2(400, FLOOR))
	for i in 5: await physics_frame
	th.check("idle, player far: not awake, head in the hand", m.state == EnemyDullahan.S_IDLE and not m.awake and m.hstate == EnemyDullahan.H_HAND)
	th.check("head drawn near the hand", m.head_pos.distance_to(m.position + m.jp.joint_pos(EnemyDullahan.HAND)) < 25.0, str(m.head_pos - m.position))
	th.check("before a touch: one hurt rect, head box", m.hurt_boxes().size() == 2 and m.contact_boxes().size() == 1)
	# V 2026-11-06: the armour takes 0 damage, only the head box damages
	var hp0 := m.hp
	var nb := m._body_rects().size()
	m.hit_part = m.hurt_boxes().find(m._bounds()) # Explicit broad guard region, independent of list order.
	var armour_dmg := m.receive_hit(50.0, 0)
	th.check("bounds guard hit: 0 damage, hp unchanged, no alive-hit wake hook", armour_dmg == 0.0 and m.hp == hp0 and not m.awake, "%s %s" % [armour_dmg, m.hp])
	m.awake = false
	m.hit_part = nb   # the head box follows the body boxes in hurt_boxes()
	var head_dmg := m.receive_hit(50.0, 0)
	th.check("head hit: damages him", head_dmg > 0.0 and m.hp < hp0, "%s %s" % [head_dmg, m.hp])
	m.hp = hp0
	m.awake = false
	# notice within 200 px -> throw the head
	p.position = Vector2(250, FLOOR)
	var thr := await _until(func(): return m.state == EnemyDullahan.S_THROW, 120)
	th.check("player within 200: 1 s pick wait, then the throw", thr and m.awake)
	var tossed := await _until(func(): return m.hstate == EnemyDullahan.H_FLY, 400)
	th.check("throw anim step 5: head launched, SE 0xa1", tossed and EnemyDullahan.SE_THROW in m.sounds)
	var y0 := m.head_pos.y
	var up := 0.0
	for i in 20:
		await physics_frame
		up = minf(up, m.head_pos.y - y0)
	th.check("head tossed up (250 px/s at (dir, -2), gravity 400)", up < -30.0, str(up))
	var roam := await _until(func(): return m.hstate == EnemyDullahan.H_ROAM, 120)
	th.check("head falls to 80 px/s, then roams", roam)
	var rel: Vector2 = m.hgoal - (m.position + m.jp.joint_pos(EnemyDullahan.ROAM_JOINT))   # 0x82308ab8: body + joint 1 point, not the player
	var side := 1.0 if m.facing < 0 else -1.0   # behind the facing: skeleton flag 0 (left) adds, flag 1 (right) subtracts
	th.check("roam point from the body's joint 1: 30..50 behind the facing, 30..50 above (slack 10 for the anim since the pick)", rel.x * side >= 20.0 and rel.x * side <= 60.0 and rel.y <= -20.0 and rel.y >= -60.0, str(rel))
	var top := 0.0
	for i in 120:
		await physics_frame
		top = maxf(top, m.hspeed)
	th.check("roam speed within 30..150", top <= 150.01 and top >= 30.0, str(top))
	# pick weights 0x82307620
	m.last_pick = 0
	m.repeats = 1
	var n := [0, 0, 0, 0, 0]
	for i in 4000:
		n[m._pick()] += 1
	th.check("repeat damping: lunge 40 -> 20, others 40 / 40", absf(n[0] / 4000.0 - 0.2) < 0.03 and absf(n[1] / 4000.0 - 0.4) < 0.04, str(n))
	m.repeats = 0
	n = [0, 0, 0, 0, 0]
	for i in 4000:
		n[m._pick()] += 1
	th.check("base weights 40 / 30 / 30", absf(n[0] / 4000.0 - 0.4) < 0.04 and absf(n[2] / 4000.0 - 0.3) < 0.04, str(n))
	# lunge
	await _until(func(): return m.state == EnemyDullahan.S_WAIT, 600)
	var x0 := m.position.x
	m._go(EnemyDullahan.S_LUNGE)
	var thrust := await _until(func(): return m.sword, 400)
	th.check("lunge: native sword quad on at the thrust step, SE 0xa6", thrust and m.sword_shapes().size() == 1 and EnemyDullahan.SE_THRUST in m.sounds)
	await _until(func(): return m.state == EnemyDullahan.S_WAIT, 400)
	# Net travel also includes the starting pose's root motion. The old guessed
	# >20 px cutoff varied with preceding AI states; native dash magnitudes have
	# fixed numerical coverage in dullahan_lunge_motion_test.gd.
	th.check("lunge completes with finite native placement and sword off", is_finite(m.position.x) and not m.sword, str(m.position.x - x0))
	# short lunge (state 7): dash 100 px/s slowed at 120 px/s^2 (0x821c3110), not 230
	m.position.x = 400
	m._go(EnemyDullahan.S_LUNGE_UP)
	await _until(func(): return m.state == EnemyDullahan.S_LUNGE_UP and m.sub == 2, 400)
	var d0: float = m.dash
	await physics_frame
	await physics_frame
	th.check("short lunge decel 120 px/s^2", absf((d0 - m.dash) / (2.0 / 60.0) - 120.0) < 15.0, str(d0 - m.dash))
	await _until(func(): return m.state == EnemyDullahan.S_WAIT, 400)
	# jump stab -> stuck -> ground blades
	m.position.x = 400
	shots.clear()
	var b0 := m.blades
	m._go(EnemyDullahan.S_JUMP)
	var air := await _until(func(): return m.state == EnemyDullahan.S_JUMP and m.sub == 2, 200)
	var takeoff_y := m.position.y
	var peak := takeoff_y
	for i in 60:
		await physics_frame
		peak = minf(peak, m.position.y)
		if m.sub >= 3: break
	th.check("jump: rises (0.43 s, ~75 px)", air and peak < takeoff_y - 50.0 and peak > takeoff_y - 95.0, str(takeoff_y - peak))
	var stuck := await _until(func(): return m.sub >= 3, 200)
	th.check("stab sticks in the floor: first blade made", stuck and m.blades == b0 + 1)
	await _until(func(): return shots.size() >= 4, 120)
	var bl: Array = shots.filter(func(s): return is_instance_valid(s) and s is EnemyGroundBlade)
	th.check("first blade gains 0x80 on load", bl.size() >= 1 and bl[0].flags == 0x40000081)
	th.check("child blades keep 0x80 without becoming breakable", bl.size() >= 3 and bl[1].flags == 0x40000081 and bl[2].flags == 0x40000081)
	th.check("blades run on 14 px apart along the floor", bl.size() >= 3 and absf(absf(bl[1].position.x - bl[0].position.x) - 14.0) < 0.5 and bl[1].position.y == FLOOR - 1.0, str(bl.size()))
	var blade_hit := false
	for i in 30:
		await physics_frame
		for b in bl:
			if is_instance_valid(b) and not b.hit_rects().is_empty(): blade_hit = true
	th.check("blades have hit rects", blade_hit)
	var pulled := await _until(func(): return m.state == EnemyDullahan.S_WAIT, 400)
	th.check("stuck 3 s, pull out, back to wait", pulled)
	# head attack -> ghost head
	shots.clear()
	var g0 := m.ghosts
	m._go(EnemyDullahan.S_HEAD_ATK)
	th.check("head attack: head recalled", m.hstate == EnemyDullahan.H_RECALL)
	var spit := await _until(func(): return m.ghosts == g0 + 1, 400)
	th.check("after 2.5 s + 0.5 s: ghost head spat", spit and shots.any(func(s): return is_instance_valid(s) and s is EnemyGhostChaser))
	var back := await _until(func(): return m.state == EnemyDullahan.S_WAIT, 400)
	th.check("head rests 1 s, body anim 15, wait", back and m.head_done)
	# turn: the player behind
	var f0 := m.facing
	p.position = Vector2(m.position.x - 200.0 * f0, FLOOR)
	var turned := await _until(func(): return m.state == EnemyDullahan.S_TURN, 900)
	var sprite_on := await _until(func(): return m.turn_spr.spr.visible and not m.jp.visible, 200)
	await _until(func(): return m.state == EnemyDullahan.S_WAIT, 400)
	th.check("player behind: turn (turn sprite), facing flips", turned and sprite_on and m.facing == -f0, str(m.facing))
	# death
	m.kill()
	th.check("death: head burns", m.hstate == EnemyDullahan.H_DIE or m.hstate == EnemyDullahan.H_BURN)
	var gone := await _until(func(): return m.hstate == EnemyDullahan.H_GONE, 400)
	th.check("head burns out (5 x 0.5 s + anim + 1 s fade)", gone)
	var broke := await _until(func(): return m.state == EnemyDullahan.S_DEATH and m.sub == 3, 900)
	th.check("body breaks into 20 pieces, SE 0xa7", broke and m._pieces.size() == 20 and EnemyDullahan.SE_BREAK in m.sounds, "%d %d %d %d" % [m.state, m.sub, m.hstate, m._pieces.size()])
	var removed := await _until(func(): return m.removed, 400)
	th.check("pieces fall and fade, removed", removed)
	th.finish()
