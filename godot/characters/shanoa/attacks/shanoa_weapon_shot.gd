## The cast objects of Shanoa's two glyph-weapon rows (SHANOA.md 3b): queue type 1 -> factory case 10 (`Function_8248A0E0`), damage category 10 (the weapon ATK of the hand,
## no separate table). Pushed at the swing Enter (the same `Function_8325AC90(weapon, 1, a, 0)` as the other weapon casts); `a` = 1 for the X hand, 0 for the Y hand.
## - Lapiste (row 0x85, ctor `0x8253a900`, `p_ram0a` frame 11 / 12, box (-30, -14, 68 x 26)): a slash that follows the caster; alpha +1500 /s to 255, held to 0.3 s, then -700 /s;
##   the box is live while alpha >= 127; no after-hit response (pierces). CONFIRMED, follow offset included (-10 dir, -12 / -7 by facing vs hand).
## - Pneuma (row 0x86, ctor `0x825373d8`, `p_ram01`, state `0x82537b28`, box `0x82538c78`, after-hit `0x82538ef0`): a projectile. State 1 flies at 250 px/s for at most 0.8 s;
##   floor contact -> state 2 (slides: speed 2000 t^2 up to 250, braking 2000 /s after t = 0.64 s, ends at t = 1.0 s or on a wall / lost floor); the first hit ends the flight
##   (state 3, shrink / fade 0.5 s, then state 4 and removal at t > 1.0). The upright box exists in states 1..3 for 0.1 s <= t < 1.3 s.
##   A sliding Pneuma can merge with the other hand's shot (power x 1.2, brighter, ends on the third hit).
class_name ShanoaWeaponShot extends Node2D

const RAM0A := "res://assets/fx/skill/ram/ram0a"
const RAM01 := "res://assets/fx/skill/ram/ram01"
const LAPISTE := 0x85
const PNEUMA := 0x86
# Lapiste (0x8253aec8)
const LAPISTE_FRAME := [11, 12]        # facing flag (+0x19c) == hand flag (+0x1b0) / differs (0x8253aec8 state 0): an X slash facing right and a Y slash facing left use 11
const LAPISTE_BOX := Rect2(-30, -14, 68, 26)
const LAPISTE_RAMP := 1500.0           # alpha per second, state 1
const LAPISTE_HOLD := 0.3
const LAPISTE_THRUST := 300.0         # px/s, set by state 0 (0x8253b55c)
const LAPISTE_THRUST_TIME := 0.09     # 0x821efa68
const LAPISTE_THRUST_BRAKE := 2000.0  # px/s^2, 0x82103664
const LAPISTE_FALL := 700.0
const LAPISTE_BOX_ALPHA := 127.0
const LAPISTE_OFFSET_X := -10.0        # x dir: 0x821f8a60 (-10) facing right, 0x821f89d0 (+10) facing left, i.e. 10 px behind the body centre (0x8253abc0, all vaddfp128)
const LAPISTE_OFFSET_Y := [-12.0, -7.0]   # 0x821f9070 when facing flag == hand flag, else 0x821f9080
const LAPISTE_SE := 0x102
# Pneuma
const PNEUMA_SE := 0x1f1
const SPEED := 250.0                   # 0x821c4440
const LIFE := 0.8                      # 0x821c497c: flight state limit
const HEADING_Y := 0.5                 # 0x821f88c0: state 1 stores (dir, 0.5) at 0x380 every tick, so vy = +125 px/s
const ACCEL_K := 2000.0                # 0x82103664: speed = t^2 x 2000 (state 2), braking rate
const BRAKE_AT := 0.64                 # 0x821dfdd4
const SLIDE_END := 1.0                 # 0x82102fdc
const MIN_SPEED := 0.1                 # 0x821037d8
const BOX_FROM := 0.1                  # 0x821037d8
const BOX_UNTIL := 1.3                 # 0x3c4 (1.6, 0x821ca718) - 0.3 (0x821c1240)
const FADE_TIME := 0.5                 # state 3 (0x82103838)
const REMOVE_AT := 1.0                 # state 4
const MERGE_WINDOW := 0.15             # 0x821c448c
const MERGE_POWER := 1.2               # 0x821c0710
const WISP_EVERY := 0.05               # 0x821bfa40: PN-V1 one wisp record per 0.05 s (states 1 / 2) while t < 1.6
const WISP_MAX := 15                   # records per Pneuma (the count is never reset)
const WISP_UNTIL := 1.6                # 0x821ca718
const WISP_FRAMES := [9, 10]           # p_ram01 frames of the wisp and its companion (40 x 48, origin (-20, -48))
const TILT_RATE := 3.0 / 0.425         # PN-A1: state 2 angle rate 3 / (0.5 (1 + 0.15 (n - 1))), n = 0 -> 7.06 rad/s
const SLOPE_DIV := 1.14                # 0x821dfde0: PN-S2 slide speed divisor on a slope tile

