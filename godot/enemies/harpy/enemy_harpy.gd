# Harpy ("harpy") per docs/enemies/harpy.md. Factory 0x822d2af0 (0xf3e0 bytes), ctor 0x822d2908, vtable 0x821e30e0: load 0x822d2b40,
# vt+0x6c 0x822d3090 (knife / feather spawner), Think 0x822d3590 (state +0xf3a4, sub +0xf3a8, timer +0xf3c8), OnDeath 0x822d55d8.
# A flier with flap physics: gravity 90 px/s^2 (vy < 100), a flap on anim ticks 19..21 sets vy = -60 / -70 and vx = +-70. It patrols a
# band around its spawn until a player is in the box +-150 x +-100, then hovers over the player and attacks: a dive kick (3), a spin and
# knife throw (4, once: it carries one knife) or three Featherblades (5). The vector maths is read from the VMX128 listing where tagged.
class_name EnemyHarpy extends EnemyBase
const S_INIT := 0
const S_PATROL := 1
const S_HOVER := 2
const S_KICK := 3
const S_KNIFE := 4
const S_FEATHER := 5
const S_DEAD := 6
const S_GONE := 7

func accepts_target() -> bool:   # vt+0x48 0x822d3070: a new player only while patrolling
	return state == S_PATROL

const GRAV := 90.0               # 0x821dab1c, while vy < 100 (0x821c4464)
const VY_MAX := 100.0
const FLAP_PATROL := -60.0       # 0x821f97a0
const FLAP_HOVER := -70.0        # 0x821f93f0
const VX := 70.0                 # 0x821f8b30 / 0x821f93f0
const PATROL_X := 80.0           # 0x821f9230 / 0x821f8d30 band x around the spawn
const PATROL_Y := 20.0           # 0x821f8990 / 0x821f8b00 band y
const JITTER := 20.0             # 0x825c0958(-20, 20) per frame (0x821cb31c / 0x820f8cdc)
const HOVER_X := 100.0           # 0x821f8f10 / 0x821f8d10 around the player x
const HOVER_Y := 30.0            # home y = target.y - 30 (0x821f8c30)
const FLAP_ON := 16.0
const FLAP_OFF := 30.0           # flap stops higher than home.y - 30 (0x821f8c30), starts again lower than home.y - 16 (0x821f8e78 lane, the -40 lane is subsumed)
const NOTICE := Vector2(150, 100) # 0x8224eeb8(-150, -100, 150, 100)
const FLY := 100.0               # approach speed 0x821f8f10
const NEAR := 5.0                # 0x821d8700
const KICK_RISE := Vector2(30, -80)   # point = target + (d 30, -80) (0x821bfa84, 0x821f8d30)
const KICK_APPROACH_T := 1.5     # 0x821c67c8
const KICK_WAIT := 0.5           # 0x82103838
const KICK_T := 0.8              # 0x821c497c
const KICK_VX := 30.0            # VMX listing 0x822d42f8: vel.x = d 30
const KICK_DV := 9.0             # vel.y += 9 - 15 t per frame (0x821bd820, 0x821c4528), listing 0x822d4330
const KICK_DT := 15.0
const KICK_SE_TICK := 25         # anim tick > 0x19
const KNIFE_RISE := Vector2(70, -100)   # 0x821c4510, 0x821f8d10
const KNIFE_APPROACH_T := 2.0    # 0x821d8f38
const KNIFE_WAIT := 1.0          # 0x82102fdc
const SPIN_START := 0.1          # +0xf3d4 = 0x821037d8: tilt speed, x 0.9 per frame (0x821bd4a8) down to 0.01 (0x821c8af0)
const SPIN_HOLD := 0.5
const SPIN_SPEED := 0.3          # 0x821c1240 rad per 60 Hz frame
const SPIN_TURN := TAU + 0.1     # 0x828f64c0 (2 pi) + 0.1
const AFTER_THROW := 1.0
const FEATHER_RISE := Vector2(100, -50) # 0x821c4464, 0x821f8bd0
const FEATHER_APPROACH_T := 2.0
const FEATHER_WAIT := 2.0
const FEATHER_ANGLE := 0.2618    # double 0x821e0000 (15 deg below forward; lane INFERRED)
const KNIFE_ANGLE := PI / 4.0    # double 0x821e0008
const KNIFE_AT := Vector2(-10, 30)    # 0x821c123c, 0x821f8b50
const DEATH_POP := -200.0        # 0x821c0694
const DEATH_VX := -80.0          # 0x821c3004 x d
const DEATH_G := 300.0           # 0x821d9470
const DEATH_FADE := 127.5        # alpha 255 - 127.5 t (0x821ec750, 0x821ddf30)
const DEATH_SPIN := 2.0          # after 0.5 s: angle (t - 0.5) x d x 2 (0x821d8f38)
const SE_KICK := 0x40            # SE_EN_HARPIE_KICK
const SE_KNIFE := 0x41           # SE_EN_HARPIE_KNIFE
const SE_WING := 0x42            # SE_EN_HARPIE_WING
const VX_OUT := "VX_HARPIE_OUT"

