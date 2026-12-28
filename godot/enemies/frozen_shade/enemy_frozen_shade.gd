# Frozen Shade ("oferia") per docs/enemies/oferia.md. Think 0x82340ec8 (state +0xf3a4, sub +0xf568), vt+0x6c 0x82340788 (needles / breath).
# States: 0 init, 1 hover, 2 turn, 3 ice needles, 4 breath, 6 death, 7 gone. OPD anims: 0 float, 1 breath wind-up, 2 breath loop, 3 breath end, 4 turn.
class_name EnemyFrozenShade extends EnemyBase
const S_INIT := 0
const S_HOVER := 1
const S_TURN := 2
const S_NEEDLE := 3
const S_BREATH := 4
const S_DEAD := 6
const S_GONE := 7
const SPEED_MAX := 20.0        # +0xf578 grows 0.1 per frame up to 20 (0x820f8cdc, 0x821037d8)
const SPEED_STEP := 0.1
const BOB_K := Vector2(0.7, 1.0)   # vel = speed x frand(0.7, 1) x (sin t, cos t) (0x82103bc8)
const NEAR := Vector2(200, 100)    # 0x8224eeb8(-200, -100, 200, 100) (0x821c0694, 0x821d8780, 0x821d7aa4, 0x821c4464)
const PULL := 0.15             # in range: vel.y += (target.y - body.y) x 0.15, x untouched (0x821c448c; listing 0x82341aa4..0x82341ba0)
const HOME := 0.1              # out of range: vel += unit(spawn - body) x speed x 0.1 (0x821f8b70; listing 0x82341ba4..0x82341dc8)
const TURN_BOX := Vector3(200, -100, 100)   # 0x8224f0f8(200, -100, 100): |dx| <= 200, dy in [-100, 100]
const ATTACK_BOX := Vector3(200, -10, 40)   # 0x8224f0f8(200, -10, 40) (0x821c123c, 0x821d8f34)
const TURN_DAMP := 0.95        # state 2: speed x 0.95 per frame (0x821ca2b4)
const NEEDLE_DECEL := 1.0      # state 3 sub 0: speed -> [-1, 1] by 1 per frame (0x82102fdc)
const NEEDLE_REST := 5.0       # state 3 sub 3: back to hover after 5 s (0x821d8700)
const BREATH_DECEL := 0.2      # state 4 sub 0: speed -> [-0.2, 0.2] by 0.2 per frame (0x82103d38)
const BREATH_TICK := 186       # state 4 sub 1 -> breath after anim tick 186 (0xba)
const BREATH_TIME := 2.0       # vt+0x6c sub 3: 2 s (0x821d8f38)
const RECOIL := 20.0           # breath: speed 20 backwards, -0.1 and -1 per frame (0x820f8cdc, 0x821037d8, 0x82102fdc)
const SPRAY_SPREAD := 0.5235988   # emitter 0x8249a4c8 spread pi/6 (0x821d7a9c), range 60 (0x821c3000), interval 2 frames
const SPRAY_RANGE := 60.0
const SPRAY_MOUTH := Vector2(5.0, -7.0)   # vt+0x6c state 4 sub 2: emitter at part 0 point + (5 x dir, -7) (0x821d8700, 0x821f9080), aimed (dir, 0)
const NEEDLE_AT := Vector2(30.0, 0.0)     # vt+0x6c state 3: spawner at part 0 point + (30 x dir, 0) (0x821bfa84, 0x821f8ad0; listing 0x82340c90..0x82340dd8)
const BODY := Vector2(0, -20)  # body box centre above the anchor (frame 0 box 60,56,8,40, anchor = feet (64,96), INFERRED)
const POINT := Vector2(0, -30) # part 0 point = exe position = frame pivot (64, 66) on every body frame (OPD); the Godot anchor is the feet (64, 96)
# Death mist (vt+0xb0 0x82342290, called by Think in states 6 sub 1 and 7): parts 1..15 of the body list (load 0x823402f8: anim 5, frames 22..29,
# 2 ticks each, pivot (0, 0)), records at +0xf3a8 (0x1c B: x, y, vx = 0, vy, -, t, state byte). CONFIRMED values.
const MIST_N := 15
const MIST_FRAME0 := 22
const MIST_R := 15.0           # spawn on the lower half circle: point + (0, 30) + 15 (cos a, sin a), a = frand(0, 180) deg (0x821c4528, 0x821f8b50)
const MIST_VY := Vector2(0.3, 1.2)   # state 0, every frame: vy = -frand(0.3, 1.2) px / frame (0x821c1240, 0x821c0710)
const MIST_SPAWN_T := 80.0     # spawn only while the death clock +0xf56c < 80 (0x821d64d0), chance 1 in 20 per frame
const MIST_SCALE := 0.8        # scale 0.8 + frand(-0.2, 0.2) (vt+0x50; 0x821c497c, 0x821d89dc / 0x82103d38)
const MIST_RISE := 1.0 / 30.0  # state 1: y += vy - t / 30 per frame (0x821df820)
const DEATH_FRAMES := 100.0    # state 6: t += 60 dt; > 100 -> gone (0x821c4464)
const SE_BREATH := 0x46        # SE_EN_FROZEN_BREATH
const SE_OUT := 0x47           # SE_EN_FROZEN_OUT
const SE_TAME := 0x48          # SE_EN_FROZEN_TAME (breath wind-up)

