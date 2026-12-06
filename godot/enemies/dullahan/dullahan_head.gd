class_name DullahanHead extends RefCounted
# Split out of EnemyDullahan (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyDullahan

func _init(p_g: EnemyDullahan) -> void:
	own = p_g

# ---- head 0x82305a40 ---------------------------------------------------------------------------------------------------------------
func _hand_point() -> Vector2:   # hand joint + (+-15, 14) turned by the hand angle (x sign by facing)
	var off := Vector2(own.HAND_OFF.x * (1.0 if own._right() else -1.0), own.HAND_OFF.y)
	var s: Sprite2D = own.jp.sprites[own.HAND]
	return own.position + own.jp.joint_pos(own.HAND) + off.rotated(s.rotation)

func _roam_point() -> Vector2:   # 0x82308ab8: body position (+0x58) + joint 1 point (+0xcc[1]) + (rx behind the facing, ry above)
	var base := own.position + own.jp.joint_pos(own.ROAM_JOINT)
	var rx := own._random_range(own.ROAM_X.x, own.ROAM_X.y)
	var ry := own._random_range(own.ROAM_Y.x, own.ROAM_Y.y)
	return base + Vector2(-rx if own._right() else rx, ry)

func _steer(goal: Vector2, dt := 1.0 / 60.0) -> void:   # 0x82308d20
	var to := goal - own.head_pos
	if to.length() < 0.0001:
		return
	var nd := own.hdir * own.STEER_KEEP + to.normalized() * own.STEER_TURN
	if nd.length() > 0.0001:
		# The native signed angle is returned in vector register v1, while
		# scalar f1 still holds dt. 0x82308ed0..ee0 multiplies them by 2.
		var current := own.hdir.normalized()
		var desired := nd.normalized()
		var angle := acos(clampf(current.dot(desired), -1.0, 1.0))
		if current.cross(desired) < 0.0:
			angle = -angle
		own.hdir = current.rotated(angle * dt * own.STEER_RATE).normalized()

