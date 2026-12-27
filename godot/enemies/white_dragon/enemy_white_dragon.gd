# White Dragon ("wdrag") per docs/enemies/wdrag.md. Think 0x82368b60 (state +0xf3a4, sub +0xf3a8), neck 0x8236ad18, idle 0x82369548,
# breath 0x823697a8, lunge 0x82369d90, death 0x8236a858. A head on a 19-node neck that grows out of a wall: node 0 at the wall
# (weight 0), node 18 = the head; each node follows the next one's velocity 3 frames late, scaled by its weight.
# The enemy position is node 0 (the root); the head sprite (`spr`, anim 1 "WDRAG01") sits on a pivot at node 18.
# OPD frames use a canvas origin of (64, 64).
class_name EnemyWhiteDragon extends EnemyBase
const S_INIT := 0
const S_START := 1
const S_IDLE := 2
const S_BREATH := 3
const S_LUNGE := 4
const S_DEAD := 5

const NODES := 19
const HEAD := 18
const ANCHOR := 12                   # node 12: wander centre and room (Init: +0xfa4c, +0xf3b0)
const DELAY := 3                     # +0xf9b4: history index (frames at 60 Hz)
const HIST := 8                      # 0x8236c8d8: history kept to 8 entries
const SPACING_K := 0.5               # Init: node i at x + dir x i x width(frame 5) x 0.5
const STRIKE_K := 0.65               # 0x8236b5d8: strike line i x width(frame 5) x 0.65 (0x821c2cb8)
const SPEED_A := Vector2(1.2 * PI, 1.6 * PI)   # 0x828f7230 / 34 (rad/s)
const AMP_A := Vector2(50, 75)       # 0x821c4524, 0x821c083c
const SPEED_B := Vector2(0.5 * PI, PI)         # 0x828f7228 / 2c
const AMP_B := Vector2(15, 25)       # 0x821c4528, 0x821bd494
const OSC_T := 0.5                   # 0x82103838
const WANDER_R := 40.0               # 0x8236ba48: frand(0, 40) (0x821d8f34)
const WANDER_REST := 2.0             # 0x82369548: new target 2.0 s after arriving (0x821d8f38)
const WANDER_T := 1.0                # 0x82102fdc
const PICK_T := 2.0                  # Think state 2: 2.0 s with the player in the room (0x821d8f38)
const PICK_STEP := 30.0              # 0x8236bd68: weight += 30 (0x821bfa84), cap 100
const BREATH_TURN := 1.2217305       # 70 deg (0x821dfe74)
const LUNGE_TURN := 0.8726646        # 50 deg (0x821dfa00)
const MOUTH_OPEN := 0.2669336        # head anim time of the open mouth (0x821dfe70)
const MOUTH_LOOP := 0.333667         # breath: the mouth flutter restarts here (0x821dfe78)
const BREATH_START := 1.0            # 0x82102fdc
const BREATH_LEN := 1.5              # 0x821c67c8
const BREATH_AIM_T := 0.5            # 0x82103838
const SPRAY_SPREAD := 0.43633232     # 25 deg (0x821dffdc)
const SPRAY_RANGE := 130.0           # 0x821c9014
const SPRAY_AT := 10.0               # emitter at the head + dir x 10 (0x821f89d0)
const LUNGE_WIND := 0.3              # 0x821c1240
const LUNGE_AMP := 60.0              # 0x821c3000
const LUNGE_CHOMPS := 3              # +0xfa78
const LUNGE_COIL := 10.0             # head target = root + aim x 10 (0x821f89d0)
const STRIKE_T := 0.2                # 0x82103d38
const STRIKE_HOLD := 0.5             # 0x82103838
const NECK_ATK := 0.5                # neck nodes hit at ATK x 0.5 (0x823690c0)
const DEATH_STEP := 0.05             # 0x821bfa40
const SE_BREATH := 0x73
const SE_POP := 0x38

