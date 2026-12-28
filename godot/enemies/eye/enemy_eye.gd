# Peeping Eye ("eye") per docs/ENEMY_AI.md "Peeping Eye" (ctor 0x822cbc18, vtable 0x821e2f20, update 0x822cc4a8).
# States (+0xf3a4): 0 init, 1 dormant (param 0/1), 2 wander near home (param 2), 3 chase, 4 lunge (no entry found: GAP), 5 death.
# Flying, no gravity. Body box +-5 px (CONFIRMED 0x821f8a10). Frame parts (Load 0x822cbf08, list +0xf8): OPD frames 14, 13, 12, 12, 11, 11 (tail, tip -> base),
# 15 (eye ball), 16 (pupil), all behind the body sprite (list +0x108). Tail chain (vt+0xb4) and the blink (part +0x4c play mode) from the listing (2026-11-07).
# Gap: the wander steering (0x822ce5b0) form.
class_name EnemyEye extends EnemyBase
const S_INIT := 0
const S_DORMANT := 1
const S_WANDER := 2
const S_CHASE := 3
const S_LUNGE := 4
const S_DEATH := 5
const S_DONE := 6               # Godot-only: death finished (original: state 5 sub 2)
const WAKE_BOX := 150.0         # px, 0x8224eeb8(target, -150..150, -150..150) 0x821dc080/0x821c4468
const ACC := 0.8                # chase steer per frame (0x821c497c / 0x821dfb28)
const SPD_HI := 60.0            # chase speed band (0x821c3000 / 0x821d8f34)
const SPD_LO := 40.0
const SPD_RATE := 90.0          # +-90*dt, applied *dt*60 again (0x821dfb30, CONFIRMED double scaling)
const TURN := 0.05              # pupil turn step rad/frame (0x821bfa40)
const AMP_MAX := 12.0           # tail amplitude cap (0x821bf80c), +18/s (0x821035d8)
const DEATH_STEP := 5.0         # frames per vanishing segment (0x822cc600 divw 5)
const TAIL_FRAMES := [14, 13, 12, 12, 11, 11]   # +0xf8[0..5]: tip -> base (Load 0x822cbf08 0x82242c88(0xe, 0xd, 0xc, 0xc, 0xb, 0xb))
const BALL_FRAME := 15          # +0xf8[6]
const PUPIL_FRAME := 16         # +0xf8[7]

var param := 0                  # +0xf42c from set.dat
var sub := 0                    # +0xf420
var param_wake := false         # +0xf430: param 1 wakes only on 0x82240348 (unknown test) or a hit
var aggro := false              # +0xf432 set by vt+0x84 (damaged)
var dizzy := false              # +0xf428 pupil spin (vt+0xbc); no writer of 1 found (GAP)
var t := 0.0                    # +0xf434 frames
var spin_t := 0.0               # +0xf464 frames
var dirv := Vector2.ZERO        # +0xf404 (velocity before vel copy)
var spd := 0.0                  # +0xf44c
var spd_d := 0.0                # +0xf450
var amp := 0.0                  # +0xf440
var phase := 0.0                # +0xf43c, frand(0, pi)
var phase_rate := 2.0           # +0xf45c deg/frame, frand(1.5, 3.5)
var pupil_angle := 0.0          # +0xf460
var wake_test: Callable = Callable()   # optional override of the param 1 wake test (EnemyBase.is_solid = the stage's StageHit.point)
var acc_v := Vector2.ZERO       # +0xf444 / +0xf448
var tail: Array = []
var blink := false              # +0xf469: toggled on a rand(0, 200) == 0 roll
var _wrapped := false           # body part +0x4a == 0: the anim advance (0x823d3330) reached the end / wrapped on the last update
var _hidden_segs := 0
var ball: Sprite2D = null
var pupil: Sprite2D = null

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-5: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (the body box centre)

func _frame_sprite(dir: String, frame: int) -> Sprite2D:
	var f = sf.get_meta("frames")[frame]
	var s := Sprite2D.new()
	s.texture = OpdLoader.held("%s/frames/%03d.png" % [dir, frame]) as Texture2D
	s.material = spr.material
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)   # the frame part's own offset about its anchor (pivot 0)
	return s

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	# list +0xf8 draws in index order, all behind the body sprite (+0x108: depth = last part + step, Init 0x822cc198): tail tip -> base, ball, pupil, body
	for fr in TAIL_FRAMES:
		var s := _frame_sprite(dir, fr)
		add_child(s)
		tail.append(s)
	ball = _frame_sprite(dir, BALL_FRAME)
	add_child(ball)
	pupil = _frame_sprite(dir, PUPIL_FRAME)
	add_child(pupil)
	move_child(spr, get_child_count() - 1)
	spr.animation_looped.connect(func() -> void: _wrapped = true)
	spr.animation_finished.connect(func() -> void: _wrapped = true)

