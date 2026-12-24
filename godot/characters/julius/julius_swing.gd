## Julius's magnet swing (JULIUS.md 3, dllJulius states 0x28 and 0x29, CONFIRMED code unless tagged): an RB lash whose weapon box holds a magnet point
## (JuliusAttack) hangs him from it. State 0x28 (Enter 0x832e2c20, Update 0x832e2e28) is a pendulum around the magnet: the angle from straight down
## (+ = right of the magnet), radius = the distance at the grab clamped to 10..30 px, the body top (feet - 40) on the circle. Left / right push the swing
## (20 rad/s^2 from rest, 2 while it moves, only toward the centre half: |angle| < pi/4), a constant 5 rad/s^2 pulls back to the bottom, 0.3 rad/s^2 friction,
## and past 3/4 pi outward the speed is cut to x0.8. Releasing RB or pressing jump lets go into state 0x29 (Update 0x832e33f0): a launch with the
## swing's tangent speed (x50, plus half of |w| x50 outward), vx capped to 150 px/s, vy at most -203 (always at least a double-jump hop), braked by
## 0.3 x vx; in the flight X / Y / B attack (the air lash overlay, and an RB lash can grab the next magnet), one jump press is a double jump in place
## (vy -203), a second with down held the dive kick; left / right steer only back toward the walk speed (+-0.1 x walk per frame) until |vx| is below it.
## Landing faster than half the walk speed is the rolling landing 0x14 with vx / 3, else the plain fall landing.
class_name JuliusSwing extends CharacterSkill

enum Phase { NONE, SWING, FLIGHT }

## Body anims (DLL ids): hang (0x102), swing out to the facing side (0x103), to the back side (0x104), flight fall (0x22), flight double jump (0x20).
const ANIM_HANG := 0x102
const ANIM_OUT := 0x103
const ANIM_BACK := 0x104
const ANIM_FLIGHT := 0x22
const ANIM_DJ := 0x20
## Pendulum (rad, rad/s, rad/s^2; 0x832d2xxx constants).
const R_MIN := 10.0
const R_MAX := 30.0
const TOP := 40.0           # the hand point = feet - 40 (minus the standing rect y1)
const PULL := 5.0           # 0x832d2224 / 0x832d2de8: toward the bottom
const FRICTION := 0.3       # 0x832d2154
const PUSH := 2.0           # 0x832d2228: push while swinging
const PUSH_START := 20.0    # 0x832d2de4: push from rest
const REST_W := 0.2         # 0x832d214c: |w| below this and |angle| below REST_A = at rest
const REST_A := 0.1         # 0x832d2150
const PUSH_LIMIT := 0.25    # x pi (0x832d2dc8): a push only while |angle| < pi/4 on the push side
const OUT_LIMIT := 0.75     # x pi (0x832d2dec): past it, outward speed x OUT_DAMP
const OUT_DAMP := 0.8       # 0x832d2260
const ROT := 1.0 - 1.0 / 3.0  # body rotation = angle x (1 + (-1/12) / (1/4)) (0x832d2df0)
const SIDE_ANIM := 0.375    # x pi (0x832d2df4 / 0x832d2df8): beyond it the side anims 0x103 / 0x104
## Launch (0x832e2e28 tail).
const LAUNCH_K := 50.0      # 0x832d223c
const LAUNCH_VX_MAX := 150.0  # 0x832d2248
const LAUNCH_VY := -203.0   # 0x832d21b0: the slow launch and the cap of vy (also the flight double jump)
const LAUNCH_BRAKE := -0.3  # 0x832d2e00: ax = vx x this
## Flight (0x29).
const FLIGHT_STEER := 0.1   # 0x832d2150: counter-steer per frame, x walk speed
const LAND_ROLL_VX := 0.5   # x walk: faster landings roll (0x14)
const LAND_ROLL_KEEP := 1.0 / 3.0  # 0x832d2dcc
## Rope drawn between the hand and the magnet (host effect 13, params 0x832d2200 = {10, r, angle, magnet, hand}: 10 links CONFIRMED 2026-11-16).
const ROPE_LINKS := 10

