class_name DraculaForm3States extends RefCounted
# Split out of DraculaForm3 (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: DraculaForm3

func _init(p_g: DraculaForm3) -> void:
	own = p_g

# ---- S0 start
func _s_start(dt: float) -> void:
	own.fade = minf(own.fade + dt, 1.26)   # 0x82285820: k1 0 -> 0.25 (the wings grow from P), then k1 -> 1 and k2 0 -> 1 (1 s) -> S1
	own.mesh.k1 = minf(own.fade, 0.25) if own.fade < 0.25 else minf(own.fade, 1.0)
	own.mesh.k2 = clampf(own.fade - 0.25, 0.0, 1.0) if own.fade >= 0.25 else 0.0
	if own.fade > 1.25:
		own.mesh.k1 = 1.0
		own.mesh.k2 = 1.0
		own._to(own.S_IDLE)
		own.phase = 0

# ---- S2 claw thrusts
func _s_claws(dt: float) -> void:
	match own.sub:
		0:
			own.sway_on = false
			own.vel = Vector2.ZERO
			own._claw_anim(0, 8, 2.0)
			own._claw_aim(0, own._tpt(), own.REACH)
			own.claw_front[0] = true
			own._cue("SE_EN_SOCCERBOY_KICK")
			own.t = 0.0
			own.sub = 1
		1:
			own.t += dt
			if own.t > 0.25:
				own._claw_anim(0, 9, 1.5)
				own._claw_anim(1, 8, 2.0)
				own._claw_aim(1, own._tpt(), own.REACH)
				own.claw_front[1] = true
				own._cue("SE_EN_SOCCERBOY_KICK")
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 0.25:
				own._claw_anim(1, 9, 1.5)
				own._claw_anim(2, 8, 2.0)
				own._claw_aim(2, own._tpt(), own.REACH)
				own.claw_front[2] = true
				own._cue("SE_EN_SOCCERBOY_KICK")
				own.t = 0.0
				own.sub = 3
		3:
			own.t += dt
			if own.t > 1.0 and own._claw_arrived(0) and own._claw_arrived(1) and own._claw_arrived(2):
				for k in 3:
					own._claw_return(k, own.RETURN_SPEED)
				own._claw_anim(2, 9, 1.5)
				own.sub = 4
		4:
			if own._claws_home():
				for k in 3:
					own.claw_front[k] = false   # the tip depths go back only here, all claws home (0x82285e34)
				own.sway_on = true
				own._to(own.S_IDLE)
				own.phase = 0

# ---- S3 claw web
func _s_web(dt: float) -> void:
	match own.sub:
		0:
			own.sway_on = false
			own.vel = Vector2.ZERO
			# 0x82285ed8 (pass 4, CONFIRMED): rand(0, 1000) < 500 -> b = (0, 60), claws at P + b, P + R(-120 deg) b, P + R(+120 deg) b (a triangle pointing down); else b = (0, -45),
			# claw 0 at P + b, claw 1 at P + R(+120 deg) b, claw 2 at P + R(-120 deg) b (pointing up); R = 0x8222ada8 (x' = x c - y s, y' = x s + y c; the side claws' order INFERRED)
			own.s3_base_up = own.rng.randi() % 1000 >= 500
			var base := Vector2(0, -45) if own.s3_base_up else Vector2(0, 60)
			var sgn := 1.0 if own.s3_base_up else -1.0
			var pts := [base, base.rotated(sgn * TAU / 3.0), base.rotated(-sgn * TAU / 3.0)]
			for k in 3:
				own._claw_aim(k, own.position + (pts[k] as Vector2), own.REACH)
				own._claw_anim(k, 8, 2.0)
			own._cue("SE_EN_SOCCERBOY_KICK")
			own.sub = 1
		1:
			if own._claw_arrived(0) and own._claw_arrived(1) and own._claw_arrived(2):   # 0x8228e488 tested for all three claws
				for k in 3:
					own.tip_marker[k] = own.claw_tip[k] + Vector2(0, 8)
				own.markers_on = true   # tip markers at each tip + (0, 8)
				own.latch = "web"
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 5.0:
				if own.web != null and is_instance_valid(own.web):
					own.web.end()
				own.web = null
				own.markers_on = false
				for k in 3:
					own._claw_anim(k, 9, 1.5)
					own._claw_return(k, 60.0)
				own.sub = 3
		3:
			if own._claws_home():
				for k in 3:
					own._claw_anim(k, 7)
				own.sway_on = true
				own._to(own.S_IDLE)
				own.phase = 0

# ---- S4 / S5 strafe