func _init_state() -> void:   # state 0 (0x822cd528)
	z_index = DrawOrder.FRONT   # Init 0x822cc198: vt+0xb0(5) on every part = render layer 5, in front of the players
	exe_terrain.clear()
	if param != 2:   # Init 0x822cc198: 0x82243b90 with the rect (-7, -7, 7, 7) unless param 2; +0x11d stays 1 (a dormant eye falls to its floor)
		exe_terrain.register_rect(-7, -7, 7, 7)
	phase = rng.randf_range(0.0, PI)
	phase_rate = rng.randf_range(1.5, 3.5)
	match param:
		0:
			state = S_DORMANT; param_wake = false
		1:
			state = S_DORMANT; param_wake = true
		_:
			state = S_WANDER
			play(4, true)
	sub = 0
	var a := rng.randf_range(0.0, PI)
	dirv = Vector2(cos(a), sin(a))   # INFERRED component order

func _sign(d: float) -> float:
	return 1.0 if d > 0.0 else (-1.0 if d < 0.0 else 0.0)

func _tp() -> Vector2:   # +0x60 / the vt+0x6c point (0x8224f358): the target player's body middle
	return target.target_point() if target.has_method("target_point") else target.position

var room_at: Callable = Callable()   # stage hook: room id of a point (0x823c3150)

# 0x8224eeb8(-150, -150, 150, 150, part 0, +0x60) with r9 = 1: the target point inside the box (inclusive) AND the same room id at part 0 and at the point
# Param 1 wake 0x82240348(this, 1, 0) (CONFIRMED 2026-11-07): with +0x125 cleared (sub 0 cleared it) it runs the floor probe 0x823c2d80 at the
# point + (0, 1) and returns 1 when it finds no floor (the 16 px point scan, FACTS): a param-1 eye lies on its floor (the first-frame drop) and wakes
# only on a hit or when that floor is gone. Godot: no solid row in y + 1 .. y + 16.
func _no_floor_below() -> bool:
	if not is_solid.is_valid():
		return false
	for dy in range(1, 17):
		if is_solid.call(position + Vector2(0, dy)):
			return false
	return true

func _dormant_clear_terrain() -> void:   # 0x822cc4a8 dormant sub 0 with +0xf430 (param 1): +0x11d = +0x125 = 0, counts 0
	if param_wake:
		exe_terrain.clear()
		exe_terrain.gravity_on = false

func _in_wake_box() -> bool:
	if target == null:
		return false
	var p := _tp()
	var d := p - position
	if absf(d.x) > WAKE_BOX or absf(d.y) > WAKE_BOX:
		return false
	return not room_at.is_valid() or room_at.call(position) == room_at.call(p)