var row := PNEUMA
var dir := 1
var hand := 0                          # 0x350: 0 = X, 1 = Y
var power := 0.0
var dead := false
var done: Dictionary = {}              # candles / bones hit (CharacterAttack._apply_boxes)
var follow := Callable()               # () -> caster body centre
var is_solid := Callable()             # (Vector2) -> bool
var caster: Node2D
var player_attacks: HitCheck.PlayerAttacks
var room_hit: StageHit
var _attack_box: Rect2

var state := 0
var t := 0.0
var alpha := 0.0                       # Lapiste
var speed := 0.0
var scale_f := 1.0                     # 0x3b8: box / sprite scale
var base_bright := 1.0                 # 0x3b4
var vel := Vector2.ZERO
var thrust := 0.0                      # Lapiste +0x1ac: forward speed
var thrust_x := 0.0                    # Lapiste +0x18c: way made, on top of the follow point
var heading := Vector2.ZERO            # 0x380 / 0x384 (the after-hit zeroes it)
var hits := 0                          # 0x398
var merged := false                    # 0x351
var ended := false                     # 0x3cd: the after-hit stopped it
var fade_t := 0.0                      # 0x3ac
var braking := false                   # 0x3cb
var spr: Sprite2D                      # Lapiste only: the Pneuma has no body sprite (PN-V1)
var mat: ShaderMaterial
var feet := Vector2.ZERO               # PN-P1: the owner's feet point at the cast (body-box centre x, feet y); unset = the cast point
var has_feet := false
var tile_at := Callable()              # PN-S2: (Vector2 px) -> tile type byte (0x823c31d8)
var angle := 0.0                       # PN-A1: object angle +0x3bc (counter-clockwise on screen), the tilt of new wisps
var flew := false                      # +0x3cc: set by every flight update, never cleared: no companions after a flight
var wisp_acc := 0.0
var wisp_n := 0                        # +0x39c
var wisps: Array = []                  # 15 records {state, sx, sy, ang, alpha, flip, frame, w: Sprite2D, c: Sprite2D}
var _frames_cache: Array = []

func setup_shot(p_row: int, facing: int, p_hand: int, dmg: float, at: Vector2) -> void:
	row = p_row
	dir = -1 if facing < 0 else 1
	hand = p_hand
	power = dmg
	z_index = DrawOrder.WEAPON
	position = at

## PN-P1: the owner's feet point, read at the init (0x82448998).
func set_feet(p: Vector2) -> void:
	feet = p
	has_feet = true

func _ready() -> void:
	var path := RAM0A if row == LAPISTE else RAM01
	var sf := OpdLoader.load_object(path)
	mat = OpdLoader.make_material(path)
	material = mat
	if row == PNEUMA:
		_build_wisps(path)
		return
	var fr: int = LAPISTE_FRAME[0 if _lapiste_same() else 1]
	var f: Dictionary = (sf.get_meta("frames") as Array)[fr]
	spr = Sprite2D.new()
	spr.texture = OpdLoader.held("%s/frames/%03d.png" % [path, fr])
	spr.material = mat
	spr.centered = false
	spr.position = Vector2(float(f.ox), float(f.oy))
	spr.visible = false
	add_child(spr)

