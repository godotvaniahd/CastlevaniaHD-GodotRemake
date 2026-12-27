class_name DeathAttackStates extends RefCounted
# Split out of EnemyDeath (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyDeath

func _init(p_g: EnemyDeath) -> void:
	own = p_g

# ---- S3 turn 0x822bd7c8
func _s_turn(dt: float) -> void:
	own.t += dt   # no velocity code: v is held (RE pass 3), only the clamp acts
	if own.sub == 0:
		own._anim(2, false, true)
		own.sub = 1
	elif not own.busy:
		own._flip()
		own._to(own.S_FLY)

# ---- S4 danmaku 0x822bd880
func _s_danmaku(dt: float) -> void:
	match own.sub:
		1:
			var q := own._tpt()
			var turn := own._need_turn(q)
			var nf := -own.facing if turn else own.facing
			var yy := own._B() - 48.0
			own.store_pt = Vector2(minf(own.position.x + 80.0, own._R() - 80.0), yy) if nf < 0 else Vector2(maxf(own.position.x - 80.0, own._L() + 64.0), yy)
			if turn:
				own._anim(2, false, true)
				own.sub = 2
			else:
				_s4_move_anim()
				own.sub = 3
		2:
			if not own.busy:
				own._flip()
				_s4_move_anim()
				own.sub = 3
				own.t = 0.0
		3:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if not own.busy:
				own.t = 0.0
				own.vel = (own.store_pt - own.position) * 2.0
				own.parts[0].visible = false
				own.sub = 4
		4:
			own.t += dt
			if own.t >= 0.5:
				own.saved_v = own.vel
				own.t = 0.0
				own.sub = 5
		5:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if own.t >= 0.5:
				own.vel = Vector2.ZERO
				own.sub = 6
		6:
			own._anim(5, true, true)
			own._voice(own.S_DANMAKU)
			own.sub = 7
		7:
			if not own.busy:
				own._anim(6, true, true)
				own.sub = 8
				own.t = 0.0
				own.spawn_t = 0.0
				own.counter = 0
		8:
			own.t += dt
			own.spawn_t += dt
			var iv := 0.06 if own.hard else 0.08
			if own.spawn_t >= iv:
				own.spawn_t = 0.0
				_stream_scythe()
			if own.t >= 3.0:
				own._anim(7, false, true)
				own.sub = 9
		9:
			if not own.busy:
				own.vel = Vector2(float(own.facing), 0.0)
				own._to(own.S_FLY)

func _s4_move_anim() -> void:
	if own._behind(own.store_pt):
		own._anim(3, false, true)
	else:
		own._anim(0, true, true)

func _stream_scythe() -> void:   # kind 2 at P + ((rand(0, 32) + 48) dir, -rand(0, 48)) (RE pass 3), heading (cos a dir, sin a), a in [-pi/4, pi/4]
	var a := own.rng.randf_range(-PI / 4.0, PI / 4.0)
	var at := own.position + Vector2((own.rng.randf_range(0.0, 32.0) + 48.0) * own.facing, -own.rng.randf_range(0.0, 48.0))
	own._make_scythe(2, at, Vector2(cos(a) * own.facing, sin(a)).normalized(), (own.counter & 1) == 1)
	own.counter += 1

# ---- S5 patin = finger snap, ground scythes 0x822be200
func _s5_sub0() -> void:
	if own.position.y + 0.5 * own.vel.y < own._B() - 120.0:
		own.saved_v.y = 0.0

func _s_patin(dt: float) -> void:
	match own.sub:
		0:
			_s5_sub0()
			own.sub = 1
		1:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			own._anim(8, true)
			own.sub = 2
		2:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if not own.busy and own._stopped():
				own._anim(9, true, true)
				own.counter = 0
				own.store_pt = own._tpt()
				own._voice(own.S_PATIN)
				own.t = 0.0
				own.sub = 3
		3:
			own.t += dt
			if own.t >= 0.4:
				own.t = 0.0
				_ground_pair(own.counter)
				own.counter += 1
				if own.counter >= 3:
					own.sub = 4
		4:
			own.t += dt
			if own.t >= 1.5:
				own._anim(10, false, true)
				var kir: DeathPart = own.parts[9]
				kir.visible = true
				kir.play_anim(own.PART_KIRA_ANIM, false, true)
				own.t = 0.0
				own.sub = 5
		5:
			own.t += dt
			if not own.busy:
				own._anim(11, false, true)
				own.parts[9].visible = false
				own.sub = 6
		6:
			own.t += dt
			if not own.busy:
				own._anim(0, true, true)
				own.sub = 7
		7:
			own.t += dt
			if own.t > 2.0:
				own._to(own.S_FLY)