func _think(dt: float) -> void:
	var f := dt * 60.0
	match state:
		S_DORMANT:
			if sub == 0:
				_dormant_clear_terrain()
				play(0, true)
				vel = Vector2.ZERO
				sub = 1
			elif sub == 1:
				z_index = DrawOrder.ENEMY   # asleep: every part vt+0xb0(3), depth 10000: behind the players
				var wake := aggro
				if not wake:
					if param_wake:
						wake = bool(wake_test.call(self)) if wake_test.is_valid() else _no_floor_below()
					else:
						wake = _in_wake_box()
				if wake:
					z_index = DrawOrder.FRONT   # vt+0xb0(5) again, depth 25000
					play(4, false)
					sub = 2
			elif sub == 2:   # wait for the body anim (part +0x49), INFERRED meaning
				if anim_finished():
					sub = 3
			else:
				play(4, true)
				state = S_CHASE; sub = 0; t = 0.0
			_aim()
		S_WANDER:
			if sub == 0:   # 0x822ccccc sub 0: probes cleared (no drop), start direction (cos, sin)(pi / n), n = int((x + y) x 0.1) % 55 + 1
				var n := int((position.x + position.y) * 0.1) % 55 + 1
				dirv = Vector2(cos(PI / n), sin(PI / n)).normalized()
				sub = 1
			else:
				_blink()
				_wander(dt)
				_tail(dt)
				if aggro or _in_wake_box():
					state = S_CHASE; sub = 0
					play(4, true)
				t += f   # no pupil routine here (0x822ccccc): it does not look at the player
		S_CHASE:
			if sub == 0:
				dirv.y -= 1000.0                          # 0x822ccb68: points the start vector up
				dirv = dirv.normalized() * spd
				sub = 1
			_blink()
			_chase(dt)
			_tail(dt)
			t += dt
			_aim()
		S_LUNGE:   # 0x822cc824, unreachable in class code (GAP): start 200 px/s, -5 per frame down to 20, then chase
			if sub == 0:
				play(2, false)
				spd = 200.0; spd_d = 0.0; sub = 1
			else:
				_tail(dt)
				if spd >= 20.0:
					spd_d = -5.0
				spd += spd_d
				vel = dirv.normalized() * spd
				if amp < AMP_MAX:
					amp += 0.3
				if spd <= 20.0:
					spd_d = 2.0
					state = S_CHASE; sub = 0
		S_DEATH:   # 0x822cc500: sub 0 anim 4; sub 1 hides the body, ball and pupil at once, tail + dizzy keep running, a burst per update at segment t / 5
			vel = Vector2.ZERO
			if sub == 0:
				play(4, false)
				t = 0.0; sub = 1
			else:
				spr.visible = false
				ball.visible = false
				pupil.visible = false
				_tail(dt)
				var i := int(floorf(float(int(t)) / 5.0))   # int(t) / 5
				if i < 8:
					_burst(i)
					var part := 7 - i   # list index hidden after the burst: 7 pupil, 6 ball (gone already), 5..0 tail base -> tip
					if part < tail.size():
						tail[part].visible = false
						_hidden_segs = tail.filter(func(x): return not x.visible).size()
				t += f
				if t * 0.2 > 7.0:
					state = S_DONE
					visible = false
					removed = true

# vt+0xc0 0x822cefb0: SE 0x38 at the body, a p_com00 effect (`0x8222d4d0` type 0, anim 0) at the point rising from (0, -10) with accel (0, -300), and the flame
# emitter 0x822cf1c0 (burst emitter at the point + (0, 2), radius 5, 0.2 s, 1 object, blob factory 0x822cf2f8: drift (0, -frand(0.2, 0.5)), damping
# frand(0.85, 0.95) per axis, colour 0xFFCC7F99, fade after 0.4 s). The point of segment i is the table entry i of +0xf3ac (CONFIRMED 2026-11-07: the part
# that is hidden next, i.e. its joint).
func _burst(i: int) -> void:
	SePlayer.play(0x38, position)
	var par := get_parent()
	if par == null:
		return
	var at := position
	var part := 7 - i
	if part < tail.size():
		at = position + _joint_of(part)
	var fx := FxSprite.front(FxSprite.spark(par, 0, at))   # layer 5 (0x822cefb0); the blob's emitter 0x822cf1c0: layer 3
	if fx != null:
		fx.vel = Vector2(0, -10)
		fx.accel = Vector2(0, -300)
	var r := rng
	FxBurst.start(par, at + Vector2(0, 2), 5.0, 0.2, 1, func(pt: Vector2) -> void:
		FxBlob.spawn(par, pt, Vector2(0.0, -r.randf_range(0.2, 0.5)), Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.4))

# Blink (Think states 2 sub 1 / 3, CONFIRMED 2026-11-07): rand(0, 200) == 0 toggles +0xf469; flag clear -> when the body anim reached its end on the last
# advance (part +0x4a == 0) the body part's play mode +0x4c = 0 (0x823d6ed0 hands it to the advance 0x823d3330: 1 = advance, 0 = hold, 2 = backwards);
# flag set -> mode 1 and the flag cleared. Anim 4 (frames 0 1 2 3 2 1 = open, shut, open) thus plays once per roll and rests on frame 0 (open).
func _blink() -> void:
	if rng.randi_range(0, 199) == 0:
		blink = not blink
	if not blink:
		if _wrapped:
			spr.speed_scale = 0.0
	else:
		spr.speed_scale = 1.0
		blink = false
	_wrapped = false

