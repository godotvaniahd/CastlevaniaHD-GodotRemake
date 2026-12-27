# Soma's R. Black Leopard soul (DLC local 0x46; SO-B2-24, docs/attacks/soul/r-black-leopard.md): `dllshotSoulFCpanther`. A leap then a run, made at the cast point: p_FCpanther anim 1
# looped (anim 2 on landing), art faces left (x mirror when dir >= 0), palette row 1. Probes: floor (18 dir, 6) (ahead of the paws), ceiling (0, -18), left (-12, -14), right (12, -14).
# v (150 dir, -120), gravity 640, a wall ahead sets vx = 32 dir; landing -> run state 1: v (150 dir, 16); a wall ahead turns it round (probe x = 18 dir, vx = 150 dir); no floor
# ahead -> jump v (150 dir, -120). Life 3 + 0.25 rank s or a guard region: stop -> pop (p_FCcommon anim 2 at (0, -8)), removed. Pierces enemies.
# Flags 0x80000062 (row), knock 150, re-hit 20 f. Rule 9: BREAKABLE NO (no hurt record).
# INFERRED (docs: "pairing of the shell mover with +0xbc / the rect not traced"): `airborne` (vt+0x214) = no floor at (0, 1); the run state keeps the feet on the floor with the floor probe.
class_name SomaSoulLeopard extends SomaDllShot
const FLAGS := 0x80000062
const LEAP := Vector2(150.0, -120.0)
const RUN := Vector2(150.0, 16.0)
const GRAVITY := 640.0
const WALL_VX := 32.0
const POP_AT := Vector2(0, -8)
var life := 3.0
var stopped := false
var foot_x := 18.0
var turns := 0
var jumps := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/02/dll_fcpanther/fcpanther"
	anim = 1
	palette_row = 1

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	vel = Vector2(LEAP.x * dir, LEAP.y)
	flip_x = dir >= 0
	foot_x = 18.0 * dir
	draw_layer = 3; draw_depth = 10000.0
	set_body(0, 0, 8, -16)   # SO-G1
	tag(FLAGS, 150.0)

func _wall_ahead() -> bool:
	return probe_right(Vector2(12, -14)) if dir >= 0 else probe_left(Vector2(-12, -14))

func _airborne() -> bool:   # vt+0x214: the shell mover byte (SO-G1)
	return airborne

func _stop() -> void:
	if not stopped:
		stopped = true
		vel = Vector2.ZERO
		box_on = false

func _on_solid() -> void:   # guard region (vt+0x40)
	_stop()

func _settle() -> void:
	if stage_hit != null:
		var o := stage_hit.floor_ofs(int(position.x), int(position.y), false, true)
		if o < 0:
			position.y += float(o)

func _update(dt: float) -> void:
	if t > life and state < 3 and not stopped:
		_stop()
	if stopped and state < 3:
		state = 3
		vel = Vector2.ZERO
		shown = false
		start_pop(POP_AT)
	match state:
		0, 2:
			vel.y += GRAVITY * dt
			if _wall_ahead():
				vel.x = WALL_VX * dir
			if vel.y < 0.0:
				if probe_ceil(Vector2(0, -18)):
					vel.y = 0.0
			elif not _airborne():
				if state == 0:
					vel.y = 0.0
				state = 1
				play(2)
		1:
			vel = Vector2(RUN.x * dir, RUN.y)
			if _wall_ahead():
				dir = -dir
				flip_x = dir >= 0
				foot_x = 18.0 * dir
				vel.x = RUN.x * dir
				turns += 1
			elif not probe_floor(Vector2(foot_x, 6)):
				vel = Vector2(RUN.x * dir, LEAP.y)
				state = 2
				jumps += 1
				play(1)
		3:
			vel = Vector2.ZERO
			if pop_done:
				state = 4
		4:
			remove()
