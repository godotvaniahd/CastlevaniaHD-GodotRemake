## Maria's Doves (class 0x82588A88, vtable 0x821f3510, weapon row 77 = category 10 id 77; MARIA.md 2). One bird per cast, drawn from p_wpa5.opd (anim 0, then anim 1).
## It is anchored to the caster (body-rect bottom = feet - 1, then (0, -24): feet + (0, -25), 0x82448998) and flies a boomerang by offsets: phase 0 for 0.4 s with the velocity (dir x 360, 0) and the acceleration
## (-900 dir, -300) (the forward speed ends at 0 after 72 px, 24 px up), then phase 1 for 0.4 s with the velocity (0, -120) and the acceleration (-800 dir, +900)
## (back toward the caster, ending 8 px ahead at the anchor height), then it is removed (0.8 s). The offset never crosses behind the caster; when the caster crouches
## the anchor sinks up to 16 px (60 px/s). No tile or enemy slot: it flies through walls and enemies.
class_name MariaDoves extends MariaShot

func _init() -> void:
	use_pivot = true   # M-P1
	var record: Dictionary = ItemCatalog.row(128)   # Doves, weapon row 77
	exe_flags = CharacterSpells.set_shot_contact(self, int(record.o0a), int(record.o0c))

const SPEED := 360.0                  # 0x821ee778, start velocity x
const ACCEL_Y := -300.0               # 0x821d82c0
const PHASE := 0.4                    # 0x821f8930 / 0x821c06c4
const ACCEL_X1 := -800.0              # 0x821dfa4c
const ANCHOR := Vector2(0, -25)       # DV-A1: feet - 1 - 24 (body-rect bottom centre 0x82448998 + 0x821f8ee0)
const CROUCH_SINK := 16.0             # 0x821bdd38, rate 60 px/s (0x821c3000)

var offset := Vector2.ZERO            # +0x180
var v := Vector2.ZERO                 # +0x188
var a := Vector2.ZERO                 # (+0x190, +0x194)
var mdir := 1                          # motion direction (the cast facing); `dir` is the sprite facing
var sink := 0.0                       # +0x198

func setup_doves(facing: int, dmg: float, at: Vector2) -> void:
	base_dir = WP
	setup(DOVES, 1, facing, dmg, at)

func _start() -> void:
	z_index = DrawOrder.WEAPON   # layer 3, depth 15000 + 0.001 x index (0x82588d70)
	mdir = dir
	set_anim("wpa5", 0)
	v = Vector2(SPEED * mdir, 0.0)
	a = Vector2(-SPEED * mdir / PHASE, ACCEL_Y)   # -dir x 360 / 0.4 = -900 dir
	_follow()
	if is_instance_valid(thrower) and "crouching" in thrower and thrower.crouching:
		sink = CROUCH_SINK   # ctor 0x82588a88: cast crouching starts fully sunk (+0x198 = 16)

func _anchor() -> Vector2:
	return (thrower.position if is_instance_valid(thrower) else position) + ANCHOR

func _follow() -> void:
	position = _anchor() + offset + Vector2(0, sink)

func _update(dt: float) -> void:
	if not is_instance_valid(thrower):
		remove()
		return
	var crouched: bool = "crouching" in thrower and thrower.crouching
	sink = minf(sink + 60.0 * dt, CROUCH_SINK) if crouched else maxf(sink - 60.0 * dt, 0.0)
	# 0x82588f40: v += a dt first, then the clock is tested with its value from before this update; a phase change starts it at 0
	v += a * dt
	if state == 0:
		if life < PHASE - 1e-5:   # 24 single-float steps of 1/60 reach 0.4
			life += dt
		else:
			# phase 1: x speed 0, vy = a_y x 0.4, new accelerations (the return to 24 px, 2 (24 - dy) / 0.16)
			state = 1
			life = 0.0
			v = Vector2(0.0, ACCEL_Y * PHASE)
			var dy := v.y * PHASE
			a = Vector2(ACCEL_X1 * mdir, 2.0 * (24.0 - dy) / 0.16)
			set_anim("wpa5", 1)
			face(-dir)   # DV-F1: the dove turns round at the phase change (0x82588f40); the motion keeps the cast direction
	elif state == 1:
		if life >= PHASE - 1e-5:
			remove()
			return
		life += dt
	offset += v * dt
	if (mdir > 0 and offset.x < 0.0) or (mdir < 0 and offset.x > 0.0):
		offset.x = 0.0
	_anim_step(dt, true)
	_follow()