var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var sub := 0
var t := 0.0                      # +0xf3c8
var has_knife := true             # +0xf3d8
var flap_up := true               # +0xf3da
var go_right := true              # +0xf3db
var home := Vector2.ZERO          # +0xf3b0 point of the current move
var tilt := 0.0                   # +0xf3d0
var tilt_v := 0.0                 # +0xf3d4
var feather_t := 0.0              # +0xf3cc death feather clock
var start_dir := Vector2.ZERO     # +0xf3c0
var home_room := -1
var knives := 0
var feathers := 0
var _last_tick := 0
var _last_frame := 0
var _wrapped := false
var fx_n := 0                      # tests: death feathers spawned

func _ready() -> void:
	origin_shift = Vector2(-58, -52)   # frame pivot (58, 52) on the body frames 0..16 = the exe position (set.dat x / y) = the body box centre

func _tp() -> Vector2:   # +0x60: the target player's body middle (the exe aims every point and box test at it)
	return target.target_point() if target.has_method("target_point") else target.position

# vt+0x84 shared 0x82300138: a hit while patrolling (state 1) switches to the hover (state 2); the sub (1) is kept, so the fly anim is not restarted.
func _on_hit_alive() -> void:
	if state == S_PATROL:
		state = S_HOVER

func _init_state() -> void:   # load 0x822d2b40
	z_index = DrawOrder.FRONT   # Init 0x822d2b40: vt+0xb0(5) on every part = render layer 5, in front of the players
	home_room = room_at.call(position) if room_at.is_valid() else 0
	go_right = facing > 0
	var k := int((position.x + position.y) * 0.1)   # +0x58 + +0x5c (position x + y); the start direction is (cos a, sin a), a = pi / (k % 55 + 1): 0x82755460 = cos, 0x82755380 = sin (0x822d2b40, CONFIRMED)
	var a := PI / float(posmod(k, 55) + 1)
	start_dir = Vector2(cos(a), sin(a))
	play(2 if has_knife else 0, true)
	_seek_ticks(int(posmod(k, 7) * 6.0))   # anim start offset (k % 7) x 0.1 s = (k % 7) x 6 ticks (FUN_8225cec0's first arg; was not applied)
	state = S_INIT

# Advance the body anim by `ticks` 60 Hz ticks (the exe's anim-play start offset, Init 0x822d2b40).
func _seek_ticks(ticks: int) -> void:
	var a := spr.animation
	if sf == null or not sf.has_animation(a) or ticks <= 0:
		return
	var acc := 0.0
	var n := sf.get_frame_count(a)
	for i in n:
		var d := sf.get_frame_duration(a, i)
		if acc + d > float(ticks):
			spr.frame = i
			spr.frame_progress = (float(ticks) - acc) / d if d > 0.0 else 0.0
			return
		acc += d
	spr.frame = n - 1
	spr.frame_progress = 1.0

func _anim_fly() -> int:
	return 2 if has_knife else 0

func _rel() -> Vector2:
	return _tp() - position if target != null else Vector2(99999, 99999)

func _sees() -> bool:   # 0x8224eeb8(-150, -100, 150, 100) and the same room
	var d := _rel()
	if absf(d.x) > NOTICE.x or absf(d.y) > NOTICE.y:
		return false
	return not room_at.is_valid() or room_at.call(_tp()) == home_room

func _show_tilt() -> void:   # part angles are counter-clockwise (FACTS "Sprite angle handedness")
	rotation = -tilt

func _d() -> float:
	return 1.0 if facing > 0 else -1.0

