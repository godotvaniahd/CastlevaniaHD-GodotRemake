## One Zhu Que bird (beast row 1; class 0x8254a818, vtable 0x821f0468, movement 0x8254ab60; MARIA.md 3). The cast creates two birds at the cast point (the invisible
## main object 0x8254a390 only spawns them and ends with them): flag 1 flies left first, flag 0 right first. Each bird turns at 2 pi rad/s from the angle pi
## (horizontal, outward) up through 270 deg (straight up) to 400 deg (40 deg below horizontal, inward), so it loops up and over; the speed starts at 300 px/s and
## grows by 50 per second. Velocity = (speed cos a, speed sin a) with the x sign +1 for flag 1 and -1 for flag 0. State 0 lasts until the angle reaches 400 deg
## (0.61 s), state 1 flies on until it is within 20 px of the cast height, state 2 slows the vertical speed by 750 px/s^2 (speed x sin 400 deg to start) until it is
## more than 100 px from the cast height, then the 0.2 s fade (state 3) removes it. A solid object ends it at once (slot +0x90). It pierces enemies and ignores tiles
## (no slot +0x6c). Damage is sub-weapon record 1, the Axe (the ctor passes category 1, id 1; MARIA.md 5). Sprite p_mws00 anim 3, hit box 16 x 16.
## MEASURED (Xenia log maria_zhu2, 5 birds, MARIA.md 3c): the whole path above (turn, 253 px/s outward after the loop, state 2 slowing at 750 px/s^2 from +212 down to
## -425, the state 3 switch at 100 px above the cast height) reproduces the logged positions within about 6 px; in state 3 the VELOCITY IS KEPT (the bird flies on
## at (+-253, -425) during the fade, only the hit flag goes off); cast height = feet + 5.5 (+0x190); the bird is gone about 2.07 s after the cast. The state 1 -> 2
## distance is the code's 20 (0x820f8cdc); the logged birds entered state 2 at 20.0 / 16.2 / 16.7 px above the cast height (back-computed from (y, vy)), which fits it.
class_name MariaZhuQue extends MariaShot

func _init() -> void:
	use_pivot = true   # M-P1
	var record: Dictionary = ItemCatalog.row(MariaSpells.AXE_ID)
	exe_flags = CharacterSpells.set_shot_contact(self, int(record.o06), int(record.o08))

const TURN_RATE := TAU            # 0x8292e05c (static init: 2 pi)
const A_UP := 4.71238898          # 270 deg
const A_END := 6.98131701         # 400 deg (0.0174533 x 400)
const SPEED0 := 300.0             # 0x821d9470
const SPEED_GAIN := 50.0          # 0x821c4524
const SINK_DECEL := 750.0         # 0x821ecd38
const SOUND := 0x1eb
const SE_CRY := 0x1ed              # SE_PL_SUZAKU: the main object's start slot 0x8254a6d0, once per cast
const NEAR := 20.0                # 0x820f8cdc (= 20, CONFIRMED in honeb.md): state 1 -> 2 distance to the cast height; maria_zhu2 entries 20.0 / 16.2 / 16.7 px fit it

var flag := 1                     # +0x194: 1 = left first
var angle := PI                   # +0x178
var speed := SPEED0               # +0x184
var cast_y := 0.0                 # +0x190
var after: AfterimageTrail = null

func setup_bird(f: int, type: int, dmg: float, at: Vector2) -> void:
	base_dir = MWS
	setup(1, type + 1, 1, dmg, at)
	flag = f
	cast_y = at.y

func _sign() -> float:
	return 1.0 if flag != 0 else -1.0

func _start() -> void:
	z_index = DrawOrder.FRONT   # layer 5 (0x8254ab20)
	set_anim("mws00", 3)
	if flag == 1:
		Player.attack_se(self, SE_CRY, position)
	if flag == 1 and get_parent() != null:   # ZQ-T1: afterimage on the flag-1 bird only (0.3, 1.0, 0.03)
		after = AfterimageTrail.new()
		after.z_index = z_index - 1
		after.material = spr.material
		after.start(0.3, 1.0, 0.03)
		after.free_when_done = true
		get_parent().add_child.call_deferred(after)
	_velocity()
	face(1 if vel.x >= 0.0 else -1)

func _exit_tree() -> void:   # the bird is gone: the trail draws its last ghosts and frees itself
	if after != null and is_instance_valid(after):
		after.stop()

func _velocity() -> void:
	vel = Vector2(speed * cos(angle) * _sign(), speed * sin(angle))

func _update(dt: float) -> void:
	life += dt
	if life > 20.0:
		remove()
		return
	snd_t += dt
	if snd_t > 0.2:   # every state (0x8254ab90)
		snd_t = 0.0
		Player.attack_se(self, SOUND, position)
	_anim_step(dt, true)
	if after != null and is_instance_valid(after) and state < 3:
		after.set_frame_source(spr.texture, spr.position, spr.flip_h, false)
		after.record_frame(global_position, rotation)
	match state:
		0:
			angle += TURN_RATE * dt
			speed += SPEED_GAIN * dt
			if angle > A_END:
				angle = A_END
				state = 1
				set_anim("mws00", 4)   # ZQ-S1: anim 4 at the angle clamp
			_velocity()
			face(1 if vel.x >= 0.0 else -1)
		1:
			_velocity()
			if absf(cast_y - position.y) < NEAR:
				state = 2
				speed *= sin(angle)
		2:
			rotation -= float(dir) * 2.0 * dt   # ZQ-S1: state 2: angle += side x 2 rad/s (0x8254ab60), counter-clockwise: the rising bird lifts its head
			speed -= SINK_DECEL * dt
			vel.y = speed
			if absf(cast_y - position.y) > 100.0:
				harmful = false   # MEASURED: the hit flag goes off here, the velocity is kept (the bird flies on at vy -425 while it fades)
				state = 3
		3:
			fade_step(dt)

## Slot +0x90 (0x8254b1d0): while the hit flag is on and the state is below 3, the bird stops, loses its hit flag and fades.
func _on_solid() -> void:
	if harmful and state < 3:
		vel = Vector2.ZERO
		harmful = false
		state = 3
