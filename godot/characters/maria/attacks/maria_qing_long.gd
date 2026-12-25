## Qing Long (beast row 0; class 0x8253b7e0, vtable 0x821efb18, update 0x8253bc48; MARIA.md 3). The azure dragon spawns 20 px ahead of and 48 px above the cast point,
## dives and bends into a horizontal run: an angle starts at pi/2 and falls at 2 pi x 1.5 = 9.42 rad/s (1/6 s) while the velocity is
## ((cos a x R + 100) dir, sin a x R), R = 25 x type + 200 (type = level byte 0..8); then it flies straight. Its lifetime is 1.0 s (then the 0.2 s fade, which keeps the
## velocity); a tile (type without bit 0x10 / 0x20) or a solid object stops it at once and starts the fade. It pierces enemies (slot +0x94 is empty). Sound 0x1eb every 0.2 s.
## Sprite p_mws00 anim 0 `RYU`, hit box = the anim frame box.
class_name MariaQingLong extends MariaShot

func _init() -> void:
	tile_precheck = true   # ctor 0x8253b7e0 sets shell +0x15e = 1 (SO-P6-2)
	use_pivot = true   # M-P1
	var record: Dictionary = MariaSpells.beast(MariaSpells.BEAST_BASE)
	exe_flags = CharacterSpells.set_shot_contact(self, int(record.o0c), int(record.o08))

const TURN_RATE := 9.42477796      # 2 pi x 1.5 (static init at 0x82850880)
const LIFETIME := 1.0              # 0x82102fdc
const SOUND := 0x1eb

var radius := 200.0                # +0x178
var angle := PI * 0.5              # +0x17c

func setup_qing_long(facing: int, type: int, dmg: float, at: Vector2) -> void:
	base_dir = MWS
	setup(0, type + 1, facing, dmg, at + Vector2(20.0 * (-1 if facing < 0 else 1), -48.0))
	radius = float(clampi(type, 0, 8)) * 25.0 + 200.0
	probe = Vector2(16.0 * dir, 16.0)   # +0x34 / +0x38

var after: AfterimageTrail = null   # +0x190: made in the first update (0x8253bc48), kept while state < 2

func _start() -> void:
	set_anim("mws00", 0)
	if get_parent() != null:
		after = AfterimageTrail.new()
		after.z_index = z_index - 1
		after.material = spr.material
		after.start(0.3, 1.0, 0.02)
		after.free_when_done = true
		get_parent().add_child.call_deferred(after)
	_velocity()

func _exit_tree() -> void:   # the last ghosts are drawn, then the trail frees itself
	if after != null and is_instance_valid(after):
		after.stop()

func _velocity() -> void:
	vel = Vector2((cos(angle) * radius + 100.0) * dir, sin(angle) * radius)

func _update(dt: float) -> void:
	if state < 3:
		snd_t += dt
		if snd_t > 0.2:
			snd_t = 0.0
			Player.attack_se(self, SOUND, position)
	life += dt
	if life > LIFETIME and state < 2:
		state = 2
	_anim_step(dt, true)
	if state == 0:
		angle -= TURN_RATE * dt
		if angle < 0.0:
			angle = 0.0
			state = 1
		_velocity()
	elif state >= 2:
		if after != null and is_instance_valid(after):
			after.stop()
		fade_step(dt)
	if after != null and is_instance_valid(after) and state < 2:
		after.set_frame_source(spr.texture, spr.position, spr.flip_h, false)
		after.record_frame(global_position, rotation)

## Slot +0x6c: a touched tile stops the dragon unless the tile carries bit 0x10 / 0x20 (the guard of 0x8253c298).
func _on_tile(t: int) -> void:
	if t & 0x30 != 0:
		return
	stop_and_fade()
