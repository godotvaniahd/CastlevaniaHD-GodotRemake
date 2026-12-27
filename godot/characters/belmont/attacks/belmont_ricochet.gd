## Ricochet Rock (row 4, global id 1555; ctor 0x82538fc0, JONATHAN.md 4 "The other eleven objects"). Thrown at 400 px/s, pi/8 below
## forward; every tile it touches reflects it at the same speed (sound 0x16 per bounce). Hurts for 3 + 0.25 b s, then fades over 0.5 s
## and is gone at 4 + 0.25 b s. A solid object halves and reverses it and ends it. Removed at once if spawned in a floor. Pierces.
## GAPS: the game reflects off the contact normal of the tile (slopes 45 / 22.5 degrees, VMX code 0x825396b0); here a wall flips x, a
## floor / ceiling flips y, a slope tile reflects off its 45 degree normal (INFERRED).
class_name BelmontRicochet extends BelmontShot

const SPAWN := Vector2(16, -16)
const SPEED := 400.0
const ANGLE := PI / 8.0      ## 0x821df6e0
const PROBE := 4.0

var fade_t := 0.0
var soul := false            # Soma's Lerajie soul (category 0): the line trail is red, 0x82539488 (new 0xff3030ff / old 0xff303000), SO-E5
var last_cell := Vector2i(-99999, -99999)   # +0x180 / +0x184 (RR-B3)
var prev := Vector2.ZERO     ## position before the current step (axis test of the tile reflection)

## Soma's Lerajie soul (dispatcher case 0x31 -> 0x82538fc0 with category 0, id 0x31): the same class at the cast point + (16 forward, -16); power = soul damage (no Brilliant Mail
## term); the trail is red for every category but 1.
static func make_soul(facing: int, level: int, dmg: float, cast_point: Vector2) -> BelmontRicochet:
	var r := BelmontRicochet.new()
	r.soul = true
	var d := -1 if facing < 0 else 1
	r.setup(4, level, facing, dmg, cast_point + Vector2(SPAWN.x * d, SPAWN.y))
	return r

static func live_time(lb: int) -> float:
	return 3.0 + 0.25 * float(lb)

func _start() -> void:
	set_anim("uy00", 0)
	if soul:
		add_trail(0.5, 0.2, Color8(0xff, 0x30, 0x30, 0xff), Color8(0xff, 0x30, 0x30, 0), DrawOrder.ENEMY_BACK)
	else:
		add_trail(0.5, 0.2, Color8(0x30, 0x30, 0xff, 0xff), Color8(0xff, 0xff, 0xff, 0), DrawOrder.ENEMY_BACK)   # R-T1; depth 0.9 on layer 3 (0x82539528): behind every character
	vel = Vector2(cos(ANGLE) * dir, sin(ANGLE)) * SPEED
	probe = vel.normalized() * PROBE
	if solid_at(position):
		remove()

func step(dt: float) -> void:
	prev = position
	super.step(dt)

func _update(dt: float) -> void:
	_anim_step(dt, true)
	if age > live_time(b) + 1.0:
		remove()
		return
	if age > live_time(b):
		harmful = false
		fade_t += dt
		fade(fade_t, 510.0)

## Slot +0x6c (0x825396b0): reflect at the same speed.
func _on_tile(t: int) -> void:
	if (t & 0xc0) == 0 and (t & (8 | 4 | 0x20 | 0x10)) != 0:   # RR-B2: spikes, half cells and the 0x10 / 0x08 tiles are flown through
		return
	var cell := Vector2i(floor((position.x + probe.x) / 16.0), floor((position.y + probe.y) / 16.0))
	var same_cell := cell == last_cell   # RR-B3: one bounce per 16 px cell (stored after every call)
	last_cell = cell
	if same_cell:
		return
	# Axis by a swept test: move only in x (or only in y) from the position before this step, with the same tile query as the contact.
	# Testing the stepped position (even with the solid / tile query) failed when the step already ended inside the tile: both axes read
	# solid and both flipped, so the rock came back the way it went (V 2026-10-31); a ledge hit is a flat surface: y flips, x keeps.
	var now := position + probe
	var before := prev + probe
	var hx := int(tile_type.call(Vector2(now.x, before.y))) != 0
	var hy := int(tile_type.call(Vector2(before.x, now.y))) != 0
	if (t & 0xc0) != 0:
		# RR-B1: slope normal with the steepness s = (t >> 6) & 3 -> s' = 1 / 2 / 4 (y down): floor slopes (bit 2 clear) n = (+-1, -s'), ceiling slopes n = (-+1, s')
		var sp: float = [0.0, 1.0, 2.0, 4.0][(t >> 6) & 3]
		var n := Vector2(-1.0 if (t & 4) != 0 else 1.0, -sp)
		if (t & 2) != 0:
			n = Vector2(1.0 if (t & 4) != 0 else -1.0, sp)
		n = n.normalized()
		if vel.dot(n) < 0.0:   # reflect only when moving into the surface
			vel = vel - 2.0 * vel.dot(n) * n
	else:   # flat tile: the swept axis test (the back-cell rule 4 is optional, ~99 %)
		if hx:
			vel.x = -vel.x
		if hy:
			vel.y = -vel.y
		if not hx and not hy:
			vel = -vel
	vel = vel.normalized() * SPEED
	probe = vel.normalized() * PROBE
	Player.attack_se(self, 0x16, position)   # SE_SW_JEWEL

## Slot +0x90 (0x8253a318): halved, reversed, harmless, gone.
func _on_solid() -> void:
	vel *= -0.5
	harmful = false
	remove()
