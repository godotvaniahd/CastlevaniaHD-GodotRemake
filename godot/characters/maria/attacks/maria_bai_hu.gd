## Bai Hu (beast row 2; class 0x82517698, vtable 0x821ee580, update 0x82517a60; MARIA.md 3). The white tiger spawns 16 px ahead of and 8 px above the cast point with
## the velocity (speed dir, -50), speed = 15 x type + 120 px/s (type = level byte 0..8). State 0 is the pounce: gravity 588 px/s^2 (vy capped at 450); on the floor it
## runs (state 1) at the full speed, follows the floor and falls again off a ledge; a wall in front, a solid object or the 3.0 s lifetime end it (state 2: speed 0, hit
## flag off, then the 0.2 s fade). It pierces enemies. Sound 0x1ea every 0.2 s while it runs. Sprite p_mws00 anim 1 `RUN` (box 24 x 16, from the object point to the
## right). MEASURED live (docs/MARIA.md 3): speed 120 (type 0), 3.0 s timeout, 0.2 s fade, floor wobble 1.3 px. Floor follow and step height (< 16 px) = the ground probe 0x823c2d80 (CONFIRMED 2026-11-21, bai-hu.md); there is no ribbon companion (BH-V1: the exe only plays the vanish anim).
class_name MariaBaiHu extends MariaShot

func _init() -> void:
	use_pivot = true   # M-P1
	var record: Dictionary = MariaSpells.beast(MariaSpells.BEAST_BASE + 2)
	exe_flags = CharacterSpells.set_shot_contact(self, int(record.o0c), int(record.o08))

const GRAVITY := 588.011
const FALL_CAP := 450.0            # 0x82103c28
const LIFETIME := 3.0              # 0x821be748
const SOUND := 0x1ea

var speed := 120.0

func setup_bai_hu(facing: int, type: int, dmg: float, at: Vector2) -> void:
	base_dir = MWS
	setup(2, type + 1, facing, dmg, at + Vector2(16.0 * (-1 if facing < 0 else 1), -8.0))
	speed = float(clampi(type, 0, 8)) * 15.0 + 120.0
	vel = Vector2(speed * dir, -50.0)
	probe = Vector2(12.0 * dir, 0.0)   # BH-G2: ctor +0x34 / +0x38 = (12 dir, 0)

func _start() -> void:
	set_anim("mws00", 1)

func _update(dt: float) -> void:
	life += dt
	if life > LIFETIME and state < 2:
		state = 2
	_anim_step(dt, true)
	match state:
		0:
			if vel.y < FALL_CAP:
				vel.y += GRAVITY * dt
		1:
			snd_t += dt
			if snd_t >= 0.2:
				snd_t = 0.0
				Player.attack_se(self, SOUND, position)
			if stage_hit != null:   # BH-G2: ground probe at the object point itself: 0 -> pounce again, -16 < d -> snap, else the run ends (16 px step / wall)
				var d := stage_hit.floor_ofs(int(floor(position.x)), int(floor(position.y)), false, true)
				if d == 0:
					state = 0
				elif d > -16:
					position.y += d
				else:
					stop_and_fade()
		2:
			vel = Vector2.ZERO
			harmful = false
			set_anim("mws00", 2)   # BH-V1: the vanish anim from the start, then the 0.2 s fade
			state = 3
		3:
			fade_step(dt)

func _on_tile(t: int) -> void:   # BH-T1
	if t == 1 or t == 8 or state >= 2:
		return
	if (t & 0xc0) != 0:   # slope: slower, down onto it
		vel = Vector2(speed * 0.7 * dir, 4.0)
		state = 1
		return
	# BH-T2 (0x82517d50): the wall test runs only for tiles with bit 0x01 and 0x20 clear; a solid 0x03 never wall-tests (walls end the run through the ground probe)
	var n := contact_normal()
	if (t & 1) == 0 and (t & 0x20) == 0 and (stage_hit == null or (absf(n.x) > 0.9 and n.y < 0.1)):
		stop_and_fade()
	else:
		vel = Vector2(speed * dir, 4.0)
		state = 1
