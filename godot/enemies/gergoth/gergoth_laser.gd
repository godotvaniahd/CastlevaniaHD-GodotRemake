class_name GergothLaser extends RefCounted
## Gergoth states 6 (charge beam) and 8 (laser): aim, mouth point, beam objects (docs/enemies/gergoth.md), moved out of enemy_gergoth.gd (M10 P4).
## The aim fields (_laser_start, _laser_far, _laser_beam) and LASER_* constants stay on EnemyGergoth.

var own: EnemyGergoth

func _init(o: EnemyGergoth) -> void:
	own = o

# State 6 (0x82292760 in vt+0x6c; re-read 2026-11-03): NOT a run at the player. Sub 0: anim 0x31 once and the companion request (+0xf424): the
# 0x1050-byte object ctor 0x824b0cf8 = Soma's Gergoth soul beam in boss mode (EnemyGergothHBeam); if it was not made, +0xf3c8 = 1.5 and state 14.
# Sub 1: at the end of 0x31, anim 0x32 (loop). Sub 2: after 1.0 s anim 0x33 (once, 180 ticks), the beam gets its start flag, and vx = s x -120
# (the same sign formula as the laser recoil, measured backwards) falling by 128 t^2 per update until the sign changes. Sub 3: at anim step 1 of 0x33
# vx = 0 and the beam gets its stop flag (its handle is dropped); at the end of the anim +0xf3c8 = 1.0 and state 14. Dust every 10th update.
func _charge_step(dt: float) -> void:
	match own.sub:
		0:
			if own.hbeam == null:
				own._end(EnemyGergoth.CHARGE_ABORT * 0.5)   # companion not made (no stage hook): +0xf3c8 = 1.5, counted down twice as fast in state 14
				return
			if own.anim_finished():
				own.play(EnemyGergoth.A_CHARGE[1], true)
				own.sub = 1
				own.timer = 0.0
		1:
			if own.timer >= EnemyGergoth.CHARGE_HOLD:
				own.play(EnemyGergoth.A_CHARGE[2], false)
				own.hbeam.start()
				own.recoil_v = EnemyGergoth.CHARGE_KICK
				own.recoil_t = 0.0
				own._dust_t = 0.0
				own.sub = 2
		2:
			own.recoil_t = minf(own.recoil_t + dt, 1.0)
			if own.jp.step >= 1 and own.hbeam != null:   # the stop event (anim step 1): velocity 0, beam stop flag, handle dropped
				own.recoil_v = 0.0
				own.hbeam.stop()
				own.hbeam.follow = Callable()
				own.hbeam = null
			if own.recoil_v > 0.0:
				own._run_dust(dt)
				own.recoil_v -= EnemyGergoth.CHARGE_DECEL * own.recoil_t * own.recoil_t * dt
				if own.recoil_v <= 0.0:
					own.recoil_v = 0.0
			own.vel.x = -own.facing * own.recoil_v
			if own.anim_finished():
				own.vel.x = 0.0
				if own.hbeam != null:
					own.hbeam.stop()
					own.hbeam = null
				own._end(EnemyGergoth.DECIDE_MOVE)

func _laser_step(dt: float) -> void:
	var anims := EnemyGergoth.A_LASER_UP if own.angled else EnemyGergoth.A_LASER
	match own.sub:
		0:
			if own.anim_finished():
				own.play(anims[1], true)
				own._laser_far = own._mouth() + own._head_axis() * EnemyGergoth.LASER_FAR   # +0xf408 / +0xf40c, stored when the charge starts (0x82293218 sub 1; 0x82293f00..0x8229408c)
				own._laser_start = own._mouth() + own._head_axis() * EnemyGergoth.LASER_START_K   # beam +0x2c / +0x30 (0x82293e08..0x82293ef0)
				own._charge_beam()
				own.sub = 1
				own.timer = 0.0
		1:
			if own.timer >= EnemyGergoth.LASER_CHARGE:
				own.play(anims[2], false)
				own._fire_beam()
				own.recoil_v = EnemyGergoth.LASER_RECOIL_V
				own.recoil_t = 0.0
				own._dust_t = 0.0
				own.sub = 2
		2:
			_follow_beam()
			if own.recoil_v > 0.0:   # MEASURED recoil: vx 120 backwards, falling by 512 t^2 per tick, ends at the sign change
				own.recoil_t += dt
				own.recoil_v -= EnemyGergoth.LASER_RECOIL_K * own.recoil_t * own.recoil_t * dt
				if own.recoil_v > 0.0:
					own._run_dust(dt)   # 0x82293684: every 10th update of the recoil
				if own.recoil_v <= 0.0:
					own.recoil_v = 0.0
				own.vel.x = -own.facing * own.recoil_v
			if own.anim_finished():
				own.vel.x = 0.0
				own._end(EnemyGergoth.DECIDE_MOVE)