## 0x8228d530(DRA3, side): a smear copy of the shoulder part's and the hand part's current frame (S4: parts 8 + 13 = left, S5: parts 9 + 14 = right)
func _gust(right: bool) -> void:
	if DraculaForm3._gust_mat == null:
		DraculaForm3._gust_mat = OpdLoader.make_material(DraculaFx.DIR3, OpdLoader.BLEND_ADD)
	for pr in ([own.wing_l, own.hand_l] if right else [own.wing_r, own.hand_r]):
		DraculaGust.spawn(own, pr, DraculaForm3._gust_mat, own)

func _s_strafe(dt: float) -> void:
	var right := own.state == own.S_STRAFE_R
	var wing: DeathPart = own.wing_l if right else own.wing_r
	own.gust_t += dt   # a gust every 0.05 s from the state start to its end (S4 / S5 listings)
	while own.gust_t >= 0.05:
		own.gust_t -= 0.05
		_gust(right)
	match own.sub:
		0:
			own.t += dt
			if own.t > 1.0:
				own.vel = Vector2(240.0 if right else -240.0, 0.0)
				wing.play_anim(5, false, true)
				own._cue("SE_BS_MENAS_CHOP")
				own.sub = 1
		1:
			own.t += dt
			own.vel.x = move_toward(own.vel.x, 0.0, 240.0 * dt)
			if own.t > 1.8:
				own.vel = Vector2.ZERO
				wing.play_anim(6, false, true)
				own.sub = 2
		2:
			if not wing.busy:
				own._to(own.S_IDLE)
				own.phase = 0

# ---- gliding states (7 / 8 / 10)
func _glide_start() -> void:
	own.vel = Vector2(own.ARENA_X - own.position.x, 0.0)

func _glide_done() -> bool:
	if absf(own.position.x - own.ARENA_X) < 8.0:
		own.vel = Vector2.ZERO
		return true
	return false

# ---- S6 charm
func _s_charm(dt: float) -> void:
	match own.sub:
		0:
			own.vel = Vector2.ZERO
			own._circle(1.0, Color8(255, 0, 255), 0)   # kind 0, colour 0xff00ffff = RGBA magenta
			own.t = 0.0
			own.sub = 1
		1:
			own.t += dt
			if own.t > 1.0:
				own.wing_l.play_anim(5, false, true)
				own.wing_r.play_anim(5, false, true)
				own.sub = 2
		2:
			if own._wings_done():
				own.hand_l.play_anim(4, false, true)
				own.hand_r.play_anim(4, false, true)
				own.latch = "charm"
				own.t = 0.0
				own.sub = 3
		3:
			own.t += dt
			if own.t > 1.0 and own.charm_shot != null and is_instance_valid(own.charm_shot):
				own.charm_shot.release()   # +0x164 = 2: the 16 hearts fly outward
			if own.t > 3.0:   # 1.0 s to the release, then +0xf67c from 0 over 2.0 s
				own._close()
				own.sub = 4
		4:
			if own._closed():
				own._to(own.S_IDLE)
				own.phase = 0

func _on_grab(p: Node2D) -> void:   # 0x82281f40: the female character is held for 12.5 + 2.5 s: possession flag +0x93c = 1 (the pad is replaced by zeros), sparkle emitter 0x8228d7e8
	own.charm_t = 15.0
	own.charm_target = p
	p.set("possessed_by", own)
	p.set("forced_dir", 0)
	if own.charm_sparkles != null and is_instance_valid(own.charm_sparkles):
		own.charm_sparkles.queue_free()
	own.charm_sparkles = DraculaCharm.Sparkles.new()
	own.charm_sparkles.player = p
	own.charm_sparkles.time = 15.0
	own._spawn(own.charm_sparkles)

func _release_charm() -> void:   # 0x822824e8: +0x93c / +0x940 / +0x944 / +0xa90 = 0, emitter freed (timeout, DRA3 death, target gone)
	if own.charm_target != null and is_instance_valid(own.charm_target) and own.charm_target.get("possessed_by") == own:
		own.charm_target.set("possessed_by", null)
		own.charm_target.set("forced_dir", 0)
	if own.charm_sparkles != null and is_instance_valid(own.charm_sparkles):
		own.charm_sparkles.queue_free()
	own.charm_sparkles = null

func _tick_charm(dt: float) -> void:   # 0x822821d0: released after 15 s or when she dies
	if own.charm_t > 0.0:
		own.charm_t -= dt
		if own.charm_target == null or not is_instance_valid(own.charm_target) or bool(own.charm_target.get("dead")):
			own.charm_t = 0.0
		if own.charm_t <= 0.0:
			_release_charm()
			own.charm_target = null

