class_name DeathLateStates extends RefCounted
# Split out of EnemyDeath (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

const THROWN_PUSH := 2.0   # 0x821f8940 (0x822c38d0): px per step of the thrown scythe's start vector

var own: EnemyDeath

func _init(p_g: EnemyDeath) -> void:
	own = p_g

# ---- S9 arc sweep with scythe rain 0x822c01f8
func _s_sweep(dt: float) -> void:
	var pl := Vector2(own._L() + 64.0, own._B() - 64.0)
	var pr := Vector2(own._R() - 48.0, own._B() - 64.0)
	match own.sub:
		0:
			var right := absf(own.position.x - pr.x) < absf(own.position.x - pl.x)   # the nearer corner
			own.sweep_right = right   # +0xfb25 = 1 for PR (he goes to PR, then sweeps left)
			var corner := pr if right else pl
			if own._behind(corner):
				own._anim(4, true, true)   # in front: the running anim goes on (0x822c0a10..50)
			own.vel = Vector2.ZERO
			own.mv_p0 = own.position
			own.mv_vec = corner - own.position
			own.t = 0.0
			own.counter = 0
			own.sw_turn = 0
			own.sub = 1
		1:
			own.t += dt
			own.position = own.mv_p0 + own.mv_vec * sin(PI * 0.5 * minf(own.t, 1.0))
			if own.t >= 1.0:
				own.position = own.mv_p0 + own.mv_vec
				own.sweep_dest = pl if own.sweep_right else pr
				if (own.sweep_dest.x - own.position.x) * float(own.facing) > 0.0:
					own._anim(1, true, true)
					own.turn_latch = false
				else:
					own._anim(2, false, true)
					own.turn_latch = true
				own.sub = 2
		2:
			if own.turn_latch:
				if not own.busy:
					own._flip()
					own._anim(1, true, true)
					own.turn_latch = false
					own._voice(own.S_SWEEP)
					own.t = 0.0
					own.spawn_t = 0.0
					own.sub = 3
			else:
				own._voice(own.S_SWEEP)
				own.t = 0.0
				own.spawn_t = 0.0
				own.sub = 3
		3:
			own.t += dt
			var k := minf(own.t / 2.0, 1.0)
			var going_right := not own.sweep_right
			var l2 := pl.x
			var r2 := pr.x
			var x := l2 + (r2 - l2) * sin(PI * 0.5 * k) if going_right else r2 - (r2 - l2) * sin(PI * 0.5 * k)
			own.position = Vector2(x, (own._B() - 64.0) - 100.0 * sin(PI * k))
			own.vel = Vector2.ZERO
			if k > 0.5 and own.sw_turn == 0:
				own.sw_turn = 1
				own._anim(2, false, true)
			elif own.sw_turn == 1 and not own.busy:
				own._flip()
				own._anim(0, true, true)
				own.sw_turn = 2
			own.spawn_t += dt
			var iv := 0.06 if own.hard else 0.08
			if own.spawn_t >= iv:
				own.spawn_t = 0.0
				_sweep_scythe(going_right)
			if own.t >= 2.0:
				own.position = own.sweep_dest
				own.facing = -1 if going_right else 1
				own._all_parts()
				own.sub = 4
		4:
			own.vel = Vector2.ZERO
			own.counter = 0
			own._to(own.S_FLY)

func _sweep_scythe(going_right: bool) -> void:   # S9h 0x822c2d60: aim at the floor line B - 24, at his x mirrored about the arena middle
	var m := (own._L() + own._R()) * 0.5
	var x := own.position.x
	var a: float
	if going_right:
		a = 2.0 * m - x if x > m else m + x - (own._L() + 64.0)
	else:
		a = 2.0 * m - x if x < m else m + x - (own._R() - 48.0)
	var h := Vector2(a - x, (own._B() - 24.0) - own.position.y).normalized()
	own._make_scythe(4, own.position, h, (own.counter & 1) == 1)
	own.counter += 1

