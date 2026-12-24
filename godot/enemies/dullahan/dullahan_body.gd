class_name DullahanBody extends RefCounted
# Split out of EnemyDullahan (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyDullahan

func _init(p_g: EnemyDullahan) -> void:
	own = p_g

func _pick() -> int:   # 0x82307620: weights with the last pick divided by (repeats + 1), half the cut shared out to the others
	var w: Array = own.WEIGHTS.duplicate()
	if own.last_pick < 3 and own.repeats != 0:
		w[own.last_pick] = w[own.last_pick] / float(own.repeats + 1)
		var give: float = (own.WEIGHTS[own.last_pick] - w[own.last_pick]) * 0.5
		for i in 3:
			if i != own.last_pick:
				w[i] += give
	var r := own._random_range(0.0, 100.0)
	var acc := 0.0
	for i in 3:
		if r >= acc and r < acc + float(w[i]):
			return i
		acc += float(w[i])
	return 4

# 0x82308f38: anchored foot ray, eight-pixel floor check, then three body rays.
func path_ok(d: float, dist: float) -> bool:
	if own.hit != null:
		var contact := own.anchor_point()
		if contact == Vector2.INF: return false
		var start := Vector2(int(own.position.x), int(contact.y) - 2)
		if _path_wall(start, d, dist, true): return false
		var end := start + Vector2(d * dist, 0)
		if not own.hit.ray_hit(end, end + Vector2(0, 8), 0x103): return false
		for y in [40.0, 5.0, -30.0]:
			if _path_wall(own.position + Vector2(0, y), d, dist, false): return false
		return true
	# Minimal callback-only worlds used by standalone simulations.
	if not own.is_solid.is_valid():
		return true
	var x := 8.0
	while x <= dist:
		if own._solid(own.position + Vector2(d * x, -16.0)):
			return false
		x += 8.0
	var end := own.position + Vector2(d * dist, 0.0)
	for i in 4:
		if own._solid(end + Vector2(0.0, 8.0 * i)):
			return true
	return false

func _path_wall(start: Vector2, d: float, dist: float, foot: bool) -> bool:
	var h := own.hit
	var x := int(start.x)
	var y := int(start.y)
	if (not foot or (h.tile_px(x, y) & 2) != 0) and h.floor_ofs(x, y, false, true) != 0:
		return true
	return h.ray_hit(start, start + Vector2(d * minf(dist, 4096.0), 0), 2 if foot else 3)

func _decide() -> void:
	# Native6/7/8 branch is unreachable: callers823026fc/823056cc/f0 use idle/wait.
	if own.dying:
		own._go(own.S_DEATH)
		return
	if not own.awake:
		if not own._notice():
			return
		own.awake = true
		own.next_state = own.S_THROW
	elif own.state == own.S_IDLE:
		own.next_state = own.S_THROW
	elif own.target != null:
		var dx := own.target.position.x - own.position.x
		var d := 1.0 if dx > 0.0 else -1.0
		var ad := absf(dx)
		if (dx > 0.0) == own._right():   # the player is in front
			if not own.atk_set and own.BAND - own.band <= ad and ad <= own.BAND + own.band:
				var p := _pick()
				if p == 4:
					own.atk_set = false
					own.repeats = 0
				else:
					own.atk_set = true
					own.repeats = own.repeats + 1 if p == own.last_pick else 1
				own.last_pick = p
			if own.atk_set:
				own.atk_set = false
				match own.last_pick:
					0:
						if path_ok(d, own.PATH_LUNGE) and path_ok(-d, own.BAND):
							own.next_state = own.S_LUNGE_UP if own.above else own.S_LUNGE
						else:
							own.next_state = own.S_BACK if (own._random_word() & 8) != 0 and path_ok(-d, own.BAND) else own.S_HEAD_ATK
					1:
						if path_ok(d, own.PATH_JUMP):
							own.next_state = own.S_JUMP
						else:
							own.next_state = own.S_BACK if (own._random_word() & 8) != 0 else own.S_HEAD_ATK
					_: own.next_state = own.S_HEAD_ATK
			elif ad >= own.BAND:
				own.next_state = own.S_FWD if path_ok(d, own.BAND) else own.S_BACK
			else:
				own.next_state = own.S_FWD if not path_ok(-d, own.BAND) else own.S_BACK
		else:
			own.next_state = own.S_TURN
	own._go(own.S_NEXT)

