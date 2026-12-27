# Soma's Flying Flower soul (DLC local 0x52; SO-B2-34, docs/attacks/soul/flying-flower.md): `dllshotSoulFumaHisyouka`. A hopper made at the cast point: p_hisyouka anim 0 ("nobi") looped,
# anim 1 ("tijimi") for the 0.1 s landing, art faces left (x mirror when dir <= 0), palette row 1, behind Soma (layer 3, depth 10000). Probes: floor (0, 1), ceiling (0, -21),
# left (-5, -12), right (5, -12). v (80 dir, -110), gravity 320; a wall ahead bounces it (dir flips, vx = -vx); landing = state 1 for 0.1 s then the next hop. Life 3 + 0.25 rank s
# or a guard region: stop -> vanish (p_fumacom anim 5 at point - (0, 8)), removed. Pierces enemies. Flags 0x80000042 (row), knock 100, re-hit 30 f. Rule 9: BREAKABLE NO.
# Frame order (soma.md SO-P7-1/2): move by v dt, then its own probes + update (landing = floor probe (0, 1), wall bounce at +-5), then the shell body mover (rect (0, 0, 6, -8), side push on).
class_name SomaSoulFlower extends SomaDllLife
const FLAGS := 0x80000042
const HOP := Vector2(80.0, -110.0)
const GRAVITY := 320.0
const LAND := 0.1
var timer := 0.0
var hops := 0

func _init() -> void:
	sheet = "res://assets/enemies_dlc/03/dll_hisyouka/hisyouka"
	anim = 0
	palette_row = 1

func _init_soul() -> void:
	life = 3.0 + 0.25 * float(rank)
	vel = Vector2(HOP.x * dir, HOP.y)
	flip_x = dir <= 0
	draw_layer = 3; draw_depth = 10000.0
	set_body(0, 0, 6, -8)   # SO-G1 (side push on, SO-P7-2)
	tag(FLAGS, 100.0)

func _update(dt: float) -> void:
	if t > life and state < 3 and not stopped:
		_stop()
	if stopped and state < 3:
		state = 3
		fuma_vanish()
	match state:
		0, 2:
			vel.y += GRAVITY * dt
			if wall_ahead(5, -12):
				dir = -dir
				flip_x = dir <= 0
				vel.x = -vel.x
			if vel.y < 0.0:
				if probe_ceil(Vector2(0, -21)):
					vel.y = 0.0
			elif probe_floor(Vector2(0, 1)):   # SO-P7-2: its own floor probe (0, 1), not vt+0x214; v = 0 comes from state 1 on the next update
				state = 1
				timer = 0.0
				play(1)
		1:
			vel = Vector2.ZERO
			timer += dt
			if timer >= LAND:
				vel = Vector2(HOP.x * dir, HOP.y)
				hops += 1
				play(0)
				state = 2
		3:
			state = 4
		4:
			remove()