var sub := 0                   # +0xf568
var t := 0.0                   # +0xf56c
var speed := 0.0               # +0xf578
var flick := 0.0               # +0xf584 alpha clock
var seen := false              # +0xf598
var recoil_dir := 1.0          # +0xf55c
var spray: EnemySpray = null
var spawn_shot: Callable = Callable()
var mist: Array = []           # [{spr, pos, vy, t, st}] per part 1..15
var mist_ticks := 0.0          # anim 5 clock (all parts start together at load; loop INFERRED from the part ctor +0x1c = 1)
var melt: FrozenShadeMelt = null   # the death frame part +0xf8[0] (frame 0), drawn as the melting 1 x 2 grid in state 6

func _ready() -> void:
	origin_shift = Vector2(-64, -96)
	position -= POINT   # set.dat x / y is the exe position (+0x58) = the frame pivot (64, 66); the Godot anchor is the feet, 30 px lower
	_make_mist()

func _make_mist() -> void:   # load 0x823402f8: 15 more body parts on anim 5, hidden (vt+0x20(0))
	for i in MIST_N:
		var m := Sprite2D.new()
		m.centered = false
		m.offset = Vector2(-4, -4)   # frames 22..29: 8 x 8 at (-4, -4), pivot (0, 0)
		m.visible = false
		add_child(m)   # body list +0x108 draws after +0xf8; parts 1..15 after the body part 0
		mist.append({"spr": m, "pos": Vector2.ZERO, "vy": 0.0, "t": 0.0, "st": 0})

func _init_state() -> void:   # state 0 (Think): anim 0, t = frand(0, pi/2), state 1
	# Init 0x823403b0: part vt+0xb0(5) on every part = render layer 5 (SRN2D_FRONT), in front of the players. Set here, not in _ready: the
	# stage calls setup() after add_child, and EnemyBase.setup resets z_index to the enemy band.
	z_index = DrawOrder.FRONT
	play(0, true)
	t = rng.randf_range(0.0, PI / 2.0)
	state = S_HOVER
	sub = 0

func _point() -> Vector2:   # 0x822400e0(this, 0, 0): body part 0 point = the exe position
	return position + POINT

func _tp() -> Vector2:   # +0x60 copied to +0xf54c at the top of Think: the target player's body middle
	return target.target_point() if target.has_method("target_point") else target.position

func _same_room(tp: Vector2) -> bool:   # the box tests also need the same room id (0x823c3150)
	return hit == null or hit.room_px(_point()) == hit.room_px(tp)

