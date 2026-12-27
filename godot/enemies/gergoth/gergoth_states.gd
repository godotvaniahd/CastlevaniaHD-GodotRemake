class_name GergothStates extends RefCounted
## Gergoth movement sub-states: jump (2), vacuum (10), slide (17), floor break (12) and fall (13) (docs/enemies/gergoth.md), moved out of enemy_gergoth.gd (M10 P4).
## Terrain and state fields (_aim, _aim_ok, sub-state counters) stay on EnemyGergoth and are read as own.x.

var own: EnemyGergoth

func _init(o: EnemyGergoth) -> void:
	own = o

func _jump(vx: float, vy: float) -> void:
	own.vel = Vector2(vx, vy)   # the next update's mover lifts him; the base collision turns airborne once the feet leave the floor
	own.air_t = 0.0

# Jump at the target (state 2, CONFIRMED 0x82292080 sub 1, frame 0x1f): d = target point (+0x60) - object point (+0x58);
# vx = sign(d.x) x min(|d|, 96) (0x8228e530 = the length of the whole vector, 0x82454930 normalises (d.x, 0), cap 0x821d0cc4 = 96), vy = -288 (0x821f9910).
func _aim_vx(ax: float, ay: float, cap: float) -> float:
	var dx := ax - own.position.x
	var dy := ay - (own.position.y - EnemyGergoth.OBJ_LIFT)
	if dx == 0.0:
		return 0.0
	return signf(dx) * minf(sqrt(dx * dx + dy * dy), cap)

func _jump_at(gx: float, gy: float) -> void:
	own._jump(own._aim_vx(gx, gy, EnemyGergoth.JUMP_VX_MAX), EnemyGergoth.JUMP_VY)

func _jump_step(landed: bool) -> void:
	match own.sub:
		0:
			if own.jp.step >= EnemyGergoth.JUMP_CUE_STEP:
				own._sound(EnemyGergoth.SE_JUMP)
				if own.target != null:
					var tp: Vector2 = own._target_pt()   # +0x60
					_jump_at(tp.x, tp.y)
				else:
					own._jump(0.0, EnemyGergoth.JUMP_VY)
				own.sub = 1
		1:
			if own.vel.y >= -144.0:
				own.play(EnemyGergoth.A_RISE, false)
				own.sub = 2
		2:
			if landed:
				own._land()
				own.play(EnemyGergoth.A_LAND, false)
				own._sound(EnemyGergoth.SE_CHAKUTI)
				own._rumble(EnemyGergoth.LAND_SHAKE, EnemyGergoth.Rumble.RIGHT)
				own._dust3(own.position)
				own.sub = 3
		3:
			if own.anim_finished():
				own._end(EnemyGergoth.DECIDE_MOVE)

func _vacuum_step(dt: float) -> void:
	own._vac_step(dt)   # 0x8229be10 runs from the first update after the state starts
	match own.sub:
		0:
			if own.anim_finished():
				own.play(EnemyGergoth.A_VACUUM[1], true)
				own.sub = 1
				own.timer = 0.0
		1:
			if own.timer > EnemyGergoth.VAC_EMIT_T:
				own.vac_emit = false
			if own.timer <= EnemyGergoth.VAC_TIME:
				own._inhale(own.timer)
			else:
				own.play(EnemyGergoth.A_VACUUM[2], false)
				own.sub = 2
		2:
			if not own.fx_done and own.jp.step >= EnemyGergoth.BITE_STEP:
				own.fx_done = true
				own._sound(EnemyGergoth.SE_BITE)
			if own.anim_finished():
				own._end(EnemyGergoth.DECIDE_MOVE)

