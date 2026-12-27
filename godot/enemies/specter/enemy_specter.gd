# Specter ("spec00") per docs/enemies/spec00.md (vtable 0x821e37b0, ctor 0x822e5fb8, Init 0x822e6210, Aux 0x822e64a8, Think 0x822e6720 /
# 0x822e6980, state entry 0x822e6780, state 0 0x822e6c80, state 1 0x822e6f80, state 2 0x822e7130, state 3 0x822e74c0, state 4 0x822e77e8,
# OnDeath 0x822e98a0). A floating wisp holding a swinging lantern (SpecterLantern): it drifts around its spawn ("home"), accelerates to
# 100 px/s, bobs (sin x 20 px, pi/2 rad/s) and pulses (alpha abs(sin) x 255, pi/4 rad/s); it turns only through the brake state, and the
# turn itself waits for the pulse alpha to be 0 (invisible). Seen players (192 px) or a hit make it chase (state 2); 576 px from its target
# point (= the spawn) it heads back (state 3). On death the lantern is released (falls, breaks on the floor) and the body is invisible at
# once (the exe's alpha sum rounds to 0, see _dying), then removed after 1 s with VX_SPECTOR_OUT.
# `position` = the exe +0x58 at draw / box time = logic point + (facing x 11.5, bob): the Aux (after the mover) removes the two offsets,
# Think runs on the logic point and adds them back (own_move: mover -> Aux -> Think, like the exe update 0x82241300 / tick 0x822417e0).
# Hooks (stage_objects): is_solid, spawn_shot (the lantern; it has no hit box, so it stays off the bones list), on_se.
class_name EnemySpecter extends EnemyBase

const S_DRIFT := 0
const S_BRAKE := 1
const S_AIM := 2
const S_HOME := 3
const S_DEATH := 4
const S_GONE := 5

const SPEED_MIN := 20.0                 # ctor: speed = frand(20, 60) (0x820f8cdc, 0x821c3000)
const SPEED_MAX := 60.0
const ACCEL := 30.0                     # 0x821bfa84: speed += 30 dt (states 0 / 2 / 3)
const SPEED_CAP := 100.0                # 0x821c4464
const BRAKE := 45.0                     # 0x828f6778: speed -= 45 dt (state 1)
const SPEED_ACTIVE := 60.0              # state 0 waits until speed >= 60 before its logic (0x821c3000)
const FAR_TARGET := 576.0               # 0x822e7aa0: true when the logic point is >= 576 px from the target point (0x828f6774)
const HOME_NEAR := 28.8                 # state 3: within 576 x 0.05 px of the target -> drift (DAT_8292024c, static init 0x827da6d0)
const SEEN_RANGE := 192.0               # 0x822e7b18: seen = player within 192 px (0x82103bec)
const SEEN_EPS := 0.00001               # 0x8210378c: the player point counts when x or y > 1e-5
const REAIM := 1.0                      # +0xf3fc re-aim timer (0x82102fdc)
const HOME_LO := 64.0                   # state 0 entry: home range = frand(0, 16) + 64 (0x821bdd38, 0x821d6c94)
const HOME_SPAN := 16.0
const STOP_DIST := 8.0                  # state 2: within 8 px of the player -> drift (0x821c0328)
const BOB_AMP := 20.0                   # 0x820f8cdc: bob = sin(angle) x 20 px
const BOB_RATE := PI / 2.0              # DAT_82920250 = 0x828f6744 (pi/2), static initializer 0x827da6f0
const PULSE_RATE := PI / 4.0            # DAT_82920254 = pi/2 x 0.5, static initializer 0x827da708
const FACE_OFF := 11.5                  # +0xf3e8 = (facing right ? 1 : -1) x 11.5 (0x821df9a0)
const DEATH_FADE := 1.0                 # state 4 timer (0x82102fdc)
const ALPHA_BASE := 4294967040.0        # 0x821df808 = 0xffffff00 as a float (the colour word white + alpha byte)
const VOICE_DEATH := 400                # VX_SPECTOR_OUT (string 0x821e37a0, played by name via 0x825993b0; se.json id 400)