var base: Array[Vector2] = []        # node +0x00 (rest position; node 18 = head tween value)
var disp: Array[Vector2] = []        # node +0x10 (node 18: the oscillation +0xf970)
var hist: Array = []                 # node +0x3c velocity history, newest first
var zdisp: Array[float] = []         # lane 2 (depth) of node +0x10: the neck vectors carry it like x / y (node 18: amp A x cos(phase A))
var zhist: Array = []                # lane 2 of the velocity history
var _order_dirty := true            # true until the neck children were placed once
var draw_order: Array = []           # +0xfd10: node indices in draw order (0x82369d90: sorted by z, largest first, every frame but state 4)
var ang: Array[float] = []           # node +0x30
var weight: Array[float] = []        # node +0x34
var shown: Array[bool] = []          # node +0x38
var strike: Array = []               # +0xfa84 + 0x20 i: per-node 2-D tweens of the strike
var spacing := 8.0                   # width(frame 5) x 0.5
var sub := 0
var t := 0.0                         # +0xfa70
var t2 := 0.0                        # +0xfa74
var head := {"v": Vector2.ZERO, "s": Vector2.ZERO, "e": Vector2.ZERO, "t": 0.0, "d": 1.0}   # +0xfa2c
var aim_t := {"v": 0.0, "s": 0.0, "e": 0.0, "t": 0.0, "d": 0.0}    # +0xfa18 head angle
var spd_a := {"v": 0.0, "s": 0.0, "e": 0.0, "t": 0.0, "d": 0.0}    # +0xf9c0
var amp_a := {"v": 0.0, "s": 0.0, "e": 0.0, "t": 0.0, "d": 0.0}    # +0xf9d4
var spd_b := {"v": 0.0, "s": 0.0, "e": 0.0, "t": 0.0, "d": 0.0}    # +0xf9f0
var amp_b := {"v": 0.0, "s": 0.0, "e": 0.0, "t": 0.0, "d": 0.0}    # +0xfa04
var ph_a := 0.0                      # +0xf9b8
var ph_b := 0.0                      # +0xf9e8
var cyc_a := 0.0                     # +0xf9bc
var cyc_b := 0.0                     # +0xf9ec
var pick_w := 0.0                    # +0xfa60
var last_pick := -1                  # +0xfa68
var repeats := 0                     # +0xfa6c
var chomps := 0                      # +0xfa78
var aim := Vector2.RIGHT             # +0xfa7c
var frozen := false                  # +0xfce4: neck follow off (strike)
var parity := 0                      # +0xfd0c
var death_i := 0                     # +0x3f3c
var death_t := 0.0
var hits := 0                        # +0xfcf8: head-piece contacts, counted by the part-contact hook vt+0xa4 0x823694e8 (SE 0x72 each)
const HEAD_REST := 0.6               # 0x82247d00 restitution of the flung head
const HEAD_GRAV := 280.0   # +0xf354, set by the death routine (0x8236ad00)
var _head_deb: Debris = null         # the head piece's look (fades 0.6 s, INFERRED); the slot below outlives it
var _head_c := Vector2.ZERO          # slot point (world)
var _head_v := Vector2.ZERO
var _head_spin := 0.0
var _head_live := false
var spray: EnemySpray = null         # +0xfce8
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var pivot := Node2D.new()            # head
var neck: Array = []                 # node sprites (frame 5)
# head anim 1 player: time +0x68, mode 0 hold / 1 forward / 2 backward (FUN_8225cec0 last argument)
var m_time := 0.0
var m_mode := 0
var m_len := 0.0

func _init() -> void:
	origin_shift = Vector2(-72, -64)   # the head frames' pivot (72, 64) on the neck's end; the neck frame has its own, (64, 64)

func _init_state() -> void:   # Init 0x823684b0 (+ the wall snap 0x82368278)
	z_index = DrawOrder.FRONT - 2   # draws 0x82368ea0 / 0x8236c1d8: head and neck on render layer 5 at depth 25000: in front of the players (its breath, 25065, in front of it)
	_snap_to_wall()
	var f5 = sf.get_meta("frames")[5]
	spacing = float(f5.w) * SPACING_K
	base.clear(); disp.clear(); hist.clear(); ang.clear(); weight.clear(); shown.clear(); strike.clear()
	for i in NODES:
		base.append(Vector2(facing * i * spacing, 0))   # relative to the root (the enemy position)
		disp.append(Vector2.ZERO)
		hist.append([])
		zdisp.append(0.0)
		zhist.append([])
		ang.append(0.0)
		weight.append(0.01 * i if i < 3 else 0.0030246913 * i * i + 0.02)
		shown.append(true)
		strike.append({"v": Vector2.ZERO, "s": Vector2.ZERO, "e": Vector2.ZERO, "t": 0.0, "d": STRIKE_T})
	if pivot.get_parent() == null:
		add_child(pivot)
		spr.reparent(pivot, false)
		pivot.z_index = 1
		var tex := load("%s/%s" % [asset_dir, f5.png]) as Texture2D
		for i in NODES:
			var h := Node2D.new()
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.material = spr.material
			s.position = Vector2(f5.ox - f5.px, f5.oy - f5.py)
			h.add_child(s)
			add_child(h)
			neck.append(h)
	head.v = base[HEAD]
	m_len = 0.0
	for i in sf.get_frame_count("a001"):
		m_len += sf.get_frame_duration("a001", i) / 60.0
	_mouth(0.0, 0)
	state = S_START
	sub = 0
	_place()

