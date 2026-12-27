# Soma's R. Zombie soul (DLC local 0x49; SO-B2-27, docs/attacks/soul/r-zombie.md): `dllshotSoulFCzombi`. A walker made at the cast point + (0, 24): p_FCzombi anim 0 looped,
# art faces left (x mirror when dir >= 0), palette row 1, behind Soma (layer 3, depth 10000). Probes: floor (0, 0) while falling / (0, 8) while walking, left (-2, -14), right (2, -14).
# State 0 -> 1 (fall: vy += 640 dt, lands on the floor probe: y += probe y + the floor distance), state 2 (walk 60 dir, a wall ahead turns it, the floor probe follows slopes
# within 8 px, no floor -> falls again). Life 3 + 0.25 rank s, or a guard region: stop -> pop (p_FCcommon anim 2 at (0, -16)), removed. Pierces enemies.
# Flags 0x80000042 (row), knock 100, re-hit 20 f. Rule 9: BREAKABLE NO (no hurt record).
class_name SomaSoulZombie extends SomaDllLife
const FLAGS := 0x80000042
const GRAVITY := 640.0
const WALK := 60.0
const POP_AT := Vector2(0, -16)
var foot := 0.0       # the floor probe's y
var turns := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/02/dll_fczombi/fczombi"
	anim = 0
	palette_row = 1
	spawn_offset = Vector2(0, 24)

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	flip_x = dir >= 0
	draw_layer = 3; draw_depth = 10000.0
	tag(FLAGS, 100.0)

func _update(dt: float) -> void:
	if t > life and state < 3 and not stopped:
		_stop()
	if stopped and state < 3:
		state = 3
		vel = Vector2.ZERO
		shown = false
		start_pop(POP_AT)
	match state:
		0:
			foot = 0.0
			state = 1
		1:
			vel.y += GRAVITY * dt
			if vel.y >= 0.0 and probe_floor(Vector2(0, foot)):
				floor_snap(foot)
				vel.y = 0.0
				state = 2
				foot = 8.0
		2:
			vel.x = WALK * dir
			if wall_ahead(2, -14):
				dir = -dir
				flip_x = dir >= 0
				vel.x = WALK * dir
				turns += 1
			if probe_floor(Vector2(0, foot)):
				floor_snap(foot)
			else:
				vel.x = 0.0
				state = 1
				foot = 0.0
		3:
			vel = Vector2.ZERO
			if pop_done:
				state = 4
		4:
			remove()