# State 17 (MEASURED gergoth2, 3 runs): anim 5, at its step 3 the jump back (vy0 -288, vx = the exe aim vector length (_aim_back)); anim 0x21 from vy -144;
# landing -> crouch 0x2b until its last step (105 ticks); slide 0x2c from 236 px/s slowing 90 px/s^2 until the body centre is 80 px off the wall
# ahead (it stops dead with ~110 px/s left: x 3214.6 / 3416.7 / 3415.3); stand up 0x2d until its last step (120 ticks); then the 0.5 s wait.
func _slide_step(dt: float, landed: bool) -> void:
	match own.sub:
		0:   # jump back when the room behind allows it
			if own.jp.step >= EnemyGergoth.JUMP_CUE_STEP:
				if own._aim_ok:
					own._sound(EnemyGergoth.SE_JUMP)
					own._jump(_jump_back_vx(), EnemyGergoth.JUMP_VY)
					own._risen = false
					own.sub = 1
				else:
					_slide_crouch()
		1:
			if not own._risen and own.vel.y >= -144.0:
				own.play(EnemyGergoth.A_RISE, false)
				own._risen = true
			if landed and own._risen:   # +0xf44a: only once anim 0x21 has started
				own._land()
				own._sound(EnemyGergoth.SE_CHAKUTI)
				own._rumble(EnemyGergoth.LAND_SHAKE, EnemyGergoth.Rumble.RIGHT)
				own._dust3(own.position + Vector2(own.jp.joint_pos(5).x, 0.0))
				_slide_crouch()
		4:   # crouch
			own.vel.x = 0.0
			if own.anim_finished():
				own.play(EnemyGergoth.A_SLIDE[1], false)   # request flags 0x40: once, its last pose is held for the rest of the slide
				_slide_on = false
				own.sub = 2
				own._rumble(EnemyGergoth.SLIDE_SHAKE, EnemyGergoth.Rumble.RIGHT)   # 0x82297d70
		2:   # case 5 0x82297d78: until the anim's only pass is over; stopped at the arena edge before that, the slide starts anew (speed and sound) every update
			own.vel.x = 0.0
			if not _slide_on:
				_slide_on = true
				own.cmag = EnemyGergoth.SLIDE_V_HARD if own.hard else EnemyGergoth.SLIDE_V
				_slide_n = 0
				_slide_snd = SePlayer.enemy_loop_cue(own, "SE_BS_GEGOS_SLIUDE", own.position)   # 0x82297dcc (sic), handle +0xf460; no loop point: it plays once
			if own.anim_finished():
				own.sub = 5
				own._rumble(EnemyGergoth.SLIDE_END_SHAKE, EnemyGergoth.Rumble.RIGHT)   # 0x82297dfc
			_slide_move(dt)
		5:   # case 6 0x82297e10: the pose is held until the speed is 0
			own.vel.x = 0.0
			if own.cmag == 0.0:
				own.play(EnemyGergoth.A_SLIDE[2], false)
				own.sub = 3
				SePlayer.stop(_slide_snd)
				_slide_snd = null
			_slide_move(dt)
		3:   # stand up
			own.vel.x = 0.0
			if own.anim_finished():
				own._end(EnemyGergoth.DECIDE_MOVE)   # MEASURED: the wait after the slide is 31..32 ticks like every other move (DECIDE_CHARGE was INFERRED here)

## 0x82297ecc, the tail of the state while +0xf3f4 is set: the speed falls to 0, the arena edge clears speed and flag, x += speed x dt (the velocity stays 0,
## log velx 0.0, so no wall probes are registered), then the dust.
var _slide_on := false
var _slide_snd: AudioStreamPlayer2D = null
func _slide_move(dt: float) -> void:
	if not _slide_on:
		return
	own.cmag = maxf(own.cmag - EnemyGergoth.SLIDE_DECEL * dt, 0.0)
	if _slide_stop_due():
		own.cmag = 0.0
		_slide_on = false
	own.position.x += own.facing * own.cmag * dt
	_slide_dust()

func _slide_crouch() -> void:
	own.play(EnemyGergoth.A_SLIDE[0], false)
	own.sub = 4