func net_extra() -> Array:   # the neck chain (boxes, draw) is run by the host only
	return [base, disp, shown, parity, zdisp]

func net_apply_extra(a: Array) -> void:
	base.assign(a[0])
	disp.assign(a[1])
	shown.assign(a[2])
	parity = int(a[3])
	if a.size() > 4:
		zdisp.assign(a[4])
	_place()

func _snap_to_wall() -> void:   # 0x82368278 (decompile): 16 px steps from int(x) behind the facing; first tile whose edge probe is non-zero: x += edge
	if hit != null:
		var ix := int(position.x)
		var iy := int(position.y)
		if facing >= 0:   # facing right: wall on the left, steps x -= 16 while x > 0, edge_l (0x823c2468): x = x + (16 - (x & 15))
			while ix > 0:
				var e := hit.edge_l(ix, iy, true)
				if e != 0:
					position.x = float(ix + e)
					break
				ix -= 16
		else:   # facing left: wall on the right, steps x += 16 below the stage width, edge_r (0x823c2720): x = x + edge + 1
			while ix < hit.w * StageHit.TILE:
				var e := hit.edge_r(ix, iy, true)
				if e != 0:
					position.x = float(ix + e + 1)
					break
				ix += 16
		spawn_pos = position
		return
	if not is_solid.is_valid():
		return
	var y := position.y
	for k in 512:
		var x := position.x - facing * k
		if _solid(Vector2(x - facing, y)):
			position.x = x
			spawn_pos = position
			return

func world(i: int) -> Vector2:
	return position + base[i] + disp[i]

func head_world() -> Vector2:
	return world(HEAD)

## The exe aim point (vt+0x6c `0x823689c8`, AIM-7; FACTS "Enemy aim point"): the head node, no dead freeze (the breath's own head point).
func aim_point() -> Vector2:
	return head_world()

static func tw_start(ch: Dictionary, a, b, d: float, rng_: RandomNumberGenerator) -> void:   # 0x8236b868
	ch.s = ch.v
	if a is Vector2:
		ch.e = a
	else:
		ch.e = a if absf(float(a) - float(b)) <= 1e-5 else rng_.randf_range(float(a), float(b))
	ch.t = 0.0
	ch.d = d

static func tw_step(ch: Dictionary, dt: float) -> bool:   # 0x8236b8f0 / 0x822b8160
	ch.t += dt
	var f := 1.0
	if absf(ch.d) > 1e-5:
		f = clampf(ch.t / ch.d, 0.0, 1.0)
	ch.v = ch.s + (ch.e - ch.s) * f
	return ch.t >= ch.d

func _osc_start() -> void:   # Think state 1 / lunge sub 6
	tw_start(spd_a, SPEED_A.x, SPEED_A.y, OSC_T, rng)
	tw_start(amp_a, AMP_A.x, AMP_A.y, OSC_T, rng)
	tw_start(spd_b, SPEED_B.x, SPEED_B.y, OSC_T, rng)
	tw_start(amp_b, AMP_B.x, AMP_B.y, OSC_T, rng)

func _wander_target() -> Vector2:   # 0x8236ba48
	var lo := 0.0
	var hi := PI
	if target != null and _tp().y - (position.y + base[HEAD].y) < 0.0:
		lo = PI; hi = TAU
	var r := rng.randf_range(0.0, WANDER_R)
	var a := fposmod(rng.randf_range(lo, hi), TAU)
	return base[ANCHOR] + Vector2(cos(a), sin(a)) * r

func _new_wander() -> void:
	head.s = head.v
	head.e = _wander_target()
	head.t = 0.0
	head.d = WANDER_T

func _tp() -> Vector2:   # +0x60 (0x82448730): the player's body centre
	return target.target_point() if target.has_method("target_point") else target.position

func _room_ok() -> bool:   # 0x8236bcb8: the player in node 12's room (+0xf3b0)
	if target == null:
		return false
	if not room_at.is_valid():
		return true
	var up := Vector2(0, -8)
	return room_at.call(_tp() if target.has_method("target_point") else target.position + up) == room_at.call(position + base[ANCHOR] + up)

