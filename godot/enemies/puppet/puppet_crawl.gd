class_name PuppetCrawl extends RefCounted
# Split out of EnemyPuppet (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyPuppet

func _init(p_g: EnemyPuppet) -> void:
	own = p_g

# ---- anchor point pick 0x822b5a28: list A = maidens with flag 0 (map), B = flag set (boss room); low HP and A non-empty -> A, else B
func _pick_maiden() -> void:
	own.low_hp = own.hp / own.max_hp <= 0.75
	var a: Array = []
	var b: Array = []
	for i in own.maiden_points.size():
		if i == own.maiden_cur or own._sealed(i):
			continue
		(b if own.maiden_points[i].flag else a).append(i)
	var pool: Array = a if (own.low_hp and not a.is_empty()) else b
	if pool.is_empty():
		return
	own.maiden_cur = pool[own.rng.randi() % pool.size()]
	var p: Vector2 = own.maiden_points[own.maiden_cur].pos
	# 0x822af728 end (listing 0x822afaa4..): +0xf700 = the anchor's point, +0xf598 = (x - sign(x - body x) x 80, y - 80) (DAT_821d64d0, _UNK_821f9230)
	own.maiden_pos = Vector2(p.x - signf(p.x - own.position.x) * 80.0, p.y - 80.0)
	own.has_target = true

# ---- state 5: crawl to the Iron Maiden (0x822b1540 + 0x822b2198; arrival = body + 60 x heading (_UNK_821f89a0 = 60), grab = joint 0 + 100 x heading, T 1.2 s reach / 2 s body: CONFIRMED)
func _nearest_limb(skip: int, to: Vector2) -> int:
	var best := -1
	var bd := 1.0e9
	for i in 4:
		if i == skip:
			continue
		var d: float = (own.limbs[i].pos[0] - to).length()
		if d < bd:
			bd = d
			best = i
	return best

func _crawl_step(dt: float) -> void:
	own.drop_t += dt
	if own.drop_t >= 1.5:   # 0x822b1e40: 1 doll (Normal) / 2 (Hard), life 4 s, at the head
		own.drop_t = 0.0
		for k in (2 if own.hard else 1):
			own._spawn_doll(4.0, own.position + Vector2(0, 2))
	match own.sub:
		0:   # heading, first reach (0x822b1c28)
			own.crawl_dir = (own.maiden_pos - own.position).normalized()
			own.rdy = false
			own.anchor = -1
			own.reach_i = -1
			own.reach_ph = 0
			_reach_start()
			own.sub = 1
		1:   # until the reach is done (0x822b1af4), then the hand it planted pulls the body
			if _reach_step(dt):
				if own.anchor >= 0:
					own.hold[own.anchor] = false
				own.anchor = own.reach_i   # +0xf5d8 = +0xf5dc, +0xf5dc = -1
				own.reach_i = -1
				own.plant = own.grab
				own.body_from = own.position
				own.body_to = own.position + own.crawl_dir * 60.0   # _UNK_821f89a0..ac
				own.sub = 2
				own.t = 0.0
		2:   # the body accelerates along the heading (speed += 120 / T^2 x dt, T = 2 s) while the anchor limb stays planted
			_reach_step(dt)
			own.t += dt
			var k := minf(own.t / 2.0, 1.0)
			own.position = own.body_from.lerp(own.body_to, k * k)
			own.limbs[own.anchor].want = own.plant
			if k >= 1.0:
				own.sub = 3
				own.t = 0.0
				own._hand4(own.anchor, false, 0.6 * own._hand4_len())   # listing 0x822b17ec: the anchor hand's anim 4 once from 0.6 x its length
				own.sw_amp[own.anchor] = clampf(own.hand_ang[own.anchor], 0.0, 0.7853982)   # 0x822b1540: amplitude = the hand record's value clamped to [0, pi / 4], phase pi / 5 when > 0
				own.sw_ph[own.anchor] = PI / 5.0 if own.hand_ang[own.anchor] > 0.0 else 0.0
				own.rdy = true   # +0xf3b8 = 1 at the end of sub 2: the chooser may start 6 / 7 from here
			elif own.reach_i < 0 and own.t >= 0.7 * 2.0:   # 0x822b1abc: from 0.7 T the next limb reaches while this one still pulls
				_reach_start()
		3:   # wait 0.2 s (DAT_82103d38), then re-aim at the target point (+0xf5b8 = normalise(+0xf598 - body), ready flag off), sub 1 again
			_reach_step(dt)
			own.t += dt
			own.limbs[own.anchor].want = own.plant
			if own.t >= 0.2:
				own.crawl_dir = (own.maiden_pos - own.position).normalized()
				own.rdy = false
				own.sub = 1
		4:   # a limb can reach the anchor point: the crawl idles here (ready) until the chooser starts a 6 / 7
			pass
	if own.sub != 4 and own.rdy and own.has_target and own.maiden_cur >= 0 and _limb_pick(own.maiden_points[own.maiden_cur].pos) >= 0:   # 0x822b1540 tail: free ready limb -> sub 4
		for i in 4:
			own.hold[i] = false
		own.anchor = -1
		own.reach_i = -1
		own.reach_ph = 0
		own.sub = 4