func _head(dt: float) -> void:
	if own.hstate == own.H_LOAD or own.hstate == own.H_GONE:
		return
	match own.hstate:
		own.H_HAND, own.H_GRAB, own.H_HOLD, own.H_READY:
			own.head_pos = _hand_point()
			# 0x823d01a0 stores -joint_angle in the native hand sprite. State 1
			# retains the head's angle and latches its relation to that hand;
			# states 2..4 preserve that relation as the grab/throw pose changes.
			var hand_angle := -(own.jp.sprites[own.HAND] as Sprite2D).rotation
			if own.hstate == own.H_HAND:
				own.head_relative_angle = own.head_angle - hand_angle
			else:
				own.head_angle = wrapf(own.head_relative_angle + hand_angle, -PI, PI)
			own.head_flip = own._right()
			if own.hstate == own.H_GRAB:
				own._pplay(own.head, own.P_GRAB, false)
				own.hstate = own.H_HOLD
			elif own.hstate == own.H_HOLD and own.head.done:
				own.hstate = own.H_READY
		own.H_TOSS:
			own._pplay(own.head, own.P_FLY, true, 0)
			own.hspeed = own.HEAD_TOSS_V
			own.head_random_period = own._random_range(1.0, 4.0)
			own.hdir = Vector2(own.HEAD_TOSS_DIR.x * (1.0 if own._right() else -1.0), own.HEAD_TOSS_DIR.y).normalized()
			own.ht = 0.0
			own.spinning = true
			own._spin_n = 0
			own.hstate = own.H_FLY
		own.H_FLY:
			own.head_pos += own.hdir * own.hspeed * dt
			var v := own.hdir * own.hspeed + Vector2(0.0, own.HEAD_G * dt)
			own.hspeed = v.length()
			own.hdir = v.normalized()
			if v.y >= own.HEAD_FALL:
				own.head.spr.z_index = DrawOrder.FRONT - own.z_index
				own.hstate = own.H_PICK
		own.H_PICK:
			_go_pick()
		own.H_ROAM:
			own.ht += dt
			if own.state != own.S_HEAD_ATK and int(own.head.get("mode", 1)) != 0 and own.head.get("just_ended", false):
				own._pplay(own.head, own.P_FLY, false, 0)
			own.head_pos += own.hdir * own.hspeed * dt
			if own.wobble and dt > 0.0:   # 0x82305a40 case 8; 0x821e017c / 0x821c4528
				own.head_pos.y += sin(own.ht / dt * 0.6283185482) * 15.0 * dt
			_steer(own.hgoal, dt)
			if (own.hgoal - own.head_pos).length() >= own.ROAM_NEAR:
				own.hspeed += own.ROAM_ACC * dt
			else:
				own.hspeed -= own.ROAM_ACC * dt
			own.hspeed = clampf(own.hspeed, own.ROAM_MIN, own.ROAM_MAX)
			if own.state != own.S_HEAD_ATK:
				if own.ht >= own.ROAM_T:
					own.ht = 0.0
					own.hstate = own.H_PICK
			elif own.ht >= own.RECALL_T:
				own.ht = 0.0
				own.hstate = own.H_OPEN
		own.H_TURN:
			own._pplay(own.head, own.P_FLY, false)
			own.hstate = own.H_TURN2
		own.H_TURN2:
			if own.head.t >= own._ptotal(own.head) * 0.5:
				own.head_flip = not own.head_flip
				own._pplay(own.head, own.P_FLY, false, 0)
				own.hstate = own.H_PICK
		own.H_RECALL:
			own.head_done = false
			own.hgoal = own.position + Vector2(own.RECALL_OFF.x * (1.0 if own._right() else -1.0), own.RECALL_OFF.y)
			own.head_start = own.head_pos
			var delta: Vector2 = own.hgoal - own.head_start
			own.head_control = Vector2(minf(own.head_start.x, own.hgoal.x) + own._random_range(0.0, absf(delta.x)), minf(own.head_start.y, own.hgoal.y) + own._random_range(0.0, absf(delta.y) * 1.5))
			own.ht = 0.0
			own._pplay(own.head, own.P_MOUTH, true)
			own.hstate = own.H_ROAM
		own.H_OPEN:
			if own.head.get("just_ended", false):
				own._pplay(own.head, own.P_MOUTH, false, 0)
				own.ht = 0.0
				own.hstate = own.H_AIM
		own.H_AIM:
			own.ht += dt
			if own.ht >= own.AIM_T:
				own.ht = 0.0
				own.hstate = own.H_SPIT
				_spit()
		own.H_SPIT:
			own.ht += dt
			if absf(own.recoil) > 0.00001:
				own.recoil -= own.RECOIL_DECEL * dt
				# exe: > 0 keeps moving; a remainder under 1e-5 would re-arm the 200 px/s recoil (fixed 1/60 s steps hit that), so Godot ends it there
				if own.recoil > 0.00001:
					own.head_pos.x -= float(own.facing) * own.recoil * dt   # backward (sign lane lost: INFERRED away from the facing)
				else:
					own.recoil = 0.0
					own.ht = 0.0
					own.hstate = own.H_REST
			elif own.ht >= own.RECOIL_DELAY:
				own.recoil = own.RECOIL_V
		own.H_REST:
			own.ht += dt
			if own.ht >= own.REST_T:
				own.head_done = true
				own.hstate = own.H_PICK
		own.H_DIE:
			own.head.spr.z_index = DrawOrder.FRONT - own.z_index
			own._pplay(own.head, own.P_BURN0, true)
			own._burn_anim = own.P_BURN0
			own.ht = 0.0
			own._fire_t = 0.0
			own._ring_t = 0.0
			own.hstate = own.H_BURN
		own.H_BURN:
			own._fire_t += dt
			if own._fire_t > own.FIRE_SE_T:
				own._fire_t -= own.FIRE_SE_T
				own._se(own.SE_FIRE, own.head_pos)
			own.ht += dt
			if own.ht >= own.BURN_STEP and own.head.get("just_ended", false):
				own._burn_anim += 1
				if own._burn_anim == own.P_BURN_LAST:
					own._pplay(own.head, own.P_BURN_LAST, false)
					own.hstate = own.H_LAST
				else:
					own._pplay(own.head, own._burn_anim, true)
				own.ht = 0.0
		own.H_LAST:
			if own.head.done:
				own._pplay(own.head, own.P_ASH, true)
				own.ht = 0.0
				own.hstate = own.H_FADE
		own.H_FADE:
			own.ht += dt
			if own.ht < own.FADE_T:
				own.head_alpha = (own.FADE_T - own.ht) * 255.0
			else:
				own.head_alpha = 0.0
				own.hstate = own.H_GONE
	if own.spinning:
		_spin(dt)
	if own.hstate > 0x10 and own.hstate < 0x14:
		own._ring_t += dt
		if own._ring_t >= own.RING_TICK:
			own._ring_t = 0.0
			_head_ring()