var phase := Phase.NONE
var attack: JuliusAttack = null
## Swing state: magnet point, angle, angular speed, radius.
var mag := Vector2.ZERO
var angle := 0.0
var w := 0.0
var radius := R_MAX
## Flight state.
var vx := 0.0
var vy := 0.0
var ax := 0.0
var grav := Player.GRAVITY
var dj_used := false
var steer_free := false
## JS-P1: `obj+0x4c` bit 2 = no landing on one-way floors: set in the swing, held 0.1 s after the launch, then kept only while a one-way floor is under the feet.
var drop_through := false
var _drop_t := 0.0
## Tests: left / right / RB / down held, jump pressed this frame.
var script_left := false
var script_right := false
var script_rb := true
var script_down := false
var script_jump := false

var _rope: Node2D = null

func setup_swing(p: Player, atk: JuliusAttack) -> void:
	player = p
	attack = atk
	atk.swing = self
	if p.spr != null:   # Player re-places the sprite on every frame / anim change; connected after its own handler, this turns it again
		p.spr.frame_changed.connect(_reapply_pose)
		p.spr.animation_changed.connect(_reapply_pose)
	_build_rope()

# --- CharacterSkill hooks ---
## The swing refuses attack requests (state slot 3 = 0); the flight accepts them (0x832eab38).
func busy() -> bool:
	return phase == Phase.SWING

func pose() -> String:
	return ""

# --- input ---
func _left() -> bool:
	return script_left if player.use_script else GameInput.held("left")

func _right() -> bool:
	return script_right if player.use_script else GameInput.held("right")

func _rb_held() -> bool:
	return script_rb if player.use_script else (InputMap.has_action("guardian") and GameInput.held("guardian"))

func _down() -> bool:
	return script_down if player.use_script else GameInput.held("down")

func _jump_pressed() -> bool:
	if player.use_script:
		var j := script_jump
		script_jump = false
		return j
	return GameInput.just("jump")

# --- 0x28 Enter ---
## Latch onto magnet point `m`: angle and radius from the body centre (the standing rect, 0x832e13f8), posture 3, no speed.
func begin(m: Vector2) -> void:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		return
	_stop_other_parts()
	mag = m
	var c := p.position + Vector2(0.0, -20.5)   # rect (-4, -40, 4, -1) centre
	var d := c - m
	angle = atan2(d.x, d.y)   # 0 = straight below the magnet (confirmed CRT atan2(y, x) 0x832f0540, Enter 0x832e2c20 passes dx, dy)
	w = 0.0
	radius = clampf(d.length(), R_MIN, R_MAX)
	phase = Phase.SWING
	drop_through = true
	p.on_ground = false
	p.vel = Vector2.ZERO
	p.slide_t = -1.0
	p.dash_t = -1.0
	p.land = 0
	p.crouching = false
	p.air_mvx = 0.0
	p.air_ax = 0.0
	_play(ANIM_HANG)
	_place()
	_show_rope(true)

func _stop_other_parts() -> void:
	var p := player
	if p.attack != null and p.attack.attacking:
		p.attack.cancel()
	if p.soul != null and p.soul.casting:
		p.soul.cancel()
	if phase == Phase.FLIGHT:
		phase = Phase.NONE

## The held whip takes over from the flight (the lash overlay ended with X down): leave it as a plain fall.
func stop_flight() -> void:
	if phase == Phase.FLIGHT:
		phase = Phase.NONE
		player.vel = Vector2(0.0, vy)
		player.air_mvx = vx
		player.gravity = Player.GRAVITY
		player._air(Player.Air.FALL)

func _skill_update(dt: float) -> bool:
	match phase:
		Phase.SWING:
			return _swing(dt)
		Phase.FLIGHT:
			return _flight(dt)
	return false

