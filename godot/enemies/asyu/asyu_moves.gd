class_name AsyuMoves extends RefCounted
# Split out of EnemyAsyu (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyAsyu

func _init(p_g: EnemyAsyu) -> void:
	own = p_g

# ---- leap 0x82263f08 .. 0x82264768
func _s_leap(dt: float) -> void:
	match own.state:
		own.S_LEAP1:
			if own.ent:
				own.pair(24, false)
				own._se("SE_BS_ASH_AIR_AGE")
				own.ent = false
			if own._wt(dt, 0.62):
				own._go(own.S_LEAP2)
		own.S_LEAP2:
			if own.ent:
				own.pair(26, false)
				own.ent = false
			if own.t >= 0.37:
				_leap_start()
			else:
				own.t += dt
		own.S_AIR:
			if own.ent:
				own.pair(28, true)
				own.tri_t = 0.15
				own.ent = false
			if own.t >= 0.2:
				own.tri_t += dt
				while own.tri_t > 0.15:
					_triangle()
					own.tri_t -= 0.15
			if own.t >= 0.8:
				own._decel = 2.0 * (0.0 - own.vel.x)   # 0x82264348: +0xf494 is never written (0): the horizontal speed is damped from here
				own._go(own.S_FALL)
			else:
				own.vel.y += own.RISE_G * dt
				own.vel.x += own._decel * dt
				own.t += dt
		own.S_FALL:
			if own.ent:
				own.vel.y = 0.0
				own.ent = false
			if own.t < 0.7:
				own.t += dt
				own.tri_t += dt
				while own.tri_t > 0.15:
					_triangle()
					own.tri_t -= 0.15
			own.vel.y += own.FALL_G * dt
			own.vel.x += own._decel * dt   # 0x822645c8: the +0xf49c computed once at 0.8 s
			if _grounded():
				_land()
		own.S_LAND:
			if own.ent:
				own.pair(30, false)
				own._se("SE_BS_ASH_CHAKUTI")
				own.vel.x = 0.0
				own.ent = false
			if own._wt(dt, 0.37):
				own._go(own.S_HUB)

func _grounded() -> bool:   # 0x82240348(this, 5, 0) false = landed: while +0x125 is set the base collision's in-air byte +0x126 (the last resolve, one frame late)
	return not own.exe_terrain.in_air

func _land() -> void:   # the base collision already zeroed vy and snapped the feet; S_LAND entry clears vx
	own._go(own.S_LAND)

func _leap_start() -> void:   # 0x82263fd0 at 0.37 s
	own.pair(28, true)
	own._se("VX_ASH_ATK1" if (own.rng.randi() & 8) == 0 else "VX_ASH_ATK2")
	own._se("SE_BS_ASH_JUMP")
	own.exe_terrain.gravity_on = false   # +0x11d = 0 (0x822640bc) until the landing
	var d := own.LEAP_D
	if own.hit != null:   # line probe 0x823c37d0 mode 3 from (int x, int y - 5) back (-facing) over 150 px (axis walk, 16 px steps): a hit closer than that shortens the jump to distance - 16
		var a := Vector2(int(own.position.x), int(own.position.y - 5.0))
		var h := own.hit.ray_cast(a, a - Vector2(float(own.facing) * own.LEAP_D, 0.0), 3, true)
		if h != Vector2.INF and a.distance_to(h) < own.LEAP_D:
			d = a.distance_to(h) - 16.0
	var vx0: float = d * -float(own.facing) * 0.7 * 2.2727272
	own.vel = Vector2(vx0, own.LEAP_VY)
	own._decel = vx0 * -1.125
	own._go(own.S_AIR)

func _triangle() -> void:   # aux flag +0xf492 -> spawner 0x82501960
	own.tri_count += 1
	var b := AsyuTriangle.make(own.position, own.facing, own.atk)
	CharlotteBound.tag(b, own)   # BS-C2: Delta Spark 1878
	b.is_solid = own.is_solid
	own._emit(b)

# ---- swing A 0x82264850 .. 0x82264b28: contact only through the frame boxes (hagoromo anim 42), lunge forward
func _s_swing_a(dt: float) -> void:
	match own.state:
		own.S_SWA1:
			if own.ent:
				own.pair(40, false)
				own.ent = false
			if own._wt(dt, 0.67):
				own._go(own.S_SWA2)
		own.S_SWA2:
			if own.ent:
				own.pair(42, false)
				own._se("SE_BS_ASH_SODE_FURI")
				own._se("VX_ASH_ATK1" if (own.rng.randi() & 8) == 0 else "VX_ASH_ATK2")
				own.ent = false
			if own._wt(dt, 0.36):
				own._go(own.S_LUNGE)
		own.S_LUNGE:
			if own.ent:
				own.vel.x = float(own.facing) * own.LUNGE_V
				own._lunge_t = 0.0
				own.ent = false
			own._lunge_t += dt
			own.vel.x = float(own.facing) * maxf(own.LUNGE_V - 320.0 * own._lunge_t, 0.0)
			if own._lunge_t >= own.LUNGE_T:
				own.vel.x = 0.0
				own._go(own.S_SWA_BACK)
		own.S_SWA_BACK:
			if own.ent:
				own.pair(44, false)
				own.ent = false
			if own._wt(dt, 0.47):
				own._go(own.S_HUB)

# ---- swing B 0x82264be0 .. 0x82264f50: staff, sweep box + sand whirl
func _s_swing_b(dt: float) -> void:
	match own.state:
		own.S_SWB1:
			if own.ent:
				own.pair(46, false)
				own._se("SE_BS_ASH_AIR_AGE")
				own.ent = false
			if own._wt(dt, 0.43):
				own._go(own.S_SWB2)
		own.S_SWB2:
			if own.ent:
				own.pair(48, false)
				own.ent = false
			if own._wt(dt, 0.3):
				own._go(own.S_SWB3)
		own.S_SWB3:
			if own.ent:
				own.pair(50, false)
				own._se("VX_ASH_ATK1" if (own.rng.randi() & 8) == 0 else "VX_ASH_ATK2")
				own._se("SE_BS_ASH_AIR_FURI")
				own._sweep = true
				own.ent = false
				_whirl()
			if own._wt(dt, 0.4):
				own._go(own.S_SWB4)
		own.S_SWB4:
			if own.ent:
				own.pair(52, true)
				own.ent = false
			if own._wt(dt, 0.5 - 0.4):   # +0xf4a8 (5 pieces x 0.1 s) - 0.4 s
				own._sweep = false
				own._go(own.S_SWB5)
		own.S_SWB5:
			if own.ent:
				own.pair(54, false)
				own.ent = false
			if own._wt(dt, 0.27):
				own._go(own.S_HUB)

func _whirl() -> void:   # aux flag +0xf4a4 -> spawner 0x82500728: 5 pieces, one released every 0.1 s
	var at := own.position + Vector2(float(own.facing) * 60.0, -38.0)
	own._whirl_t = 0.0
	for i in 5:
		var w := AsyuWhirl.make(at, Vector2(float(own.facing), 0.0), own.atk)
		own._emit(w)
		own._whirl_q.append(w)

func _whirl_update(dt: float) -> void:
	if own._whirl_q.is_empty():
		return
	own._whirl_t += dt
	while own._whirl_t > 0.1 and not own._whirl_q.is_empty():
		own._whirl_t -= 0.1
		var w = own._whirl_q.pop_front()
		if is_instance_valid(w):
			w.release()

