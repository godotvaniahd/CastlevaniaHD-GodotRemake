# Soma's Chimyriad soul (DLC local 0x59; SO-B2-39, docs/attacks/soul/chimyriad.md): `dllshotSoulFumaRyukibi`, player head (mode 0). The cast object is a flickering head at the cast
# point + (25 dir, -50): p_ryukibi anim 5 ("ryutoukibi") looped, flip x when dir > 0, palette row 1, no box, common life 4 s. State 0: count = 1 (levels 1..4) or 2 (5..9) pairs;
# timer starts at 0 (the first pair at once), each push adds 2.0 / count to it; a pair = jet A at (x, y + 36) mode 0x111 on even pushes / 0x11 on odd ones and jet B at (x + 8 dir, y - 32)
# mode 0x21 on even / 0x121 on odd, velocity (dir, 0); after the last pair state 1 waits 1.0 s, then the head is removed. The jets / fragments / sparks are the enemy-side
# `DllShotFumaSoul` modes (170 px/s with +-460 vertical accel, burst on a tile into mode 2 fragments (jet A) / mode 3 sparks (jet B)) carrying the row values: flags 0x80001042 (the
# pieces | 8), knock 100, power by level, re-hit 20 f; a player owner keeps palette row 1 (no cycle). Rule 9: BREAKABLE NO for the jets (no hurt bit); the pieces carry bit 3 but only a
# team-test hurt hit (co-op partners) reaches them: enemy attacks cannot break them.
class_name SomaSoulChimyriad extends SomaDllShot
const FLAGS := 0x80001042
const LIFE := 4.0
var on_shot := Callable()       # (Node2D) -> void: hands a new jet / piece to the host
var jets: Array = []
var counter := 0
var timer := 0.0
var wait := 0.0
var rng := RandomNumberGenerator.new()

func _init() -> void:
	sheet = "res://assets/enemies_dlc/03/dll_ryukibi/ryukibi"
	anim = 5
	palette_row = 1
	spawn_offset = Vector2(25, -50)

func _init_soul() -> void:
	flip_x = dir > 0
	box_on = false
	tag(FLAGS, 100.0)

static func pairs_for(rank_v: int) -> int:
	return 1 if rank_v < 4 else 2

func hit_rects() -> Array:
	return []

static func _tag_child(c: Node2D) -> void:
	c.set_meta("hit_flags", int(c.flags) if "flags" in c else FLAGS)
	c.set_meta("knock_speed", 100.0)

func _jet(pos: Vector2, m: int) -> void:
	var j := DllShotFumaSoul.make({"pos": pos, "vel": Vector2(dir, 0), "mode": m, "flags": FLAGS, "power": power, "face_left": dir <= 0, "player_owner": true}, rng)
	j.is_solid = is_solid
	var host := on_shot
	j.spawn_shot = func(c: Node2D) -> void:
		SomaSoulChimyriad._tag_child(c)
		if host.is_valid():
			host.call(c)
	SomaSoulChimyriad._tag_child(j)
	jets.append(j)
	if host.is_valid():
		host.call(j)
	elif get_parent() != null:
		get_parent().add_child(j)

func _update(dt: float) -> void:
	shown = not shown
	if t > LIFE:
		shown = false
		remove()
		return
	match state:
		0:
			timer -= dt
			if timer <= 0.0:
				var n := pairs_for(rank)
				timer += 2.0 / float(n)
				var even := counter % 2 == 0
				_jet(position + Vector2(0, 36), 0x111 if even else 0x11)
				_jet(position + Vector2(8.0 * dir, -32), 0x21 if even else 0x121)
				counter += 1
				if counter >= n:
					state = 1
					wait = 0.0
		1:
			wait += dt
			if wait > 1.0:
				shown = false
				remove()
