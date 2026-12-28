## Cross (row 3, global id 1554; ctor 0x8251bfb0, update 0x8251c518, JONATHAN.md 4 "The other eleven objects"). Flies 300 px/s forward to
## 120 px past its spawn x, turns over an angle 0..pi at 2pi rad/s (a quarter of that speed between 3pi/8 and 5pi/8; vx = cos x 300), comes
## back at 300 until 120 px behind the spawn x, then fades over 0.5 s (still hurting). After the outward leg the thrower catches it by
## touching it (gone). A tile or a solid object bounces it (80 against its motion, -120 up, no hit, falls, fades 0.5 s). Spins 6pi rad/s
## (x1.3 in the slow part of the turn); sound 0x13 every 0.2 s. Pierces. Damage also scales with Staurolite (BelmontSubweapons).
## Afterimages every 0.04 s: BelmontCrossGhost.
class_name BelmontCross extends BelmontShot

func _init() -> void:
	wall_fx = true
	tile_precheck = true   # ctor 0x8251bfb0 sets shell +0x15e = 1 (SO-P6-2)

const SPAWN := Vector2(12, -12)
const SPEED := 300.0
const REACH := 120.0
const TURN := TAU            ## 0x8292cc14 = 2pi
const SPIN := 3.0 * TAU      ## 0x8292cc18 = 6pi
const LIFE := 60.0
const FADE := 0.5
const GHOST_EVERY := 0.04

enum { OUT, BACK, TURNING, FADING, CAUGHT }
var state := OUT
var start_x := 0.0
var turn := 0.0              ## +0x184
var state_t := 0.0           ## +0x174
var sound_t := 0.0
var bounced := false
var ghost_t := 0.0
var prev_pos := Vector2.ZERO   # previous position (+0x190)
var spin_sign := 1.0           # CR-S1

func _start() -> void:
	set_frame("uy00", 2 if b == 8 else 0)
	start_x = position.x
	prev_pos = position
	vel = Vector2(SPEED * dir, 0.0)

func _update(dt: float) -> void:
	if age > LIFE:
		remove()
		return
	var slow := false
	match state:
		OUT:
			if (prev_pos.x - start_x) * dir > REACH:   # +0x190, the position before this move (stored by the pre-step 0x8251c370)
				state = TURNING
				state_t = 0.0
		TURNING:
			state_t += dt
			slow = turn > 3.0 * PI / 8.0 and turn < 5.0 * PI / 8.0
			turn += TURN * (0.25 if slow else 1.0) * dt
			if turn >= PI:
				state = BACK   # vx stays at the turn's last value (298.357 at 60 fps)
				state_t = 0.0
			else:
				vel.x = cos(turn) * SPEED * dir
		BACK:
			if (prev_pos.x - start_x) * dir < -REACH:
				state = FADING
				state_t = 0.0
		FADING:
			state_t += dt
			if bounced:
				fall(dt)
			fade(state_t, 510.0)
			if state_t > FADE:
				remove()
				return
		CAUGHT:   # set by the pre-step, removed by the update that follows
			remove()
			return
	rotation += SPIN * (1.3 if slow else 1.0) * dt * float(dir) * spin_sign
	if state < FADING:
		sound_t += dt
		if sound_t > 0.2:
			sound_t = 0.0
			Player.attack_se(self, 0x13, position)   # SE_SW_CROSS
	ghost_t += dt
	if state < FADING and ghost_t > GHOST_EVERY:   # CR-G1: an afterimage every 0.04 s while out / turning / back
		ghost_t = 0.0
		if get_parent() != null:
			BelmontCrossGhost.ghost(get_parent(), position, rotation, dir, b)
	if state != OUT and _caught():
		state = CAUGHT
	prev_pos = position

## Pre-step 0x8251c370: after the outward leg the thrower's body catches it.
func _caught() -> bool:
	if thrower == null or not thrower.has_method("body_rect"):
		return false
	var hit := _segment_hits(prev_pos, position, thrower.body_rect())   # CR-C1: the swept segment, not just the box
	return hit

## Slot +0x6c (0x8251c978) -> +0x90 (0x8251c9b0): bounce off, harmless, falling and fading.
func _on_tile(_t: int) -> void:
	_on_solid()

func _on_solid() -> void:
	if bounced:
		return
	bounced = true
	spin_sign = -1.0   # CR-S1: the spin reverses after a bounce
	harmful = false
	vel = Vector2(-80.0 if vel.x > 0.0 else 80.0, -120.0)
	state = FADING
	state_t = 0.0
	Player.attack_se(self, 0x32, position)

## Does the segment a -> b touch rect r (CR-C1: centre segment against the thrower's body box)?
static func _segment_hits(a: Vector2, b_: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b_):
		return true
	var t0 := 0.0
	var t1 := 1.0
	var d := b_ - a
	for axis in 2:
		var lo: float = r.position[axis]
		var hi: float = r.end[axis]
		if absf(d[axis]) < 1e-9:
			if a[axis] < lo or a[axis] > hi:
				return false
		else:
			var u := (lo - a[axis]) / d[axis]
			var v := (hi - a[axis]) / d[axis]
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
			if t0 > t1:
				return false
	return true