# --- 0x28 Update ---
func _swing(dt: float) -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		_end_swing()
		return false
	var left := _left()
	var right := _right() and not left
	var moving := absf(w) >= REST_W or absf(angle) >= REST_A
	if moving or left or right:
		var swinging := true
		var push := PUSH
		if not moving:
			swinging = false
			push = PUSH_START
		var acc := 0.0
		if swinging:
			acc = PULL if angle < 0.0 else (-PULL if angle > 0.0 else 0.0)
			if w > 0.0:
				acc -= FRICTION
			elif w < 0.0:
				acc += FRICTION
		var lim := PI * PUSH_LIMIT
		if left and w <= 0.0 and angle > -lim:
			acc -= push
		elif right and w >= 0.0 and angle < lim:
			acc += push
		w += acc * dt
		angle += w * dt
		var out := PI * OUT_LIMIT
		if (angle < -out and w < 0.0) or (angle > out and w > 0.0):
			w *= OUT_DAMP
	else:
		angle = 0.0
		w = 0.0
	var aid := ANIM_HANG
	var side := PI * SIDE_ANIM
	if angle > side:
		aid = ANIM_OUT if p.facing > 0 else ANIM_BACK
	elif angle < -side:
		aid = ANIM_BACK if p.facing > 0 else ANIM_OUT
	_play(aid)
	_place()   # after the anim: _play re-places the sprite at the frame offset
	_place_rope()
	if not _rb_held() or _jump_pressed():
		_launch()
	return true

## Feet on the circle: x = magnet + sin(a) r, y = magnet + cos(a) r + 40; the body is rotated by 2/3 of the angle around the hand point (host 0x82449c30 / 0x8244a350).
## Positive angles rotate counter-clockwise (confirmed by 0x824476b8).
func _place() -> void:
	var p := player
	var pos := mag + Vector2(sin(angle), cos(angle)) * radius + Vector2(0.0, TOP)
	p.fx = pos.x
	p.fy = pos.y
	p.position = Vector2(floor(pos.x), floor(pos.y))
	_rotate(-angle * ROT)

func _reapply_pose() -> void:
	if phase == Phase.SWING:
		_rotate(-angle * ROT)

## The hang anims (OPD 43..45) are drawn from the grip: the frame origin is the hand (the sprite is 72 px tall hanging below it, the fist at its top, MEASURED
## from the OPD frames 209..211), not the feet, so while swinging the sprite origin sits on the hand point and the body turns rigidly about it.
func _rotate(r: float, hanging := true) -> void:
	var p := player
	if p.spr == null or p.spr.sprite_frames == null:
		return
	p._place_sprite()
	if hanging:
		p.spr.position = Vector2(0.0, -TOP) + p.spr.position.rotated(r)
	p.spr.rotation = r

func _play(dll_id: int) -> void:
	var p := player
	var n := "a%03d" % maxi(p.def.opd_of(dll_id), 0)
	if p.spr != null and p.spr.sprite_frames != null and p.spr.sprite_frames.has_animation(n):
		p._play(n, true)

# Release: the launch speed (0x832e2e28 tail) and state 0x29.
func _launch() -> void:
	var p := player
	vx = 0.0
	vy = LAUNCH_VY
	if absf(w) > REST_W:
		var s := sin(angle)
		var c := cos(angle)
		vx = (w * c + s * absf(w) * 0.5) * LAUNCH_K
		vy = (c * absf(w) * 0.5 - w * s) * LAUNCH_K
		if absf(vx) > LAUNCH_VX_MAX:
			vx = LAUNCH_VX_MAX if vx > 0.0 else -LAUNCH_VX_MAX
		vy = minf(vy, LAUNCH_VY)
	ax = vx * LAUNCH_BRAKE
	grav = Player.GRAVITY
	dj_used = false
	steer_free = false
	drop_through = true
	_drop_t = 0.1
	p.air_jump_used = false
	_show_rope(false)
	_rotate(0.0, false)
	phase = Phase.FLIGHT
	_play(ANIM_FLIGHT)

