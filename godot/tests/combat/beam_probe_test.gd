# Headless test: godot --headless --path godot --script res://tests/combat/beam_probe_test.gd
# Beams end where the exe's probes end: Gungner (0x825626d0: any floor / wall bit, cell face), Dracula's fan rays (0x824bce28 state 0, the code of Aura Blast's 0x8250ac98:
# snapped to the surface, jump-through floors pass), Dracula form 2's wall distance (line probe 0x823c37d0 mode 3).
extends SceneTree
var th := TestHarness.new(self)

class Boss extends Node2D:
	var hit: StageHit = null

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var sh := StageHit.new()
	sh.w = 100
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = 1
			if x == 0 or x == 99 or y == 0 or y >= 35:
				sh.data[(y * sh.w + x) * 2 + 1] = 3
	sh.data[(20 * sh.w + 60) * 2 + 1] = 1      # thin ledge cell x 960..975, y 320..335
	sh.data[(24 * sh.w + 30) * 2 + 1] = 0x30   # lower half cell x 480..495, y 384..399
	var g := GungnerArt.new()
	g.terrain = sh
	g.dir = 1
	th.check_near("Gungner: ends at the ledge's face", g._wall_distance(Vector2(400, 326)), 559.0, 1.01)
	th.check_near("Gungner: at the wall's face, not up to 8 px inside", g._wall_distance(Vector2(403, 200)), 1583.0 - 403.0, 1.01)
	th.check_near("Gungner: a half cell lets it pass", g._wall_distance(Vector2(400, 392)), 1583.0 - 400.0, 1.01)
	g.dir = -1
	th.check_near("Gungner: to the left", g._wall_distance(Vector2(403, 200)), 403.0 - 16.0, 1.01)
	g.free()
	var b := Boss.new()
	b.hit = sh
	root.add_child(b)
	var ends: Array = []
	for a in [PI * 1.5, PI * 1.25, 0.0]:   # straight down, down left, right
		var r := DraculaRayFan.FanRay.new()
		r.boss = b
		r.is_solid = sh.point
		if "stage_hit" in r:
			r.stage_hit = sh
		r.angle = a
		r.position = Vector2(965, 200) if a == PI * 1.5 else Vector2(803, 207)
		root.add_child(r)
		ends.append([r.e, r.normal_a])
	th.check("fan ray down: through the ledge to the floor", absf(ends[0][0].y - 559.0) <= 1.0, str(ends[0]))
	th.check("fan ray slanting: on the floor, on its line", absf(ends[1][0].y - 559.0) <= 1.0 and absf((803.0 - ends[1][0].x) - (ends[1][0].y - 207.0)) < 1.0 and is_zero_approx(ends[1][1]), str(ends[1]))
	th.check("fan ray right: at the wall's face, its end turned to the wall", absf(ends[2][0].x - 1583.0) <= 1.0 and is_equal_approx(absf(ends[2][1]), PI * 0.5), str(ends[2]))
	th.finish()
