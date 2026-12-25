# Soma's Bat guardian soul (RB, soulset 48, summon variant 4 -> class 0x82579600, init 0x825798c8, update 0x82579c00, box slot 0x8257add0; docs/attacks/soul/bat.md).
# Everything it shares with the Ghost is in SomaSoulFamiliar. CONFIRMED from the code (2026-10-23, 2026-10-31, whole class 2026-12-25):
# count 1 / 2 / 3 for type (level - 1) < 4 / 4..7 / 8 (0x82577520, +0x179); orbit phase PI / n x (i - 1) (+0x1a8), angle = phase x 2.5 (0x821d4ac4).
# Follow: speed +-1 per update toward 100 + rand(0..100) (0x821c4464); step = min(speed, distance to the anchor) (0x8257ad18) + 0.2 rand(-30, 30) + 30; the heading turns at most
# 0.05 rad per update (0x821bfa40). Search radius 300 px (0x12c).
# Attack: sub 0 recoil vel -= dir x 100, drawn toward the target; sub 1 vel x 0.95 per update for 0.5 s (0x82103838), then aims again at the same point, speed = 0; sub 2 speed +40 per
# update up to 400, vel = dir x speed, until within sqrt(30) px of the point or 1.0 s; sub 3 speed and vel x 0.85 per update until speed < cruise, then follow again.
# **It hurts only in sub 2** (box slot 0x8257add0: state 3 and sub 2), with the OPD frame boxes of anim 2 (13 px wide, 12..29 high). It fades out only while following.
# Wings: anim rate = |v| x 0.01 following, |v| / 110 attacking (part vt+0xec). SE 0x9e (follow) / 0x9f (attack) at each anim wrap (part byte +0x4a).
class_name SomaSoulBat extends SomaSoulFamiliar
const ORBIT_K := 2.5
const DASH_ACC := 40.0        # per 60 Hz update (0x821d8f34)
const DASH_MAX := 400.0       # 0x821eb7e0
const DASH_TIME := 1.0        # 0x82102fdc
const RANGE := 300.0
const CRUISE_MIN := 100.0     # 0x821c4464
const JITTER := 30.0          # step += 0.2 rand(-30, 30) + 30 (0x821d49a4, 0x821bfa84, 0x82103d38)
const TURN := 0.05            # rad per update (0x821bfa40)
const RECOIL := 100.0         # 0x821f8f10
const WIND := 0.5             # 0x82103838
const WIND_DAMP := 0.95       # per update (0x821f8ac0)
const BRAKE := 0.85           # per update (0x821d8eb0, 0x821f8c00)
const NEAR_SQ := 30.0         # 0x821bfa84
const RATE_FOLLOW := 0.01     # wing speed per px/s
const RATE_ATTACK := 1.0 / 110.0
const SE_FLAP := 0x9e
const SE_ATTACK := 0x9f
const DIR := "res://assets/fx/skill/gs/gs16"
const ANIM := 2

func _dir_path() -> String: return DIR
func _anim() -> int: return ANIM
func _range() -> float: return RANGE
func _orbit_angle() -> float: return phase * ORBIT_K
func _turn_step() -> float: return TURN
func _drift() -> float: return 0.2 * rng.randf_range(-JITTER, JITTER) + JITTER

func setup_bat(i: int, count: int, p_facing: int, dmg: float, origin: Vector2) -> void:
	_setup(i, count, p_facing, dmg, origin)
	set_meta("hit_flags", 0x80000022)   # SO-P5-5: box flags (bat.md), knock 100
	set_meta("knock_speed", 100.0)
	phase = PI / float(n) * float(i - 1)
	cruise = CRUISE_MIN + rng.randf_range(0.0, 100.0)

func _ready() -> void:
	super()
	if spr != null:
		spr.animation_looped.connect(func(): Player.attack_se(self, SE_ATTACK if state == 3 else SE_FLAP, position))

func hit_rects() -> Array:
	return _frame_rects() if not dead and state == 3 and sub == 2 else []

func _animate() -> void:
	if spr != null and vel != Vector2.ZERO:
		spr.speed_scale = vel.length() * (RATE_ATTACK if state == 3 else RATE_FOLLOW)

func _attack(dt: float, f: float) -> void:
	_animate()
	var to := target_pos - position
	match sub:
		0:
			att_t = 0.0
			sub = 1
			found = false
			vel -= to.normalized() * RECOIL
			_look(to.x >= 0.0)
		1:
			att_t += dt
			vel *= pow(WIND_DAMP, f)
			if att_t > WIND:
				attack_dir = to.normalized()
				att_t = 0.0
				speed = 0.0
				sub = 2
		2:
			speed = minf(speed + DASH_ACC * f, DASH_MAX)
			vel = attack_dir * speed
			att_t += dt
			if to.length_squared() < NEAR_SQ or att_t > DASH_TIME:
				sub = 3
		3:
			speed *= pow(BRAKE, f)
			vel *= pow(BRAKE, f)
			if speed < cruise:
				state = 2
				sub = 0