## 0x82297470 tail: while joint 2 is the anchor, every 10th update a dust cloud at joints 17, 19 and 16 (+ 8 px down).
var _slide_n := 0
func _slide_dust() -> void:
	if int(own.jp.sk.poses[own.jp.from_pose].anchor) != 2:
		return
	_slide_n += 1
	if _slide_n % 10 == 0:
		own._dust3(own.position + own.jp.joint_pos(17))
		own._dust3(own.position + own.jp.joint_pos(19))
		own._dust3(own.position + own.jp.joint_pos(16) + Vector2(0.0, 8.0))

func _landing_smoke(at: Vector2) -> void:
	if own.get_parent() != null:
		FxSprite.front(FxSprite.smoke(own.get_parent(), at, own.rng.randf_range(0.4, 0.6), own.rng.randf_range(1.0, 2.0), own.rng.randf_range(2.0, 3.0), own.rng.randf_range(15.0, 30.0)))   # layer 5 (0x82295d68)

func _aim_back() -> void:
	own._aim_ok = false
	if own.hit == null:
		return
	var a := roundf(own.position.x + EnemyGergoth.AIM_ANCHOR_AHEAD * own.facing)
	var p0 := Vector2(a, own.position.y + 1.0 - EnemyGergoth.AIM_RAY_UP)   # b = ground contact 1 px below the floor row top (353 on floor 368; 352 once in the logs)
	var h: Vector2 = own.hit.ray_cast(p0, p0 + Vector2(-own.facing * EnemyGergoth.AIM_RAY_LEN, 0.0), 3, true)
	var dist := 0.0 if h == Vector2.INF else p0.distance_to(h)
	if dist < EnemyGergoth.AIM_MIN_ROOM:
		return
	own._aim = Vector2(a - own.facing * dist + own.facing * EnemyGergoth.AIM_OFF_WALL, p0.y)
	own._aim_ok = true

func _jump_back_vx() -> float:
	if not own._aim_ok:
		return 0.0
	return own._aim_vx(own._aim.x, own._aim.y, INF)

# Slide stop (CONFIRMED 0x82297470 tail): the probe pos.x + joint 15 x + 16 s must stay within 3100..3530 (hard-coded world x).
func _slide_stop_due() -> bool:
	var px := own.position.x + own.jp.joint_pos(EnemyGergoth.SLIDE_PROBE_JOINT).x + EnemyGergoth.SLIDE_PROBE_DX * own.facing
	return px < EnemyGergoth.SLIDE_X_MIN or px > EnemyGergoth.SLIDE_X_MAX

# Charge and slide: a dust effect every 10 frames at the feet (docs states 6 / 17; puff count INFERRED 1).
func _run_dust(dt: float) -> void:
	own._dust_t += dt
	while own._dust_t >= EnemyGergoth.DUST_PERIOD:
		own._dust_t -= EnemyGergoth.DUST_PERIOD
		own._dust3(own.position + own.jp.joint_pos(5) + Vector2(0.0, own.rng.randf_range(-32.0, 0.0) + 32.0))   # 0x8229a038 at joint 5 + (0, frand(-32, 0) + 32)

# 0x82295d68 run, foot events 2 and 5: dust at the foot (2 = joint 5 +0x14, 5 = joint 13 +0x34; + 32 down), SE 0x147, rumble.
func _run_footfall() -> void:
	if own.jp.step == own._foot_step:
		return
	own._foot_step = own.jp.step
	if own.jp.step in EnemyGergoth.RUN_STEPS:
		var fj := 13 if own.jp.step == 5 else 5
		own._dust3(own.position + own.jp.joint_pos(fj) + Vector2(0.0, 32.0))
		own._sound(EnemyGergoth.SE_FOOT)
		own._rumble(EnemyGergoth.RUN_SHAKE, EnemyGergoth.Rumble.LEFT)

