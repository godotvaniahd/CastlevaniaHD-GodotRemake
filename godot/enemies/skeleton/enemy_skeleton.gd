# Skeleton ("ya_skl"), docs/enemies/ya_skl.md (checklist 2026-11-02). States (+0xf3a4): 0 idle, 1 turn, 2 walk, 3 throw, 4 fall, 5 death, 6 gone.
# Anims: 0 A_SKEL_0 walk, 1 A_SKEL_1 throw, 2 A_SKEL_2 idle; the fall pose is OPD frame 22 (frame part 0x16), the death parts frame 31 (0x1f).
# Hooks: spawn_bone Callable(EnemyBone). Think 0x8236d278, walk 0x8236e140, bone 0x8236d030, OnDeath 0x8236da80.
class_name EnemySkeleton extends EnemyBase
const S_IDLE := 0
const S_TURN := 1
const S_WALK := 2
const S_THROW := 3
const S_FALL := 4
const S_DEAD := 5
const S_GONE := 6
const SPEED := 45.0          # 0x821d8028
const WAKE_DIST := 160.0     # 0x821be488: 2D distance between the target point (+0x60) and the position (+0x58)
const GIVE_UP := 256.0       # 0x821d9a34, 2D distance
const NEAR := 64.0           # |dx| <= 64: stop + retreat
const FAR := 128.0           # |dx| <= 128: throw window
const THROW_VY := -179.6     # 0x821dffd8
const THROW_VX_SUB := 20.0   # 0x820f8cdc
const PIVOT_Y := 77.0        # every frame 0..13 / 21..31: pivot (69, 77); the body box ends at canvas y 96 = 19 px below it (the Godot position is the feet)
const FEET_BELOW := 19.0
const BODY_RECT := [-5, -18, 3, 19]   # 0x82243b08(this, 0): box 0 of frame 0 (64, 59, 8 x 37) - pivot (69, 77), unflipped (same frames as EnemyNovaSkeleton)
const PIVOT_X := 69.0
const FALL_FRAME := 22
const DIE_FRAME := 31
# frame 31 "skl_dead": 6 parts [canvas x, y, w, h] (OPD); the exe loop knows part 4 as the skull (0x8236d278 state 5, bounce callback 0x8236d9a0)
const DIE_PARTS := [[63, 73, 8, 24], [55, 70, 12, 8], [58, 60, 16, 16], [62, 62, 16, 16], [57, 57, 10, 10], [72, 77, 8, 18]]
const SKULL := 4
const GRAVITY := 400.0       # +0xf354 = 0x821eb7e0 (OnDeath), read by the part integrator 0x82247fd0
const REST_PART := 0.5       # restitution (f2 of 0x82247d00) of parts 0..3 / 5: 0x82103838
const REST_SKULL := 0.75     # 0x82103380
const DEATH_DELAY := 1.0     # +0xf400: nothing else happens (also no skull burst) for 1 s
const SKULL_LIMIT := 5.0     # +0xf41c clock: forces the burst (0x821d8700)

var spawn_bone: Callable = Callable()
var throw_dist := 96.0       # +0xf3b4
var walk_t := 0.0            # +0xf3b0
var away_on := false         # +0xf3b8: retreat / cooldown window
var away_t := 0.0            # +0xf3a8
var away_len := 0.0          # +0xf3ac
var stop_on := false         # +0xf40d: walk suspended
var stop_t := 0.0            # +0xf410
var thrown := false          # +0xf3b9
var halted := false          # +0xf3ba
var throw_t := 0.0
var parts: Array = []        # death parts [sprite, velocity, spin, alpha, fade step, restitution, contacts]
var die_clock := 0.0         # +0xf41c
var die_delay := 0.0         # +0xf400
var skull_flag := false      # +0xf414
var skull_t := 0.0           # +0xf418
var _hit_power := 0.0        # +0x1cc: the attack object's +0x18 knock speed (floor 0), written by the hit routine 0x82246df0
var _hit_dir := Vector2.ZERO # +0x1b4: unit(attacking region +0x20 vector), or unit(victim centre - attacker centre) (0x823c7010) when that is zero
var hit_from := Vector2.INF  # HitCheck.mark_attack: attacker region centre of the coming hit
var hit_knock := 0.0         # the attack object's +0x18 (weapon rec +0x0c, skill / subweapon |o08|)
var hit_vec := Vector2.ZERO  # the attacking region's +0x20 vector