# The mouth joint (+0x40 of the joint table = joint 16): the vacuum point, the laser origin and the state 6 beam origin (0x82294348, 0x82293218, 0x8228f3b8).
func _mouth() -> Vector2:
	if own.jp != null and not own.jp.wx.is_empty():
		return own.position + own.jp.joint_pos(EnemyGergoth.MOUTH_JOINT)
	return own.position + Vector2(EnemyGergoth.MOUTH.x * own.facing, EnemyGergoth.MOUTH.y)

func _target_pt() -> Vector2:   # the target point +0x60 (the player's body middle)
	if own.target == null:
		return own.position
	return own.target.target_point() if own.target.has_method("target_point") else own.target.position

func _make_hbeam() -> void:
	if not own.spawn_shot.is_valid():
		own.hbeam = null
		return
	var b := EnemyGergothHBeam.new()
	b.setup(own.facing, own.atk * 1.5, own.is_solid, own.beam_row)   # power ATK x 1.5 (+0x110 = ATK x 0x821c67c8)
	b.follow = Callable(own, "_mouth")
	b.soul.guard_regions = Callable(self, "_guards")
	b.soul.position = own._mouth() + Vector2(EnemyGergothHBeam.OFFSET.x * own.facing, EnemyGergothHBeam.OFFSET.y)
	own.hbeam = b
	own._shots.append(b)
	own.spawn_shot.call(b)


## The guard-box stop of the tracer (0x824b6270, flag 0x10 found with mask 0x40000003) runs for an enemy owner in every mode: the guard-type box (0x80000010) of every
## living player, a raised shield or the Bound Spells field (Player.guard_region), cuts the beam (SURVIVAL.md RP-4, open item (e)).
func _guards() -> Array:
	var out: Array = []
	for p in own.players:
		if is_instance_valid(p) and not p.dead and p.guard_region().size != Vector2.ZERO:
			out.append(p.guard_region())
	return out

func _head_axis() -> Vector2:
	if own.jp == null or own.jp.wx.is_empty():
		return Vector2(own.facing, 0.0)
	var d := own.jp.joint_pos(15) - own.jp.joint_pos(10)
	return d.normalized() if d.length() > 0.0 else Vector2(own.facing, 0.0)

func _charge_beam() -> void:
	var b := EnemyGergothBeam.new()
	b.position = own._laser_start if own._laser_start != Vector2.ZERO else own._mouth()
	b.dir = own._head_axis()
	b.k = 1 if own.facing > 0 else -1   # +0x164 = 2 when the anim facing flag +0x28 is set (s = +1)
	b.atk = own.atk * 1.5   # beam object power ATK x 1.5 (docs/enemies/gergoth.md "Beam object")
	b.trace_charge = true
	b.is_solid = own.is_solid
	own._laser_beam = b
	own._shots.append(b)
	if own.spawn_shot.is_valid():
		own.spawn_shot.call(b)
		b.start_charge()
	else:
		b.free()
		own._laser_beam = null

# 0x822932c4, every update of sub 3 (also while it fades): the beam starts 24 px before the mouth joint along the head axis and points at the stored far point.
func _follow_beam() -> void:
	var b := own._laser_beam
	if b == null or not is_instance_valid(b) or b.dead:
		return
	b.position = own._mouth() + own._head_axis() * EnemyGergoth.LASER_P_K
	if own._laser_far != Vector2.ZERO:
		b.dir = (own._laser_far - b.position).normalized()

# The shot (sub 2 at 2.5 s): +0x164, +0x19c = unit(F - P), flags 0x40000001, fire 0x824e1620.
func _fire_beam() -> void:
	var dir := Vector2(own.facing, 0)
	if own.jp != null and not own.jp.wx.is_empty() and own._laser_far != Vector2.ZERO:
		var p := own.position + own.jp.joint_pos(10) + (own.jp.joint_pos(15) - own.jp.joint_pos(10)) * EnemyGergoth.LASER_P_K
		if (own._laser_far - p).length() > 0.0:
			dir = (own._laser_far - p).normalized()
	if own._laser_beam == null or not is_instance_valid(own._laser_beam) or own._laser_beam.dead:
		own._laser_start = own._laser_start if own._laser_start != Vector2.ZERO else own._mouth()
		own._charge_beam()
	var b := own._laser_beam
	if b == null:
		return
	b.dir = dir
	b.k = 1 if own.facing > 0 else -1   # +0x164 = 2 when the anim facing flag +0x28 is set (s = +1)
	b.flags = 0x40000001
	b.fire()
	own.beams_n += 1