var next := -1                          # +0xf3a8 (-1 none)
var cur_anim := 4                       # +0xf3b4
var speed := 0.0                        # +0xf3e4
var dir := Vector2.ZERO                 # +0xf3d0 / +0xf3d4
var bob_angle := 0.0                    # +0xf3f4
var pulse_angle := 0.0                  # +0xf3f0
var bob := 0.0                          # +0xf3ec = sin(bob_angle) x 20
var pulse_mag := 0                      # +0xf3f8 = int(abs(sin(pulse_angle)) x 255) (truncated)
var face_off := 0.0                     # +0xf3e8
var timer := 0.0                        # +0xf3fc re-aim timer (ctor 0)
var home_range := 0.0                   # +0xf3e0 (not set by the ctor: heap content until the first state 0 entry, 0 here, INFERRED)
var home := Vector2.ZERO                # +0xf3c0 / +0xf3c4 (Init: the spawn point)
var target_pt := Vector2.ZERO           # +0xf3b8 / +0xf3bc (Init: the spawn point; nothing else writes it)
var player_pt := Vector2.ZERO           # +0xf3c8 / +0xf3cc
var seen := false                       # +0xf3b0
var was_hit := false                    # +0xf400
var flipped := false                    # +0xf401 brake: the turn is done
var fade := 0.0                         # +0xf3dc death timer
var alpha_byte := 255                   # the colour alpha written to both sprites (vt+0x8c)
var lantern: SpecterLantern = null      # +0xf3d8 child handle
var spawn_shot: Callable = Callable()   # stage hook: adds the lantern to the stage
var on_se: Callable = Callable()

func _init() -> void:
	art_dir = -1
	own_move = true

func _pivot_x() -> float:
	return 0.0   # body-frame pivot (0, 0); mirror axis x = 0

func _tp() -> Vector2:   # +0x60 / +0x64 = the player's body middle
	if target == null:
		return Vector2.ZERO
	return target.target_point() if target.has_method("target_point") else target.position

func _logic() -> Vector2:   # the point the states see (Aux removed the two draw offsets)
	return position - Vector2(face_off, bob)

func _front(p: Vector2) -> bool:   # 0x822e7900(self, p) = self.x > p.x; "in front" = facing toward p
	var right_of := _logic().x > p.x
	return right_of if facing < 0 else not right_of

# ctor 0x822e5fb8 + Init 0x822e6210: anim 4 looped, sprites on layer 5, speed = frand(20, 60), dir = (facing, 0), the angles at
# frand(rate / 3, rate) (0x821df680), timer 0, state 0 without its entry, home = target = the spawn point, the facing offset and the first
# bob / pulse values (not added to the position: the first Aux removes them, so the first drawn point is the spawn point), the lantern.
func _init_state() -> void:
	z_index = DrawOrder.FRONT   # vt+0xb0(5) on both sprites, depth 25000 + id x 0.001: in front of the players
	state = S_DRIFT
	next = -1
	speed = rng.randf_range(SPEED_MIN, SPEED_MAX)
	dir = Vector2(float(facing), 0.0)
	bob_angle = rng.randf_range(BOB_RATE / 3.0, BOB_RATE)
	pulse_angle = rng.randf_range(PULSE_RATE / 3.0, PULSE_RATE)
	timer = 0.0
	home = position
	target_pt = position
	face_off = FACE_OFF * float(facing)
	bob = sin(bob_angle) * BOB_AMP
	pulse_mag = int(absf(sin(pulse_angle)) * 255.0)
	alpha_byte = 255
	cur_anim = 4
	play(4, true)
	_make_lantern()

func _make_lantern() -> void:
	var s := SpecterLantern.make(position, facing < 0, sf, spr.material)
	s.is_solid = is_solid
	s.hit = hit
	lantern = s
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# The owner's destructor 0x822e6120: a lantern still held (handle set) is removed at once (0x82487e90 -> vt+0x58 -> +0x16c -> dead).
func _exit_tree() -> void:
	if lantern != null and is_instance_valid(lantern):
		lantern.remove_now()
	lantern = null