# 0x822ce178 (vt+0xb8) chase steering, CONFIRMED constants.
func _chase(dt: float) -> void:
	var f := dt * 60.0
	if target:   # +0xf444 / +0xf448: -0.8 when the eye is right of / below the target point, +0.8 when left / above, unchanged when level (kept per axis)
		var tp := _tp()
		if position.x > tp.x:
			acc_v.x = -ACC
		elif position.x < tp.x:
			acc_v.x = ACC
		if position.y > tp.y:
			acc_v.y = -ACC
		elif position.y < tp.y:
			acc_v.y = ACC
	var a := acc_v
	if spd >= SPD_HI:
		spd_d = -SPD_RATE * dt
	elif spd <= SPD_LO:
		spd_d = SPD_RATE * dt
	dirv += a * f
	spd += spd_d * f
	dirv = dirv.normalized() * spd
	if amp < AMP_MAX:
		amp += 18.0 * dt
	vel = dirv

# 0x822ce5b0 wander (listing read 2026-11-07, CONFIRMED; no Ghidra function there): j = (frand(0, 0.02), frand(0, 0.02)) (0x821c2cb4);
# n = normalize(vel); when the point part 0 + 10 n (0x821f89d0) is in the spawn room (+0xe4, room map 0x823c3150) a = j toward home per axis
# (part > home -> -j, home >= part -> +j), else a = (j + 0.02) x dt x 60 toward home (0x821ec8d8 = -60 / 0x821c3000 = 60); dir +0xf404 += a x dt x 60
# (the second dt x 60 also on the other-room branch, as the chase's double scaling), dir = normalize(dir); +0xf450 = 1.5 sin(0.01 t) (0x82755380 = sin,
# 0x821c67c8), speed = 30 + +0xf450 x dt x 60 (0x821bfa84); vel = dir x speed; home - part 0 longer than 150 px (|d|^2 > 22500, 0x821dfeb8) ->
# vel += normalize(home - part) x 0.5 x speed x dt x 60 (0x821f88c0, 0x821f89a0); t +0xf434 += dt x 60; amplitude += 18 dt while < 12.
var home_room := -2
func _wander(dt: float) -> void:
	var f := dt * 60.0
	var j := Vector2(rng.randf_range(0.0, 0.02), rng.randf_range(0.0, 0.02))
	var n := vel.normalized()
	if home_room == -2:
		home_room = room_at.call(spawn_pos) if room_at.is_valid() else -1
	var same: bool = not room_at.is_valid() or room_at.call(position + n * 10.0) == home_room
	var a := Vector2.ZERO
	for k in 2:
		var to_home := 1.0 if spawn_pos[k] >= position[k] else -1.0
		a[k] = j[k] * to_home if same else (j[k] + 0.02) * f * to_home
	dirv += a * f
	dirv = dirv.normalized()
	spd_d = sin(t * 0.01) * 1.5
	var s := 30.0 + spd_d * f
	vel = dirv * s
	var h := spawn_pos - position
	if h.length_squared() > 22500.0:
		vel += h.normalized() * 0.5 * s * f
	if amp < AMP_MAX:
		amp += 18.0 * dt

# vt+0xb0 0x822cd778 / vt+0xbc 0x822cdbd0 via 0x822cd6d8: pupil turns 0.05 rad/frame toward the target, snaps inside 0.05;
# while dizzy it spins (angle = spin_t * 0.25) for 50 frames.
func _aim() -> void:
	if dizzy and state != S_DEATH:
		spin_t += 1.0
		pupil_angle = fmod(spin_t * 0.25, TAU)
		if spin_t > 50.0:
			spin_t = 0.0
			dizzy = false
		return
	if target == null:
		return
	var want := (_tp() - position).angle()
	var d := want - pupil_angle
	if d > PI: d -= TAU
	elif d < -PI: d += TAU
	if absf(d) < TURN:
		pupil_angle = want
	else:
		pupil_angle = wrapf(pupil_angle + TURN * _sign(d), -PI, PI)