func _go_pick() -> void:   # head state 7
	own.wobble = own._random_range(0.0, 100.0) < 50.0
	var mode := int(own._random_range(0.0, 100.0) <= 35.0)
	own._pplay(own.head, own.P_FLY, false, mode)   # native +4c selects hold or forward
	own.hspeed = own.ROAM_MIN
	own.head_random_period = own._random_range(1.0, 4.0)
	own.hgoal = _roam_point()
	own.ht = 0.0
	if own.hdir == Vector2.ZERO:
		own.hdir = Vector2(-1.0 if own._right() else 1.0, 0.0)
	own.hstate = own.H_ROAM

func _spin(dt: float) -> void:   # 0x82307530: 2 turns/s (left +, right -) until the angle has crossed 0 twice
	var prev := own.head_angle
	var a := own.head_angle + (1.0 if not own._right() else -1.0) * TAU * own.SPIN * dt
	a = wrapf(a, -PI, PI)
	own.head_angle = a
	if absf(a) < PI * 0.5 and a * prev < 0.0:
		own._spin_n += 1
		if own._spin_n > 1:
			own.head_angle = 0.0
			own._spin_n = 0
			own.spinning = false

func _spit() -> void:   # +0xf4bd -> driver 0x82301d60: 0x824d1708(0, 0x33, ..) at the head + (10 x facing, 0) (0x82103b00)
	own.ghosts += 1
	var cb := own.players_fn if own.players_fn.is_valid() else func() -> Array: return [own.target] if own.target != null else []
	var g := EnemyGhostChaser.launch(own.head_pos + Vector2(own.GHOST_OFF * float(own.facing), 0.0), own.facing, own.atk, cb)
	g.is_solid = own.is_solid
	g.pre_hit = own.hit
	CharlotteBound.tag(g, own)   # BS-C2: Ghost Chaser 1882
	if own.spawn_shot.is_valid():
		own.spawn_shot.call(g)
	elif own.get_parent() != null:
		own.get_parent().add_child(g)

# ---- effects 0x82309378 / 0x82309460 / 0x82309540 / 0x823096a0 / 0x82309bc0 -----------------------------------------------
func _fx_parent() -> Node:
	return own.get_parent() if own.get_parent() != null else own

# Flame object 0x821e3e70 (start 0x823097f0, re-read 2026-11-15): p_com00 anim 0x3b (fx +0x66; the old "anim 0x97" was the palette field),
# palette row 0x97 (fx +0x58 -> sprite +0x54), additive (fx +0x5b = sprite +0x8c = 1), flip 2 when rand(0, 100) < 50, angle = the emitter's angle
# (+0x28, copied by the emitter's place hook 0x822a7ef0) + rand(-10, +10) deg, the factory's velocity turned by that angle (0x8236e4f8).
# Layer 3 (emitter default), depth int(enemy depth) (ring) / int(skeleton depth - 0.001) (neck): just behind the body and head parts.
func _flame(at: Vector2, scale: float, v: Vector2, base_angle := 0.0) -> void:
	if not is_instance_valid(own) or own.is_queued_for_deletion():   # a neck / ring emitter outliving its freed Dullahan spawns nothing and runs out
		return
	var f := FxSprite.spawn(_fx_parent(), own.FLAME_ANIM, at)
	if f == null:
		return
	if own._flame_mat == null:
		own._flame_mat = OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
		if own._flame_mat != null:
			own._flame_mat.set_shader_parameter("palette_offset", own.FLAME_SHIFT)
			own._flame_mat.set_shader_parameter("shift_all", true)
	f.material = own._flame_mat
	f.z_index = own.z_index + own.jp.z_index + own.jp.min_draw_z() - 1   # behind every body joint (the effect lives in the enemy's parent)
	f.scale = Vector2.ONE * scale
	f.flip_x = own._random_range(0.0, 100.0) < 50.0
	f._place()
	var a := base_angle + deg_to_rad(own._random_range(-own.FLAME_JIT, own.FLAME_JIT))
	f.vel = v.rotated(a)
	f.rotation = a
	own.fx_n += 1

