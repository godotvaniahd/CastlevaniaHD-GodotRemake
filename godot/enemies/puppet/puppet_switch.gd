class_name PuppetSwitch extends RefCounted
# Split out of EnemyPuppet (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

const SPARKLE_K := 0.8   # 0x821f8c10

var own: EnemyPuppet

func _init(p_g: EnemyPuppet) -> void:
	own = p_g

func _switch_step(dt: float) -> void:
	var s := -6.0 if own.sw_limb % 2 == 0 else 6.0
	var mp: Vector2 = own.maiden_points[own.maiden_cur].pos if own.maiden_cur >= 0 and own.maiden_cur < own.maiden_points.size() else Vector2.ZERO
	match own.sub:
		0:
			if own.sw_limb < 0:
				own.sub = 6
				return
			own.sw_t = 0.0
			own._reset_limits()
			own.doll_pt = mp - Vector2(s, 74.0)
			var l: Dictionary = own.limbs[own.sw_limb]
			own.hold[own.sw_limb] = true
			l.from = l.want
			l.to = own.doll_pt + Vector2.DOWN.rotated(deg_to_rad(own.rng.randf_range(-50.0, 50.0))) * 30.0   # CONFIRMED 2026-11-05: to = doll - body + rot(a) x (0, 1) x 30, a = rand(-50, +50 deg) (listing 0x822b3218 sub 0, constants 0x821f8b50 = 30, 0x828f62d8 = 0.8727)
			l.et = 0.0
			l.edur = 2.5   # DAT_821d4ac4
			own.weak_n = (5 if own.hard else 3) * maxi(own.session_players().size(), 1)   # 0x822b3218: so many hits per player
			own.weak_broken = false
			own.decision = -1
			own.reply = 0
			own._se("VX_PAPET_ATK3")
			for i in 4:   # listing 0x822b3510 / 0x822b33xx: every limb part plays anim 4 once (force), replay counters +0xf698 + i = 0
				own._hand4(i, false)
				own.sw_rep[i] = 0
			var h0: AnimatedSprite2D = own.arms[own.sw_limb][2]
			own.sparkle = PuppetFx.sparkles(own.get_parent(), own.position + h0.position + (Vector2(s, 74.0) * SPARKLE_K).rotated(h0.rotation))   # 0x822b7978, handle +0xf6e8
			own.sub = 1
		1:
			for i in 4:   # 0x822b3908: a free hand whose anim 4 has ended (+0x49 clear) replays it while its counter < 3 (DAT_821be748), then holds the last frame
				if i != own.sw_limb and not own.arms[i][2].is_playing() and own.sw_rep[i] < 3:
					own.sw_rep[i] += 1
					own._hand4(i, false)
			var l: Dictionary = own.limbs[own.sw_limb]
			l.et = minf(l.et + dt, l.edur)
			l.want = l.from.lerp(l.to, l.et / l.edur)
			if own.sparkle != null and is_instance_valid(own.sparkle):   # the emitter follows the hand: hand + rot(-hand angle) x (s, 74) x 0.8
				var h: AnimatedSprite2D = own.arms[own.sw_limb][2]
				own.sparkle.move_to(own.position + h.position + (Vector2(s, 74.0) * SPARKLE_K).rotated(h.rotation))
			if l.et >= l.edur:
				own._se("VX_PAPET_ATK4")
				own.sparkle = null   # +0xf6e8 = -1: the emitter runs out on its own
				var h: AnimatedSprite2D = own.arms[own.sw_limb][2]
				own.sf.set_animation_loop("a006", false)
				h.play("a006")
				l.from = l.want
				l.to = own.doll_pt
				l.et = 0.0
				l.edur = 3.0   # DAT_821be748
				own.decision = -1
				own.t = 0.0
				own.sub = 2
		2:
			var hs: AnimatedSprite2D = own.arms[own.sw_limb][2]
			if not hs.is_playing() and hs.animation == &"a006":   # 0x822b3994: anim 6 ended -> anim 7 (loop)
				hs.play("a007")
			var l: Dictionary = own.limbs[own.sw_limb]
			l.et = minf(l.et + dt, l.edur)
			l.want = l.from.lerp(l.to, l.et / l.edur)
			var sealed: bool = own.maiden_cur < 0 or own._sealed(own.maiden_cur)
			if own.weak_broken or sealed:
				own.decision = 1
			elif l.et >= l.edur:
				own.t += dt
				if own.t >= 0.5:
					own.decision = 0
			if own.decision == 0:
				own.sw_t = 0.0
				own.reply = 0
				if own.maiden_request.is_valid():
					own.maiden_request.call(own, own.maiden_cur, own.target)
				elif own.maiden_points[own.maiden_cur].has("node") and is_instance_valid(own.maiden_points[own.maiden_cur].node):   # event 0x211 to the maiden
					own.maiden_points[own.maiden_cur].node.boss = own
					own.maiden_points[own.maiden_cur].node.boss_request_net(own.target)   # online: every console's maiden takes it (M5/34)
				own.sub = 3
			elif own.decision == 1:
				own._puff(mp)
				own._hand_idle()
				own._forget_maiden()
				own.sub = 5
		3:
			own.sw_t += dt
			if own.reply == 1:   # 0x212: the maiden caught the player
				own._se("VX_PAPET_LAUGH")
				own._hand_idle()
				own.doll_spr.visible = true
				own.doll_spr.scale.x = -1.0 if own.sw_limb % 2 == 0 else 1.0   # +0xf6ac = 2 (mirror) for an even limb
				own.fall_pt = own._tp() if own.target != null else mp   # no player: the maiden point
				own.doll_spr.position = own.fall_pt - own.position
				own.doll_v = 0.0
				own.sw_limb = -1
				for i in 4:
					own.hold[i] = false
				own.sub = 4
			elif own.reply == 2 or own.sw_t >= 1.5:   # 0x213 or no answer
				own._puff(mp)
				own._hand_idle()
				own._forget_maiden()
				own.sub = 5
		4:
			own.doll_v += 400.0 * dt   # DAT_821eb7e0
			own.fall_pt.y += own.doll_v * dt
			own.doll_spr.position = own.fall_pt - own.position
			if own._solid(own.fall_pt):
				own._puff(own.fall_pt)
				own.doll_spr.visible = false
				own._forget_maiden()
				own.sub = 5
		5:
			own.sub = 6
		6:
			for i in 4:
				own.hold[i] = false
			own.sw_limb = -1
			own.armed = true
			own.atk_t = 0.0
			own.rdy = true
			own._enter(own.S_WAIT)
			own.rdy = true