# The reach 0x822b2198, its own phase +0xf658 beside the body's sub: 0 none / done, 1 elbow flip, 2 reach, 3 hand. The grab point is body relative
# (+0xf5a8, moved with the body by _shift_targets).
func _reach_start() -> void:   # phase 0 with the start flag: nearest free limb, grab point 100 px along the heading, joint-1 limits by the side of the bend
	own.reach_i = _nearest_limb(own.anchor, own.maiden_pos)
	own.hold[own.reach_i] = true
	var l: Dictionary = own.limbs[own.reach_i]
	own.grab = l.pos[0] + own.crawl_dir * 100.0
	var gr: Vector2 = own.grab - own.position
	var cross := own.crawl_dir.x * gr.y - own.crawl_dir.y * gr.x
	if cross * l.ang[1] < 0.0:   # elbow flip first (phase 1): joint 0 -> -a0 (+-2pi when |a0| > pi/2), joint 1 -> -a1 over 0.6 s, no IK
		var a0: float = l.ang[0]
		var t0 := -a0
		if absf(a0) > PI * 0.5:
			t0 = (-a0 - TAU) if a0 < 0.0 else (TAU - a0)
		own.flip = [a0, t0, l.ang[1], -l.ang[1], 0.0]
		l.amin = own.FLIP_LIM[own.reach_i][0]   # table 0x829039e0
		l.amax = own.FLIP_LIM[own.reach_i][1]
		own.reach_ph = 1
		return
	l.amin = -PI if cross < 0.0 else 0.0
	l.amax = 0.0 if cross < 0.0 else PI
	_reach_go(l)

func _reach_go(l: Dictionary) -> void:   # the reach vector, its uniform acceleration and the hand record over T = 1.2 s (DAT_821c0710 / +0xf660)
	l.from = l.want
	l.to = own.grab
	l.et = 0.0
	l.edur = 1.2
	own.hand_rec = [own.hand_ang[own.reach_i], Vector2.DOWN.angle_to(own.grab - l.want), 0.0, 1.2]   # 0x825c0d50(reach vector, axis) over T
	own.reach_ph = 2

func _reach_step(dt: float) -> bool:   # true when the phase is back at 0
	if own.reach_ph == 0:
		return true
	var l: Dictionary = own.limbs[own.reach_i]
	match own.reach_ph:
		1:   # elbow flip, 0.6 s linear records (+0xf5e0 / +0xf5f4), angles wrapped by x - trunc(x / 2pi) x 2pi
			own.flip[4] = minf(own.flip[4] + dt, 0.6)
			var k: float = own.flip[4] / 0.6
			l.ang[0] = fmod(lerpf(own.flip[0], own.flip[1], k), TAU)
			l.ang[1] = clampf(fmod(lerpf(own.flip[2], own.flip[3], k), TAU), l.amin, l.amax)
			own._fk(own.reach_i)
			l.want = l.pos[2]
			if k >= 1.0:
				l.amin = -PI if l.ang[1] < 0.0 else 0.0
				l.amax = 0.0 if l.ang[1] < 0.0 else PI
				_reach_go(l)
		2:   # uniform acceleration over T = 1.2 s: distance = len x (t / T)^2 (accel = 2 len / T^2)
			l.et = minf(l.et + dt, l.edur)
			var k: float = l.et / l.edur
			l.want = l.from.lerp(l.to, k * k)
			own.hand_rec[2] = minf(own.hand_rec[2] + dt, own.hand_rec[3])
			own.hand_ang[own.reach_i] = lerpf(own.hand_rec[0], own.hand_rec[1], own.hand_rec[2] / own.hand_rec[3])   # +0xf41c = its record
			if l.et < l.edur and l.edur - l.et <= 0.8 * own._hand4_len():   # listing 0x822b25b4..ec: in the last 0.8 x len(anim 4) the hand's anim 4 is restarted every update
				own._hand4(own.reach_i, false)
				own.arms[own.reach_i][2].set_frame_and_progress(0, 0.0)   # force flag: held on its first frame (play() alone does not rewind)
			if l.et >= l.edur:
				own.reach_ph = 3
		3:   # listing 0x822b2250..a8: once the hand's anim 4 has run half its length it restarts at 0.6 x its length (once), then the reach is done
			if own._hand4_time(own.reach_i) / own._hand4_len() >= 0.5:
				own._hand4(own.reach_i, false, 0.6 * own._hand4_len())
				own.reach_ph = 0
				return true
	return false

# ---- limb pick 0x822b5d48(this, p = +0xf700, the anchor's own point): scans only when the body is within 15 px of the crawl target +0xf598 or the target is behind
# the heading (+0xf5b8 . (+0xf598 - body) <= 0); the limb whose joint 0 (world) is nearest to (p.x, p.y - 16) within [20, 110] and under the running minimum (120)
# (the 16 comes from the splat at listing 0x822b5e84: v63 = y, v62 = _UNK_821f89f0 = 16 in every lane)
func _limb_pick(p: Vector2) -> int:
	var d := own.maiden_pos - own.position
	if not (d.length() <= 15.0 or own.crawl_dir.dot(d) <= 0.0):
		return -1
	var tp := Vector2(p.x, p.y - 16.0)
	var best := -1
	var bd := 120.0
	for i in 4:
		var dd: float = (own.limbs[i].pos[0] - tp).length()
		if dd >= 20.0 and dd <= 110.0 and dd < bd:
			bd = dd
			best = i
	return best
