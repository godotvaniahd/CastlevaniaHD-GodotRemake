# When a walking zombie sinks (Think 0x8236e9e0, state 2, 0x8236ed0c..0x8236efa4), besides 10 s, a wall and a new room: ground only under a side foot (+0x114), a slope (+0x124,
# both written by the base collision 0x82243ea8), leaving the zone rect (x0, y0 - 16) .. (x1, y1 + 16), and no ground on the 16 px below the point P + facing x (16, 16):
# the exe adds facing x 16 to both axes, so walking right it looks 16 .. 32 px under the feet (a one-tile platform is no ground), walking left 16 px above .. the feet row.
extends SceneTree
var th := TestHarness.new(self)

func _map(rows: int, slope_from := -1) -> StageHit:
	var h := StageHit.new()
	h.w = 40
	h.h = 20
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for r in rows:
			h.data[((10 + r) * h.w + tx) * 2 + 1] = 3
	if slope_from >= 0:   # a 45 degree cell on the floor row, more floor behind it one tile higher
		h.data[(9 * h.w + slope_from) * 2 + 1] = 0x41
		for tx in range(slope_from + 1, h.w):
			h.data[(9 * h.w + tx) * 2 + 1] = 3
	return h

func _zombie(h: StageHit, f: int) -> EnemyZombie:
	var z := EnemyZombie.new()
	root.add_child(z)
	z.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")))
	z.set_physics_process(false)
	z.hit = h
	z.register_frame_box(8)
	z._first = false
	z.rise_room = 0
	z.floor_below = func(p: Vector2, l: float) -> bool:   # as StageObjects._floor_below
		for d in range(0, int(l) + 1, 2):
			if not h.type_at(int(p.x) >> 4, (int(p.y) + d) >> 4) in [0, 1, 4]:
				return true
		return false
	z.position = Vector2(200, 160)
	z.state = EnemyZombie.S_WALK
	z.facing = f
	z.vel = Vector2(30.0 * f, 0.0)
	return z

func _steps(z: EnemyZombie, n: int) -> int:   # updates until it sinks, -1 = still walking
	for i in n:
		z._physics_process(1.0 / 60.0)
		if z.state == EnemyZombie.S_SINK:
			return i
	return -1

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for f: int in [1, -1]:
		var z := _zombie(_map(3), f)
		th.check("thick ground, facing %d: walks on" % f, _steps(z, 60) == -1)
		z.free()
	var a := _zombie(_map(1), 1)
	th.check("one-tile platform, right: sinks at once", _steps(a, 60) == 0)
	a.free()
	a = _zombie(_map(1), -1)
	th.check("one-tile platform, left: walks on", _steps(a, 60) == -1)
	a.free()
	a = _zombie(_map(3, 15), 1)   # slope cell x 240..255
	var n := _steps(a, 200)
	th.check("slope: sinks 16 px before it (the base collision looks ahead)", n > 0 and a.position.x > 222.0 and a.position.x < 230.0, "%d at %s" % [n, a.position])
	a.free()
	a = _zombie(_map(3), 1)
	_steps(a, 1)
	a.exe_terrain.edge = true
	a._think(1.0 / 60.0)
	th.check("only a side foot on the ground: sinks", a.state == EnemyZombie.S_SINK)
	a.free()
	for c: Array in [["inside", Rect2(100, 100, 300, 50), -1], ["11 px under the rect", Rect2(100, 100, 300, 49), -1], ["17 px under it", Rect2(100, 100, 300, 43), 0],
			["x past the edge", Rect2(100, 100, 99, 100), 0], ["17 px above it", Rect2(100, 177, 300, 50), 0], ["15 px above it", Rect2(100, 175, 300, 50), -1]]:
		a = _zombie(_map(3), 1)
		a.has_zone = true
		a.zone_rect = c[1]
		th.check("zone: %s" % c[0], _steps(a, 5) == c[2])
		a.free()
	th.finish()