func _init() -> void:
	origin_shift = Vector2(-PIVOT_X, -(PIVOT_Y + FEET_BELOW))   # frame pivot = the exe position; Godot position = feet (box bottom, 19 px lower)
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame) on the exe point
	exe_pt = Vector2(0.0, -FEET_BELOW)

func _pivot_x() -> float:   # the sprite and the boxes mirror about the pivot (the exe position)
	return 0.0

func _pt() -> Vector2:   # +0x58: the exe position = the frame pivot
	return position + Vector2(0.0, -FEET_BELOW)

func _tp() -> Vector2:   # +0x60: the target player's body middle
	if target == null:
		return _pt()
	return target.target_point() if target.has_method("target_point") else target.position

func _dist() -> float:   # 0x824f19d0
	return (_tp() - _pt()).length()

func _init_state() -> void:   # Load 0x8236cdb8 (throw distance), Init 0x8236ce48
	throw_dist = 96.0 + rng.randf_range(-16.0, 16.0)
	exe_terrain.register_rect(BODY_RECT[0], BODY_RECT[1], BODY_RECT[2], BODY_RECT[3])   # Init 0x8236ce48 -> 0x82243b08(this, 0); Load sets +0x11d (gravity_on)
	_idle()

func _idle() -> void:
	vel = Vector2.ZERO
	play(2, true)
	state = S_IDLE

func _think(dt: float) -> void:
	if state != S_DEAD and state != S_GONE and exe_terrain.registered:
		if exe_terrain.in_air:   # 0x82240348(this, 1, 0) = +0x126; the fall itself is the base collision (EnemyTerrain.resolve)
			if state != S_FALL:
				state = S_FALL
				show_frame(FALL_FRAME)
			return
		if state == S_FALL:
			vel = Vector2.ZERO
			walk_t = 0.0
			play(2, true)
			state = S_IDLE
	match state:
		S_IDLE:
			if target != null and _dist() < WAKE_DIST:
				state = S_TURN
		S_TURN:   # vel = (+-1, 0) x 45 toward the target, anim 0, face along it
			vel = Vector2(signf(_tp().x - _pt().x) * SPEED, 0.0)
			play(0, true)
			if vel.x != 0.0:
				facing = 1 if vel.x > 0.0 else -1
			state = S_WALK
		S_WALK:
			if stop_on:
				stop_t -= dt
				if stop_t <= 0.0:
					stop_t = 0.0
					stop_on = false
			else:
				_walk(dt)
		S_THROW:
			_throw(dt)
		S_DEAD:
			_dying(dt)
		S_GONE:
			removed = true
			visible = false

# Walk 0x8236e140. dir = +1 toward the target, -1 away; every branch ends in vel = (sign(dx) x dir x 45, 0) and "face the target".
func _walk(dt: float) -> void:
	walk_t += dt
	if away_on:
		away_t += dt
		if away_t > away_len:
			away_on = false
	if _dist() > GIVE_UP:
		walk_t = 0.0
		exe_terrain.air_t = 0.0
		play(2, true)
		vel = Vector2.ZERO
		state = S_IDLE
		return
	var dx := _tp().x - _pt().x
	var adx := absf(dx)
	var dir := 1.0
	if adx <= FAR:
		if adx <= NEAR:
			if not away_on:   # stop for 2 s (the walk is suspended, the velocity of this update stays), then retreat for frand(2, 3) s of walking
				away_t = 0.0
				away_on = true
				stop_on = true
				stop_t = 2.0
				away_len = rng.randf_range(2.0, 3.0)
			else:
				dir = -1.0
		elif not away_on:
			# throw when nearer than the throw distance - 2, else after walking 2 s (hard 1 s)
			if adx < throw_dist - 2.0 or walk_t > (1.0 if hard else 2.0):
				_face_target()
				play(1, false)
				walk_t = 0.0
				thrown = false
				halted = false
				throw_t = 0.0
				state = S_THROW
				return
		else:
			dir = -1.0
	vel = Vector2(signf(dx) * dir * SPEED, 0.0)
	_face_target()

func _face_target() -> void:   # 0x82242a88: toward the target point, right on equal x
	facing = 1 if _tp().x >= _pt().x else -1