func _mouth(at: float, mode: int) -> void:
	m_time = at
	m_mode = mode
	_mouth_frame()

func _mouth_frame() -> void:
	var tick := m_time * 60.0
	var n := sf.get_frame_count("a001")
	var acc := 0.0
	var idx := n - 1
	for i in n:
		acc += sf.get_frame_duration("a001", i)
		if tick < acc:
			idx = i
			break
	if spr.animation != &"a001":
		spr.animation = "a001"
	spr.stop()
	if spr.frame != idx:
		spr.frame = idx

func mouth_done() -> bool:   # head +0x49 clear: the anim reached its end (forward) or start (backward)
	return m_mode == 0

func _mouth_step(dt: float) -> void:
	if m_mode == 1:
		m_time += dt
		if m_time >= m_len:
			m_time = m_len
			m_mode = 0
	elif m_mode == 2:
		m_time -= dt
		if m_time <= 0.0:
			m_time = 0.0
			m_mode = 0
	_mouth_frame()

func _osc_step(dt: float) -> void:   # phases A / B advance and wrap at 2 pi
	ph_a = fposmod(ph_a + spd_a.v * dt, TAU)
	ph_b = fposmod(ph_b + spd_b.v * dt, TAU)

func _idle(dt: float) -> void:   # 0x82369548
	if tw_step(head, dt) and head.t - head.d >= WANDER_REST:
		_new_wander()
	tw_step(aim_t, dt)
	var da: bool = tw_step(spd_a, dt)
	var aa: bool = tw_step(amp_a, dt)
	_osc_step(dt)
	if da and aa:
		cyc_a += spd_a.v * dt
		if cyc_a >= TAU:
			tw_start(spd_a, SPEED_A.x, SPEED_A.y, OSC_T, rng)
			tw_start(amp_a, AMP_A.x, AMP_A.y, OSC_T, rng)
			cyc_a = 0.0
	var db: bool = tw_step(spd_b, dt)
	var ab: bool = tw_step(amp_b, dt)
	if db and ab:   # the exe tests B's speed tween with A's amplitude flag (uVar8); same timing here
		cyc_b += spd_b.v * dt
		if cyc_b >= TAU:
			tw_start(spd_b, SPEED_B.x, SPEED_B.y, OSC_T, rng)
			tw_start(amp_b, AMP_B.x, AMP_B.y, OSC_T, rng)
			cyc_b = 0.0

func _neck(dt: float) -> void:   # 0x8236ad18 (CONFIRMED from the listing)
	var old := head_world()
	var zold: float = zdisp[HEAD] if zdisp.size() > HEAD else 0.0
	base[HEAD] = head.v
	disp[HEAD] = Vector2(amp_b.v * sin(ph_b), amp_a.v * sin(-ph_a))
	zdisp[HEAD] = amp_a.v * cos(ph_a)   # lane 2 = amp A x sin(pi/2 - phase A): the head's draw depth term
	var v := (head_world() - old) / maxf(dt, 1e-6)
	_push(HEAD, v)
	_zpush(HEAD, (zdisp[HEAD] - zold) / maxf(dt, 1e-6))
	var k := float(DELAY) * clampf(0.01668335 / maxf(dt, 1e-6), 0.0, 1.0)
	var i0 := int(k)
	var fk := k - i0
	var w_next := head_world()   # world(i + 1): the node above was already updated this pass
	var face := Vector2(facing, 0)
	for i in range(HEAD - 1, -1, -1):
		var h: Array = hist[i + 1]
		if h.size() <= i0 + 1:
			w_next = world(i)
			continue
		var a: Vector2 = h[i0]
		var b: Vector2 = h[i0 + 1]
		var vv := a + (b - a) * fk
		disp[i] += vv * weight[i] * dt
		_push(i, vv)
		var zh: Array = zhist[i + 1]
		if zh.size() > i0 + 1:
			var zv: float = float(zh[i0]) + (float(zh[i0 + 1]) - float(zh[i0])) * (k - i0)
			zdisp[i] += zv * weight[i] * dt
			_zpush(i, zv)
		var w_i := world(i)
		ang[i] = fposmod(face.angle_to(w_next - w_i), TAU)   # = _rel_angle(world(i + 1) - world(i))
		w_next = w_i

func _zpush(i: int, v: float) -> void:
	var h: Array = zhist[i]
	h.push_front(v)
	if h.size() > HIST:
		h.pop_back()