func _end_swing() -> void:
	phase = Phase.NONE
	_show_rope(false)
	if player.spr != null:
		player.spr.rotation = 0.0
	player.vel = Vector2.ZERO
	player.gravity = Player.GRAVITY
	player._air(Player.Air.FALL)

# --- 0x29 Update ---
func _flight(dt: float) -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		phase = Phase.NONE
		return false
	if ax * vx > 0.0:
		ax = 0.0   # the brake stops at 0 (no reversal)
	var atk_running := p.attack != null and p.attack.attacking
	# jump: the first press is a double jump in place (anim 0x20, vy -203, SE 1); the next one with down held is the dive kick (0x832eede0)
	if _jump_pressed():
		if not dj_used:
			dj_used = true
			p.air_jump_used = true
			vy = LAUNCH_VY
			grav = Player.GRAVITY
			SePlayer.play(1, p.position)
			_play(ANIM_DJ)
		elif _down():
			_to_fall()
			p.jump_held = false
			return false   # the Player's own update sees the press this frame and starts the dive kick
	# air control: target = +-walk speed; normal control once |vx| is within it, before that only a counter-steer of 0.1 x walk per frame
	var spd := p.walk_speed()
	var left := _left()
	var right := _right() and not left
	if left or right:
		var target := -spd if left else spd
		if not atk_running:
			p.facing = -1 if left else 1
		if absf(vx) <= spd:
			ax = 0.0   # +0x158 = 0 (0x832e33f0, JU-S1)
			steer_free = true
		if steer_free:
			vx = target
		elif target * vx <= 0.0:
			vx += target * FLIGHT_STEER
	vx += ax * dt
	var landed := _step(dt)
	if not landed:
		_flight_pose(atk_running)
	p._place_sprite()
	if landed:
		phase = Phase.NONE
		drop_through = false
		p.air = Player.Air.NONE
		p.air_jump_used = false
		p.gravity = Player.GRAVITY
		p.vel = Vector2.ZERO
		if absf(vx) > Player.WALK * LAND_ROLL_VX:
			p._set_land(0x14, vx * LAND_ROLL_KEEP)
		else:
			p.air_vx = 0.0
			p._set_land(0x11, 0.0)
		p.cur_anim = ""
		return false
	return true

# Flight pose: the air lash / throw overlay's body anim (restarted at a new swing / cast, as Player does), else the fall anim 0x22.
func _flight_pose(atk_running: bool) -> void:
	var p := player
	if atk_running:
		if p.attack.fresh:
			p.attack.fresh = false
			p.cur_anim = ""
		p._play(p.attack.body_anim(), true)
	elif p.soul != null and p.soul.casting:
		if p.soul.cast_fresh:
			p.soul.cast_fresh = false
			p.cur_anim = ""
		p._play(p.soul.body_anim(), true)
	else:
		_play(ANIM_FLIGHT)

# Wall or ceiling contact in the flight: fall 0xf from rest in y (0x832e37d8).
func _to_fall() -> void:
	var p := player
	phase = Phase.NONE
	p.vel = Vector2.ZERO   # vy 0 (0x154 = 0)
	p.air_mvx = 0.0
	p.gravity = Player.GRAVITY
	p._air(Player.Air.FALL)