# 0x8224f0f8(w, y0, y1, me = part 0 point, target point): |dx| <= w, dy in [y0, y1], same room.
func _in_box(b: Vector3, side := 0) -> bool:   # 0x8224f0f8: side +1 = in front only, -1 = behind only, 0 = either
	if target == null:
		return false
	var tp := _tp()
	var d := tp - _point()
	if side != 0 and d.x * facing * side < 0.0:
		return false
	return absf(d.x) <= b.x and d.y >= b.y and d.y <= b.z and _same_room(tp)

func _near() -> bool:   # 0x8224eeb8(-200, -100, 200, 100) around the part 0 point
	if target == null:
		return false
	var tp := _tp()
	var d := tp - _point()
	return absf(d.x) <= NEAR.x and absf(d.y) <= NEAR.y and _same_room(tp)

func _think(dt: float) -> void:
	_wrapped = spr.animation == "a000" and _last_anim == "a000" and spr.frame < _last_step   # a long frame can skip frame 0's start
	_last_anim = spr.animation
	_last_step = spr.frame
	# Think head: alpha = sin(clock) x 51 + 153 (0x821dfc44, 0x821dfe90): a 102..204 shimmer. CONFIRMED.
	if state != S_DEAD and state != S_GONE:
		spr.modulate.a = (sin(flick) * 51.0 + 153.0) / 255.0   # body part 0 colour (vt+0x8c); the mist parts keep their own
	flick += dt
	match state:
		S_HOVER:
			if speed < SPEED_MAX:
				speed += SPEED_STEP * dt * 60.0
			var k := rng.randf_range(BOB_K.x, BOB_K.y)
			vel = Vector2(cos(t), sin(t)) * speed * k   # x 0x82755460 = cos, y 0x82755380 = sin
			if _near():
				seen = true
				vel.y += (_tp().y - _point().y) * PULL   # height only: it matches the player's height, not x
			else:
				var home := spawn_pos - position
				if home.length() > 0.5:
					vel += home.normalized() * speed * HOME
			# listing 0x82341dd8..0x82341f1c: turn when the player is in the box on the far side (side 0 facing right / 2 facing left);
			# then, independently, at the end of an anim 0 loop (+0x4a clear) the attack roll with the box in front (side = facing).
			if _in_box(TURN_BOX, -1):
				state = S_TURN
				play(4, false)
			if anim_finished() or _loop_done():
				if _in_box(ATTACK_BOX, 1):
					var r := rng.randi_range(0, 4)   # rand(0, 5): 1 -> needles, 2 -> breath
					if r == 1:
						t = 0.0; state = S_NEEDLE; sub = 0
					elif r == 2:
						t = 0.0; state = S_BREATH; sub = 0
			t += dt
		S_TURN:
			speed *= pow(TURN_DAMP, dt * 60.0)
			vel = vel.normalized() * minf(vel.length(), speed) if vel.length() > 0.0 else Vector2.ZERO
			if anim_finished():
				facing = -facing
				play(0, true)
				state = S_HOVER
		S_NEEDLE:
			match sub:
				0:
					speed = move_toward(speed, clampf(speed, -NEEDLE_DECEL, NEEDLE_DECEL), NEEDLE_DECEL * dt * 60.0)
					vel = vel.normalized() * absf(speed) if vel.length() > 0.0 else Vector2.ZERO
					if absf(speed) <= NEEDLE_DECEL:
						sub = 1
				1:
					vel = Vector2.ZERO
					t = 0.0
					sub = 2
				2:
					_needles()
					sub = 3
				3:
					if t > NEEDLE_REST:
						play(0, true)
						state = S_HOVER
						sub = 0
						t = 0.0
					t += dt
		S_BREATH:
			match sub:
				0:
					speed = move_toward(speed, 0.0, BREATH_DECEL * dt * 60.0)
					vel = vel.normalized() * absf(speed) if vel.length() > 0.0 else Vector2.ZERO
					if absf(speed) <= BREATH_DECEL:
						vel = Vector2.ZERO
						play(1, false)
						recoil_dir = -facing
						speed = RECOIL
						t = 0.0
						SePlayer.play(SE_TAME, position)
						sub = 1
				1:
					if _tick() > BREATH_TICK:
						sub = 2
					t += dt
				2:
					SePlayer.play(SE_BREATH, position)
					SePlayer.play_cue("VX_FROZEN_ATK", position)
					_breath()
					t = 0.0
					sub = 3
				3:
					if speed > 0.0:
						speed = maxf(speed - (SPEED_STEP + 1.0) * dt * 60.0, 0.0)
					vel = Vector2(recoil_dir * speed, 0.0)   # the emitter stays where it was placed (sub 3 never moves it)
					t += dt
					if t > BREATH_TIME:
						_drop_spray()
						play(3, false)
						sub = 4
					elif anim_finished():
						play(2, true)
				4:
					vel = Vector2.ZERO
					if anim_finished():
						play(0, true)
						state = S_HOVER
						sub = 0
		S_DEAD:
			vel = Vector2.ZERO
			if sub == 0:   # SE + cue, t = k = 0, vel 0, the death part shown and flipped by the facing (drawn only through vt+0x14 in sub 1)
				SePlayer.play(SE_OUT, position)
				SePlayer.play_cue("VX_FROZEN_OUT", position)
				t = 0.0
				_make_melt()
				sub = 1
			else:   # sub 1: the body part hidden, the death part melts (FrozenShadeMelt), the mist runs; t > 100 -> state 7 (death part hidden)
				spr.visible = false
				t += dt * 60.0
				if melt != null:
					melt.visible = true
					melt.step(dt)
				_mist_step(dt)
				if t > DEATH_FRAMES:
					state = S_GONE
					if melt != null:
						melt.visible = false
		S_GONE:   # state 7: part 0 hidden, vt+0xb0 every frame (no new puffs: t > 80); the class never removes itself, Godot does once the mist is out
			_mist_step(dt)
			if mist.all(func(m) -> bool: return m.st == 0):
				visible = false
				removed = true