func _on_hit_alive() -> void:   # vt+0x84 0x822e78e8: +0xf400 = 1 (no flinch)
	was_hit = true

func _on_death() -> void:   # OnDeath 0x822e98a0: base (clear ailments), next = 4 when none is pending
	if next == -1:
		next = S_DEATH

func _reset() -> void:
	_exit_tree()
	_first = true
	modulate.a = 1.0

# ---- state entry 0x822e6780
func _enter() -> void:
	var s := next
	next = -1
	var anim := -1
	var loop := false
	match s:
		S_DRIFT:
			home_range = rng.randf_range(0.0, HOME_SPAN) + HOME_LO
			timer = REAIM
			anim = 4
			loop = true
		S_BRAKE:
			timer = REAIM
			flipped = false
		S_HOME:
			was_hit = false
		S_DEATH:
			anim = 0
			dir = Vector2.ZERO
			fade = DEATH_FADE
			if lantern != null and is_instance_valid(lantern):
				lantern.release()   # 0x82487e28 -> lantern vt+0x5c (+0x16d): it drops
			lantern = null
			if on_se.is_valid():
				on_se.call(VOICE_DEATH, position)
		S_GONE:
			removed = true
			visible = false
	state = s
	if dead_flag() and s != S_DEATH and s != S_GONE:
		next = S_DEATH
	if anim >= 0 and anim != cur_anim and s != S_GONE:
		play(anim, loop)
		cur_anim = anim

func dead_flag() -> bool:   # +0x1d2 (dying)
	return hp <= 0.0

# ---- update: mover (vt+0x74), Aux 0x822e64a8, Think 0x822e6720 / 0x822e6980
func _think(dt: float) -> void:
	position += vel * dt
	_aux(dt)
	if next != -1:
		_enter()
		if removed:
			return
	_refresh()
	match state:
		S_DRIFT: _drift(dt)
		S_BRAKE: _brake(dt)
		S_AIM: _aim(dt)
		S_HOME: _home(dt)
		S_DEATH: _dying(dt)
	vel = dir * speed
	position.y += bob
	if state < S_DEATH and lantern != null and is_instance_valid(lantern):
		lantern.anchor = position   # +0x18c / +0x190 = the logic x, logic y + bob
		lantern.alpha_byte = pulse_mag   # +0x188
	position.x += face_off

# Aux 0x822e64a8: remove the bob and the facing offset, then (state < 4) advance the angles: bob += pi/2 dt (wrapped by -2 pi), pulse +=
# pi/4 dt (past 2 pi it restarts at 0), bob = sin x 20, pulse = int(abs(sin) x 255), colour 0xffffff00 + pulse on both sprites.
func _aux(dt: float) -> void:
	position -= Vector2(face_off, bob)
	if state >= S_DEATH:
		return
	bob_angle += BOB_RATE * dt
	pulse_angle += PULSE_RATE * dt
	if bob_angle > TAU:
		bob_angle -= TAU
	if pulse_angle > TAU:
		pulse_angle = 0.0
	bob = sin(bob_angle) * BOB_AMP
	pulse_mag = int(absf(sin(pulse_angle)) * 255.0)
	alpha_byte = pulse_mag

# 0x822e7b18: player point = +0x60; seen = the point is set (x or y > 1e-5) and within 192 px of the logic point.
func _refresh() -> void:
	player_pt = _tp()
	seen = false
	if player_pt.x > SEEN_EPS or player_pt.y > SEEN_EPS:
		seen = _logic().distance_to(player_pt) < SEEN_RANGE

func _far() -> bool:   # 0x822e7aa0
	return _logic().distance_to(target_pt) >= FAR_TARGET

func _pick_player() -> void:   # player in front -> 2 (chase), behind -> 1 (brake = turn)
	if next == -1:
		next = S_AIM if _front(player_pt) else S_BRAKE

func _pick_target() -> void:   # far from the target: facing it -> 3 (head back), else 1 (turn first)
	if next == -1:
		next = S_HOME if _front(target_pt) else S_BRAKE