# Floor break (state 12, docs/enemies/gergoth.md "28b"): jump back, run to the far side, leap to the middle, stomp.
func _shatter_step(landed: bool) -> void:
	match own.sub:
		0:   # leap away from the target (anim 5, cue at step 3): MEASURED vx 172.9, vy0 -320 (landed 185 px away at 1.07 s)
			if own.jp.step >= EnemyGergoth.JUMP_CUE_STEP:
				own._sound(EnemyGergoth.SE_JUMP)
				own._jump(_jump_back_vx(), EnemyGergoth.SHATTER_JUMP_VY)
				own._risen = false
				own.sub = 1
		1:
			if not own._risen and own.vel.y >= -144.0:   # anim 0x21 once vy >= -144 (as state 2; MEASURED at vy -139)
				own.play(EnemyGergoth.A_RISE, false)
				own._risen = true
			if landed and own._risen:   # case 3: probe hit, vy >= 0 and +0xf44a
				own._land()
				own.play(EnemyGergoth.A_LAND, false)   # MEASURED: anim 0x22 (65 ticks) before 0x1b
				own._sound(EnemyGergoth.SE_CHAKUTI)
				own._rumble(EnemyGergoth.LAND_SHAKE, EnemyGergoth.Rumble.RIGHT)
				own._dust3(own.position)
				own.sub = 7
		7:
			if own.anim_finished():
				own.play(EnemyGergoth.A_SHATTER[0], false)
				own.sub = 2
		2:
			if own.anim_finished():
				own.play(EnemyGergoth.A_SHATTER[1], true)
				own.jp.speed = maxf(own.jp.speed, 1.2)   # anim speed 1.2 (sub 6)
				own.facing = -1 if own.position.x > EnemyGergoth.STOMP_X else 1   # MEASURED: he ran from the far side (x 3473) back across the arena to 3172, still facing the target
				own._place_sprite()
				own.timer = 0.0
				own.sub = 3
		3:
			_run_footfall()
			# 0x82295d68 case 7: at foot event 3, once he is past the middle band in his direction, or after 3 s (the log's run: event 3 at tick 203)
			var past := own.position.x > EnemyGergoth.ARENA_X1 if own.facing > 0 else own.position.x < EnemyGergoth.ARENA_X0
			if own.jp.step != own._cut_step:
				own._cut_step = own.jp.step
				if own.jp.step == 3 and (past or own.timer > EnemyGergoth.RUN_T):
					own.vel.x = 0.0
					own.play(EnemyGergoth.A_SHATTER[2], false)
					own.sub = 8
		8:   # jump wind-up: the leap at frame 0x5d = anim 0x1d step 1 (MEASURED 17.5 ticks at 1.2)
			if own.jp.step >= 1:
				own._sound(EnemyGergoth.SE_JUMP)
				own._jump(-own.facing * absf(own.position.x - EnemyGergoth.STOMP_MID), EnemyGergoth.STOMP_VY)   # CONFIRMED 0x82295d68 case 8: vx = -|x - 3320| s, vy = -350
				own.sub = 4
		4:
			if landed:   # case 10: probe hit and vy >= 0
				own._land()
				own.play(EnemyGergoth.A_SHATTER[3], false)
				own._sound(EnemyGergoth.SE_FUMITSUKE)
				own._rumble(EnemyGergoth.STOMP_SHAKE, EnemyGergoth.Rumble.RIGHT)
				own._dust3(own.position)
				own.broken_under = own._stomp_floor()
				own.sub = 5
				for k in 2:   # two smoke puffs at the point under him and 32 px beside it (0x8222dd18)
					_landing_smoke(own.position + Vector2(32.0 * k, 0.0))
		5:
			if own.anim_finished():
				if own.broken_under:
					own.play(EnemyGergoth.A_SHATTER[4], false)
					own.sub = 6
				else:
					own._end(EnemyGergoth.DECIDE_MOVE)
		6:
			own._crack_below()   # state 12 sub 12 (0x82297128 case 0xc): 0x82299d10 every frame while anim 0x1f plays
			if own.anim_finished():
				own._enter(EnemyGergoth.S_FALL)

# Floor under him: 0x823c2d80 at 100 px below, message 0x207 byte 1 (stomp). Returns true when a floor was found.
func _stomp_floor() -> bool:
	var f = _floor_at(own.position, 100.0)
	if f == null:
		return false
	f.message(1, own.position)
	return true