# Killer's victory voice (PS3-death-1, state 10 sub 1 0x822c0aa8: FINISH1 / FINISH2 = 0x10 | ((~r >> 8) & 1), 50 / 50); the hit player stands in for the killer handle.
func _finish_voice() -> void:
	var killer: Node2D = own.target
	if killer != null and is_instance_valid(killer) and "def" in killer:
		SePlayer.voice(0x10 | (randi() & 1), killer.position, killer)

# ---- S10 death 0x822c0aa8
func _s_death(dt: float) -> void:
	_thrown_update(dt)
	match own.sub:
		0:
			own.sub = 1
		1:
			own._anim(27, true, true)
			own.vel = Vector2.ZERO
			for p in own.parts:
				p.visible = false
			_start_thrown()
			own.wisp_stop = false
			own.wisp_cd = 0.0
			own.boss_music_stop.emit()
			SePlayer.play_cue("VX_DEATH_OUT")   # 0x82599468: no point, full level everywhere
			_finish_voice()
			own.t = 0.0
			own.sub = 2
		2:
			own.t += dt
			if own.t > 2.0 and own.th_landed:
				own.spr.visible = false
				own.f_die2.visible = true
				own.f_die.visible = true
				own.f_die.alpha = 0.0
				own.t = 0.0
				own.sub = 3
		3:
			own.t += dt
			own.f_die.alpha = minf(own.t, 1.0)
			own.f_die.place()
			if own.t > 1.0:
				own.f_die2.visible = false
				own.f_die.visible = false
				var fr = own.sf.get_meta("frames")[own.DIE_FRAME]
				var tex := OpdLoader.held(own.asset_dir + "/" + fr.png) as Texture2D
				var off := Vector2(float(fr.ox), float(fr.oy))
				var mir := own.facing != own.art_dir   # frame part +0xf8[1] carries flip mode 2 when f = 1: positions and UVs mirrored, the row shift is added after (0x823d46c8)
				if mir:
					off.x = -(off.x + tex.get_width())
				own.fx.start_dissolve(tex, off, mir)
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t > 2.0:   # 0x822c0c00: before the wisp routine
				own.wisp_stop = true
			_wisps(dt)
			if own.t > 5.0:
				own.finished = true
				own.t = 0.0
				own.sub = 5
		5:
			own.t += dt
			if own.t >= 4.0:
				own.scythe_a = clampf(1.0 - (own.t - 4.0), 0.0, 1.0)
				own.f_scythe.alpha = own.scythe_a
				own.f_scythe.place()
			if own.t > 5.0:
				own.finished = true
				own.removed = true
				own.visible = false
				own.sub = 6

func _start_thrown() -> void:   # 0x822c38d0
	own.f_scythe.visible = true
	own.f_scythe.z_as_relative = true
	own.f_scythe.z_index = 4
	var d := -1.0 if own.facing > 0 else 1.0
	own.th_off = Vector2(18.0 * d, -24.0)
	own.th_c = 0.0
	own.th_landed = false
	own.th_acc = 0.0
	own.f_scythe.rot = 0.0
	own.f_scythe.extra = own.th_off
	own.f_scythe.place()

func _thrown_update(dt: float) -> void:   # 0x822c3ad0, at 59.94 Hz
	if not own.f_scythe.visible:
		return
	if own.th_landed:
		own.f_scythe.extra = own.th_off
		own.f_scythe.place()
		return
	own.th_acc += dt
	var w := Vector2(-0.3 if own.facing > 0 else 0.3, -1.0).normalized() * THROWN_PUSH
	while own.th_acc >= own.THROWN_STEP and not own.th_landed:
		own.th_acc -= own.THROWN_STEP
		own.th_c += own.THROWN_STEP
		own.f_scythe.rotation = (1.0 if own.facing < 0 else -1.0) * TAU * 0.033367 * 59.94 * own.th_c   # exe angle (f = 0 ? -1 : 1) x ..., Godot rotation = -angle (FACTS "Sprite angle handedness")
		var st := w + Vector2(0.0, 0.5 * 9.80665 * own.th_c * own.th_c)
		own.th_off += st   # two half steps per update: the floor is asked between them (0x822c3d2c..), the second one is always done (0x822c3eb0)
		var wp := own.position + own.th_off
		if own.th_off.y > 0.0 and wp.y > own.position.y:
			if own._tile_hit(Vector2(wp.x, wp.y + 48.0)) or wp.y > own.stage_size.y:   # the stage-height test is a Godot guard (exe: only above his y, unreachable)
				own.th_landed = true
				own.f_scythe.rotation = (1.0 if own.facing < 0 else -1.0) * PI * 0.5   # exe angle f = 0 ? -pi/2 : +pi/2, Godot rotation = -angle
				own.f_scythe.z_as_relative = false
				own.f_scythe.z_index = DrawOrder.EFFECT_ORTHO   # vt+0xb0(3) at 0x822c3e60: the lying scythe leaves layer 5 (depth 25004)
		own.th_off += st
	own.f_scythe.extra = own.th_off
	own.f_scythe.place()

