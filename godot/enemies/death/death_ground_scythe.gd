# Death's ground scythe (state 5, class 0x824ebb50, vtable 0x821ecb80, size 0x1a4; read 2026-11-09, docs/enemies/death.md "Shots"). A small scythe (p_sgami00 anim 0x20
# kogama2 kirakira) appears, waits, then flies straight for `delay`, then homes on the target's live point. CONFIRMED from the update 0x824ebd50:
#   state 0: heading = normalize(aim - pos), angle a = its angle, turn side = (a > 0, i.e. heading x > 0), sprite rotation a (a = heading.angle_to(DOWN), heading = (sin a, cos a)), SE 0x178 -> state 1; state 1: anim end -> state 2;
#   state 2: after 2.8 s start the afterimage trail (0x82233d28: life 0.2, scale 1.0, interval 0.06; frame anim 0x21), speed 2.0 -> state 3; state 3: every 0.02 s
#   speed += 6 up to 512; while the delay d > 0 (d -= dt) v = heading x speed; afterwards homing: clock += dt, desired angle toward the target's live point (else the aim point),
#   turn r = 0.00942 rad per update (0.0314 after 1.0 s of homing; runtime globals 0x828fff64 / 68, PE values), side 0: if a < desired or |a - desired| < r or |a - desired| > 2r
#   then a -= r else a = desired, and below -2.199115: a = -2.199115 - (clock / dt) x 0.00628; side 1 mirrored (+); heading = (sin a, cos a), v = heading x speed;
#   after 5.0 s of homing: trail removed, anim 0x20 reversed, state 4; state 4: anim end -> removed. No tile slot (passes walls).
# Flags 0x40000021 (no bit 3): NOT breakable (rule 9: no hit / hurt slot). Power = owner ATK x 1.0 (weapon base 0x82481d60: an enemy owner's +0xa8 into +0x110, +0x114 = 1.0; RE pass 7).
# Box (RE pass 7): the OPD boxes of the current frame as quads rotated with the sprite (+0xc1 = 1, hit_quads); speed is px/s (weapon tick 0x824823a0: pos += v dt), the turn
# constants are per 60 Hz update (scaled by dt x 60); sprite rotation = -a (CONFIRMED 2026-11-12, FACTS "Sprite angle handedness").
class_name DeathGroundScythe extends EnemyProjectile

const ANIM_APPEAR := 0x20
const ANIM_TRAIL := 0x21
const WAIT := 2.8
const SPEED0 := 2.0
const SPEED_STEP := 6.0
const SPEED_EVERY := 0.02
const SPEED_MAX := 512.0
const TURN := 0.00942
const TURN_LATE := 0.0314
const TURN_LATE_AT := 1.0
const A_LIMIT := -2.199115
const A_RUN := 0.00628
const HOME_END := 5.0
const SE_APPEAR := 0x178

var boss: Node = null
var target: Node2D = null
var aim := Vector2.ZERO
var delay := 0.0
var flipped := false
var flags := 0x40000021
# is_solid: StageHit.point
var state := 0
var t := 0.0
var speed := 0.0
var speed_t := 0.0
var home_t := 0.0
var over_n := 0.0               # +0x194 / dt: updates past the angle limit
var angle := 0.0
var side := 0
var heading := Vector2.RIGHT
var part: DeathPart = null
var trail: AfterimageTrail = null

func _init() -> void:
	harmful = false   # until its own code switches it on

func _ready() -> void:
	z_index = DrawOrder.FRONT - 1   # 0x824ebc70: layer 5, base depth 24934: behind Death
	var fr := DeathScythe.frames()
	part = DeathPart.make(fr, DeathScythe._mat, 1.0, 0)
	part.mirror = flipped
	part.visible = true
	add_child(part)
	part.play_anim(ANIM_APPEAR, false, true)
	harmful = true

func _live_point() -> Vector2:
	if target != null and is_instance_valid(target):
		return target.target_point() if target.has_method("target_point") else target.position
	return aim