# vt+0xb0 0x82342290, per part i = 1..15, per frame (values above):
# st 0: hidden, vy re-rolled; 1 in 20 (rand(0, 20) == 0) while t < 80 -> st 1, age 0, placed on the half circle, scale set.
# st 1: shown, y += vy - age / 30, alpha = min(int(age + 1) x 20, 255); rand(0, 10) > 5 and age > 20 -> st 2, age 0. age += 1.
# st 2: y += vy, age += 1, alpha = 255 - int(rand(1, 10) + age) x 10; at <= 0 hidden and, for parts 1..5 or rand(0, 100) < 20, st 0.
func _mist_step(dt: float) -> void:
	var f := dt * 60.0
	mist_ticks += f
	var fr := MIST_FRAME0 + int(mist_ticks / 2.0) % 8
	for i in MIST_N:
		var m: Dictionary = mist[i]
		var s: Sprite2D = m.spr
		match int(m.st):
			0:
				s.visible = false
				m.vy = -rng.randf_range(MIST_VY.x, MIST_VY.y)
				if rng.randi_range(0, 19) == 0 and t < MIST_SPAWN_T:
					m.st = 1
					m.t = 0.0
					var a := deg_to_rad(rng.randf_range(0.0, 180.0))
					m.pos = POINT + Vector2(0, 30) + Vector2(cos(a), sin(a)) * MIST_R
					var k := MIST_SCALE + rng.randf_range(-0.2, 0.2)
					s.scale = Vector2(k, k)
			1:
				s.visible = true
				m.pos.y += (m.vy - m.t * MIST_RISE) * f
				if rng.randi_range(0, 9) > 5 and m.t > 20.0:
					m.t = 0.0
					m.st = 2
				var a1 := mini(int(m.t + 1.0) * 20, 255)
				m.t += f
				s.modulate.a = a1 / 255.0
			2:
				m.pos.y += m.vy * f
				m.t += f
				var a2 := 255 - int(rng.randi_range(1, 9) + m.t) * 10
				if a2 > 0:
					s.modulate.a = a2 / 255.0
				else:
					s.modulate.a = 0.0
					s.visible = false
					if i < 5 or rng.randi_range(0, 99) < 20:
						m.st = 0
		s.position = m.pos
		if asset_dir != "" and int(s.get_meta("fr", -1)) != fr:
			s.texture = OpdLoader.held("%s/frames/%03d.png" % [asset_dir, fr])
			s.material = spr.material
			s.set_meta("fr", fr)

