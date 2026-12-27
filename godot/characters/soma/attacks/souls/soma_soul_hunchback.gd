# Soma's R. Hunchback soul (DLC local 0x44; SO-B2-22, docs/attacks/soul/r-hunchback.md): `dllshotSoulFCnomi`. A hopper made at the cast point: p_FCnomi anim 2 looped (landing anim 1
# for 0.1 s), art faces right (x mirror when dir <= 0), palette row 1, behind Soma (layer 3). Probes: floor (0, 1), ceiling (0, -21), left (-10, -12), right (10, -12). v (140 dir, -90),
# gravity 640. Small hops (140 dir, -90) twice, then a big hop (60 dir, -260) (every third hop, or when a wall stopped a small hop); a wall ahead sets vx = 24 dir; landing = state 1
# for 0.1 s (a pending wall turn flips dir there). Life 3 + 0.25 rank s, or a guard region: stop -> pop (p_FCcommon anim 2 at (0, -8)), removed. Pierces enemies.
# Flags 0x80000042 (row), knock 100, re-hit 30 f. Rule 9: BREAKABLE NO (no hurt record).
# INFERRED: the shell terrain mover (rect (0, 0, 6, -8)) only settles the feet on the floor; here the landing lifts the point out of the floor with the floor probe.
class_name SomaSoulHunchback extends SomaDllShot
const FLAGS := 0x80000042
const SMALL := Vector2(140.0, -90.0)
const BIG := Vector2(60.0, -260.0)
const GRAVITY := 640.0
const WALL_VX := 24.0
const LAND := 0.1
const POP_AT := Vector2(0, -8)
var life := 3.0
var timer := 0.0
var turn_req := false
var big_next := false
var hops := 0
var stopped := false
var hop_log: Array = []     # the vectors of the hops made (tests)

func _init() -> void:
	sheet = "res://assets/enemies_dlc/02/dll_fcnomi/fcnomi"
	anim = 2
	palette_row = 1

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	vel = Vector2(SMALL.x * dir, SMALL.y)
	flip_x = dir <= 0
	draw_layer = 3; draw_depth = 10000.0
	set_body(0, 0, 6, -8)   # SO-G1
	tag(FLAGS, 100.0)

func _wall_ahead() -> bool:
	return probe_right(Vector2(10, -12)) if dir >= 0 else probe_left(Vector2(-10, -12))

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
	if t > life and state < 4 and not stopped:
		_stop()
	if stopped and state < 4:
		state = 4
		vel = Vector2.ZERO
		shown = false
		start_pop(POP_AT)
	var wall := _wall_ahead() if state <= 3 else false
	match state:
		0, 2, 3:
			vel.y += GRAVITY * dt
			if wall:
				vel.x = WALL_VX * dir
				if state != 3:
					big_next = true
			if vel.y < 0.0:
				if probe_ceil(Vector2(0, -21)):
					vel.y = 0.0
				if state == 3:
					turn_req = wall
			elif not airborne:   # vt+0x214 (shell mover byte, SO-G1)
				if state == 3 and wall and not turn_req:
					big_next = true
				state = 1
				timer = 0.0
				vel = Vector2.ZERO
				play(1)
		1:
			vel = Vector2.ZERO
			timer += dt
			if timer >= LAND:
				if turn_req:
					turn_req = false
					dir = -dir
					flip_x = dir <= 0
				if not big_next:
					hops += 1
				if big_next or hops % 3 == 0:
					big_next = false
					hops = 0
					state = 3
					vel = Vector2(BIG.x * dir, BIG.y)
				else:
					state = 2
					vel = Vector2(SMALL.x * dir, SMALL.y)
				hop_log.append(vel)
				play(2)
		4:
			vel = Vector2.ZERO
			if pop_done:
				state = 5
		5:
			remove()