func _face_vel() -> void:   # 0x82242960
	if absf(vel.x) > 0.01:
		facing = 1 if vel.x > 0.0 else -1

func _face_target() -> void:   # 0x82242a88(this, +0x60)
	if target != null and target.position.x != position.x:
		facing = 1 if target.position.x > position.x else -1

func _think(dt: float) -> void:
	_wrapped = spr.frame < _last_frame   # body anim loop end (the exe tests the part's +0x4a byte, clear at a loop end)
	_last_frame = spr.frame
	if state >= S_PATROL and state <= S_FEATHER:
		_wing_se()
	match state:
		S_INIT:
			vel = start_dir * VX
			state = S_PATROL
			sub = 1
		S_PATROL:
			_patrol(dt)
		S_HOVER:
			_hover(dt)
		S_KICK:
			_kick(dt)
		S_KNIFE:
			_knife(dt)
		S_FEATHER:
			_feather(dt)
		S_DEAD:
			_dying(dt)
		S_GONE:
			vel = Vector2.ZERO

# Think tail: SE 0x42 every frame in states 1..5 (0x82250ad8). Godot plays it once per wing cycle (looping cue INFERRED).
func _wing_se() -> void:
	var tk := _tick()
	if tk < _last_tick:
		SePlayer.play(SE_WING, position)
	_last_tick = tk

# Flap physics shared by 1 and 2: gravity while vy < 100; on the downstroke ticks 19..21 vy = flap (when flap_up) and vx = +-70.
func _fly(dt: float, flap: float) -> void:
	if vel.y < VY_MAX:
		vel.y += GRAV * dt
	_face_vel()
	var tk := _tick()
	if tk > 18 and tk < 22:
		if flap_up:
			vel.y = flap
		vel.x = VX if go_right else -VX

# The part anim speed (part vt+0xec, 0x8225d170; PS3 Harpy::GetAnimeSpeed): |v| x 0.01 every frame in states 1 and 2 (sub 1), skipped when 0,
# 1.0 on patrol -> hover and hover -> attack. The anim start 0x8225cec0 leaves it alone, so it persists across play() (PS3-harpy-1).
func _wing_speed() -> void:
	var s := vel.length() * 0.01
	if s > 0.0:
		set_part_speed(s)

func _patrol(dt: float) -> void:
	var jx := rng.randf_range(-JITTER, JITTER)
	var jy := rng.randf_range(-JITTER, JITTER)
	_fly(dt, FLAP_PATROL)
	if position.x > spawn_pos.x + PATROL_X + jx:
		go_right = false
	elif position.x < spawn_pos.x - PATROL_X + jx:
		go_right = true
	if position.y < spawn_pos.y - PATROL_Y + jy:
		flap_up = false
	elif position.y > spawn_pos.y + PATROL_Y + jy:
		flap_up = true
	if room_at.is_valid() and room_at.call(position) != home_room:   # strayed into another room: head back to the spawn side
		go_right = position.x <= spawn_pos.x
	_wing_speed()
	if target != null and _sees():
		set_part_speed(1.0)
		sub = 0
		state = S_HOVER

func _hover(dt: float) -> void:
	if sub == 0:
		play(_anim_fly(), true)
		_last_frame = 0
		sub = 1
		return
	_wing_speed()
	_fly(dt, FLAP_HOVER)
	home =_tp() - Vector2(0, HOVER_Y) if target != null else home
	if position.x > home.x + HOVER_X:
		go_right = false
	elif position.x < home.x - HOVER_X:
		go_right = true
	if position.y < home.y - FLAP_OFF:   # hysteresis: between home.y - 30 and home.y - 16 the latch keeps its value
		flap_up = false
	elif position.y > home.y - FLAP_ON:
		flap_up = true
	if not _wrapped or target == null or not _sees() or rng.randi_range(0, 4) != 0:   # only at an anim loop end (+0x4a clear); rand(0, 5) excludes 5
		return
	var r := rng.randi_range(0, 2)   # rand(0, 3) excludes 3: 0 kick (no knife), 1 knife, 2 feathers
	if r < 1 and not has_knife:
		state = S_KICK
	elif r == 1 and has_knife:
		state = S_KNIFE
	elif r == 2:
		state = S_FEATHER
	sub = 0