# Neck flame 0x823096a0 (death step 2, at pts4 record 8): burst radius 2, 3.5 s, 60 objects, scale 0.6, v (0, -100). Emitter +0x68 = joint 1's
# sprite angle now, +0x64 = 0; every death update (tail of 0x82305060) 0x82309b20 moves it to pts4 record 8 and sets its angle to
# joint 1's angle - +0x68 + +0x64.
func _neck_flame() -> void:
	if own.jp == null or own.jp.sk.points4.size() <= 8:
		return
	var at := own._pts4_point(own.jp.sk.points4[8])
	own._neck_fx = FxBurst.start(_fx_parent(), at, own.NECK_R, own.NECK_T, own.NECK_N, func(p: Vector2) -> void:
		_flame(p, own.NECK_SCALE, own.NECK_V, _burst_angle(own._neck_fx)))   # the first object comes inside start(): angle 0
	if own._neck_fx != null:
		own._neck_fx.set_meta("start", _joint_angle(1))
		own._neck_fx.set_meta("offset", 0.0)
		own._neck_fx.set_meta("angle", 0.0)

# Head flame ring 0x82309540 (every 0.5 s in the burn states 0x11..0x13): 5 emitters at n x 20 deg + base + i x 72 deg + rand(-10, +10) deg
# (listing 0x8230740c..0x82307458), each radius 3, 0.6 s, 6 objects, scale 0.5, v (0, -80). Emitter +0x64 = +0x28 = that angle (wrapped
# to 0..2 pi), +0x68 = the head angle now; every head update +0x64 += pi dt and 0x82309b20 moves it to the head and sets its angle to
# head angle - +0x68 + +0x64.
func _head_ring() -> void:
	if own._ring_base == 0.0:
		own._ring_base = deg_to_rad(own._random_range(0.0, 360.0))
	for i in own.RING_SEGS:
		var a := fposmod(deg_to_rad(own._ring_n * 20.0) + own._ring_base + deg_to_rad(float(i) * 72.0) + deg_to_rad(own._random_range(-own.FLAME_JIT, own.FLAME_JIT)), TAU)
		var holder := {"b": null}
		var b := FxBurst.start(_fx_parent(), own.head_pos, own.RING_R, own.RING_T, own.RING_N, func(p: Vector2) -> void:
			_flame(p, own.RING_SCALE, own.RING_V, _burst_angle(holder.b) if holder.b != null else a))
		if b != null:
			holder.b = b
			b.set_meta("start", own.head_angle)
			b.set_meta("offset", a)
			b.set_meta("angle", a)
			own._ring_fx.append(b)
	own._ring_n += 1

# 0x82309b20 angle of an emitter: (owner angle now - +0x68) + +0x64, wrapped to 0..2 pi (0x821df6bc / 0x821df6c0).
func _burst_angle(b: FxBurst) -> float:
	if b == null or not is_instance_valid(b):
		return 0.0
	return b.get_meta("angle", 0.0)

func _joint_angle(j: int) -> float:
	if own.jp == null or own.jp.sprites.size() <= j or own.jp.sprites[j] == null:
		return 0.0
	return (own.jp.sprites[j] as Sprite2D).rotation

func _flame_follow(dt: float) -> void:
	if own._neck_fx != null:
		if not is_instance_valid(own._neck_fx):
			own._neck_fx = null
		elif own.jp != null and own.jp.sk.points4.size() > 8:
			own._neck_fx.position = own._pts4_point(own.jp.sk.points4[8])
			own._neck_fx.set_meta("angle", fposmod(_joint_angle(1) - float(own._neck_fx.get_meta("start")) + float(own._neck_fx.get_meta("offset")), TAU))
	var keep: Array = []
	for b in own._ring_fx:
		if not is_instance_valid(b):
			continue
		b.set_meta("offset", float(b.get_meta("offset")) + own.RING_TURN * dt)
		b.position = own.head_pos
		b.set_meta("angle", fposmod(own.head_angle - float(b.get_meta("start")) + float(b.get_meta("offset")), TAU))
		keep.append(b)
	own._ring_fx = keep

func _draw_parts() -> void:
	var hv := own.hstate != own.H_LOAD and own.hstate != own.H_GONE
	own.head.spr.visible = hv
	if hv:
		own._pdraw(own.head, own.head_pos - own.position, own.head_angle, own.head_flip, own.head_alpha)
	if own.turn_spr.spr.visible:
		var contact := own.anchor_point()
		own._pdraw(own.turn_spr, contact - own.position if contact != Vector2.INF else Vector2.ZERO, 0.0, own._right(), 255.0)