# ---- S7 Demonic Megiddo
func _s_megiddo(dt: float) -> void:
	match own.sub:
		0:
			_glide_start()
			own.sub = 1
		1:
			if _glide_done():
				own._circle(1.0, Color.WHITE, 4)
				if own.hard:
					own.latch = "six"   # +0xf737: six short pillars
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 1.0:
				own._open()
				own.tm = 1.35
				own.sub = 3
		3:
			own.tm -= dt
			if own.tm <= 0.0:
				own.latch = "megiddo"
				own._cue("VX_DRA_WAZA1")
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t > 5.0:
				own._close()
				own.sub = 5
		5:
			if own._closed():
				own._to(own.S_IDLE)
				own.phase = 0

# ---- S8
func _s_s8(dt: float) -> void:
	match own.sub:
		0:
			_glide_start()
			own.sub = 1
		1:
			if _glide_done():
				own._circle(1.0, Color.WHITE, 0)   # S8 ray fan
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 1.0:
				own._open()
				own._cue("VX_DRA_TAME")
				own._s8_target = own._tpt()
				own.tm = 3.28
				own.sub = 3
		3:
			own.tm -= dt
			if own.tm <= 0.0:
				own.latch = "s8"
				own._cue("VX_DRA_ATK1")
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t > 5.0:
				own._close()
				own.sub = 5
		5:
			if own._closed():
				own._to(own.S_IDLE)
				own.phase = 0

# ---- S9 fireballs (Hard: pillar row)
func _s_fire(dt: float) -> void:
	match own.sub:
		0:
			own.vel = Vector2.ZERO
			if own.t == 0.0:
				own._circle(1.0, Color.WHITE, 2)   # S9 start, at once
			own.t += dt
			if own.t > 1.0:
				own.wing_l.play_anim(5, false, true)
				own.wing_r.play_anim(5, false, true)
				own.sub = 1
		1:
			for k in 3:   # 0x82287908: restarted (at 2.0 s) every update until the wings are open
				own._claw_anim(k, 8, 2.0)
			if own._wings_done():
				own.hand_l.play_anim(4, false, true)
				own.hand_r.play_anim(4, false, true)
				own._cue("VX_DRA_TAME")
				own.latch = "fire"
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 4.0:
				own._close()
				for k in 3:
					own._claw_anim(k, 9)   # from its start here: 264 ticks
				own.sub = 3
		3:
			if own._closed() and not own.claws[0].busy and not own.claws[1].busy and not own.claws[2].busy:   # 0x82287720 sub 6: the claws' +0x49 too
				own._to(own.S_IDLE)
				own.phase = 0

# ---- S10 hunting pillars
func _s_hunt(dt: float) -> void:
	match own.sub:
		0:
			own.hunt_target = own.target
			_glide_start()
			own.sub = 1
		1:
			if _glide_done():
				own._circle(5.0, Color.WHITE, 2)   # S10 start, speed 5
				own.t = 0.0
				own.sub = 2
		2:
			own.t += dt
			if own.t > 1.0:
				own._open()
				own._cue("VX_DRA_TAME")
				own.tm = 3.28
				own.sub = 3
		3:
			own.tm -= dt
			if own.tm <= 0.0:
				own.hunt_t = 0.0
				own.t = 0.0
				_queue_pillar()
				own.sub = 4
		4:
			own.t += dt
			own.hunt_t += dt
			var gone := own.hunt_target == null or not is_instance_valid(own.hunt_target) or bool(own.hunt_target.get("dead"))
			if own.hunt_t >= 0.5 and not gone:
				own.hunt_t = 0.0
				_queue_pillar()
			if own.t > 5.0 or gone:
				own._close()
				own.sub = 5
		5:
			if own._closed():
				own._to(own.S_IDLE)
				own.phase = 0

# PS3-DRA3-2: the target's body point is sampled when the pillar is queued (0x82287bd8 -> +0xf6e4); the consumer (next update) uses the saved point
func _queue_pillar() -> void:
	own.latch = "pillar"
	own.hunt_pt = own._pt_of(own.hunt_target) if own.hunt_target != null and is_instance_valid(own.hunt_target) else null

# ---- S11 immunity
func _s_immune(_dt: float) -> void:
	if own.rng.randi() % 100 < 50:
		own.imm_a = true
		own.imm_b = false
	else:
		own.imm_a = false
		own.imm_b = true
	own.imm_t = 10.0
	own.trail.start(0.25, 1.1, 0.05)
	own.trail.colour = Color8(0, 255, 255, 0x80) if own.imm_a else Color8(255, 255, 255, 0x80)
	own._to(own.S_IDLE)
	own.phase = 0