func _ground_pair(n: int) -> void:   # 0x822c35b0: two ground scythes at (X +- (64 + 32 n), Y - (24 + 32 n)), delay n x 0.4
	var yy := own._B() - 16.0 if own.bounded else own.store_pt.y
	var aim := Vector2(own.store_pt.x, own._B() - 16.0 if own.bounded else own.store_pt.y)
	for sgn in [1.0, -1.0]:
		var p := Vector2(own.store_pt.x + sgn * (64.0 + 32.0 * n), yy - (24.0 + 32.0 * n))
		if p.x - 20.0 < 64.0 or p.x + 20.0 > own.stage_size.x - 64.0 or p.y - 16.0 < 64.0 or p.y + 20.0 > own.stage_size.y - 64.0:
			continue
		var g := DeathGroundScythe.new()
		g.position = p
		g.aim = aim
		g.delay = float(n) * 0.4
		g.flipped = own.rng.randi() % 2 == 0
		g.atk = own.atk
		g.boss = own
		g.target = own.tgt
		own._spawn(g)

# ---- S6 bourei = ghost trio 0x822be840
func _s_bourei(dt: float) -> void:   # the three decays last 1.0 s (f1 = 0x82102fdc at 0x822bea88 / ea10 / e988)
	match own.sub:
		0:
			if own.position.y + own.vel.y * dt < own._B() - 120.0:   # 0x822beafc: one step ahead here (0.5 s in S5)
				own.saved_v.y = 0.0
			own.sub = 1
		1:
			own.t += dt
			own.vel = own._ease(1.0, own.t, own.saved_v)
			own._anim(12, false, true)
			own._voice(own.S_BOUREI)
			own.sub = 2
		2:
			own.t += dt
			own.vel = own._ease(1.0, own.t, own.saved_v)
			if not own.busy:
				own._anim(13, true, true)
				own.sub = 3
		3:
			own.t += dt
			own.vel = own._ease(1.0, own.t, own.saved_v)
			if own._stopped():
				_trio()
				own.vel = Vector2.ZERO
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t >= 1.2:
				own._anim(14, false, true)
				own.t = 0.0
				own.sub = 5
		5:
			own.t += dt
			if own.t >= 5.0:
				own._anim(15, false, true)
				own.sub = 6
		6:
			if not own.busy:
				own._to(own.S_FLY)

func _trio() -> void:   # 0x822c3740: angles 0 / 2.094 / 4.189, one random spin side, flags 0x40001001, power ATK
	var side := own.rng.randi() % 2 == 1
	for a in [0.0, 2.0943952, 4.1887903]:
		var g := DeathGhost.new()
		g.centre = own.position
		g.angle = a
		g.side = side
		g.hard = own.hard
		g.atk = own.atk
		g.boss = own
		own._spawn(g)

# ---- S7 tategiri = rise and vertical slash fall 0x822bebb0
func _s_tategiri(dt: float) -> void:
	match own.sub:
		1:
			var tp := own._tpt()
			if own._need_turn(tp):
				own._anim(2, false, true)
				own.sub = 2
				return
			_s7_start(tp)
		2:
			if not own.busy:
				own._flip()
				_s7_start(own._tpt())
		3:
			own.t += dt
			own.vel = Vector2.ZERO
			own.position = own.mv_p0 + own.mv_vec * sin(PI * 0.5 * minf(own.t / 0.3, 1.0))
			if own.t >= 0.3:
				own.position = own.mv_p0 + own.mv_vec
				own.t = 0.0
				own.sub = 4
		4:
			own.t += dt
			if own.t >= (0.0 if own.hard else 0.2):
				own._anim(19, true, true)
				own._se(own.SE_SWING)
				own.mv_p0 = own.position
				own.mv_vec = Vector2(own.store_pt.x, own._B() - 24.0) - own.position
				own.store_pt = own.mv_p0 + own.mv_vec
				own._voice(own.S_TATEGIRI)
				own.slashed = 0
				own.t = 0.0
				own.sub = 5
		5:
			own.t += dt
			own.position = own.mv_p0 + own.mv_vec * sin(PI * 0.5 * minf(own.t / 0.3, 1.0))
			for i in 8:
				var p: DeathPart = own.parts[i]
				if (own.slashed & (1 << i)) == 0 and own.t > float(i) * 0.025:
					own.slashed |= 1 << i
					p.visible = true
					p.play_anim(own.PART_SLASH_ANIM, false, true)
				elif p.visible and not p.busy:
					p.visible = false
			if own.t >= 0.3:
				own.position = own.mv_p0 + own.mv_vec
				own._anim(20, false, true)
				for p in own.parts.slice(0, 8):
					p.visible = false
				own.sub = 6
		6:
			if not own.busy:
				own._to(own.S_FLY)