# Floor 192 px below: message 0x207 byte 0 (cracked from above).
func _crack_below() -> bool:
	var f = _floor_at(own.position, 192.0, true)
	if f == null:
		return false
	f.message(0, own.position)
	own._rumble(EnemyGergoth.STOMP_SHAKE, EnemyGergoth.Rumble.RIGHT)   # 0x82299d10
	return true

# 0x82299ec8 / 0x82299d10 search downward from his feet: the nearest intact floor whose row lies within depth px below p
# (the one he stands on counts; a broken one is skipped, so the crack search finds the next one down).
func _floor_at(p: Vector2, depth: float, stomped_too := false) -> Node:
	var best: Node = null
	var best_y := INF
	for f in own.fafni_floors:
		if not is_instance_valid(f):
			continue
		var r: Rect2 = f.rect()
		if p.x < r.position.x or p.x > r.end.x or r.end.y < p.y or r.position.y > p.y + depth:
			continue
		if f.state != 0 and not (stomped_too and f.state == GimmickFafniFloor.STOMPED):   # the crack ray finds a stomped floor's own quads first
			continue
		if r.position.y < best_y:
			best_y = r.position.y
			best = f
	return best

# State 13: fall to FALL_Y with the base fall formula, landing (broken = phase 2), then the head.
func _fall_step(dt: float) -> void:
	if own.sub == 0:
		own._crack_below()   # state 13 sub 1 (0x822951a8): 0x82299d10 every frame, so every floor he falls past (within 192 px below) cracks
		# 0x822951a8 sub 1: vx = 0 and no probes (the lists were cleared, no anchor in anims 0x15), so no gravity: the vy carried from anim 0x1f
		# is moved by the capped mover (480 px/s, MEASURED 8.0 px per tick); the fall ends once object + joint 5 + (0, 32) reaches y 1968 (0x821e0198).
		own.vel.x = 0.0
		own.vel.y = maxf(own.vel.y, own.fall_v)
		if int(own.position.y + own.jp.joint_pos(5).y + EnemyGergoth.LAND_PROBE_DY) >= int(EnemyGergoth.FALL_Y):
			own.broken = true
			own.position.y = EnemyGergoth.FALL_Y
			own.vel.y = 0.0
			own._sound(EnemyGergoth.SE_CHAKUTI)
			own._rumble(EnemyGergoth.STOMP_SHAKE, EnemyGergoth.Rumble.RIGHT)
			_landing_smoke(own.position)
			for k in 3:
				own._dust3(own.position + Vector2(own.rng.randf_range(-128.0, 128.0), own.rng.randf_range(-64.0, 0.0)))
			own.play(EnemyGergoth.A_FALL_LAND, false)
			own.sub = 1
	elif own.sub == 1:
		own.vel.y = 0.0
		if own.anim_finished():
			own.play(EnemyGergoth.A_FALL_STAND, true)   # loop (flags 0x62), MEASURED held 240.7 ticks
			own.timer = 0.0
			own.sub = 2
			if own.rocks != null and own.jp != null:
				own.rocks.spawn(own.position + own.jp.joint_pos(10), own.facing)   # 0x8229b018 + 0x8229b418
			own._head_ev = -1
	elif own.sub == 2:
		if own.timer >= EnemyGergoth.FALL_STAND_T:
			own.play(EnemyGergoth.A_HEAD, false)
			own._sound(EnemyGergoth.SE_HEAD)
			own.sub = 3
	elif own.sub == 3:
		if own.rocks != null and own.jp.step != own._head_ev:   # anim 0x18 step events (state 13 sub 4)
			own._head_ev = own.jp.step
			if own.jp.step == 1:
				own.rocks.launch_floor(own.position + own.jp.joint_pos(10))
			elif own.jp.step == 4:
				own.rocks.launch_held(own.facing)
		if own.anim_finished():
			if own.rocks != null:
				own.rocks.launch_held(own.facing)   # sub 5: any held rock still in the mouth goes now
			own._end(EnemyGergoth.DECIDE_MOVE)
