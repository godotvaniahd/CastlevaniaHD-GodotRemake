# Soma's R. The Count soul (DLC local 0x4f; SO-B2-32, docs/attacks/soul/r-the-count.md): `dllshotSoulFCdracula`. Made at the cast point + (0, 16): p_FCdracula anim 6 ("jump start")
# looped, anim 7 for the 0.2 s landing, anim 5 for the pose, art faces left (x mirror when dir > 0), palette row 1, behind Soma (layer 3, depth 10000). Frame order: move by v dt, own probes + update, body mover (SO-P7). Probes: floor (0, 0) (then
# (0, 6)), ceiling (0, -30), left (-16, -24), right (16, -24). Leap v (400 dir, -150), gravity 640, rebounds from a wall ahead (dir flips, vx = 400 dir). Lands: 0.2 s (anim 7),
# pose (anim 5) until it ends. Life: hits until 2.0 s, then no box and the colour blinks (0xffffffff / 0 every update) until 2.5 s, then removed. Pierces enemies; a guard region
# does not stop it. Flags 0x80021042 (row), knock 300, re-hit 50 f. Rule 9: BREAKABLE NO (no hurt record). No rank use.
class_name SomaSoulCount extends SomaDllLife
const FLAGS := 0x80021042
const LEAP := Vector2(400.0, -150.0)
const GRAVITY := 640.0
var foot := 0.0
var timer := 0.0
var rebounds := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/02/dll_fcdracula/fcdracula"
	anim = 6
	palette_row = 1
	spawn_offset = Vector2(0, 16)

func _init_soul() -> void:
	vel = Vector2(LEAP.x * dir, LEAP.y)
	flip_x = dir > 0
	set_body(0, 0, 12, -24)   # SO-G1
	draw_layer = 3; draw_depth = 10000.0
	tag(FLAGS, 300.0)

func _on_solid() -> void:   # a guard region does not stop it
	pass

func _update(dt: float) -> void:
	if t >= 2.5 - 1e-4:
		remove()
		return
	if t >= 2.0 - 1e-4:
		box_on = false
		alpha = 0.0 if alpha > 0.5 else 1.0   # colour toggles every update
	match state:
		0:
			vel.y += GRAVITY * dt
			if vel.x != 0.0 and wall_ahead(16, -24):
				dir = -dir
				flip_x = dir > 0
				vel.x = LEAP.x * dir
				rebounds += 1
			if vel.y < 0.0:
				if probe_ceil(Vector2(0, -30)):
					vel.y = 0.0
			elif probe_floor(Vector2(0, foot)):   # SO-P7-2: its own (0, 0) floor probe only (the mover byte is never read); vel stays on the landing frame, state 1 zeroes it next update
				foot = 6.0
				state = 1
				timer = 0.0
				play(7)
		1:
			vel = Vector2.ZERO
			if probe_floor(Vector2(0, foot)):
				floor_snap(foot)
				timer += dt
				if timer >= 0.2:
					play(5)
					state = 2
			else:
				state = 0
				foot = 0.0
				play(6)
		2:
			vel = Vector2.ZERO
			if probe_floor(Vector2(0, foot)):
				floor_snap(foot)
			else:
				state = 0
				foot = 0.0
				play(6)