func _s7_start(tp: Vector2) -> void:
	own._anim(16, false, true)
	own.store_pt = Vector2(tp.x, (own.bt if own.bounded else 64.0) + 128.0)
	own.mv_p0 = own.position
	own.mv_vec = own.store_pt - own.position
	own.vel = Vector2.ZERO
	own.t = 0.0
	own.sub = 3

# ---- S8 oogama = great scythe charge and slam 0x822bf498
func _s_oogama(dt: float) -> void:
	match own.sub:
		0:
			if own._target_front():
				own.sub = 2
			else:
				own._anim(2, false, true)
				own.sub = 1
		1:
			if not own.busy:
				own._flip()
				own._anim(0, true, true)
				own.sub = 2
		2:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if own.vel.length() < 8.0:
				own._anim(21, true, true)
				var kam: DeathPart = own.parts[8]
				kam.visible = true
				kam.play_anim(own.PART_KAMAE_ANIM, false, true)
				own.vel = Vector2.ZERO
				own.sub = 3
		3:
			if not own.busy:
				own.parts[8].visible = false
				own._anim(23, true, true)
				own.spr.pause()
				own.store_pt = own._tpt()
				own.sub = 4
				var ty := own._B() - 24.0 if own.bounded else own.store_pt.y
				own.vel.y = absf(ty - own.position.y) * 2.0
		4:
			own.store_pt = own._tpt()
			var go := own.position.y > own._B() - 32.0 if own.bounded else (own.position.y > own.store_pt.y or absf(own.position.y - own.store_pt.y) < 16.0)
			if go:
				own.spr.play()
				own.vel = Vector2(float(own.facing), 0.0)
				own.t = 0.0
				own.sub = 5
		5:
			var over := (own.vel.x > 0.0 and own.facing < 0) or (own.vel.x < 0.0 and own.facing > 0)
			if own._stopped() or over or absf(own.store_pt.x - own.position.x) < 54.0:
				own._anim(24, false, true)
				own._se(own.SE_SWING)
				var cr := DeathCrescent.make(own.position, own.facing > 0)
				own._spawn_fx(cr)
				own.slam_pt = own.position
				own.slam_on = true
				own.store_pt = own.position
				own.t = 0.0
				own.saved_v = own.vel
				own._voice(own.S_OOGAMA)
				own.sub = 6
			else:
				if absf(own.store_pt.x - own.position.x) > 78.0:
					own.store_pt = own._tpt()
				own.vel.x += signf(own.store_pt.x - own.position.x) * 240.0 * dt
				own.vel.x = clampf(own.vel.x, -own.SPEED_CAP_8, own.SPEED_CAP_8)
				if own._tile_hit(own.position + Vector2(0, 48)):
					var dd := Vector2(-own.vel.x, 1.0 - absf(own.vel.x)).normalized()
					own._spark(own.position + Vector2(0, 48), dd)
		6:
			own.vel.x = own.saved_v.x
			own.vel.y = own.vel.y - 160.0 * dt
			if not own.busy:
				own.slam_on = false
				own._anim(26, false, true)
				own.saved_v = own.vel
				own.t = 0.0
				own.sub = 7
		7:
			own.t += dt
			own.vel.x = own._ease(1.0, own.t, own.saved_v).x
			if own.t >= 0.5:
				own.t = 0.0
				own.saved_v = own.vel
				own.sub = 8
		8:
			own.t += dt
			own.vel = own._ease(0.5, own.t, own.saved_v)
			if not own.busy and own._stopped():
				own._to(own.S_FLY)