# Throw state: stop at anim tick > 18, bone at tick > 30 (vt+0x6c 0x8236d030), end of the anim -> walk with the retreat window frand(0.5, 1.5) s
func _throw(dt: float) -> void:
	throw_t += dt * 60.0   # anim ticks (A_SKEL_1 = 79 ticks over 11 steps; spr.frame is a step index, not a tick)
	if throw_t > 18.0 and not halted:
		halted = true
		exe_terrain.air_t = 0.0
		vel = Vector2.ZERO
	if throw_t > 30.0 and not thrown:
		thrown = true
		_throw_bone()
	if not anim_finished():
		return
	play(0, true)
	halted = false
	away_on = true
	thrown = false
	away_t = 0.0
	away_len = rng.randf_range(0.5, 1.5)
	throw_dist = 96.0 + rng.randf_range(-32.0, 32.0)
	state = S_WALK

func _throw_bone() -> void:
	if not spawn_bone.is_valid():
		return
	var b := EnemyBone.new()
	b.position = _pt() + Vector2(0.0, -22.0)   # part 0 + (0, -22) (0x821f92f0)
	b.facing = facing
	b.atk = atk
	CharlotteBound.tag(b, self)   # BS-C2: once per caster (Summon Skeleton 1864)
	b.vel = Vector2((absf(_tp().x - _pt().x) - THROW_VX_SUB) * float(facing), THROW_VY)   # |target.x - x| - 20, toward the facing; vy -179.6
	b.room_of = func(p: Vector2) -> int: return hit.room_px(p) if hit != null else 0
	b.overlay_at = func(p: Vector2) -> bool: return hit != null and hit.overlay_point(p)
	spawn_bone.call(b)

# vt+0x84 0x8236da48: a hit while idle starts the turn (state 1; +0xf410 = 2.0 is overwritten by the stop)
func _on_hit_alive() -> void:
	if state == S_IDLE:
		state = S_TURN

# OnDeath 0x8236da80: base rewards, body hidden, frame part 31 shown (6 parts) and every part launched by 0x82247d00; gravity 400; state 5.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if hit_from != Vector2.INF or hit_vec != Vector2.ZERO:   # 0x82246df0 (FACTS "Hit region knock vector"): the attacker's data of this hit
		var hb := hurt_boxes()
		var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else _pt()
		_hit_dir = hit_vec.normalized() if hit_vec != Vector2.ZERO else (vc - hit_from).normalized()
		_hit_power = maxf(hit_knock, 0.0)
	elif target != null and is_instance_valid(target):   # a hit with no attacker record (no Godot source marks it): attacker = the target, no knock speed
		_hit_dir = (position - target.position).normalized()
		_hit_power = 0.0
	hit_from = Vector2.INF
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	return super(power, flags, dragon_helm, berserker)

func _on_death() -> void:
	vel = Vector2.ZERO
	state = S_DEAD
	SePlayer.play_cue("SE_EN_SKEL_SMALL_OUT", position)   # OnDeath 0x8236e12c
	spr.visible = false
	die_clock = 0.0
	die_delay = DEATH_DELAY
	skull_flag = false
	skull_t = 0.0
	_fling()

func _fling() -> void:
	_clear_parts()
	if sf == null or not sf.has_meta("frames"):
		return
	var f = sf.get_meta("frames")[DIE_FRAME]
	var tex := load("%s/frames/%03d.png" % [asset_dir, DIE_FRAME]) as Texture2D
	if tex == null:
		return
	var mirror := facing != art_dir
	var u := _hit_dir
	for i in DIE_PARTS.size():
		var pdef: Array = DIE_PARTS[i]
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(pdef[0] - f.ox, pdef[1] - f.oy, pdef[2], pdef[3])
		s.texture = at
		s.material = spr.material
		s.centered = true
		s.flip_h = mirror
		s.top_level = true
		s.z_index = z_index
		var cx: float = pdef[0] + pdef[2] * 0.5
		if mirror:
			cx = 2.0 * PIVOT_X - cx
		s.global_position = to_global(Vector2(cx - PIVOT_X, pdef[1] + pdef[3] * 0.5 - (PIVOT_Y + FEET_BELOW)))   # canvas -> relative to the feet (pivot = position)
		add_child(s)
		var v := Vector2.ZERO
		var spin := rng.randf_range(0.314159, 6.283185)
		var rest := REST_PART
		# spin signs: the exe spin is negative when x > 0; exe angle = -Godot rotation (boosk.md), so the Godot spin is positive then
		if i == SKULL:   # straight up 240..300 px/s, spin +-frand(0.314, 2 pi) by the hit direction x, restitution 0.75
			v = Vector2(0.0, rng.randf_range(-300.0, -240.0))
			rest = REST_SKULL
			spin *= (1.0 if u.x > 0.0 else -1.0)
		else:
			if _hit_power == 0.0:   # +0x1cc == 0 (listing 0x8236dc6c): turn frand(0.26, 0.52), or frand(-0.52, 0.26) when x > 0 (no y halving), speed frand(25, 50)
				var turn0 := rng.randf_range(-0.52, 0.26) if u.x > 0.0 else rng.randf_range(0.26, 0.52)
				v = u.rotated(turn0) * rng.randf_range(25.0, 50.0)
			else:   # turn frand(0.26, 0.52) k (negated when x > 0), k = 0.5 when y > 0; speed +0x1cc x frand(0.5, 1.2)
				var k := 0.5 if u.y > 0.0 else 1.0
				var turn := rng.randf_range(-0.52 * k, -0.26 * k) if u.x > 0.0 else rng.randf_range(0.26 * k, 0.52 * k)
				v = u.rotated(turn) * _hit_power * rng.randf_range(0.5, 1.2)
			spin *= (1.0 if v.x > 0.0 else -1.0)
		parts.append([s, v, spin, 255, rng.randi_range(4, 7), rest, 0])   # fade step rand(4, 8) = 4..7 per update

