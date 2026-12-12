class_name AsyuCharmStates extends RefCounted
# Split out of EnemyAsyu (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyAsyu

func _init(p_g: EnemyAsyu) -> void:
	own = p_g

# ---- charm 0x82262b50 .. 0x82263db8
func _s_charm(dt: float) -> void:
	match own.state:
		own.S_CH1:
			if own.ent:
				own.pair(18, true)
				own._se("VX_ASH_WAZA_D")
				own.vel.x = 0.0
				own.ent = false
				own.wave = {"pos": own.position + Vector2(float(own.facing) * 2.0, -45.0), "side": own.facing, "at": own.position}
				_wave_start()
			if own._wt(dt, 1.84):
				own._go(own.S_CH2)
		own.S_CH2:
			if own.ent:
				own.pair(20, false)
				own._se("VX_ASH_TEMP")
				own.ent = false
				_wave_release()
			if own._wt(dt, 0.78):
				own._go(own.S_CH3)
		own.S_CH3:
			if own.ent:
				own.pair(22, false)
				own.ent = false
			if own._wt(dt, 0.07):
				own._go(own.S_CH4)
		own.S_CH4:
			if own.ent:
				own.pair(10, true)
				own.ent = false
			if own.t >= 3.0:
				if not own.caught:
					own._go(own.S_HUB)
				else:
					own.caught = false
					own._go(own.S_GRAB1)
			else:
				own.t += dt
		own.S_GRAB1:
			if own.ent:
				own.pair(34, false)
				own._se("VX_ASH_WARAI")
				own.ent = false
			if own._wt(dt, 1.33):
				own.charlotte_voice()   # 0x82263858 at the end of grab 1
				own._go(own.S_GRAB2)
		own.S_GRAB2:
			if own.ent:
				own.pair(36, true)
				own.ent = false
			if own._wt(dt, 1.12):
				_chase_pick()

func _chase_pick() -> void:   # 0x82263b30 (offline): leap or swing B toward the held player, walking first
	own.directed = true
	var h = own.held[0].p if not own.held.is_empty() else null
	if h == null or not is_instance_valid(h) or not own._same_area(own._pt_of(h)):
		own._go(own.S_HUB)
		return
	var dx: float = own._pt_of(h).x - own.position.x
	var adx := absf(dx)
	var q: int
	var stop: float
	if adx >= 24.0 and (own.rng.randi() & 8) == 0:
		q = own.S_LEAP1
		stop = 24.0
	else:
		q = own.S_SWB1
		stop = 128.0
	if stop < adx:
		own.walk_time = (adx - stop) / 64.0
		own.after_walk = q
		q = own.S_WALK
	if float(own.facing) * dx < 0.0:
		own.after_turn = q
		q = own.S_TURN
	own._go(q)

# ---- the charm wave (0x824fb160): every heart is created (hidden) when the wave starts (charm 1); from the kiss the wave pops them one by one

func _wave_start() -> void:
	if own.wave.is_empty():
		return
	var na := 13 if own.hard else 7
	var nb := 7 if own.hard else 3
	var power := own.atk * 0.5
	var list_a := []
	var list_b := []
	var f := float(own.wave.side)
	var p0: Vector2 = own.wave.get("at", own.position)
	var tgt_a := p0 + Vector2(20.0 * f, 20.0)            # wave +0x178
	var tgt_b := tgt_a - Vector2(4.0 * 18.0 * f, 0.0)    # +0x178.x -= 4 x 18 f = P + (-52 f, 20)
	for fan in 2:
		var n: int = na if fan == 0 else nb
		for i in n:
			var u := float(i) / float(n - 1)
			var a: float
			if fan == 0:   # behind her: -60 .. +60 deg, mirrored toward the side away from the facing
				a = (1.0 - u) * -deg_to_rad(60.0) + deg_to_rad(60.0) * u
				if own.wave.side > 0:
					a = PI - a
			else:          # in front: +45 .. -45 deg toward the facing
				a = (1.0 - u) * deg_to_rad(45.0) - deg_to_rad(45.0) * u
				if own.wave.side < 0:
					a = PI - a
			var h := AsyuHeart.make(own.wave.pos, Vector2(cos(a), sin(a)), tgt_a if fan == 0 else tgt_b, power, own)
			h.is_solid = own.is_solid
			_emit(h)
			(list_a if fan == 0 else list_b).append(h)
	own._fans = [{"list": list_a, "iv": 0.7 / float(na), "t": 0.0}, {"list": list_b, "iv": 0.7 / float(nb), "t": 0.0}]

func _wave_release() -> void:   # the kiss (+0xf491): the wave state 0x824fb9f0 starts popping hearts (SE 0x137 is per heart, at its fly)
	if own.wave.is_empty():
		return
	own._release_q = own._fans
	own._fans = []
	own.wave = {}

func _wave_update(dt: float) -> void:   # 0x824fb9f0: every interval one heart of the fan starts
	for q in own._release_q:
		q.t += dt
		while q.t > q.iv and not q.list.is_empty():
			q.t -= q.iv
			var h = q.list.pop_front()
			if is_instance_valid(h):
				h.release()
	own._release_q = own._release_q.filter(func(q): return not q.list.is_empty())

func _emit(s: Node) -> void:
	if own.spawn_shot.is_valid():
		own.spawn_shot.call(s)
	else:
		own.get_parent().add_child(s)