var _last_anim := ""
var _last_step := 0
var _wrapped := false

func _loop_done() -> bool:   # the looping float anim 0 passed its end this frame (part byte +0x4a clear; INFERRED: the step index wrapped)
	return _wrapped

func _needles() -> void:   # vt+0x6c state 3: spawner 0x824cfba0(owner, pos, flip, 1) at part 0 point + (30 dir, 0): 4 needles circling there, then flying ahead
	var s := CharlotteIceNeedle.make_spawner(facing, atk, _point() + Vector2(NEEDLE_AT.x * facing, NEEDLE_AT.y), Callable(), func(n) -> void:
		n.atk = atk
		CharlotteBound.tag(n, self)   # BS-C2: Ice Needle 1868
		if is_solid.is_valid():
			n.is_solid = is_solid
		_add_shot(n))
	s.needle_cls = EnemyIceNeedle
	_add_shot(s)

func _breath() -> void:   # vt+0x6c state 4 sub 2: the spray emitter 0x8249a4c8 (Spittle Bone class), dir (facing, 0), interval 2, damage ATK
	spray = EnemySpray.new()
	spray.kind = 1   # ctor r9 = 1 (0x82340e9c): no SE 0x6c; instead 0x8249ab60 puts a p_com00 smoke puff (0x8222dd18) every 100 frames (EnemySpray._smoke_puff)
	spray.lifetime = INF   # enemy owner: no 1 s limit (0x8249a9f8); sub 3 stops it after 2 s
	spray.spread = SPRAY_SPREAD
	spray.range_px = SPRAY_RANGE
	spray.interval_frames = 2.0
	spray.atk = atk
	spray.dir = Vector2(facing, 0.0)
	spray.is_solid = is_solid
	spray.hit = hit   # particle wall push-out 0x8249b160
	if spawn_shot.is_valid():
		spray.spawn_particle = func(p) -> void: spawn_shot.call(p)
	_add_shot(spray)
	spray.global_position = _point() + Vector2(SPRAY_MOUTH.x * facing, SPRAY_MOUTH.y)
	spray.launch()

func _add_shot(s: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent():
		get_parent().add_child(s)

func _make_melt() -> void:
	if melt != null and is_instance_valid(melt):
		melt.queue_free()
	melt = FrozenShadeMelt.new()
	melt.setup(sf.get_meta("frames")[0], asset_dir, spr.material)
	melt.flip = facing != art_dir
	melt.position = POINT   # the grid sits on the part point = the exe position (frame pivot), 30 px above the Godot anchor
	melt.visible = false
	add_child(melt)
	move_child(melt, 0)   # +0xf8 draws before the +0x108 list (body, mist)

func _on_death() -> void:   # OnDeath 0x82341f98: rewards, state 6 (unless already 6), emitter stopped (+0x170 = 0)
	state = S_DEAD
	sub = 0
	_drop_spray()

func _drop_spray() -> void:
	if spray != null and is_instance_valid(spray):
		spray.dead = true
		spray.queue_free()
	spray = null

# Driver 0x82340728: base driver, then while petrified (+0x220) the emitter is dropped (+0x17 = 1).
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified:
		_drop_spray()

func _exit_tree() -> void:   # destructor 0x82340228: the emitter is dropped
	_drop_spray()

func _reset() -> void:
	if melt != null and is_instance_valid(melt):
		melt.queue_free()
	melt = null
	spr.visible = true
	position = spawn_pos
	speed = 0.0
	_init_state()
