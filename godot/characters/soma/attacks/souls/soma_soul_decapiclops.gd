# Soma's Decapiclops soul (DLC local 0x56; SO-B2-38, docs/attacks/soul/decapiclops.md): `dllshotSoulFumaDokugan`, player head (mode 0). The cast object is a flickering head at the cast
# point - (0, 56): p_dokugan anim 2 ("head open") looped, flip x when dir > 0, palette row 1, no box, life 3 s. On its first update (the player's shot timer starts at 0) it pushes ONE
# ball at the head + (10 dir, 16) with velocity (dir, 0.5) (unit later: 26.6 deg below the facing), mode 1 (levels 1..4), 0x11 (5..8) or 0x21 (level 9), then waits 1.0 s and is
# removed. The ball and its fragments / fire pillar are the enemy-side `DllShotFumaDokugan` modes (170 px/s until a tile, explosion; sub >= 1 = four fragments, sub 2 = a pillar)
# carrying the row values: flags 0x80001102 (fragments | 8), knock 200, power by level, re-hit 20 f. Rule 9: BREAKABLE NO for the ball / pillar (no hurt bit); the fragments carry bit 3
# (8) but the attack slot reacts only to a team-test hurt hit (co-op partners): enemy attacks cannot break them.
class_name SomaSoulDecapiclops extends SomaDllShot
const FLAGS := 0x80001102
var on_shot := Callable()       # (Node2D) -> void: hands a new ball / fragment to the host
var balls: Array = []
var pushed := false
var clock := 0.0
var rng := RandomNumberGenerator.new()

func _init() -> void:
	box_mode = BoxMode.QUAD   # SO-G5: the DLL calls vt+0x17c once
	sheet = "res://assets/enemies_dlc/03/dll_dokugan/dokugan"
	anim = 2
	palette_row = 1
	spawn_offset = Vector2(0, -56)

func _init_soul() -> void:
	flip_x = dir > 0
	box_on = false
	tag(FLAGS, 200.0)

static func ball_mode(rank_v: int) -> int:
	return 1 if rank_v < 4 else (0x11 if rank_v < 8 else 0x21)

func hit_rects() -> Array:
	return []

static func _tag_child(c: Node2D) -> void:
	c.set_meta("hit_flags", int(c.flags) if "flags" in c else FLAGS)
	c.set_meta("knock_speed", 200.0)

func _update(dt: float) -> void:
	shown = not shown
	if t > 3.0:
		shown = false
		remove()
		return
	if not pushed:
		pushed = true
		var b := DllShotFumaDokugan.make({"pos": position + Vector2(10.0 * dir, 16.0), "vel": Vector2(dir, 0.5), "mode": ball_mode(rank), "flags": FLAGS, "power": power,
				"face_left": dir <= 0, "player_owner": true}, rng)
		b.is_solid = is_solid
		var host := on_shot
		b.spawn_shot = func(c: Node2D) -> void:
			SomaSoulDecapiclops._tag_child(c)
			if host.is_valid():
				host.call(c)
		SomaSoulDecapiclops._tag_child(b)
		balls.append(b)
		if host.is_valid():
			host.call(b)
		elif get_parent() != null:
			get_parent().add_child(b)
		return
	clock += dt
	if clock > 1.0:
		shown = false
		remove()
