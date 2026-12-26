# Single rules of the base collision 0x82243ea8 (EnemyTerrain.resolve), one case each; found untested by flipping comparisons (M10/01 step 20). Expectations from the exe's code.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
var h: StageHit

func _map() -> void:
	h = StageHit.new()
	h.w = 60
	h.h = 24
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for r in 3:
			_cell(tx, 12 + r, 3)   # floor from y 192

func _cell(tx: int, ty: int, v: int) -> void:
	h.data[(ty * h.w + tx) * 2 + 1] = v

func _body(p: Vector2, head := -40.0) -> EnemyTerrain:
	var t := EnemyTerrain.new()
	t.pos = p
	t.prev = p
	t.feet = [Vector2(0, -1), Vector2(-6, -1), Vector2(6, -1)]
	t.n_feet = 3
	t.heads = [Vector2(0, head)]
	t.n_heads = 1
	t.walls[0] = Vector2(6, -20)
	t.n_walls = 1
	return t

func _init() -> void:
	SePlayer.enabled = false
	create_timer(20.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	# a head 6 px inside a ceiling in the air: pushed down to its under side (0 < c < 16: dy += c)
	_map()
	for tx in 60: _cell(tx, 5, 3)   # ceiling y 80..95
	var t := _body(Vector2(200, 130))
	t.vel = Vector2(0, -60)
	t.resolve(h, DT)
	th.check("head 6 px inside a ceiling: pushed below it", t.pos.y >= 135.0 and t.pos.y <= 138.0, str(t.pos))
	# standing still inside a wall: pushed out to the nearer free column, right side first (edge_r > -16)
	for c: Array in [["right", 13, 206.0, -1.0], ["left", 12, 210.0, 1.0]]:
		_map()
		_cell(c[1], 10, 3)
		_cell(c[1], 11, 3)
		t = _body(Vector2(c[2], 192))
		t.resolve(h, DT)
		th.check("standing 5 px inside a wall on the %s: pushed out" % c[0], signf(t.pos.x - float(c[2])) == c[3] and absf(t.pos.x - float(c[2])) >= 4.0 and absf(t.pos.x - float(c[2])) <= 9.0, str(t.pos))
	# on the floor under a ceiling that is 6 px too low: pushed down 6 px the feet are in the floor, so the step is taken back (the point of the last update)
	_map()
	for tx in range(12, 60): _cell(tx, 9, 3)   # ceiling y 144..159
	t = _body(Vector2(200, 192), -38.0)        # head point y 154, tested at 153
	t.prev = Vector2(190, 192)
	t.vel = Vector2(60, 0)
	t.resolve(h, DT)
	th.check("ceiling too low over the floor: step taken back", t.pos.is_equal_approx(Vector2(190, 192)), str(t.pos))
	t = _body(Vector2(200, 192), -30.0)        # head point y 162: 3 px of air
	t.prev = Vector2(190, 192)
	t.vel = Vector2(60, 0)
	t.resolve(h, DT)
	th.check("3 px of air over the head: walks on", t.pos.is_equal_approx(Vector2(200, 192)), str(t.pos))
	# full ground 16 px ahead: the cell 16 px above the foot decides; a slope there counts
	_map()
	_cell(13, 11, 3)
	_cell(12, 10, 0x41)
	t = _body(Vector2(200, 192))
	t.vel = Vector2(30, 0)
	t.resolve(h, DT)
	th.check("full ground ahead, slope cell above the foot: slope", t.slope, str(t.pos))
	_map()
	_cell(13, 11, 3)
	t = _body(Vector2(200, 192))
	t.vel = Vector2(30, 0)
	t.resolve(h, DT)
	th.check("full ground ahead, nothing above the foot: no slope", not t.slope, str(t.pos))
	_map()
	t = _body(Vector2(200, 192))
	t.vel = Vector2(30, 0)
	t.resolve(h, DT)
	th.check("flat ground: no slope, no edge, no wall", not t.slope and not t.edge and not t.wall_hit and t.pos.is_equal_approx(Vector2(200, 192)), str(t.pos))
	# a ledge: the first foot is past the edge, the second still stands
	_map()
	for tx in range(13, 60):
		for r in 3: _cell(tx, 12 + r, 0)
	t = _body(Vector2(210, 192))
	t.resolve(h, DT)
	th.check("only the back foot on the ledge: edge flag, still grounded", t.edge and not t.in_air, "%s %s" % [t.edge, t.in_air])
	th.finish()