## Load 0x824ebc70 sets +0xc1 = 1, so the weapon base region walk 0x824844b8 registers each frame box as a QUAD through the part's vt+0x80 (0x8225c270 -> 0x823d39d0:
## the box corners turned by the sprite angle +0x38 and scale about the frame pivot (0, 0) = the object point), i.e. the box rotates with the drawn scythe.
func hit_quads() -> Array:
	var out := []
	if dead or state < 1:
		return out
	for b in HitCheck.frame_boxes(part.sprite_frames, part.animation, part.frame):
		var r: Rect2 = SpriteFlip.box(b, position, flipped, 0.0)
		var q := PackedVector2Array()
		for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			q.append(position + (c - position).rotated(part.rotation))
		out.append(HitQuad.new(q))
	return out

## Bounding rects of the quads (broad tests, debug overlay); hits_rect is the exact test (player_damage prefers it).
func hit_rects() -> Array:
	return hit_quads().map(func(q: HitQuad) -> Rect2: return q.bounds())

func hits_rect(rect: Rect2) -> bool:
	for q in hit_quads():
		if q.intersects(rect):
			return true
	return false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	match state:
		0:
			heading = (aim - position).normalized()
			if heading == Vector2.ZERO:
				heading = Vector2.RIGHT
			angle = atan2(heading.x, heading.y)   # 0x825c0d50(heading, (0, 1)) = heading.angle_to(DOWN): 0 = down, + toward +x (listing 2026-11-10)
			side = 1 if angle > 0.0 else 0
			part.rotation = -angle
			SePlayer.enemy_play(self, SE_APPEAR, position)
			state = 1
		1:
			if not part.busy:
				state = 2
				t = 0.0
		2:
			t += dt
			if t > WAIT:
				trail = AfterimageTrail.new()
				trail.setup(part.sprite_frames, ANIM_TRAIL, DeathScythe._mat)
				trail.start(0.2, 1.0, 0.06)
				trail.z_index = -1
				add_child(trail)
				speed = SPEED0
				state = 3
		3:
			speed_t += dt
			if speed_t > SPEED_EVERY:   # 0x824ebdbc: the timer starts again at 0, so every 2nd update
				speed_t = 0.0
				speed = minf(speed + SPEED_STEP, SPEED_MAX)
			delay -= dt
			if delay > 0.0:   # 0x824ebe10
				vel = heading * speed
			else:
				home_t += dt
				_turn(dt)
				vel = heading * speed
				part.rotation = -angle
			position += vel * dt
			ShotTileHit.through(self, is_solid, position)
			if trail != null:
				trail.record(global_position, flipped, 0.0)
				if not trail.samples.is_empty():
					trail.samples[-1]["rot"] = -angle   # 0x824ec294: the trail object gets the sprite's own angle +0x178 (Godot = -a)
			if home_t > HOME_END:
				if trail != null:
					trail.hide_trail()
					trail.queue_free()
					trail = null
				part.play_anim(ANIM_APPEAR, false, true, true)
				harmful = false
				state = 4
				t = 0.0
		_:
			if not part.busy:
				dead = true
				queue_free()

func _turn(dt: float) -> void:
	var k := dt * 60.0
	var r := (TURN_LATE if home_t > TURN_LATE_AT else TURN) * k
	var dd := _live_point() - position
	var des := atan2(dd.x, dd.y)   # the same signed angle against the axis (0, 1)
	if side == 0:
		if angle < des or absf(angle - des) < r or absf(angle - des) > 2.0 * r:
			angle -= r
		else:
			angle = des
		if angle < A_LIMIT:
			over_n += k   # 0x824ec0b8
			angle = A_LIMIT - over_n * A_RUN
	else:
		if angle > des or absf(angle - des) < r or absf(angle - des) > 2.0 * r:
			angle += r
		else:
			angle = des
		if angle > -A_LIMIT:
			over_n += k   # 0x824ec054
			angle = -A_LIMIT + over_n * A_RUN
	heading = Vector2(sin(angle), cos(angle))   # 0x824ebd50: (sin a, sin(a + pi / 2)) normalised; the sprite gets vt+0x64(a) (2026-11-10: was (cos a, sin a), a mirror about y = x)