## PN-V1: 15 wisp records, each = a wisp part + a companion part (30 parts of p_ram01), additive, hidden until their record starts; both ride the object point.
## Layer 3 (behind the player) when the facing flag equals the hand flag, else layer 5 (in front) (init 0x82537768).
func _build_wisps(path: String) -> void:
	mat = OpdLoader.make_material(path, OpdLoader.BLEND_ADD)
	material = null
	z_index = DrawOrder.PLAYER - 1 if _lapiste_same() else DrawOrder.FRONT
	for k in WISP_MAX:
		var parts: Array = []
		for j in 2:
			var sp := Sprite2D.new()
			sp.centered = false
			sp.material = mat
			sp.visible = false
			add_child(sp)
			parts.append(sp)
		wisps.append({"state": 0, "sx": 0.0, "sy": 0.0, "ang": 0.0, "alpha": 0.0, "flip": false, "frame": 9, "w": parts[0], "c": parts[1]})

# --- hit boxes -----------------------------------------------------------------------------------------------------

func hit_rects() -> Array:
	if dead:
		return []
	if has_meta("snap"):
		var sn: Dictionary = get_meta("snap")
		sn["power"] = hit_power()   # the merged power is read by the attack's hit pass
	if row == LAPISTE:
		if state != 1 or alpha < LAPISTE_BOX_ALPHA:
			return []
		return [SpriteFlip.box({"x": LAPISTE_BOX.position.x, "y": LAPISTE_BOX.position.y, "w": LAPISTE_BOX.size.x, "h": LAPISTE_BOX.size.y}, position, dir < 0)]
	if merged and base_bright < 2.0:
		return []
	if not (state >= 1 and state <= 3) or t >= BOX_UNTIL or t < BOX_FROM:
		return []
	_attack_box = Rect2(position.x - 10.0 * scale_f, position.y - 50.0 * scale_f, 20.0 * scale_f, 50.0 * scale_f)
	return [_attack_box]

## Power of one hit: Pneuma x 1.2 once merged (0x82538c78: `0x110` x 0x821c0710).
func hit_power() -> float:
	return power * (MERGE_POWER if merged else 1.0)

## After-hit slot: Lapiste has none (pierces); Pneuma counts the hit in states 1 / 2 and stops after the first (merged: after the third) (0x82538ef0).
func on_hit(_e: Node2D) -> void:
	if row != PNEUMA or not (state == 1 or state == 2):
		return
	hits += 1
	if (not merged and hits > 0) or (merged and hits > 2):
		vel = Vector2.ZERO
		heading = Vector2.ZERO
		ended = true

# --- steps ---------------------------------------------------------------------------------------------------------

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	if row == LAPISTE:
		_lapiste(dt)
	else:
		_pneuma(dt)

func _end() -> void:
	dead = true
	queue_free()

## Lapiste: the facing flag (0 = right) equals the hand flag (0 = X, 1 = Y).
func _lapiste_same() -> bool:
	return (0 if dir > 0 else 1) == hand

## Lapiste follow offset from the owner's body centre (0x8253abc0; the runtime float 0x82931ac0 / 0x82931ac4 added on top is not modelled).
func lapiste_offset() -> Vector2:
	return Vector2(LAPISTE_OFFSET_X * dir, LAPISTE_OFFSET_Y[0 if _lapiste_same() else 1])

func _lapiste(dt: float) -> void:
	if follow.is_valid():
		position = (follow.call() as Vector2) + lapiste_offset() + Vector2(thrust_x, 0.0)   # 0x8253abc0 tracks the owner every tick
	match state:
		0:
			Player.attack_se(self, LAPISTE_SE, position)
			thrust = LAPISTE_THRUST
			state = 1
			t = 0.0
			spr.visible = true
		1:
			t += dt
			if t > LAPISTE_THRUST_TIME:   # 0x8253b0f0..0x8253b11c
				thrust = maxf(thrust - LAPISTE_THRUST_BRAKE * dt, 0.0)
			var step := thrust * dt * float(dir)   # 0x8253b22c..0x8253b2d0
			thrust_x += step
			position.x += step
			if t < LAPISTE_HOLD:
				alpha = minf(alpha + LAPISTE_RAMP * dt, 255.0)
			else:
				alpha -= LAPISTE_FALL * dt
			spr.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)
			if alpha <= 0.0 and t >= LAPISTE_HOLD:
				state = 2
		_:
			_end()

