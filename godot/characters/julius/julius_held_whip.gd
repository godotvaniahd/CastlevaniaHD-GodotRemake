## Julius's held whip (dllJulius state 0x27, JULIUS.md 2, CONFIRMED code unless tagged): the shared Belmont rope (BelmontHeldWhip, host effect 10, 16 links)
## started in the direction of the lash: the Enter (0x832e1ee8) asks the stroke pick again and takes per direction the body anim, the hand point and the
## rope's start angle (x pi, 0 = forward, - = up): stand forward 0xbb (37, -32) 0, up 0xc1 (0, -59) -1/2, up-forward 0xc2 (27, -52) -1/4, crouch 0xbc (37, -16) 0,
## air forward 0xbd (37, -32) 0, up 0xc3 / up-forward 0xc4 as standing, down-forward 0x4b (11, -15) +1/4, down 0x4c (1, -10) +1/2. Update (0x832e21f0):
## an air hold that lands keeps going on the floor with the stand anim of its direction (0xbd -> 0xbb, 0xc3 -> 0xc1, 0xc4 -> 0xc2), a down hold that lands ends
## (idle); a stand hold that loses the floor goes on in the air (0xbb -> 0xbd, 0xc1 -> 0xc3, 0xc2 -> 0xc4), a crouch hold falls. A rise into the hold keeps
## rising, slowed by vy x (1 - 12 dt) while vy < -32. Releasing X: crouch -> crouched with the recovery 0xc0, stand -> idle with 0xbf, air -> fall.
class_name JuliusHeldWhip extends BelmontHeldWhip

## Per stroke (vt+0x414 value): body anim, hand point from the feet (facing right), start angle x pi.
const KINDS := {
	0: [0xbb, Vector2(37, -32), 0.0], 1: [0xbc, Vector2(37, -16), 0.0], 2: [0xbd, Vector2(37, -32), 0.0],
	3: [0xc1, Vector2(0, -59), -0.5], 4: [0xc2, Vector2(27, -52), -0.25], 5: [0xc3, Vector2(0, -59), -0.5],
	6: [0xc4, Vector2(27, -52), -0.25], 7: [0x4b, Vector2(11, -15), 0.25], 8: [0x4c, Vector2(1, -10), 0.5]}
## Ground <-> air counterparts of the strokes.
const TO_AIR := {0: 2, 3: 5, 4: 6}
const TO_GROUND := {2: 0, 5: 3, 6: 4}
## Recovery anims after a ground release (the Enter's second anim, 0xbf / 0xc0).
const REC_STAND := 0xbf
const REC_CROUCH := 0xc0

## Stroke of the running hold.
var stroke := 0
## The magnet swing whose flight the hold replaces.
var swing: JuliusSwing = null

func _init() -> void:
	links = 16

func begin() -> void:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		return
	if swing != null:
		swing.stop_flight()
	attack.recovery = ""
	stroke = (attack as JuliusAttack).stroke_for(attack.aim()) if attack is JuliusAttack else 0
	if p.on_ground and attack.crouch:
		stroke = 1
	if not p.on_ground:
		if not stroke in [2, 5, 6, 7, 8]:
			stroke = 2
		pose_kind = Pose.AIR
		_air_start()
	else:
		if not stroke in [0, 1, 3, 4]:
			stroke = 0
		pose_kind = Pose.CROUCH if stroke == 1 else Pose.STAND
	active = true
	prev_dirs = _dirs()
	done.clear()
	if p.on_ground:
		_stop()
	_lay_rope(true)
	timer = 0.0
	_acc = 0.0
	_show_rope(true)

func pose() -> String:
	if active:
		return "a%03d" % player.def.opd_of(int(KINDS[stroke][0]))
	return inner.pose() if inner != null else ""

func hand() -> Vector2:
	var h: Vector2 = KINDS[stroke][1]
	return Vector2(h.x * player.facing, h.y)

## Start: the rope lies straight out from the hand at the start angle (0 = forward, MEASURED for Jonathan; effect 10 Start 0x824655a0
## places link i at i * length * (cos a, sin a)). The limp re-lay hangs it straight down.
func _lay_rope(start := false) -> void:
	pos.clear()
	vel.clear()
	var a := float(KINDS[stroke][2]) * PI
	var d := Vector2(cos(a), sin(a))
	for i in links:
		pos.append(d * (i * LINK_LEN) if start else Vector2(0.0, i * LINK_LEN))
		vel.append(Vector2.ZERO)

func _skill_update(dt: float) -> bool:
	if not active:
		return inner != null and inner.update(dt)
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		_end_hold()
		return false
	if not x_held():
		_end_hold()
		return false
	var airborne := not p.on_ground
	if pose_kind == Pose.CROUCH or pose_kind == Pose.STAND:
		if airborne:
			if not TO_AIR.has(stroke):
				_end_hold()   # crouch hold losing the floor: fall
				return false
			stroke = TO_AIR[stroke]
			pose_kind = Pose.AIR
			_air_start()
	elif not airborne:
		if not TO_GROUND.has(stroke):
			_no_recovery = true   # JS-H1: ChangeState(1, 0), no 0xbf recovery
			_end_hold()   # a down / down-forward hold that lands ends into idle
			return false
		stroke = TO_GROUND[stroke]
		pose_kind = Pose.STAND
		_seek_end = true
		_stop()
	if p.on_ground:
		_stop()
	else:
		_rise_damp(dt)   # JS-H2: only when the hold started from the jump rise 0xb / 0xc
	_step(dt, _press(_dirs()))
	_hits()
	return false

func _end_hold() -> void:
	var p := player
	var recover := not _no_recovery
	var was_ground := p.on_ground
	var crouched := pose_kind == Pose.CROUCH
	super._end_hold()
	if recover and was_ground and not p.dead and p.hurt_t <= 0.0 and not p.knock:
		var n := "a%03d" % maxi(p.def.opd_of(REC_CROUCH if crouched else REC_STAND), 0)
		attack.recovery = n
		attack.recovery_crouch = crouched
		attack.recovery_left = attack._anim_ticks(n)
