## The straight blades: Knife (row 0, global id 1551) and Kunai (row 8, 1559). Shared Belmont part; the thrower (BelmontSubweapons) picks the
## count from the level, the spawn points and the damage. Facts and addresses: JONATHAN.md 4 "Knife object", "The other eleven objects".
## Knife: 600 px/s straight, 1 / 2 / 3 knives (L1-4 / 5-8 / 9). Kunai: 450 px/s, a fan of 3 / 4 / 5 around 6 degrees up.
## Both: a 60 s cap, gone on an enemy hit (no pierce), removed if spawned inside a tile. A tile at the probe point bounces the blade
## back (Knife 120 / -160, Kunai 60 / -80, sound 0x32), a solid object (`solid_hit`) the same x 0.6; then no hit, gravity 588 (fall cap
## 300 / 200), 5 turns/s, fade over 0.6 s, gone.
## GAPS: the knife's frame is the "argument = frame id" reading (the Kunai's frame is named `kunai`, which supports it); off-screen
## removal is not traced (the 60 s cap stands in).
class_name BelmontKnife extends BelmontShot

func _init() -> void:
	wall_fx = true
	tile_precheck = true   # ctor 0x8252b158 / 0x8252bdf0 sets shell +0x15e = 1 (SO-P6-2)

const FRAME := 15
const SPEED := 600.0
const LIFE := 60.0           ## 0x821c3000
const SPIN := 10.0 * PI      ## 0x821df978
const FADE_TIME := 0.6       ## 425 alpha / s
const SOLID_FACTOR := 0.6
## Spawn offset (x forward, y) of the first knife from the cast point, and of the extra knives from the first knife, by knife count.
const OFFSETS := {
	1: [Vector2(14, -10)],
	2: [Vector2(15, -12), Vector2(13, -8)],
	3: [Vector2(14, -10), Vector2(16, -14), Vector2(12, -6)],
}
## Kunai fan: base angle -2pi/60 (up), spread 3 x 2pi/60, offsets in spreads per index by level band (0x8252bdf0).
const KUNAI_SPEED := 450.0
const KUNAI_BASE := -TAU / 60.0
const KUNAI_SPREAD := TAU / 20.0
const KUNAI_FAN := {3: [-1.0, 0.0, 1.0], 4: [-1.5, -0.7, 0.7, 1.5], 5: [-2.0, -1.0, 0.0, 1.0, 2.0]}

var kunai := false
var angle := 0.0             ## flight angle, + = down
var speed := SPEED
var tile_kick := Vector2(120, -160)
var fall_cap := 300.0
var life := LIFE
var bouncing := false
var bounce_t := 0.0

## Number of knives for a subweapon level 1..9 (the game's level byte is level - 1: 0..3 one, 4..7 two, 8 three).
static func count_for(level: int) -> int:
	var lb := clampi(level, 1, 9) - 1
	return 1 if lb < 4 else (2 if lb < 8 else 3)

## Number of kunai (the first + 2 / 3 / 4 extras for b < 4 / 4..7 / 8).
static func kunai_count(level: int) -> int:
	var lb := clampi(level, 1, 9) - 1
	return 3 if lb < 4 else (4 if lb < 8 else 5)

## Flight angles of a kunai throw (radians, + = down, before mirroring).
static func kunai_angles(level: int) -> Array:
	return KUNAI_FAN[kunai_count(level)].map(func(k): return KUNAI_BASE + k * KUNAI_SPREAD)

const KUNAI_AHEAD := 12.0   # 0x821bf80c

## Start points of a kunai throw (ctor 0x8252bdf0, init 0x8252c1b8): the first 12 px along its own direction from the throw point, every extra 12 px along its own direction
## from the first.
static func kunai_points(cast: Vector2, facing: int, level: int) -> Array:
	var s := -1.0 if facing < 0 else 1.0
	var out := []
	for a in kunai_angles(level):
		var from: Vector2 = cast if out.is_empty() else out[0]
		out.append(from + Vector2(cos(a) * s, sin(a)) * KUNAI_AHEAD)
	return out

## Spawn positions of the knives of a throw: the first at the cast point + its offset, every extra at the first knife + its own offset.
static func spawn_points(cast: Vector2, facing: int, level: int) -> Array:
	var offs: Array = OFFSETS[count_for(level)]
	var s := -1 if facing < 0 else 1
	var first := cast + Vector2(offs[0].x * s, offs[0].y)
	var out := [first]
	for i in range(1, offs.size()):
		out.append(first + Vector2(offs[i].x * s, offs[i].y))
	return out

func setup_knife(facing: int, dmg: float, at: Vector2, lvl := 1) -> void:
	setup(0, lvl, facing, dmg, at)

func setup_kunai(facing: int, dmg: float, at: Vector2, lvl: int, a: float) -> void:
	setup(8, lvl, facing, dmg, at)
	kunai = true
	angle = a
	speed = KUNAI_SPEED
	tile_kick = Vector2(60, -80)
	fall_cap = 200.0

func _start() -> void:
	if kunai:
		set_frame("uy04", 1)
		rotation = angle * float(dir)   # KU-R1: the blade points along its flight (0x8252c400: -angle x side, counter-clockwise)
	else:
		set_frame("uy00", FRAME)
	Player.attack_se(self, 0xb4, position)   # M-K1: SE_PL_ATK_KNIFE for every knife / kunai (init 0x8252b578)
	if not kunai:   # K-T1: the Knife only (the Kunai doc lists no trail)
		add_trail(0.5, 0.2, Color8(0x80, 0, 0, 0xB0), Color8(0x80, 0, 0, 0), DrawOrder.SHOT)
	var d := Vector2(cos(angle) * dir, sin(angle))
	vel = d * speed
	# probe: the knife +-2 (+-5 at level 9) ahead, the kunai 4 (10 at level 9) along its flight
	probe = d * ((5.0 if b == 8 else 2.0) if not kunai else (10.0 if b == 8 else 4.0))
	var blocked := stage_hit.ceil_ofs(int(floor(position.x)), int(floor(position.y)), true) > 0 if stage_hit != null else solid_at(position)   # KU-S1: the ceiling / wall probe 0x823c29c8 (blocking tiles only, no one-way floors)
	if blocked:   # slot +0x60: spawned inside a tile -> removed at once
		remove()

func _update(dt: float) -> void:
	if bouncing:
		bounce_t += dt
		fall(dt, fall_cap)
		rotation -= SPIN * dt * float(dir)   # 0x8252b984 / 0x8252c71c: angle += 10 pi x (left ? -1 : 1) dt, counter-clockwise
		fade(bounce_t, 255.0 / FADE_TIME)
		if bounce_t >= FADE_TIME:
			remove()
		return
	life -= dt
	if life <= 0.0:
		remove()

## Slot +0x6c: a tile at the probe point bounces the blade back.
func _on_tile(_t: int) -> void:
	if not bouncing:
		_bounce(tile_kick)
		Player.attack_se(self, 0x32, position)   # SE_HIT_T_AVOID

## Slot +0x90: a solid object bounces it back slower.
func _on_solid() -> void:
	bounce()
	probe = Vector2.ZERO   # K-S1: exe +0x34 = 0, no more tile contacts

func bounce() -> void:
	if not bouncing and not dead:
		_bounce(tile_kick * SOLID_FACTOR)

func _bounce(v: Vector2) -> void:
	bouncing = true
	trail_on = false
	harmful = false
	bounce_t = 0.0
	vel = Vector2(-float(dir) * v.x, v.y)

## Slot +0x94: an enemy hit ends the blade at once.
func _on_enemy(_e: Node2D) -> void:
	remove()
