class_name GergothAI extends RefCounted
## Gergoth AI phases 0..2 (0x82298e38: walk cut, decide, move, attack; docs/enemies/gergoth.md "AI"), moved out of enemy_gergoth.gd (M10 P4).
## State and terrain fields stay on EnemyGergoth (read as own.x); the chooser EnemyGergoth.choose_attack stays there (tests call it).

var own: EnemyGergoth

func _init(o: EnemyGergoth) -> void:
	own = o

func _ai(dt: float) -> void:
	if own.state == EnemyGergoth.S_IDLE:
		own.decide_t -= dt
		own.retarget(dt)
		if own.decide_t <= 0.0:
			own._decide()
	elif own.state == EnemyGergoth.S_WALK or own.state == EnemyGergoth.S_BACK:
		own.walk_t += dt   # +0xf3d0 += dt in states 0 and 15 (0x822913f0 / 0x822917a8)
		if own.cut_wait:
			own.decide_t -= dt
			if own.decide_t <= 0.0:
				own.cut_wait = false
				own._decide()
		elif _walk_cut_due():
			own.walk_t = 0.0
			own.decide_t = EnemyGergoth.CUT_DELAY
			own.cut_wait = true

func _walk_cut_due() -> bool:
	var st := own.jp.step
	var prev := own._cut_step
	own._cut_step = st
	if not own.cut_walks or prev < 0:
		return false
	var ev := (own.state == EnemyGergoth.S_WALK and st == 5 and prev != 5) or (own.state == EnemyGergoth.S_BACK and st == 0 and prev != 0)
	if not ev:
		return false
	return own.walk_t > EnemyGergoth.WALK_TIME_CUT or (own.facing < 0 and own.position.x < EnemyGergoth.ARENA_X0) or (own.facing > 0 and own.position.x > EnemyGergoth.ARENA_X1)   # object x (+0x58)

func _decide() -> void:
	if not own.broken and own.hp < own.max_hp * EnemyGergoth.PHASE_HP:
		own._set_state(EnemyGergoth.S_SHATTER)
		return
	var px := _ai_p().x   # phase 0 -> 2 needs P.x (object + joint 5) in the band and the last decision a move (+0xf3b4 = 1)
	if own.ai_last == 1 and px >= EnemyGergoth.ARENA_X0 and px <= EnemyGergoth.ARENA_X1:
		_attack()
	else:
		own._move()

# Phase 1 (move, listing 0x822991f4..0x822994ec, CONFIRMED 2026-11-13): nothing while turning. Target behind: the wall ray from the anchor contact
# (- 16 px) along the facing; < 128 px -> step back, else turn. Target ahead: rays from P along +x and -x; walk toward the side with more room,
# step back when that side is behind him; equal -> no change.
func _move() -> void:
	own.ai_last = 1
	if own.state == EnemyGergoth.S_TURN:
		return
	if _target_behind():
		var a := own._pose_anchor()
		var ahead := 0.0
		if a >= 0:
			var o := Vector2(roundf(own.position.x + own.jp.joint_pos(a).x), own.position.y + 1.0 - EnemyGergoth.AIM_RAY_UP)
			ahead = _ray_room(o, own.facing)
		own._set_state(EnemyGergoth.S_BACK if ahead < EnemyGergoth.FRONT_SCAN else EnemyGergoth.S_TURN)
		return
	var p := _ai_p()
	var rp := _ray_room(p, 1)
	var rm := _ray_room(p, -1)
	if rp > rm:
		own._set_state(EnemyGergoth.S_WALK if own.facing > 0 else EnemyGergoth.S_BACK)
	elif rp < rm:
		own._set_state(EnemyGergoth.S_WALK if own.facing < 0 else EnemyGergoth.S_BACK)

# 0x8224e890: distance to the first solid cell along +-x (4096 px, mode 3 line probe sampled every 16 px); without a stage the solid callable
# is stepped in 16 px samples.
func _ray_room(o: Vector2, dir: int) -> float:
	if own.hit != null:
		var h: Vector2 = own.hit.ray_cast(o, o + Vector2(dir * EnemyGergoth.AIM_RAY_LEN, 0.0), 3, true)
		return EnemyGergoth.AIM_RAY_LEN if h == Vector2.INF else o.distance_to(h)
	if own.is_solid.is_valid():
		var d := 16.0
		while d <= EnemyGergoth.AIM_RAY_LEN:
			if own._solid(o + Vector2(dir * d, 0.0)):
				return d
			d += 16.0
	return EnemyGergoth.AIM_RAY_LEN

# Phase 2 (attack, 0x82298e38 listing 0x82299128..): d = target point (+0x60) - P with P = object + joint 5 + (0, 16); a target behind
# (facing -x and d.x > 0, facing +x and d.x < 0) turns him first, else the chooser (CONFIRMED 2026-11-13).
func _ai_p() -> Vector2:
	return own.position + (own.jp.joint_pos(5) if own.jp != null and not own.jp.wx.is_empty() else Vector2.ZERO) + Vector2(0.0, 16.0)

func _target_behind() -> bool:
	if own.target == null:
		return false
	var dx := own._target_pt().x - _ai_p().x
	return (own.facing < 0 and dx > 0.0) or (own.facing > 0 and dx < 0.0)

func _attack() -> void:
	own.ai_last = 2
	if _target_behind():
		own._set_state(EnemyGergoth.S_TURN)
		return
	# 0x82299608: dy = target point y - (object y + joint 5 y + 32), i.e. 25 px less than feet to feet on the same floor; x = P.x (object + joint 5).
	# 0x8229ce08 there is the once-only fight start (boss BGM), not a turn to the target (corrected 2026-11-13).
	var jp5 := own.jp.joint_pos(5) if own.jp != null and not own.jp.wx.is_empty() else Vector2.ZERO
	var dy := own._target_pt().y - (own.position.y + jp5.y + 32.0) if own.target != null else 0.0
	var roll := own.forced_pick if own.forced_pick >= 0 else own.rng.randi_range(0, 5)
	own.forced_pick = -1
	var pick := EnemyGergoth.choose_attack(own._same_room(), _target_behind(), dy, own.broken, own.facing, own.position.x + jp5.x, roll)
	own.angled = pick.angled
	own._set_state(pick.state)