func _pneuma(dt: float) -> void:
	match state:
		0:   # 0x8253852c
			Player.attack_se(self, PNEUMA_SE, position)
			scale_f = 1.0
			base_bright = 1.0
			angle = -0.2 * PI * float(dir)   # PN-A1
			speed = SPEED
			heading = Vector2(float(dir), HEADING_Y)
			var fp := feet if has_feet else position
			if _solid(fp + Vector2(0.0, 3.0)):   # PN-P1: the owner's feet + (0, 3) is inside the floor: placed at feet + (6 dir, 3), slides
				position = fp + Vector2(6.0 * float(dir), 3.0)
				speed = 0.0
				heading = Vector2(float(dir), 0.0)
				state = 2
			else:
				angle = 0.3 * PI * float(dir)
				state = 1
		1:
			t += dt
			flew = true
			if t > LIFE:
				state = 4
				vel = Vector2.ZERO
			else:
				vel = heading * speed
				position += vel * dt
				if not ended and _solid(position):   # 0x823c2d80 at the body origin itself (the call passes pos.x / pos.y): inside the floor = contact
					state = 2
					heading = Vector2(float(dir), 0.0)
					angle = PI / 6.0 * float(dir)   # a landing from flight snaps the tilt to pi / 6
					_snap_floor()
			if ended:
				state = 3
				fade_t = 0.0
		2:
			_merge_check()
			t += dt
			if t > BRAKE_AT:
				braking = true
			if not braking:
				speed = minf(t * t * ACCEL_K, SPEED)
			else:
				speed = maxf(speed - ACCEL_K * dt, MIN_SPEED)
			scale_f = maxf(base_bright - 0.5 * t, 0.0)
			angle = minf(angle + TILT_RATE * dt, PI / 6.0) if dir > 0 else maxf(angle - TILT_RATE * dt, -PI / 6.0)   # PN-A1
			var slide := speed
			if tile_at.is_valid() and (int(tile_at.call(position + Vector2(0.0, 1.0))) & 0xc0) != 0:
				slide = speed / SLOPE_DIV   # PN-S2: slope tile under the origin
			vel = Vector2(float(dir) * slide, 0.0)
			# The probes run at the current position, the engine then moves the body by vel (0x82537b28 state 2).
			# Wall: 0x823c2720 (< 0 = in a wall) at (+10, -15), not mirrored by dir; the (-10, -15) probe 0x823c2468 returns 0..16, so it never ends the slide.
			var blocked := _solid(position + Vector2(10.0, -15.0))
			if not _snap_floor():
				blocked = true   # floor probe (0, +5) outside -20 < d < 0
			if not blocked:
				position += vel * dt
			if blocked or t > SLIDE_END or ended:
				state = 3
				fade_t = 0.0
		3:
			t += dt
			vel = Vector2.ZERO
			scale_f = maxf(1.0 - 0.5 * t, 0.0)   # PN-S3: the merge factor is dropped
			angle = maxf(angle - 3.0 * dt, -PI / 6.0) if dir > 0 else minf(angle + 3.0 * dt, PI / 6.0)   # PN-A1
			fade_t += dt
			if fade_t > FADE_TIME:
				state = 4
				t = 0.0
		_:
			t += dt
			vel = Vector2.ZERO
			if t > REMOVE_AT:
				_end()
				return
	_wisps_step(dt)