# ---- state 0 drift 0x822e6c80
func _drift(dt: float) -> void:
	speed = minf(speed + ACCEL * dt, SPEED_CAP)
	timer -= dt
	if speed < SPEED_ACTIVE:
		return
	if _far():
		_pick_target()
		return
	var lp := _logic()
	if lp.distance_to(home) > home_range:   # strayed: brake when moving away from home
		var right_of := lp.x > home.x
		if next == -1 and ((right_of and dir.x > 0.0) or (not right_of and dir.x < 0.0)):
			next = S_BRAKE
		return
	if timer >= 0.0:
		return
	timer = REAIM
	if seen or was_hit:
		_pick_player()

# ---- state 1 brake 0x822e6f80: speed -= 45 dt; the turn (sprite flip + facing offset) happens the first update the pulse alpha is 0;
# below speed 0 it waits at 0 until turned, then reverses dir and drifts.
func _brake(dt: float) -> void:
	speed -= BRAKE * dt
	if pulse_mag == 0 and not flipped:
		flipped = true
		facing = -facing
		face_off = FACE_OFF * float(facing)
	if speed < 0.0:
		if not flipped:
			speed = 0.0
		else:
			dir = -dir   # x (-1, -1) (0x821f8a50)
			if next == -1:
				next = S_DRIFT

# ---- state 2 chase 0x822e7130: re-aim at the player every 1 s (a side switch brakes instead); within 8 px -> drift.
func _aim(dt: float) -> void:
	speed = minf(speed + ACCEL * dt, SPEED_CAP)
	timer -= dt
	if _far():
		_pick_target()
		return
	var lp := _logic()
	if timer < 0.0:
		timer = REAIM
		var d := player_pt - lp
		var n := d.normalized() if d.length() > 0.0 else Vector2.ZERO
		if (dir.x > 0.0 and n.x < 0.0) or (dir.x < 0.0 and n.x > 0.0):
			if next == -1:
				next = S_BRAKE
		else:
			dir = n
		return
	if lp.distance_to(player_pt) < STOP_DIST:
		was_hit = false
		if next == -1:
			next = S_DRIFT

# ---- state 3 head back 0x822e74c0: dir = normalize(target - self) every update (a side switch brakes); near the target (< 28.8 px)
# -> drift; on the way, every 1 s a seen player (or a hit) picks 2 / 1.
func _home(dt: float) -> void:
	speed = minf(speed + ACCEL * dt, SPEED_CAP)
	timer -= dt
	var old_x := dir.x
	var lp := _logic()
	var d := target_pt - lp
	dir = d.normalized() if d.length() > 0.0 else Vector2.ZERO
	if (old_x > 0.0 and dir.x < 0.0) or (old_x < 0.0 and dir.x > 0.0):
		if next == -1:
			next = S_BRAKE
		return
	if _far():
		return
	if lp.distance_to(target_pt) < HOME_NEAR:
		if next == -1:
			next = S_DRIFT
		return
	if timer >= 0.0:
		return
	timer = REAIM
	if seen or was_hit:
		_pick_player()

# ---- state 4 death 0x822e77e8: timer 1 s -> state 5. Colour = int(f32(pulse x timer + 4294967040.0)) on both sprites: the fmuls /
# fadds are single precision (listing 0x822e7868 / 0x822e7880), the float spacing at 2^32 is 256, so the sum is 0xffffff00 or 2^32 and
# the alpha byte is 0 for every pulse value: the dying Specter is invisible for its whole death state (CONFIRMED arithmetic).
func _dying(dt: float) -> void:
	fade -= dt
	if fade < 0.0:
		fade = 0.0
		if next == -1:
			next = S_GONE
	alpha_byte = death_alpha(pulse_mag, fade)

static func f32(x: float) -> float:
	var a := PackedFloat32Array([x])
	return a[0]

static func death_alpha(pulse: int, t: float) -> int:
	var v := f32(f32(float(pulse) * f32(t)) + ALPHA_BASE)
	return int(v) & 0xff

func _place_sprite() -> void:
	super._place_sprite()
	modulate.a = float(alpha_byte) / 255.0

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DEATH else super.contact_boxes()
