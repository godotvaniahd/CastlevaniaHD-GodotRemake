## Weapon art row 0, Claimh Solais giant sword sweep (docs/attacks/art/weapon-art-00-claimh-solais.md, ctor 0x82557590, update 0x82557c20, boxes 0x82558098): the p_wp02 OPD frame 0
## (static frame, origin = the hilt) sweeps through the angle A in 0.5 s (8 pi rad/s^2 from rest), fades in over 0.1 s, then out over 0.3 s. Position = body middle + (0, -8), follows the owner.
## A starts at +f pi/2, A -= angvel f dt, clamped at -f pi/2 (WA-00b). The blade swings from behind him over his head to the front, and its two square boxes lie on it: the
## points (18 f, -66) half 25 and (16 f, -23) half 15 of the frame, turned like the sprite (0x822d2870 is a sine; read as a cosine until 2026-12-27, a quarter turn off). SE 0x79, afterimage trail (0.2, 1.0, 0.05).
class_name ClaimhSolaisArt extends AlucardCastObject

const SWEEP := 0.5
const FADE := 0.3
const ACCEL := 8.0 * PI
const OFFSET := Vector2(0.0, -8.0)

var ang := 0.0          # the exe's sprite angle A (f-signed: +f pi/2 at the start, -f pi/2 at the end of the sweep)
var angvel := 0.0
var phase := 0
var phase_t := 0.0
var part := WeaponArtPart.new()

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + OFFSET)
	ang = dir * PI / 2.0

func _ready() -> void:
	Player.attack_se(self, 0x79, position)
	if part.play_frame(self, WeaponArtPart.WP, "wp02", 0, dir):
		part.trail_on(self, 0.2, 1.0, 0.05, Color8(0, 0, 0xff), true)   # 0x82557938
	_apply()

func _apply() -> void:
	if part.pivot == null:
		return
	part.pivot.rotation = -ang   # FACTS sprite-angle rule: Godot rotation = -A
	var a := 1.0
	if phase == 0:
		a = minf(age * 10.0, 1.0)
	else:
		a = clampf(1.0 - 3.333 * phase_t, 0.0, 1.0)
	part.pivot.modulate.a = a

func _update(dt: float) -> void:
	_follow()
	if phase == 0:
		angvel += ACCEL * dt
		ang -= angvel * dir * dt
		ang = maxf(ang, -PI / 2.0) if dir > 0 else minf(ang, PI / 2.0)
		if age >= SWEEP:
			ang = -dir * PI / 2.0
			phase = 1
			phase_t = 0.0
			part.trail_stop()
	else:
		phase_t += dt
		if phase_t >= FADE:
			finish()
			return
	part.trail_record()
	_apply()

func hit_rects() -> Array:
	if dead or phase != 0:
		return []
	var out := []
	for k in [[18.0, -66.0, 25.0], [16.0, -23.0, 15.0]]:
		var ctr := position + Vector2(k[0] * dir, k[1]).rotated(-ang)   # 0x82558098 (0x822d2870 is a sine): turned with the drawn sword
		out.append(Rect2(ctr - Vector2(k[2], k[2]), Vector2(k[2], k[2]) * 2.0))
	return out