func _push(i: int, v: Vector2) -> void:
	var h: Array = hist[i]
	h.push_front(v)
	if h.size() > HIST:
		h.pop_back()

func _rel_angle(d: Vector2) -> float:   # 0x825c0d50(d, facing): signed angle from the facing to d, wrapped to [0, 2 pi)
	return fposmod(Vector2(facing, 0).angle_to(d), TAU)

func _aim_from(from: Vector2, limit: float) -> float:   # breath sub 0 / lunge sub 2: clamp the turn, aim = facing rotated
	var d := _tp() - from if target != null else Vector2(facing, 0)
	var a := Vector2(facing, 0).angle_to(d)
	if absf(a) > limit:
		a = signf(a) * limit
	aim = Vector2(facing, 0).rotated(a).normalized()
	return a

func _think(dt: float) -> void:
	match state:
		S_INIT:
			state = S_START
		S_START:
			_osc_start()
			head.s = head.v
			head.e = _wander_target()
			head.t = 0.0
			head.d = WANDER_T
			ph_a = 0.0; ph_b = 0.0; cyc_a = 0.0; cyc_b = 0.0
			state = S_IDLE
		S_IDLE:
			_idle(dt)
			_neck(dt)
			if not _room_ok():
				last_pick = -1
				t = 0.0
			else:
				t += dt
				if t >= PICK_T:
					var p := pick()
					if p != -1:
						repeats = repeats + 1 if p == last_pick else 1
						state = S_BREATH if p == 0 else S_LUNGE
						last_pick = p
						sub = 0
					t = 0.0
		S_BREATH:
			if _breath(dt):
				state = S_IDLE
				t = -1.0   # +0xfa70 = -1 (0x821030c8)
		S_LUNGE:
			var going := _lunge(dt)
			if not frozen:
				_neck(dt)
			if not going:
				state = S_IDLE
				t = -1.0
		S_DEAD:
			_death(dt)
	_mouth_step(dt)
	parity ^= 1
	_place()

func pick() -> int:   # 0x8236bd68
	pick_w = clampf(pick_w + PICK_STEP, 0.0, 100.0)
	if rng.randf_range(0.0, 100.0) > pick_w:
		return -1
	var tab := [50.0, 50.0]   # 0x821d8168
	if last_pick != -1 and repeats > 0:
		var orig: float = tab[last_pick]
		tab[last_pick] = orig / float(repeats + 1)
		for j in 2:
			if j != last_pick:
				tab[j] += orig - tab[last_pick]
	var r := rng.randf_range(0.0, 100.0)
	pick_w = 0.0
	var acc := 0.0
	for j in 2:
		if r >= acc and r < acc + tab[j]:
			return j
		acc += tab[j]
	return -1

func _breath(dt: float) -> bool:   # 0x823697a8; returns true when done. The neck does not move meanwhile.
	match sub:
		0:
			var a := _aim_from(head_world(), BREATH_TURN)
			aim_t.v = ang_head()
			tw_start(aim_t, a, a, BREATH_AIM_T, rng)
			_mouth(0.0, 1)
			t2 = 0.0
			SePlayer.play(SE_BREATH, head_world())
			sub = 1
		1:
			t2 += dt
			tw_step(aim_t, dt)
			if t2 < BREATH_START:
				if mouth_done():
					_mouth(MOUTH_LOOP, 1)
				return false
			t2 = 0.0
			_mouth(MOUTH_OPEN, 0)
			_spray_on()
			sub = 2
		2:
			t2 += dt
			if t2 < BREATH_LEN:
				return false
			_spray_off()
			_mouth(MOUTH_OPEN, 2)
			tw_start(aim_t, 0.0, 0.0, BREATH_AIM_T, rng)
			sub = 3
			return true
	return false

func ang_head() -> float:   # +0xf990 = the head angle tween value
	return aim_t.v

func _spray_on() -> void:   # emitter 0x8249a4c8 (vt+0x6c): spread 25 deg, range 130, default 2-frame interval; on until switched off
	_spray_off()
	spray = EnemySpray.new()
	CharlotteBound.tag(spray, self)   # BS-C2: the particles copy it (Raging Fire 1865)
	spray.spread = SPRAY_SPREAD
	spray.range_px = SPRAY_RANGE
	spray.interval_frames = 2.0
	spray.lifetime = INF
	spray.dir = aim
	spray.atk = atk
	if is_solid.is_valid():
		spray.is_solid = is_solid
	spray.hit = hit   # particle wall push-out 0x8249b160
	spray.position = head_world() + aim * SPRAY_AT
	if spawn_shot.is_valid():
		spray.spawn_particle = spawn_shot
		spawn_shot.call(spray)
	elif get_parent():
		get_parent().add_child(spray)
	spray.global_position = head_world() + aim * SPRAY_AT
	spray.launch()