## The state 2 floor snap (0x82537b28): 0x823c2d80 at (0, +5) returns d = minus the pixels up to the surface (scan of 16 px at most); the origin becomes
## probe + d + 2, i.e. 2 px below the surface line. False when the probe point is not in solid (floor lost).
func _snap_floor() -> bool:
	var p := (position + Vector2(0.0, 5.0)).floor()   # the probes take int coordinates
	var n := 0
	while _solid(p) and n < 16:
		p.y -= 1.0
		n += 1
	if n == 0 or n >= 16:
		return false
	position.y = p.y + 1.0 + 2.0
	return true

## Test the registered attack before movement. Only the querying shot changes.
## A partner that has already merged lets this shot join after the normal window.
func _merge_check() -> void:
	if state != 2 or merged or player_attacks == null or not _attack_box.has_area():
		return
	var other := player_attacks.first_overlap(self, _attack_box, room_hit) as ShanoaWeaponShot
	if other == null or other.dead or other.row != PNEUMA or other.caster != caster or other.hand == hand:
		return
	if t < MERGE_WINDOW or other.merged:
		merged = true
		base_bright = 2.0

## PN-V1 wisp records (0x82537b28 / the part update): a record starts every 0.05 s in states 1 / 2 while t < 1.6 (every update in state 3 while the spent timer <= 0.5 s), never more
## than 15. A started record: x scale (s + 0.2) - rand(-20, 19) 0.01, y scale 0 (0.5 from flight), angle = the object angle + frand(-0.1 pi, 0.1 pi), a random mirror, frame 9 / 10.
func _wisps_step(dt: float) -> void:
	if wisp_n < WISP_MAX:
		var start := false
		if state == 1 or state == 2:
			wisp_acc += dt
			if wisp_acc >= WISP_EVERY and t < WISP_UNTIL:
				wisp_acc -= WISP_EVERY
				start = true
		elif state == 3 and fade_t <= FADE_TIME:
			start = true
		if start:
			var r: Dictionary = wisps[wisp_n]
			wisp_n += 1
			r.state = 1
			r.sx = (scale_f + 0.2) - float(randi_range(-20, 19)) * 0.01
			r.sy = 0.5 if state == 1 else 0.0
			r.ang = angle + randf_range(-0.1 * PI, 0.1 * PI)
			r.alpha = 0.0
			r.flip = randi_range(0, 1) == 0
			r.frame = WISP_FRAMES[randi_range(0, 1)]
	for r in wisps:
		if r.state != 1:
			continue
		r.alpha = minf(r.alpha + 1000.0 * dt, 255.0)
		r.sy += (float(randi_range(-30, 29)) * 0.1 + 4.0) * dt
		r.sx -= 3.0 * dt
		if r.sx <= 0.0:
			r.sx = 0.0
			r.state = 2
			(r.w as Sprite2D).visible = false
			(r.c as Sprite2D).visible = false
			continue
		_show_record(r)
	if flew:
		for r in wisps:
			(r.c as Sprite2D).visible = false

func _show_record(r: Dictionary) -> void:
	var fd: Dictionary = _frames()[r.frame]
	var w: Sprite2D = r.w
	var c: Sprite2D = r.c
	for sp: Sprite2D in [w, c]:
		if sp.texture == null or r.frame != sp.get_meta("frame", -1):
			sp.texture = OpdLoader.held("%s/frames/%03d.png" % [RAM01, r.frame])
			sp.set_meta("frame", r.frame)
		sp.offset = Vector2(float(fd.ox), float(fd.oy))
		sp.flip_h = r.flip
		sp.modulate.a = r.alpha / 255.0
	w.visible = true
	w.scale = Vector2(r.sx, r.sy)
	w.rotation = -r.ang   # vt+0x64 is counter-clockwise on screen
	c.visible = not flew
	c.scale = Vector2(r.sx * 1.5, r.sy / 3.0)
	c.rotation = 0.0
	c.position = Vector2(-3.0 * float(dir), 3.0)

func _frames() -> Array:
	if _frames_cache.is_empty():
		_frames_cache = OpdLoader.load_object(RAM01).get_meta("frames")
	return _frames_cache
