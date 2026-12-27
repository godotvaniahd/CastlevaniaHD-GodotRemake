# Soma's Hellmont soul (DLC local 0x51; SO-B2-33, docs/attacks/soul/hellmont.md): `dllshotSoulFumaSimon`. A walking skeleton made at the cast point + (0, 24): p_sklsimon anim 0
# ("walk") looped, anim 1 ("muti", the whip) once, art faces left (x mirror when dir >= 0), palette row 1, behind Soma (layer 3). **The body is harmless** (the DLL flags are set to
# 0x80000000: no damage bits): only the whip hurts, a 40 x 6 rect from (x + 8 dir, y - 16) to (x + 48 dir, y - 22) while the part's frame is 4 (the last whip frame), with the row
# flags 0x800000c2, power and re-hit 20 f. Probes: floor (0, 8) (falling: (0, 0)), left (-2, -14), right (2, -14); the shell search (square ring, range 16) at position + (14 dir, -16)
# only in the walk state. Fall 640, walk 60 dir (a wall turns it; one frame off a ledge turns back, a second one falls); an enemy in the ring -> whip (anim 1), then walk again.
# Life 3 + 0.25 rank s or a guard region: vanish (p_fumacom anim 5). Flags 0x800000c2 (row), knock 150. Rule 9: BREAKABLE NO (no hurt record).
class_name SomaSoulHellmont extends SomaDllLife
const FLAGS := 0x800000c2
const GRAVITY := 640.0
const WALK := 60.0
const WHIP_FRAME := 4
var foot := 0.0
var ledge := false        # +0x330: the floor was found on the previous frame
var whips := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/03/dll_sklsimon/sklsimon"
	anim = 0
	palette_row = 1
	spawn_offset = Vector2(0, 24)

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	flip_x = dir >= 0
	draw_layer = 3; draw_depth = 10000.0
	tag(FLAGS, 150.0)

func search_point() -> Vector2:
	return position + Vector2(14.0 * dir, -16.0)

func whip_rect() -> Rect2:   # (x + 8 dir, y - 16) .. (x + 48 dir, y - 22)
	var x0 := position.x + 8.0 * dir
	var x1 := position.x + 48.0 * dir
	return Rect2(minf(x0, x1), position.y - 22.0, absf(x1 - x0), 6.0)

func hit_rects() -> Array:   # the body has no attack bits; the whip only
	if dead or not box_on or state != 3 or cur_frame != WHIP_FRAME:
		return []
	return [whip_rect()]

func _turn() -> void:
	dir = -dir
	flip_x = dir >= 0
	vel.x = WALK * dir

func _update(dt: float) -> void:
	if t > life and state < 4 and not stopped:
		_stop()
	if stopped and state < 4:
		state = 4
		fuma_vanish()
	match state:
		0:
			foot = 0.0
			state = 1
		1:
			vel.y += GRAVITY * dt
			if vel.y >= 0.0 and probe_floor(Vector2(0, foot)):
				floor_snap(foot)
				vel.y = 0.0
				foot = 8.0
				state = 2
				ledge = false
		2:
			vel.x = WALK * dir
			if probe_floor(Vector2(0, foot)):
				ledge = true
				if wall_ahead(2, -14):
					_turn()
				elif search_tick(search_point(), 16.0) != null:
					state = 3
					vel.x = 0.0
					play(1, false)
				floor_snap(foot)
			elif ledge:
				ledge = false
				_turn()
			else:
				vel.x = 0.0
				state = 1
				foot = 0.0
		3:
			vel.x = 0.0
			if not probe_floor(Vector2(0, foot)):
				play(0)
				state = 1
				foot = 0.0
			elif anim_ended():
				play(0)
				state = 2
		4:
			state = 5
		5:
			remove()