func _spray_off() -> void:
	if spray != null and is_instance_valid(spray):
		spray.dead = true
		spray.queue_free()
	spray = null

func _lunge(dt: float) -> bool:   # 0x82369d90; returns false when done
	var head_done := tw_step(head, dt)
	tw_step(aim_t, dt)
	tw_step(spd_a, dt)
	tw_step(amp_a, dt)
	tw_step(spd_b, dt)
	tw_step(amp_b, dt)
	_osc_step(dt)
	match sub:
		0:
			tw_start(amp_a, LUNGE_AMP, LUNGE_AMP, LUNGE_WIND, rng)
			tw_start(spd_a, PI, PI, LUNGE_WIND, rng)
			tw_start(amp_b, 0.0, 0.0, LUNGE_WIND, rng)
			_mouth(0.0, 1)
			chomps = 0
			sub = 1
		1:
			if m_time < MOUTH_OPEN:
				return true
			_mouth(MOUTH_OPEN, 2)
			sub = 2
		2:
			if not mouth_done():
				return true
			chomps += 1
			if chomps < LUNGE_CHOMPS:
				_mouth(0.0, 1)
				sub = 1
				return true
			var a := _aim_from(position + base[0] + disp[0], LUNGE_TURN)
			aim_t.v = ang_head()
			tw_start(aim_t, a, a, WANDER_T, rng)
			head.s = head.v
			head.e = base[0] + aim * LUNGE_COIL
			head.t = 0.0
			head.d = WANDER_T
			tw_start(amp_a, AMP_A.x, AMP_A.x, WANDER_T, rng)   # amplitude -> 50 (0x821c4524) over 1.0 s (f3 reloaded at 0x8236a6a4)
			tw_start(spd_a, 0.5 * PI, 0.5 * PI, WANDER_T, rng)
			sub = 3
		3:
			if head_done:
				sub = 4
				t = 0.0
		4:
			t += dt
			if t < LUNGE_WIND:
				return true
			frozen = true
			_strike_setup()
			ph_a = 0.0; ph_b = 0.0
			for ch in [amp_a, spd_a, amp_b, spd_b]:
				tw_start(ch, 0.0, 0.0, 0.0, rng)
			_mouth(0.0, 1)
			sub = 5
		5:
			if m_time >= MOUTH_OPEN:
				_mouth(MOUTH_OPEN, 0)
			if _strike_step(dt):
				return true
			sub = 6
			t = 0.0
		6:
			if m_time >= MOUTH_OPEN:
				_mouth(MOUTH_OPEN, 0)
			t += dt
			if t < STRIKE_HOLD:
				return true
			# The inline node reset (0x8236a0a8..0x8236a170) zeroes only the z lane and empties the histories: x and y of every node stay where the strike left them.
			# The head tween restarts from the strike tip (+0xf960, 0x8236a1b8..0x8236a238), so the head glides to its next wander point in 1.0 s.
			head.v = strike[HEAD].v - position
			base[HEAD] = head.v
			disp[HEAD] = Vector2.ZERO
			for i in NODES:
				zdisp[i] = 0.0
				hist[i] = []
				zhist[i] = []
			frozen = false
			_mouth(MOUTH_OPEN, 2)
			_new_wander()
			tw_start(aim_t, 0.0, 0.0, WANDER_T, rng)   # 1.0 s (f3 = 0x82102fdc at 0x8236a210, the head tween length too)
			_osc_start()
			cyc_a = 0.0; cyc_b = 0.0
			sub = 7
			return false
	return true

func _strike_setup() -> void:   # 0x8236b5d8: every node from where it is to root + aim x i x width x 0.65 in 0.2 s
	var root := position + base[0]
	var f5 = sf.get_meta("frames")[5]
	var step := float(f5.w) * STRIKE_K
	for i in NODES:
		var ch: Dictionary = strike[i]
		ch.v = world(i)
		ch.s = ch.v
		ch.e = root + aim * (i * step)
		ch.t = 0.0
		ch.d = STRIKE_T