# One step of the flight: 1 px horizontal steps, floor / ceiling checks (as BelmontArts._step). Returns true on touch-down.
func _step(dt: float) -> bool:
	var p := player
	var x := int(floor(p.fx))
	var y := int(floor(p.fy))
	if _drop_t > 0.0:
		_drop_t -= dt
	elif drop_through:   # the shared landing check keeps the bit while the floor under the feet is one-way, clears it on any other floor
		drop_through = p._floor_below(x, y, true) and not p._floor_below(x, y, false)
	var target := p.fx + vx * dt
	while int(floor(target)) != x:
		var nx := x + (1 if target > x else -1)
		if p._blocked(nx, y):
			p.fx = float(x)
			_to_fall()
			return false
		x = nx
	var ty := p.fy + vy * dt
	vy = minf(vy + grav * dt, Player.MAX_FALL)
	var ny := y
	var landed := false
	while int(floor(ty)) != ny:
		if ty > ny:
			ny += 1
			if p._floor_below(x, ny, not drop_through):
				ty = ny
				landed = true
				p.on_ground = true
				break
		else:
			if p._blocked(x, ny - 1):
				p.fx = target
				p.fy = float(ny)
				p.position = Vector2(x, ny)
				_to_fall()
				return false
			ny -= 1
	p.fx = target
	p.fy = ty
	p.position = Vector2(x, int(floor(ty)))
	p.air_vx = vx
	return landed

# --- rope (host effect 13: drawn from the hand to the magnet; INFERRED look: wpa9 link frames evenly spaced) ---
func _build_rope() -> void:
	# JS-R2: the rope is a child of the player's PARENT (the stage node) so it shares the stage transform; link positions are stage coordinates (rope_points).
	# Built when first shown (the player may not be in the tree yet at setup).
	pass

func _ensure_rope() -> void:
	if _rope != null and is_instance_valid(_rope):
		return
	var dir := attack.weapon_dir if attack != null else ""
	if dir == "" or player == null or player.get_parent() == null or not FileAccess.file_exists(dir + "/object.json"):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	var mat := OpdLoader.make_material(dir)
	_rope = Node2D.new()
	_rope.z_index = CharacterAttack.WEAPON_Z
	_rope.visible = false
	player.get_parent().add_child(_rope)
	player.tree_exiting.connect(func() -> void:
		if is_instance_valid(_rope):
			_rope.queue_free())
	for i in ROPE_LINKS:
		var f: Dictionary = data.frames[BelmontHeldWhip.FRAME_LINK]   # JS-R3: every link, the last included, is wpa9 frame 0 (exe draw 0x8246b790, static-frame part)
		var s := Sprite2D.new()
		s.centered = false
		s.texture = load(dir + "/" + str(f.png))
		s.offset = Vector2(float(f.ox), float(f.oy))
		s.material = mat
		_rope.add_child(s)

func _show_rope(on: bool) -> void:
	if on:
		_ensure_rope()
	if _rope != null and is_instance_valid(_rope):
		_rope.visible = on
		if on:
			_place_rope()

func _place_rope() -> void:
	if _rope == null or not is_instance_valid(_rope):
		return
	var n := _rope.get_child_count()
	var pts := rope_points(mag, hand_point(), angle, radius, n)
	for i in n:   # child order = draw order: link i in front of link i - 1 (depth player + 1 + 0.001 i)
		(_rope.get_child(i) as Sprite2D).position = pts[i]

## Effect 13 draw (exe `0x8246b790`): link i = 0..n-1 at t = i / (n - 1) from the magnet; d = hand - magnet. Straight (t d) while |angle| < 3/4 pi; past it the rope
## bows: A = t r (0.7071 s, -0.7071) (s = -1 when d.x < 0), w = 1 - cos(pi/2 t), point = (t d - A) w + A.
static func rope_points(magnet: Vector2, end: Vector2, ang: float, r: float, n: int) -> Array:
	var out: Array = []
	var d := end - magnet
	var bow := absf(ang) >= PI * OUT_LIMIT
	var s := -1.0 if d.x < 0.0 else 1.0
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var q := d * t
		if bow:
			var a := Vector2(0.7071 * s, -0.7071) * (t * r)
			q = (d * t - a) * (1.0 - cos(PI * 0.5 * t)) + a
		out.append(magnet + q)
	return out

## Hand point of the swing (tests).
func hand_point() -> Vector2:
	return Vector2(player.fx, player.fy - TOP)