func _wait(dt: float) -> void:   # 0x82305580
	if own.sub == 0:
		own._play(own.A_IDLE_B if own.motion.anchor_index() == 10 else own.A_IDLE, true)
		own.t = 0.0
		own.snap = true
		own.exe_terrain.gravity_on = true
		own.vel = Vector2.ZERO
		own.sub = 1
	if own.dying:
		_decide()
		return
	own.t += dt
	if own.t > own.WAIT_T:
		_decide()

func _next(dt: float) -> void:   # 0x82305700 (solo path; the net path waits for the host's packet 0x82302000)
	if own.hstate > 0x10:
		own._go(own.S_DEATH)
		return
	if own.sub == 0:
		if own.from_throw:
			own.from_throw = false
			own._play(own.A_IDLE_B if own.motion.anchor_index() == 10 else own.A_IDLE, true)
		own.jp.visible = true
		own.turn_spr.spr.visible = false
		own.t = 0.0
		own.snap = true
		own.exe_terrain.gravity_on = true
		own.sub = 1
	own.t = minf(own.t, own.NEXT_T) + dt
	if own.t > own.NEXT_T:
		own._go(own.next_state)

func _throw() -> void:   # 0x823030c0
	match own.sub:
		0:
			if own.hstate == own.H_READY:
				own.sub = 1
			if own.dying:
				own._go(own.S_DEATH)
		1:
			own._play(own.A_THROW, false)
			own.sub = 2
		2:
			if own._at_step(5):
				own._se(own.SE_THROW)
				if own.hstate <= 0x10:
					own.hstate = own.H_TOSS
			if own.jp.finished:
				own.band = own._random_range(0.0, 100.0)
				own.sub = 3
		3:
			own.from_throw = true
			own._go(own.S_WAIT)

func _walk() -> void:   # 0x82303360 / 0x82303550
	if own.sub == 0:
		own._play(own.A_FWD if own.state == own.S_FWD else own.A_BACK, false)
		own.vel = Vector2(float(own.facing) * (1.0 if own.state == own.S_FWD else -1.0), 0.0)   # 0x82303278(+-1): root motion walks
		own.sub = 1
		return
	if own.state == own.S_FWD:
		if own._at_step(2) or own._at_step(6):
			own._se(own.SE_STEP)
	else:
		if own._at_step(5) or own._at_step(1):
			own._se(own.SE_STEP)
		if own._at_step(6) or own._at_step(2):
			own._se(own.SE_STEP)
	if own.jp.finished:
		own.band = own._random_range(0.0, 100.0)
		own._go(own.S_WAIT)

func _turn(dt: float) -> void:   # 0x823037a0
	match own.sub:
		0:
			own._play(own.A_PRE_TURN_B if own.motion.anchor_index() == 10 else own.A_PRE_TURN, false)
			own.vel = Vector2.ZERO
			own.sub = 1
		1:
			if not own.jp.finished:
				return
			own.jp.visible = false
			own.facing = -own.facing
			own.turn_spr.spr.visible = true
			own._pplay(own.turn_spr, own.P_TURN, false)
			own._se_a = false
			own._se_b = false
			own.sub = 2
		2:
			var tk: float = own.turn_spr.t   # part anim time in ticks (+0x14)
			if tk >= 20.0 and tk < 70.0 and not own._se_a:
				own._se(own.SE_STEP)
				own._se_a = true
			elif tk >= 70.0 and not own._se_b:
				own._se(own.SE_STEP)
				own._se_b = true
				own._se_a = false
			elif tk > 124.0 and not own._se_a:
				own._se(own.SE_STEP)
				own._se_a = true
			if not own.turn_spr.done:
				return
			own.jp.visible = true
			own.turn_spr.spr.visible = false
			own._play(own.A_POST_TURN, false)
			own.sub = 3
		3:
			if own.jp.finished:
				own.sub = 4
		_:
			own._go(own.S_WAIT)

