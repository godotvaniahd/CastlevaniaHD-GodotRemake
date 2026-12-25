# Soma's Ghost guardian soul (RB, soulset 32, local 0x12, class 5; summon variant 5 -> class 0x8257adf8, init 0x8257b0c0, update 0x8257b6e0, box slot 0x8257c610; docs/attacks/soul/ghost.md).
# Everything it shares with the Bat is in SomaSoulFamiliar. CONFIRMED from the code (2026-10-24, 2026-10-31, whole class 2026-12-25):
# count 1 / 2 / 3 for type < 4 / 4..7 / 8 (summon +0x179); sprite data/opd/skill/mg/p_mg13.opd anim 1 (A_BOR1); orbit phase (pi / n) x 1.7 x (i - 1) (0x829020a4, 0x821de35c).
# Follow: speed +-0.5 per update toward 70 + rand(0..70) (0x821c4510); step = min(speed, distance to the anchor) + 10 + 0.2 rand(-10, 10); the heading turns at most 0.03 rad per
# update (0x821beebc), in the attack too. Search radius 210 px (0xd2).
# Attack: starts at the follow step's speed; sub 0 drawn toward the target; sub 1 turns toward the point, speed **+2 per update** up to 80 (0x821d8f38, 0x821d64d0), drawn by the sign
# of vx, until within sqrt(20) px of the point or 3.0 s; sub 2 speed x 0.95 per update until it is under the cruise speed, then follow again.
# It hurts while its alpha is over 127 (box slot 0x8257c610) with the frame box 14 x 14. Released, it fades while following and in sub 1. No sound in the update.
class_name SomaSoulGhost extends SomaSoulFamiliar
const DIR := "res://assets/fx/skill/mg/mg13"
const ANIM := 1
const PHASE_K := 1.7
const CRUISE_MIN := 70.0
const CRUISE_RAND := 70.0
const SPEED_STEP := 0.5        # per 60 Hz update
const JITTER := 10.0
const ATTACK_ACC := 2.0        # per 60 Hz update (0x821d8f38)
const ATTACK_MAX := 80.0
const ATTACK_NEAR := 20.0      # squared distance
const ATTACK_TIME := 3.0
const BRAKE := 0.95            # per 60 Hz update
const TURN := 0.03             # rad per update (0x821beebc)
const RANGE := 210.0
const HURT_ALPHA := 127.5

func _dir_path() -> String: return DIR
func _anim() -> int: return ANIM
func _range() -> float: return RANGE
func _speed_step() -> float: return SPEED_STEP
func _turn_step() -> float: return TURN
func _drift() -> float: return JITTER + 0.2 * rng.randf_range(-JITTER, JITTER)
func _fading() -> bool: return state == 2 or (state == 3 and sub == 1)

func setup_bat(i: int, count: int, p_facing: int, dmg: float, origin: Vector2) -> void:
	_setup(i, count, p_facing, dmg, origin)
	set_meta("hit_flags", 0x80001002)   # SO-P5-5: 0x80000002 | element bit 7 (ghost.md), knock 0
	set_meta("knock_speed", 0.0)
	phase = PI / float(n) * PHASE_K * float(i - 1)
	cruise = CRUISE_MIN + rng.randf_range(0.0, CRUISE_RAND)

func hit_rects() -> Array:
	return _frame_rects() if not dead and alpha >= HURT_ALPHA else []

func _attack_from(step_speed: float) -> void:
	speed = step_speed

func _attack(dt: float, f: float) -> void:
	var to := target_pos - position
	match sub:
		0:
			found = false
			attack_dir = vel.normalized()
			att_t = 0.0
			sub = 1
			_look(to.x >= 0.0)
		1:
			if vel != Vector2.ZERO:   # 0x8257c460
				_look(vel.x > 0.0)
			_turn(to, f)
			attack_dir = Vector2.from_angle(heading)
			speed = minf(speed + ATTACK_ACC * f, ATTACK_MAX)
			att_t += dt
			vel = attack_dir * speed
			if to.length_squared() < ATTACK_NEAR or att_t > ATTACK_TIME:
				att_t = 0.0
				sub = 2
		2:
			speed *= pow(BRAKE, f)
			vel = attack_dir * speed
			if attack_dir != Vector2.ZERO:
				heading = attack_dir.angle()
			if speed < cruise:
				state = 2
				sub = 0