# vt+0xb4 0x822cddf8 (listing read 2026-11-07, CONFIRMED): 0x82271ed0(this, point, idx, list 1) sets part idx of +0xf8 to `point` (part vt+0x38), not a box.
# Part 7 (pupil) at the centre +0xf410 first (the pupil routine 0x822cd6d8 runs after the tail and moves it to centre + 2 (cos, sin)). Table +0xf3ac
# (12 B per entry, s16 x / y; the ctor 0x822cbc18 zeroes entries 0..6): entries 0 and 1 stay (0, 0). With phi = +0xf43c, for r = 1..7:
#   a = pi / 3 x sin(phi + pi / 2)                              (0x821df9f8 = 1.0472, 0x822d2870 = sin)
#   r >= 2: e[r] = e[r - 1] + (sin a, cos a) x amp x L[r] / 16, each lane truncated to an integer (fctiwz), L = 16, 12, 12, 10, 9, 4 for r = 2..7
#   part 7 - r at centre + e[r] (r = 1: the ball at the centre, r = 7: the tip, part 0)
#   r < 7: phi += 0.872665 - 0.434783 x cos(a)   (0x821dfa00 / 0x821df9fc)
#   r = 7: part 0 angle (vt+0x64) = 1.9625 a + 2.29452 (0x821dfa08 / 0x821dfa10, doubles), when the eye is awake, not petrified and has parts
# Then +0xf43c = (phi0 + rate deg x pi / 180) wrapped to [0, 2 pi) (no dt: per update). y is down (exe screen), so a = 0 hangs the tail straight down.
const TAIL_LEN := [0, 0, 16.0, 12.0, 12.0, 10.0, 9.0, 4.0]
var _entries: Array = []   # +0xf3ac table e[0..7] (integers, relative to the centre)
func _entry(i: int) -> Vector2:
	return _entries[i] if i >= 0 and i < _entries.size() else Vector2.ZERO

func _joint_of(k: int) -> Vector2:   # offset of list part k (tail 0..5 = tip -> base, 6 ball) = e[7 - k]
	return _entry(7 - k)

func _tail(_dt: float) -> void:
	var c := spr.visible
	if pupil != null and state != S_DEATH:
		pupil.position = Vector2.ZERO if state == S_WANDER else Vector2.from_angle(pupil_angle) * 2.0   # centre + 2 (cos, sin), the pupil routine after the tail
		pupil.visible = c
		ball.visible = c
	var phi := phase
	_entries = [Vector2.ZERO, Vector2.ZERO]
	var a := 0.0
	for r in range(1, 8):
		a = PI / 3.0 * sin(phi + PI * 0.5)
		if r >= 2:
			var prev: Vector2 = _entries[r - 1]
			var d: Vector2 = Vector2(sin(a), sin(a + PI * 0.5)) * amp * float(TAIL_LEN[r]) / 16.0
			_entries.append(Vector2(float(int(prev.x + d.x)), float(int(prev.y + d.y))))
		if r < 7:
			phi += 0.872665 - 0.434783 * sin(a + PI * 0.5)
	if ball != null:
		ball.position = _entry(1)
	for k in tail.size():
		var s: Sprite2D = tail[k]
		s.position = _entry(7 - k)
	if tail.size() > 0:
		tail[0].rotation = -(1.9625 * a + 2.29452)   # exe angle counter-clockwise positive with y up (INFERRED handedness, as buer.md): Godot = -angle
	phase = fposmod(phase + deg_to_rad(phase_rate), TAU)

func hurt_boxes() -> Array:   # custom box list, not an OPD frame: keep every box for both (rule not applied)
	return boxes()

func contact_boxes() -> Array:
	return boxes()

func boxes() -> Array:   # vt+0x9c 0x822cf418: ONE box, body part 0 point +-5 (0x821f8a10 lanes), flags 0x40000009, power ATK, until +0xf431; the tail has no box (2026-11-07: the old 6 x 6 joint boxes were the tail part placements misread)
	if state >= S_DEATH:
		return []
	return [Rect2(position - Vector2(5, 5), Vector2(10, 10))]

func hittable() -> bool:
	return state < S_DEATH

func _on_hit_alive() -> void:   # vt+0x84 0x822cf5e8: sets +0xf432 -> wakes / starts chase
	aggro = true

func _on_death() -> void:   # vt+0x88 0x822cf600: state 5 sub 0, t 0, dizzy off
	state = S_DEATH   # the SE_EN_ZAKO_OUT_SMALL 0x38 comes with every burst of state 5 (vt+0xc0), not at the kill
	sub = 0
	t = 0.0
	dizzy = false
	vel = Vector2.ZERO

func _reset() -> void:
	for s in tail:
		s.visible = true
	_hidden_segs = 0
	spr.visible = true
	ball.visible = true
	pupil.visible = true
	aggro = false
	spd = 0.0
	amp = 0.0
	state = S_INIT
	_first = true