# Move toward `home` at 100 px/s (normalize(home - pos) x 100); true when within 5 px or after `limit` s.
func _approach(dt: float, limit: float) -> bool:
	_face_vel()
	var d := home - position
	vel = d.normalized() * FLY if d.length() > 0.0 else Vector2.ZERO
	t += dt
	return d.length() < NEAR or t > limit

func _side() -> float:   # -1 when the player is right of the harpy (point on the harpy's side), else +1 (0x822d3590 sub 0: CONFIRMED)
	return -1.0 if target != null and target.position.x > position.x else 1.0

func _kick(dt: float) -> void:
	match sub:
		0:
			set_part_speed(1.0)   # hover -> attack: vt+0xec(1.0), here on the first frame of the attack state
			play(1, true)
			t = 0.0
			home = _tp() + Vector2(_side() * KICK_RISE.x, KICK_RISE.y) if target != null else position
			sub = 1
		1:
			if _approach(dt, KICK_APPROACH_T):
				vel = Vector2.ZERO
				_face_target()
				t = 0.0
				sub = 2
		2:
			_face_target()
			t += dt
			if t > KICK_WAIT:
				t = 0.0
				play(5, false)
				sub = 3
				_kick_se = false
		3:
			if not _kick_se and _tick() > KICK_SE_TICK:
				SePlayer.play(SE_KICK, position)
				_kick_se = true
			t += dt
			vel = Vector2(_d() * KICK_VX, vel.y + KICK_DV - KICK_DT * t)   # per 60 Hz frame in the exe (dt-free); exact at 60 Hz
			if t > KICK_T:
				_kick_se = false
				sub = 0
				state = S_HOVER
var _kick_se := false

func _knife(dt: float) -> void:
	match sub:
		0:
			tilt = 0.0
			tilt_v = SPIN_START
			set_part_speed(1.0)
			play(3, true)
			t = 0.0
			home = _tp() + Vector2(_side() * KNIFE_RISE.x, KNIFE_RISE.y) if target != null else position
			sub = 1
		1:
			if _approach(dt, KNIFE_APPROACH_T):
				vel = Vector2.ZERO
				_face_target()
				t = 0.0
				sub = 2
		2:
			t += dt
			if t > KNIFE_WAIT:
				play(2, true)
				t = 0.0
				sub = 3
		3:   # tilt back: angle -= v d, v x 0.9 per frame; then 0.5 s held
			_show_tilt()
			var v := tilt_v
			tilt_v *= 0.9
			tilt -= v * _d()
			if tilt_v <= 0.01:
				tilt_v = 0.0
				t += dt
			if t > SPIN_HOLD:
				tilt_v = SPIN_SPEED
				t = 0.0
				sub = 4
		4:   # full turn forward at 0.3 rad / frame, then the knife leaves (vt+0x6c)
			t += dt
			_show_tilt()
			tilt += tilt_v * _d() * dt * 60.0
			if (_d() > 0.0 and tilt >= SPIN_TURN) or (_d() < 0.0 and tilt <= -SPIN_TURN):
				_throw()
				play(0, true)
				sub = 5
				t = 0.0
		5:
			t += dt
			if t > AFTER_THROW:
				rotation = 0.0
				sub = 0
				state = S_HOVER

func _body() -> Vector2:   # body box centre (spawn points of the shots: part offsets are canvas-relative, INFERRED anchor)
	var b := hurt_boxes()
	return b[0].get_center() if not b.is_empty() else position

# vt+0x6c state 4: SE 0x41, knife object 0x19c (vtable 0x821ec378) at part + (-10 d, 30), heading (d cos 45, sin 45) (lane INFERRED), power = ATK.
func _throw() -> void:
	has_knife = false
	knives += 1
	SePlayer.play(SE_KNIFE, position)
	var k := EnemyHarpyKnife.make(_body() + Vector2(KNIFE_AT.x * _d(), KNIFE_AT.y), Vector2(_d() * cos(KNIFE_ANGLE), sin(KNIFE_ANGLE)), atk)
	k.room_at = room_at
	if spawn_shot.is_valid():
		spawn_shot.call(k)