# Think state 5 (0x8236d278): the clock past 5 s arms the skull burst; after the 1 s delay every other part loses its fade step per update and
# the skull bursts when armed (by the third terrain contact: callback 0x8236d9a0, delay frand(0.1, 0.5), or the clock).
# The part integrator 0x82247fd0 (see enemy_spittle_bone.gd): pos += v dt; a part whose point is in the floor is pushed out along one axis,
# that component reflected, v *= restitution (stops when restitution |v| < 1), else v.y += 400 dt; angle += spin dt.
func _dying(dt: float) -> void:
	_integrate(dt)
	die_clock += dt
	if die_clock > SKULL_LIMIT:
		skull_t = 0.0
		skull_flag = true
	if die_delay > 0.0:
		die_delay -= dt
		return
	for i in parts.size():
		var p: Array = parts[i]
		if i == SKULL:
			if skull_flag:
				skull_t -= dt
				if skull_t < 0.0:
					p[3] = 0
					(p[0] as Sprite2D).modulate.a = 0.0
					FxSprite.spark(get_parent(), 0, (p[0] as Sprite2D).global_position)   # p_com00 `0x8222d4d0` type 0 (ani_fire00) at the skull
					SePlayer.play_cue("SE_EN_ZAKO_OUT_SMALL", position)   # cue name 0x821e54c8
					skull_t = 1.0
					skull_flag = true
					state = S_GONE
		elif p[3] > 0:
			p[3] = maxi(p[3] - p[4], 0)
			(p[0] as Sprite2D).modulate.a = p[3] / 255.0

func _integrate(dt: float) -> void:
	for i in parts.size():
		var p: Array = parts[i]
		var s: Sprite2D = p[0]
		var v: Vector2 = p[1]
		var q := s.global_position + v * dt
		if hit != null and hit.floor_ofs(int(q.x), int(q.y), false, true) != 0:
			var px := hit.edge_r(int(q.x), int(q.y), true) if v.x > 0.0 else hit.edge_l(int(q.x), int(q.y), true)
			var py := hit.floor_ofs(int(q.x), int(q.y), false, true) if v.y > 0.0 else hit.ceil_ofs(int(q.x), int(q.y), true)
			if py != 0 and (px == 0 or absi(py) <= absi(px)):
				q.y += py
				v.y = -v.y
			else:
				q.x += px
				v.x = -v.x
			if float(p[5]) * v.length() < 1.0:
				v = Vector2.ZERO
				p[2] = 0.0
			else:
				v *= float(p[5])
				p[2] *= float(p[5])
			p[6] += 1
			if i == SKULL:   # callback 0x8236d9a0 after the contact count is incremented
				if p[6] > 2 and not skull_flag:
					skull_flag = true
					skull_t = rng.randf_range(0.1, 0.5)
				elif not skull_flag:
					SePlayer.play_cue("SE_EN_SOCCERBOY_BOUND", position)   # 0x821e54e0
		else:
			v.y += GRAVITY * dt
		p[1] = v
		s.global_position = q
		s.rotation = wrapf(s.rotation + p[2] * dt, -PI, PI)

func _clear_parts() -> void:
	for p in parts:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	parts.clear()

func _exit_tree() -> void:
	_clear_parts()

func _reset() -> void:
	_clear_parts()
	modulate.a = 1.0
	spr.visible = true
	visible = true
	position = spawn_pos
	away_on = false
	stop_on = false
	_hit_power = 0.0
	_hit_dir = Vector2.ZERO
	_first = true
