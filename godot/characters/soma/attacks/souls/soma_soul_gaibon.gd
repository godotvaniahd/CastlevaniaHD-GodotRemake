# Soma's Gaibon familiar (DLC local 0x39, RB toggle; SO-B2-16, docs/attacks/soul/gaibon.md): `dllshotPSgaibonsoul`. p_gs14 anim 0 looped (anim 1 while it attacks), art faces left (x mirror when
# dir > 0), launched from the body middle + (-50 dir, +50) at 539.46 px/s braking 1078.92 px/s^2 (alpha +2.997/s) for 0.5 s, then follows the home point H = owner + (-50 dir, -60):
# speed +359.64/s up to 119.88 when >= 100 px away, eases to 59.94 (down 299.7 / up 59.94 per s) at 30..100 px, brakes 59.94/s inside 30 px (heading turns 0.1 rad per update
# toward H); speed 0 -> hover (a bob: heading up, speed 0 -> 29.97 -> 0, then down), back to following when Soma moved or is > 50 px off the hover height.
# While the attack cooldown is clear (3.0 s at level 1 .. 1.5 s at level 9: (8 - rank) 0.1875 + 1.5 clamped [1.5, 3]) it searches enemies within 200 px: a hit starts the attack: speed 0,
# anim 1, hit ON, afterimage trail, SE 0x215; after 0.5 s it dashes at 539.46 px/s braking 779.22 px/s^2 (about 187 px) toward the stored target point, then hit off, anim 0, follows again.
# Ending (RB release): alpha -2.997/s, removed at 0.5 s. Flags 0x80000022 (row), knock 150, re-hit 20 f. Flies through walls, pierces. Rule 9: BREAKABLE NO (no hurt record).
class_name SomaSoulGaibon extends SomaDllShot
const FLAGS := 0x80000022
const LAUNCH_SPEED := 539.46
const SE := 0x215
var speed := 539.46
var heading := 0.0
var home := Vector2.ZERO
var cooldown_len := 3.0
var cooldown_on := false
var cooldown_t := 0.0
var sub := 0
var sub_t := 0.0
var tgt := Vector2.ZERO
var ending := false
var last_owner := Vector2.INF
var bob_up := true
var bob_rising := true
var bob_speed := 0.0
var attacks := 0

func _init() -> void:
	sheet = "res://assets/fx/skill/dlc_gs14"
	anim = 0
	self_step = false
	alpha = 0.0

func setup_gaibon(facing: int, dmg: float, lvl: int, origin: Vector2) -> void:
	setup_soul(lvl, facing, dmg)
	position = origin + Vector2(-50.0 * dir, 50.0)

func _init_soul() -> void:
	cooldown_len = clampf((8.0 - float(rank)) * 0.1875 + 1.5, 1.5, 3.0)
	heading = -0.9599 if dir > 0 else -PI + 0.9599
	flip_x = dir > 0
	box_on = false
	tag(FLAGS, 150.0)
	set_meta("rehit_time", 20.0 / 59.94)

func _ofs() -> Vector2:
	return owner_point.call() if owner_point.is_valid() else position

func release() -> void:
	ending = true

func _update(dt: float) -> void:
	if ending and state < 4:
		box_on = false
		state = 4
		t = 0.0
		speed = 0.0
		trail_release()
	if owner_facing.is_valid() and state < 4:
		dir = int(owner_facing.call())
	match state:
		0:
			speed = maxf(speed - 1078.92 * dt, 59.94)
			alpha = minf(alpha + 2.997 * dt, 1.0)
			if t >= 0.5:
				speed = 59.94
				alpha = 1.0
				state = 1
		1:
			_follow(dt)
		2:
			_hover(dt)
		3:
			_attack(dt)
		4:
			speed = 0.0
			alpha -= 2.997 * dt
			if t >= 0.5:
				alpha = 0.0
				remove()
				return
	vel = Vector2.from_angle(heading) * speed
	last_owner = _ofs()

func _clock(dt: float) -> void:
	if cooldown_on:
		cooldown_t += dt
		if cooldown_t >= cooldown_len:
			cooldown_on = false
			cooldown_t = 0.0

func _search() -> bool:
	if cooldown_on:
		return false
	var e := search_tick(position, 200.0, _ofs())
	if e == null:
		return false
	tgt = enemy_point(e)
	state = 3
	sub = 0
	sub_t = 0.0
	attacks += 1
	return true

func _follow(dt: float) -> void:
	flip_x = dir > 0
	home = _ofs() + Vector2(-50.0 * dir, -60.0)
	var d := (home - position).length()
	_clock(dt)
	if d >= 100.0:
		speed = minf(speed + 359.64 * dt, 119.88)
	else:
		if _search():
			return
		if d >= 30.0:
			speed = speed - 299.7 * dt if speed > 59.94 else minf(speed + 59.94 * dt, 59.94)
		else:
			speed = clampf(speed - 59.94 * dt, 0.0, 59.94)
	if d >= 30.0:
		heading = turn_toward(heading, (home - position).angle(), 0.1 * dt * 60.0)
	if speed <= 0.0:
		state = 2
		bob_up = true
		bob_rising = true
		bob_speed = 0.0

func _hover(dt: float) -> void:
	_clock(dt)
	if _search():
		return
	var o := _ofs()
	if (last_owner != Vector2.INF and o != last_owner) or absf(position.y - (o.y - 60.0)) > 50.0:
		state = 1
		return
	heading = -PI * 0.5 if bob_up else PI * 0.5
	bob_speed += (29.97 if bob_rising else -29.97) * dt
	if bob_speed >= 29.97:
		bob_speed = 29.97
		bob_rising = false
	elif bob_speed <= 0.0:
		bob_speed = 0.0
		bob_rising = true
		bob_up = not bob_up
	speed = bob_speed

func _attack(dt: float) -> void:
	match sub:
		0:
			flip_x = tgt.x > position.x
			play(1)
			speed = 0.0
			cooldown_on = true
			cooldown_t = 0.0
			box_on = true
			trail_make(0.3, 1.5, 0.02)   # SO-G6: anim trail made with anim 0, scale0 1.5 (the oldest ghosts draw at 1.5 x)
			Player.attack_se(self, SE, position)
			sub = 1
			sub_t = 0.0
		1:
			sub_t += dt
			if sub_t >= 0.5:
				flip_x = tgt.x > position.x
				heading = (tgt - position).angle()
				speed = 539.46
				sub = 2
		2:
			trail_move()   # moved only in sub 2 with the current anim and flip
			speed = maxf(speed - 779.22 * dt, 0.0)
			if speed <= 0.0:
				sub = 3
		3:
			box_on = false
			play(0)
			trail_release()
			state = 1