func _strike_step(dt: float) -> bool:   # 0x8236b2e0: true while the nodes still move
	var moving := true
	for i in range(HEAD, -1, -1):
		if tw_step(strike[i], dt):
			moving = false
		disp[i] = strike[i].v - position - base[i]
		if i < HEAD:
			ang[i] = _rel_angle(world(i + 1) - world(i))
	return moving

func _death(dt: float) -> void:   # 0x8236a858
	_head_step(dt)
	match sub:
		0:
			_fling_head()
			pivot.visible = false
			death_i = HEAD - 1
			death_t = DEATH_STEP
			sub = 1
		1:
			if death_i >= 0:
				death_t += dt
				if death_t >= DEATH_STEP:
					death_t = 0.0
					SePlayer.play(SE_POP, world(death_i))
					_explode(world(death_i), 0.1, float(sf.get_meta("frames")[5].w), 10)
					shown[death_i] = false
					death_i -= 1
			# Contact count gates the head independently of the neck clock.
			if hits >= 2:
				var at := _head_c if _head_live else head_world()   # the piece's own point (+0x278, 0x8236aa08), not the neck's end
				SePlayer.play(SE_POP, at)
				_explode(at, 0.2, float(sf.get_meta("frames")[5].w) * 1.5, 30)
				_drop_head()
				visible = false
				removed = true
				sub = 2

# Explosion 0x8236bf18(dur, radius, pos, count): SE 0x38 and a burst emitter 0x82228780 whose objects are 0x8222d5f8 effects, anim 6 + rand(0..3) of p_com00
# (ani_fire06..09, played once). Node: 0.1 s, radius = frame 5 width (+0xfa58), 10 objects; the last at the head: 0.2 s, 1.5 x radius, 30 objects.
func _explode(at: Vector2, dur: float, radius: float, n: int) -> void:
	var par := get_parent()
	if par == null:
		return
	var r := rng   # the burst can outlive the dragon
	FxBurst.start(par, at, radius, dur, n, func(p: Vector2) -> void:
		FxSprite.front(FxSprite.spawn(par, 6 + r.randi_range(0, 3), p)))   # layer 5 (0x8236bf18)

func _fling_head() -> void:
	var par := get_parent()
	if par == null or spr.sprite_frames == null:
		return
	spr.stop()
	spr.animation = "a001"
	spr.frame = 0   # the piece is always OPD frame 0 (load 0x82368428: part +0xf8[1]), whatever the mouth shows
	var d := Debris.afterimage(par, spr, INF, 1.0)   # full alpha until the second contact clears the slots (+0x24c = 0)
	if d == null:
		return
	d.rotation = pivot.global_rotation
	d.z_index = DrawOrder.DEBRIS
	# Death 0x8236a858 sub 0: every part of the head frame (+0xf8[1]) goes through 0x82247d00(spin frand(-2 pi, 2 pi), restitution 0.6, launch vector (0, -150)):
	# up at 150 px/s. The same routine sets the integrator's gravity +0xf354 = 280 (0x8236acf8 / 0x8236ad00, 0x821dfbcc), so it falls back.
	d.vel = Vector2.ZERO   # the slot below moves it (EnemyParts.step), not Debris.step
	d.gravity = 0.0
	d.spin = 0.0
	_head_deb = d
	_head_v = Vector2(0.0, -150.0)
	_head_spin = rng.randf_range(-TAU, TAU)
	_head_c = d.global_position + d.offset + d.texture.get_size() * 0.5
	_head_live = true

func _drop_head() -> void:
	_head_live = false
	if is_instance_valid(_head_deb):
		_head_deb.queue_free()
	_head_deb = null

# The flung head piece through the base part integrator 0x82247fd0; every contact calls the hook.
func _head_step(dt: float) -> void:
	if not _head_live:
		return
	var r := EnemyParts.step(hit, _head_c, _head_v, _head_spin, HEAD_REST, HEAD_GRAV, dt)
	if is_instance_valid(_head_deb):
		_head_deb.global_position += r.pos - _head_c
		_head_deb.rotation += float(r.spin) * dt
	_head_c = r.pos
	_head_v = r.vel
	_head_spin = r.spin
	if r.contact:
		_on_part_contact()

# Part-contact hook vt+0xa4 0x823694e8 (PH-2): SE 0x72 at body part 0 and +0xfcf8 + 1 on every contact of a head piece (not on a hit: vt+0x84 is the base stub).
func _on_part_contact() -> void:
	SePlayer.play(0x72, position)
	hits += 1