func _lunge(dt: float) -> void:   # 0x82303ba0 / 0x82304028
	var up := own.state == own.S_LUNGE_UP
	match own.sub:
		0:
			own._play(own.A_LUNGE_UP if up else own.A_LUNGE, false)
			own.vel = Vector2(float(own.facing), 0.0)
			own.dash = own.LUNGE_UP_V if up else own.LUNGE_V
			own.sub = 1
		1:
			if own._at_step(8 if up else 9):
				own._se(own.SE_STEP)
			if own._at_step(7 if up else 8):
				own.sword = true
				own._se(own.SE_THRUST)
				own.sub = 2
		2:
			own.dash = maxf(own.dash - (own.LUNGE_UP_DECEL if up else own.LUNGE_DECEL) * dt, 0.0)
			var dx := float(own.facing) * own.dash * dt
			own._skeleton_translate(Vector2(dx, 0))
			if own._at_step(12):
				own.sword = false
			if own.jp.finished:
				own.sword = false
				own.sub = 3
		_:
			own._go(own.S_WAIT)

func _jump(dt: float) -> void:   # 0x823044b0
	match own.sub:
		0:
			own._play(own.A_JUMP, false)
			own.vel = Vector2(float(own.facing), 0.0)
			own.jump_v = own.JUMP_V
			own.stab = false
			own.sub = 1
		1:
			if own._at_step(3):   # off the ground: no floor snap, no anchor (+0x50 = 4)
				own.snap = false
				own.exe_terrain.gravity_on = false
				own.motion.flags = 4
				own._se(own.SE_JUMP)
				own.stab = false
				own.sub = 2
		2:
			if not own.stab and own._at_step(5):
				own.stab = true
				own.sword = true
				own._se(own.SE_STAB)
			if own.exe_terrain.wall_hit:   # +0x115 of the last base resolve
				own.jump_v.x = 0.0
			own.jump_v.y -= own.JUMP_G * dt
			own._skeleton_translate(Vector2(float(own.facing) * own.jump_v.x * dt, -own.jump_v.y * dt))
			if own.stab:
				var tip := own.foot_tip()
				var tile: int = own.hit.tile_px(int(tip.x), int(tip.y)) if own.hit != null else 0
				var contact_tile := (tile & 3) != 0 and (tile & 0x20) == 0 if own.hit != null else own._solid(tip)
				if contact_tile:   # native 0x823c31d8 tile mask, not a sub-tile point test
					own.sword = false
					# 0x823044b0 stores the integer probe contact, not the old
					# body origin offset by the probe correction. Flags 0x64
					# restore both anchor bits immediately at the stick.
					var contact := Vector2(int(tip.x), int(tip.y))
					var fy: float = contact.y + own.hit.floor_ofs(int(contact.x), int(contact.y), false, true) if own.hit != null else BodyProbe.drop_to_floor(own.is_solid, tip - Vector2(0, own.FOOT_PROBE), int(own.FOOT_PROBE) + 1)
					own.stuck_at = Vector2(contact.x, fy)
					own._skeleton_place(own.stuck_at)
					own.motion.flags = 0x64
					own._make_blade(Vector2(contact.x + float(own.facing) * own.BLADE_OFF, fy))
					own.snap = true   # the stick: floor feet registered again and the gravity flag on (+0x11d)
					own.exe_terrain.gravity_on = true
					own.sub = 3
		3:   # held at the stick point (+0xf3f4) until anim 4 ends; then +0x50 = 0x60 (anchor back on) and the floor snap
			own._skeleton_place(own.stuck_at)
			if own.jp.finished:
				own._play(own.A_STUCK, true)
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t >= own.STUCK_T and own._cycle:
				own._play(own.A_PULL, false)
				own.sub = 5
		5:
			if own.jp.finished:
				own.sub = 6
		_:
			own._go(own.S_WAIT)
