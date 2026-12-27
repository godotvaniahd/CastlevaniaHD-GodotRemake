## The Vampire Killer shot of Simon's weapon skill (dllshotFCvkshot.dll, SIMON.md 3): drawn from Simon's own player set (p_simon.opd).
## Init (0x83c91aa0): speed 150 px/s along the given direction, or straight forward by the facing when none is given; spawn x + facing x
## {50, 60, 78} by the whip level 0 / 1 / 2, y - 1; anim 26 `fireball` (loop). Update (0x83c91cf0): after 1.0 s the shot stops, its hit is
## switched off and anim 27 `fire end` plays; at that anim's end it is removed. No code removes it on an enemy hit (pierces, INFERRED from the
## update; the shot base was not traced for it). CORRECTED 2026-11-16 (weapon-skill-vampire-killer.md, hit slots `0x83c91e50`): the first enemy / breakable shot,
## solid tile at its point or guard region ends it like the timeout (SI-F1: stop, hit off, SE 0x37, `fire end`, free at its end). SI-S1: SE 0x70 at the spawn.
## SI-D1: the art faces left, so the flying part is mirrored when it flies right (exe flip 2); the `fire end` part is mirrored at random (50 %).
class_name SimonFireball extends BelmontShot

const SPEED := 150.0
const LIFE := 1.0
const SPAWN_X := [50.0, 60.0, 78.0]
const ANIM_FLY := 26
const ANIM_END := 27
const SET := "simon"

var whip_level := 0
var phase := 0   ## 0 flying, 2 fire end playing
## Mirror of the part now shown (part flip 2 in the exe): the flying part when dir > 0, the fire end at random.
var mirror := false

func _init() -> void:
	dll_shell = true

func setup_fireball(facing: int, dmg: float, at: Vector2, lvl: int) -> void:
	base_dir = "res://assets/players/"
	whip_level = clampi(lvl, 0, 2)
	setup(0, 1, facing, dmg, at + Vector2(float(SPAWN_X[whip_level]) * (-1 if facing < 0 else 1), -1.0))
	vel = Vector2(SPEED * dir, 0.0)
	mirror = dir > 0   # SI-D1
	set_anim(SET, ANIM_FLY)

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	Player.attack_se(self, 0x70, position)   # SI-S1: SE_EN_HONEBASHIRA_KAENDAN at the spawn

## SI-D1: placement with the exe's flip instead of the facing (BelmontShot mirrors with the facing).
func set_frame(name: String, n: int) -> void:
	super(name, n)
	var o := opd(name, base_dir)
	if o.is_empty() or n >= o.frames.size() or spr.texture == null:
		return
	var f: Dictionary = o.frames[n]
	spr.flip_h = mirror
	spr.position = Vector2(-(f.ox + f.w), f.oy) if mirror else Vector2(f.ox, f.oy)

func _update(dt: float) -> void:
	if phase == 0:
		_anim_step(dt, true)
		if age > LIFE:
			_burn()
	else:
		_anim_step(dt, false)
		if anim_done:
			remove()

## The end (timeout or the hit slots +0x38 / +0x40 / +0x44 / +0x48, once): stop, hit off, SE 0x37, `fire end` mirrored at random.
func _burn() -> void:
	if phase != 0:
		return
	phase = 2
	vel = Vector2.ZERO
	harmful = false
	mirror = randi_range(0, 999) < 500
	set_anim(SET, ANIM_END)
	Player.attack_se(self, 0x37, position)

func _on_enemy(_e: Node2D) -> void:
	_burn()

func _on_tile(_t: int) -> void:
	_burn()

func _on_solid() -> void:
	_burn()