func _wisps(dt: float) -> void:   # 0x822c4368
	own.wisp_cd -= dt
	if own.wisp_stop or own.wisp_cd > 0.0:
		return
	own.wisp_cd = 0.125
	var r := own.rng.randf_range(-16.0, 0.0)
	if own.facing > 0:
		r = -r
	var side := 1.0 if own.rng.randi() % 2 == 0 else -1.0
	var ang := own.rng.randf_range(0.0, 0.471239)
	if (own.facing < 0 and r < -8.0) or (own.facing > 0 and r < 8.0):
		ang = -ang
	own.fx.wisp_flip = own.facing > 0   # wisp parts #11..26: flip mode 2 when f = 1 (0x822c57d8): the ribbon's u runs the other way
	own.fx.add_wisp(Vector2(r, 37.5 * own.t - 42.0), side, ang)   # local to the boss (he does not move in the death)

# ---- S11 ghost hover 0x822c0f58 (RE pass 3)
func _disagrees(v: Vector2) -> bool:   # the facing vector's x disagrees with f
	return (v.x < 0.0 and own.facing > 0) or (v.x >= 0.0 and own.facing < 0)

func _s_ghost(dt: float) -> void:
	if own.sub == 0:
		own.contact_on = false
		SePlayer.play_cue("VX_DEATH_LAUGH")   # 0x82599468: no point
		own.sub = 1
		return
	own.ghost_alpha_t = minf(own.ghost_alpha_t + dt, 0.5)   # never reset: he blinks in from alpha 0 to 0x7f on the first ghost phase
	own.modulate.a = own.ghost_alpha_t
	own.contact_on = false
	own.wander_t += dt
	if own.wander_t >= 1.0:
		own.wander_t = 0.0
		own.wander = Vector2.ZERO
	if own.wander == Vector2.ZERO:
		var x := own.rng.randf_range(75.0, 150.0)
		if own.home_pt.x < own.position.x:
			x = -x
		own.wander = Vector2(x, own.rng.randf() * -72.0 - 64.0)
	var goal := Vector2(own.home_pt.x, own._tpt().y) + own.wander
	goal.y = clampf(goal.y, own._T() + 64.0, own._B() - 64.0)
	var dv := (goal - own.position).normalized()
	own.fvec = (own.fvec + dv).normalized() if (own.fvec + dv).length() > 0.0001 else dv
	own.vel += own.fvec * own.ACCEL * dt
	if own.sub == 1:
		own.ghost_clock += dt
		own._anim(1 if own.vel.length() > 80.0 else 0, true)
		if _disagrees(own.fvec):
			own._anim(2, false, true)
			own.sub = 2
		elif own.wake:
			own._to(own.S_WAKE)
		elif own.ghost_clock > 3.0 and absf(own._tpt().y - own.position.y) < 48.0:
			own.ghost_clock = 0.0
			own._to(own.S_STREAM)
			own.sub = 1
	elif own.sub == 2 and not own.busy:
		own._flip()
		own._anim(1 if own.vel.length() > 80.0 else 0, true)
		own.sub = 1

