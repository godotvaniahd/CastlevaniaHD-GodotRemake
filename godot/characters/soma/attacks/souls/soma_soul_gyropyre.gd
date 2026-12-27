# Soma's Gyropyre soul (DLC local 0x55; SO-B2-37, docs/attacks/soul/gyropyre.md): `dllshotSoulFumaHiguruma`. A fire wheel made at the cast point: p_higuru anim 0 looped, art faces left
# (x mirror when dir >= 0), palette row 1, behind Soma (layer 3). Probes: floor ahead (18 dir, 6), ceiling (0, -18), left (-16, -8), right (16, -8). v (150 dir, -200), gravity 640:
# a wall ahead turns it (also mid-air) with vx = 150 dir; it lands and rolls (150 dir, 16); a wall ahead or no floor ahead -> hops (vy = -200). Life 3 + 0.25 rank s or a guard
# region: stop -> vanish (p_fumacom anim 5). Pierces enemies. Flags 0x80000142 (row), knock 100, re-hit 20 f. Rule 9: BREAKABLE NO (no hurt record).
# INFERRED (as SomaSoulLeopard): the airborne flag (vt+0x214) = no floor at (0, 1); the roll keeps the feet on the floor with the floor probe.
class_name SomaSoulGyropyre extends SomaDllLife
const FLAGS := 0x80000142
const HOP := Vector2(150.0, -200.0)
const ROLL := Vector2(150.0, 16.0)
const GRAVITY := 640.0
var turns := 0
var hops := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/03/dll_higuru/higuru"
	anim = 0
	palette_row = 1

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	vel = Vector2(HOP.x * dir, HOP.y)
	flip_x = dir >= 0
	draw_layer = 3; draw_depth = 10000.0
	set_body(0, 0, 8, -16)   # SO-G1
	tag(FLAGS, 100.0)

func _no_floor_ahead() -> bool:
	return not probe_floor(Vector2(18.0 * dir, 6))

func _turn() -> void:
	dir = -dir
	flip_x = dir >= 0
	turns += 1

func _update(dt: float) -> void:
	if t > life and state < 4 and not stopped:
		_stop()
	if stopped and state < 4:
		state = 4
		fuma_vanish()
	match state:
		0, 2:
			vel.y += GRAVITY * dt
			if wall_ahead(16, -8):
				_turn()
				vel.x = HOP.x * dir
			if vel.y < 0.0:
				if probe_ceil(Vector2(0, -18)):
					vel.y = 0.0
			elif not airborne:   # landed (vt+0x214, shell mover byte, SO-G1)
				vel.x = HOP.x * dir
				if _no_floor_ahead():
					vel.y = HOP.y
					state = 2
					hops += 1
				else:
					state = 1
					vel.y = 0.0
		1:
			vel = Vector2(ROLL.x * dir, ROLL.y)
			if wall_ahead(16, -8) or _no_floor_ahead():
				vel = Vector2(HOP.x * dir, HOP.y)
				state = 2
				hops += 1
		4:
			state = 5
		5:
			remove()