# Neck batch 0x8236c1d8 (listing): nodes 0..17 each draw ONE quad = OPD frame 5's rect (its offset ox, oy .. + w, h, from 0x823d7000)
# rotated by the node angle x -facing about the node point, then x mirrored by the facing (y not): a left-facing neck is the
# right-facing one mirrored, not turned 180 deg.
func _place() -> void:   # draw 0x82368ea0 / neck batch 0x8236c1d8
	if pivot.get_parent() == null:
		return
	pivot.position = head_world() - position
	pivot.rotation = ang_head()   # signed angle from the facing: the same world turn for both facings
	var fs := -1.0 if facing < 0 else 1.0
	_depth_order()
	var here := position + base[0] + disp[0]
	for i in NODES:
		var h: Node2D = neck[i]
		h.position = here - position
		if h.scale.x != fs:
			h.scale.x = fs
		var a: float = pivot.rotation
		if i < HEAD:
			var nxt := position + base[i + 1] + disp[i + 1]   # == world(i + 1)
			a = (nxt - here).angle()
			here = nxt
		else:
			here = Vector2.ZERO
		h.rotation = a + PI if fs < 0.0 and i < HEAD else a
		var vis: bool = shown[i] and i < HEAD
		if h.visible != vis:
			h.visible = vis

# Draw depth (0x82368ea0 / 0x8236c058 / 0x82369d90): the head part draws at base - z (base + 1.8 in state 4) + id x 0.001 in layer 5, the neck batch at
# base + id x 0.001 in layer 5 (submitted after the head: it wins a tie), so the head is in front of the neck only while z < 0 or in state 4. Inside the
# batch the 18 quads are drawn in +0xfd10 order: node indices sorted by z (lane 2 of position + displacement, positions have z 0), largest first
# (back to front), every frame except state 4, where the order is the plain index order.
func _depth_order() -> void:
	if zdisp.size() < NODES or neck.size() < HEAD:
		return
	var order: Array = range(HEAD)
	if state != S_LUNGE:
		# Insertion sort from the last order (nearly sorted): the comparator (z descending, then index) is a total order, so the
		# result equals the old sort_custom one; children are only moved when the order changed.
		if draw_order.size() == HEAD:
			order = draw_order.duplicate()
		for k in range(1, HEAD):
			var v: int = order[k]
			var zv: float = zdisp[v]
			var j := k - 1
			while j >= 0:
				var u: int = order[j]
				if zdisp[u] > zv or (zdisp[u] == zv and u < v):
					break
				order[j + 1] = u
				j -= 1
			order[j + 1] = v
	var changed := draw_order != order
	draw_order = order
	if changed or _order_dirty:
		_order_dirty = false
		for k in order.size():
			move_child(neck[order[k]], k)
	pivot.z_index = 1 if (state == S_LUNGE or zdisp[HEAD] < 0.0) else -1

func boxes() -> Array:   # head frame boxes around node 18 (unrotated)
	var out := []
	_ensure_init()
	if base.size() <= HEAD or disp.size() <= HEAD:
		return out   # a puppet before the host's first chain snapshot
	var px := _pivot_x()
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, head_world(), facing != art_dir, px, origin_shift))
	return out

func neck_boxes() -> Array:   # 0x823690c0: nodes 0, 4, 8, 12, 16 and 2, 6, 10, 14 on alternate frames, the 16x16 segment box
	var out := []
	_ensure_init()
	if shown.size() < 18 or base.size() < 18:
		return out
	var j := parity
	for n in range(0, 18, 2):
		if (n >> 1) % 2 == j and shown[n]:
			out.append(Rect2(world(n) - Vector2(8, 8), Vector2(16, 16)))
	return out

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags := 0x40000009) -> float:
	if removed or not visible or hp <= 0.0:
		return 0.0
	if HitCheck.any(contact_boxes(), player_rect):
		return CvDamage.enemy_hits_player(atk, flags, player_def, player_mnd, player_max_hp, p_resist)
	if HitCheck.any(neck_boxes(), player_rect):
		return CvDamage.enemy_hits_player(float(int(atk * NECK_ATK)), 0x40000001, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

func _on_death() -> void:   # OnDeath 0x82369488: fire emitter off, +0xfcec -> state 5
	_spray_off()
	state = S_DEAD
	sub = 0

func _reset() -> void:
	hits = 0
	_head_live = false
	_spray_off()
	position = spawn_pos
	pivot.visible = true
	frozen = false
	t = 0.0
	pick_w = 0.0
	last_pick = -1
	_init_state()

func _exit_tree() -> void:
	_spray_off()
	_drop_head()   # the piece has no life of its own