# ---- S12 ghost stream 0x822c1718
func _s_stream(dt: float) -> void:
	if own.wake and own.sub != 0:
		own._to(own.S_WAKE)
		return
	match own.sub:
		1:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if own._stopped():
				if own._target_front():
					own._anim(5, true, true)
					own.sub = 3
				else:
					own._anim(2, false, true)
					own.sub = 2
		2:
			if not own.busy:
				own._flip()
				own._anim(5, true, true)
				own._voice(own.S_STREAM)
				own.sub = 3
		3:
			if not own.busy:
				own._anim(6, true, true)
				own.t = 0.0
				own.spawn_t = 0.0
				own.counter = 0
				own.sub = 4
		4:
			own.t += dt
			own.spawn_t += dt
			if own.spawn_t >= 0.16:
				own.spawn_t = 0.0
				own._stream_scythe()
			if own.t >= 3.0:
				own._anim(7, false, true)
				own.sub = 5
		5:
			if not own.busy:
				own.vel = Vector2.ZERO
				own._anim(0, true, true)
				if own.ghost_dmg > 0.0:
					own.ghost_dmg = 0.0
					own._to(own.S_REPOS)
				else:
					own._to(own.S_IDLE)
					own.phase = 0
					own.ptimer = 10.0

# ---- S13 reposition 0x822c1d60 (RE pass 3)
func _glide(dt: float) -> void:   # S13 / S14: facing vector = normalize(Q - P), v += fvec x 160 dt, the vertical speed never overshoots Q.y
	own.fvec = (own.store_pt - own.position).normalized()
	own.vel += own.fvec * own.ACCEL * dt
	if absf(own.store_pt.y - own.position.y) < absf(own.vel.y):
		own.vel.y = own.store_pt.y - own.position.y

func _s_repos(dt: float) -> void:
	if own.sub == 0 or own.sub == 1:
		var tp := own._tpt()
		var mid := (own.position + tp) * 0.5
		var cands := []
		for sx in [-200.0, 200.0]:
			for sy in [-200.0, 200.0]:
				var q := mid + Vector2(sx, sy)
				if q.x > 200.0 and q.x < own.stage_size.x - 200.0 and q.y > 200.0 and q.y < own.stage_size.y - 200.0:
					cands.append(q)
		own.store_pt = cands[own.rng.randi() % cands.size()] if not cands.is_empty() else mid
		own.sub = 2
		return
	if own.sub >= 2 and own.sub <= 3:
		_glide(dt)
	match own.sub:
		2:
			own._anim(1 if own.vel.length() > 80.0 else 0, true)
			if absf(own.store_pt.y - own.position.y) < 48.0:
				own.saved_v = own.vel
				own.t = 0.0
				own.sub = 4
			elif _disagrees(own.fvec):
				own._anim(2, false, true)
				own.sub = 3
		3:
			if not own.busy:
				own._flip()
				own.sub = 2
		4:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if own._stopped():
				if own.wake:
					own._to(own.S_WAKE)
				else:
					own._to(own.S_IDLE)
					own.phase = 0
					own.ptimer = 0.0

# ---- S14 wake-up 0x822c25e0 (RE pass 3)
func _s_wake(dt: float) -> void:
	match own.sub:
		0:
			own.store_pt = own.home_pt - Vector2(48.0, 48.0)
			own.contact_on = false
			own.sub = 1
		1:
			_glide(dt)
			own._anim(1 if own.vel.length() > 80.0 else 0, true)
			own.modulate.a = minf(own.modulate.a + dt, 1.0)
			if _disagrees(own.fvec):
				own._anim(2, false, true)
				own.sub = 2
			elif absf(own.store_pt.y - own.position.y) < 48.0:
				own.t = 0.0
				own.saved_v = own.vel
				own.sub = 3
		2:
			_glide(dt)
			if not own.busy:
				own._flip()
				own.sub = 1
		3:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if own._stopped():
				own._anim(0, true, true)
				own._to(own.S_FLY)
				own.bounded = true
				own.phase = 0
				own.ptimer = 0.0
				own.vel = Vector2.ZERO
				own.contact_on = true
				own.modulate = Color(1, 1, 1, 1)
