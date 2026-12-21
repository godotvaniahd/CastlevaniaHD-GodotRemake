## One Hymn note (class 0x82529978, vtable 0x821ef0c8, update 0x82529c98; MARIA.md 3). Frame 7 / 8 / 9 of p_es00 (box 8 x 13 / 8 x 13 / 11 x 13), drifting 60 px/s along
## the cast facing with a vertical wave: vy = sin(angle) x speed, the angle rising at pi rad/s (0x8292d2e0) from 0 and the speed from 30 by 5 px/s per second. A touched
## tile, a solid object or an enemy (slots +0x6c / +0x90 / +0x94) ends it: velocity 0, hit flag off, alpha falling by 2 per second, removed at 0. Lifetime cap 60 s
## (the game also removes objects the camera has left: here 1000 px from where it came out, INFERRED: a logged note flew 492 px).
## MEASURED (Xenia log maria_hymn3, 7 notes, MARIA.md 3c): drift 60 px/s, angle = pi x life and speed = 30 + 5 x life exactly; the note comes out at the feet + (0, -10.5)
## (x = the caster's); it stops on the first tick whose probe (7 px ahead) is inside a wall tile (no push-out), then alpha falls 2 / s (0.5 s) while the scale grows 0.5 / s.
class_name MariaHymnNote extends MariaShot

func _init() -> void:
	tile_precheck = true   # ctor 0x82529978 sets shell +0x15e = 1 (SO-P6-2)
	use_pivot = true   # M-P1
	var record: Dictionary = MariaSpells.beast(MariaSpells.BEAST_BASE + MariaSpells.HYMN)
	exe_flags = CharacterSpells.set_shot_contact(self, int(record.o0c), int(record.o08))

const DRIFT := 60.0
const SPEED0 := 30.0                # 0x821bfa84
const SPEED_GAIN := 5.0             # 0x821d8700
const WAVE_RATE := PI               # 0x8292d2e0
const LIFETIME := 60.0
const SCALE_GROW := 0.5             # MEASURED: scale 1.0 -> 1.1 in 12 ticks after the hit

var kind := 8
var angle := 0.0
var speed := SPEED0
var alpha := 1.0                    # +0x184
var fading := false
var fade_scale := 1.0               # +0x190: grows 0.5 per second while it fades (MEASURED, maria_hymn3)
var origin := Vector2.ZERO
var main: MariaHymn = null

func setup_note(facing: int, t: int, dmg: float, at: Vector2, frame_kind: int, m: MariaHymn) -> void:
	base_dir = ES
	setup(4, t + 1, facing, dmg, at)
	kind = frame_kind
	origin = at
	main = m
	probe = Vector2(7.0 * dir, 0.0)

func _start() -> void:
	set_frame("es00", kind)
	vel = Vector2(DRIFT * dir, 0.0)

func _update(dt: float) -> void:
	if not fading:
		life += dt
		speed += SPEED_GAIN * dt
		angle += WAVE_RATE * dt
		vel.y = sin(angle) * speed
		if life > LIFETIME:
			remove()
	else:
		alpha -= 2.0 * dt
		fade_scale += SCALE_GROW * dt
		scale = Vector2(fade_scale, fade_scale)
		modulate.a = clampf(alpha, 0.0, 1.0)
		if alpha < 0.0:
			remove()

func begin_fade() -> void:
	if fading:
		return
	fading = true
	harmful = false
	vel = Vector2.ZERO

func _on_tile(_t: int) -> void:
	begin_fade()

func _on_solid() -> void:
	begin_fade()

func _on_enemy(_e: Node2D) -> void:
	begin_fade()

## CC-MA-1 (0x82529df0 -> vt+0x6c(0) 0x82529db8): the note ends on the candle it breaks.
func on_candle(c: Node2D) -> void:
	_on_enemy(c)

func remove() -> void:
	if main != null and is_instance_valid(main):
		main.note_gone()
		main = null
	super.remove()
