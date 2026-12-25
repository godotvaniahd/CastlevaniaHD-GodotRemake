# Headless test: godot --headless --path godot --script res://tests/enemies/chapter2_spawn_drop_test.gd   (roadmap M4/01 "Bugs seen in play")
# The real stage 00_01 set.dat: Man-eating Plant, Yorick and Succubus stand on the floor after the first-frame drop (BodyProbe.exe_drop, base update
# 0x82240cb0), and a Spittle Bone set in the air attaches to the floor instead of switching surface every frame; the bones follow the 1:2 stair
# slopes (0x81 / 0xa1 / 0x85 / 0xa5, solid since 2026-10-31) in state 5 instead of walking through them.
extends SceneTree
var th := TestHarness.new(self)

func _gap(hit: StageHit, x: int, y: int) -> int:   # px from y down to the first ground cell of the column
	for d in 400:
		if (hit.type_at(x >> 4, (y + d) >> 4) & 3) != 0:
			return d
	return -1

func _init() -> void:
	SePlayer.enabled = false
	var hit := StageHit.load_bin("res://assets/stage00_01/stage00_01_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.set_process_input(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_01", [p])
	await physics_frame
	var seen := {}
	var slope_seen := false
	for e in so.static_enemies:
		var bottom: float = e.position.y
		var key := ""
		if e is EnemyManEatingPlant:
			key = "plant"
			bottom += 16.0   # bulb box bottom (SHIFT_BULB)
		elif e is EnemyYorick:
			key = "yorick"
		elif e is EnemySuccubus:
			key = "succubus"
		elif e is EnemyUne:
			key = "une"
			bottom += 2.0   # Init 0x82354b68: probe = bud box bottom (pivot + 3) - 1 - 1 = position + 1 on the last air row -> the origin sits 2 px above the floor row
		elif e is EnemySpittleBone:
			key = "bone"
		if key == "":
			continue
		seen[key] = seen.get(key, 0) + 1
		if key == "bone":
			e._ensure_init()
			var consecutive := 0
			var flips := 0
			var last: int = e.state
			var prev_flip := false
			var buried := 0
			for f in 600:
				e._think(1.0 / 60.0)
				slope_seen = slope_seen or e.state == EnemySpittleBone.S_FSLOPE
				var g: Vector2 = e.grav()
				if hit.solid(int(e.position.x), int(e.position.y)) and hit.solid(int(e.position.x - g.x), int(e.position.y - g.y)):
					buried += 1
				var flip: bool = e.state != last
				last = e.state
				if flip: flips += 1
				if flip and prev_flip: consecutive += 1
				prev_flip = flip
			th.check("bone at %s: no state flip on consecutive frames over 600 frames" % e.spawn_pos, consecutive == 0 and flips < 60, "flips=%d consecutive=%d" % [flips, consecutive])
			th.check("bone at %s: never more than 1 px inside the terrain (exe probes, 1:2 stair slopes solid)" % e.spawn_pos, buried == 0, "buried=%d" % buried)
		else:
			var g := _gap(hit, int(e.position.x), int(bottom))
			# Yorick: Init 0x82355b48 moves the box 3 px down, so his feet point rests 1 px above the floor row (probe + 1 = feet + 1)
			th.check("%s at %s lands on the floor" % [key, e.position], g == (1 if key == "yorick" else 0), "gap=%d" % g)
	th.check("a bone crawls the 1:2 marble stairs in the slope state 5 (0x822fba48)", slope_seen)
	for k in ["plant", "yorick", "succubus", "bone", "une"]:
		th.check(k + " spawns in 00_01", seen.get(k, 0) > 0)
	th.finish()