func _feather(dt: float) -> void:
	match sub:
		0:
			set_part_speed(1.0)
			play(3 if has_knife else 1, true)
			t = 0.0
			home = _tp() + Vector2(_side() * FEATHER_RISE.x, FEATHER_RISE.y) if target != null else position
			sub = 1
		1:
			if _approach(dt, FEATHER_APPROACH_T):
				vel = Vector2.ZERO
				_face_target()
				t = 0.0
				sub = 2
		2:
			t += dt
			if t > FEATHER_WAIT:
				play(_anim_fly(), true)
				t = 0.0
				sub = 3
		3:
			_shoot_feathers()
			sub = 4
		4:
			t += dt
			if t > 1.0:
				t = 0.0
				sub = 0
				state = S_HOVER

# vt+0x6c state 5: three Charlotte Featherblades (0x824d6d88, n = 3, index i, owner flag 0) at the part, base heading 15 deg below forward.
func _shoot_feathers() -> void:
	feathers += 1
	var base := Vector2(_d() * cos(FEATHER_ANGLE), sin(FEATHER_ANGLE)).angle()   # (cos x d, sin) CONFIRMED (0x82755460 = cos, 0x82755380 = sin)
	for i in 3:
		var b := EnemyFeatherblade.make(_body(), base, i, 3, _d(), atk)
		b.is_solid = is_solid
		CharlotteBound.tag(b, self)   # BS-C2: Featherblades 1875
		if spawn_shot.is_valid():
			spawn_shot.call(b)

# OnDeath 0x822d55d8: rewards, state 6. Sub 0: VX_HARPIE_OUT, anim 7, vy -200, 15 feathers (0x822d5628). Sub 1: a trail feather
# (0x822d57d8) every (rand(0, 5) + 1) x 0.1 s while t < 1.7; vel = (-80 d, vy + 300 dt); alpha 255 - 127.5 t (gone at 2 s); spin
# (t - 0.5) x d x 2 after 0.5 s.
func _on_death() -> void:
	state = S_DEAD
	sub = 0

func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

# One death feather (0x822d5628): at the body + (0, -5), direction (cos a, sin a), a = frand(0, 2 pi).
func _death_feather() -> void:
	var a := rng.randf_range(0.0, TAU)
	var f := EnemyHarpyFeather.make(_body() + Vector2(0.0, -5.0), Vector2(cos(a), sin(a)), rng)
	_fx_parent().add_child(f)
	fx_n += 1

# One trail feather (0x822d57d8): at the body + (rand(-100, 100) x 0.1, rand(-100, 100) x 0.1 - 5), direction (cos a x flip, sin a),
# a = frand(-2, 0).
func _trail_feather() -> void:
	var a := rng.randf_range(-2.0, 0.0)
	var at := _body() + Vector2(rng.randf_range(-100.0, 100.0) * 0.1, rng.randf_range(-100.0, 100.0) * 0.1 - 5.0)
	var f := EnemyHarpyFeather.make(at, Vector2(cos(a) * _d(), sin(a)), rng)
	_fx_parent().add_child(f)
	fx_n += 1

func _dying(dt: float) -> void:
	if sub == 0:
		SePlayer.play_cue(VX_OUT, position)
		rotation = 0.0
		play(7, false)
		vel = Vector2(0.0, DEATH_POP)
		t = 0.0
		feather_t = 0.0
		for i in 15:
			_death_feather()
		sub = 1
		return
	# a trail feather every (rand(0, 5) + 1) x 0.1 s while t < 1.7 (the exe re-rolls the gap each frame)
	if t < 1.7:
		var gap := (rng.randi_range(0, 5) + 1) * 0.1
		if feather_t >= gap:
			feather_t -= gap
			_trail_feather()
		feather_t += dt
	vel = Vector2(DEATH_VX * _d(), vel.y + DEATH_G * dt)
	t += dt
	var a := 255.0 - t * DEATH_FADE
	modulate.a = maxf(a, 0.0) / 255.0
	if a <= 0.0:
		visible = false
		removed = true
		state = S_GONE
		return
	if t > 0.5:
		rotation = -(t - 0.5) * _d() * DEATH_SPIN

func hurt_boxes() -> Array:
	return [] if state >= S_DEAD else super()

func contact_boxes() -> Array:
	return [] if state >= S_DEAD else super()

func _reset() -> void:
	modulate.a = 1.0
	rotation = 0.0
	position = spawn_pos
	has_knife = true
	sub = 0
	t = 0.0
	fx_n = 0
	_init_state()
