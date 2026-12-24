# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_terrain_test.gd
# EnemyTerrain = the exe base terrain step (mover 0x82241f10, base collision 0x82243ea8), on a floor and a wall made in an open part of 00_00.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
func _body(p: Vector2) -> EnemyTerrain:
	var b := EnemyTerrain.new()
	b.pos = p
	b.prev = p
	b.add_foot(Vector2(0, 49))        # contact 50 px below the object point (as Gergoth: ay - 1 - int(y))
	b.add_foot(Vector2(16, 49))
	b.add_foot(Vector2(-16, 49))
	return b

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	# open area inside the arena (x 3200..3456, y 400..800 is air): floor row at y 640, wall column at x 3408
	for tx in range(200, 216):
		hit.set_type(tx, 40, 3)
	for ty in range(30, 40):
		hit.set_type(213, ty, 3)
	th.check("the test cells are set", hit.tile_px(3250, 640) == 3 and hit.tile_px(3410, 600) == 3 and hit.tile_px(3250, 600) == 0)
	# standing: the contact row is the floor top (y 640): nothing moves, on the ground
	var b := _body(Vector2(3250.0, 590.0))
	b.resolve(hit, DT)
	th.check("standing on the floor: no push, not in the air", b.pos == Vector2(3250.0, 590.0) and not b.in_air and b.foot_i == 0, str(b.pos))
	# falling: no floor below -> airborne, gravity vy += 600 dt + 0.4 T^2 (T = air time after the add)
	b = _body(Vector2(3250.0, 450.0))
	b.vel = Vector2.ZERO
	b.resolve(hit, DT)
	var want := 600.0 * DT + 0.4 * DT * DT
	th.check("airborne: gravity 600 dt + 0.8 x 0.5 x T^2 (0x82244bbc)", b.in_air and absf(b.vel.y - want) < 1e-4, "vy %.5f want %.5f" % [b.vel.y, want])
	# fall onto the floor: the mover (capped) then the collision; lands with vy 0 and the contact on the floor top
	var landed := false
	for i in 120:
		b.move(DT)
		b.resolve(hit, DT)
		b.prev = b.pos
		if not b.in_air:
			landed = true
			break
	th.check("falls and lands: vy 0, contact on the floor row", landed and b.vel.y == 0.0 and int(b.pos.y + 49.0) + 1 >= 640 and int(b.pos.y + 49.0) + 1 <= 641, "pos %s vy %.1f" % [b.pos, b.vel.y])
	# mover cap: 8 px per 1/60 s
	var m := EnemyTerrain.new()
	m.vel = Vector2(0.0, 900.0)
	m.move(DT)
	th.check("mover caps the step at 8 px per 1/60 s (480 px/s)", absf(m.pos.y - 8.0) < 1e-4, str(m.pos))
	m.pos = Vector2.ZERO
	m.vel = Vector2(300.0, 0.0)
	m.move(DT)
	th.check("below the cap the step is v dt", absf(m.pos.x - 5.0) < 1e-4, str(m.pos))
	# wall: moving right with a wall probe 42 px ahead, the wall cell at x 3408: pushed out to the last free column
	b = _body(Vector2(3370.0, 590.0))
	b.add_wall(Vector2(42, 16))
	b.vel = Vector2(200.0, 0.0)
	b.resolve(hit, DT)
	th.check("wall ahead: pushed back, wall flag (+0x115)", b.wall_hit and b.pos.x < 3370.0 and int(b.pos.x + 43.0) <= 3408, "x %.2f" % b.pos.x)
	b = _body(Vector2(3300.0, 590.0))
	b.add_wall(Vector2(42, 16))
	b.vel = Vector2(200.0, 0.0)
	b.resolve(hit, DT)
	th.check("no wall ahead: no push", not b.wall_hit and b.pos.x == 3300.0, "x %.2f" % b.pos.x)
	_check_objects()
	th.finish()

# Room objects (0x823c3f30, asked before the tile by every probe): exact offsets at the edges (all inclusive), and a walker stopped / carried by them.
class Box extends RefCounted:
	var r: Rect2
	var solid := true
	var on := true
	func rect() -> Rect2: return r
	func solid_kind() -> bool: return solid
	func active() -> bool: return on

func _check_objects() -> void:
	var h := StageHit.new()
	h.w = 60
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	var bx := Box.new()
	bx.r = Rect2(200.0, 300.0, 20.0, 81.0)
	h.movers.append(bx)
	th.check("floor probe: -1 - int(y - top)", h.floor_ofs(210, 300, false, true) == -1 and h.floor_ofs(210, 305, false, true) == -6 and h.floor_ofs(210, 299, false, true) == 0)
	th.check("ceiling probe: int(bottom - y) + 1", h.ceil_ofs(210, 381, true) == 1 and h.ceil_ofs(210, 375, true) == 7 and h.ceil_ofs(210, 382, true) == 0)
	th.check("wall edges: -1 - int(x - left), int(right - x)", h.edge_r(200, 340, true) == -1 and h.edge_r(204, 340, true) == -5 and h.edge_l(220, 340, true) == 0 and h.edge_l(215, 340, true) == 5 and h.edge_r(221, 340, true) == 0)
	th.check("grid-only callers do not see it", h.floor_ofs(210, 305) == 0 and h.edge_r(204, 340) == 0 and h.ray_cast(Vector2(100, 340), Vector2(400, 340), 2) == Vector2.INF)
	th.check("ray: nearest edge crossing; a start inside answers itself", h.ray_cast(Vector2(100, 340), Vector2(400, 340), 2, true) == Vector2(200, 340) and h.ray_cast(Vector2(210, 340), Vector2(400, 340), 2, true) == Vector2(210, 340))
	h.set_type(10, 21, 3)   # a wall cell at x 160..175, y 336..351: nearer than the box
	th.check("ray: the nearer of tile and object wins", h.ray_cast(Vector2(100, 340), Vector2(400, 340), 2, true).x < 200.0)
	h.set_type(10, 21, 0)
	bx.solid = false
	th.check("one-way top: floor probe only, passed over with skip_oneway", h.floor_ofs(210, 305, false, true) == -6 and h.floor_ofs(210, 305, true, true) == 0 and h.edge_r(204, 340, true) == 0 and h.ceil_ofs(210, 375, true) == 0)
	bx.solid = true
	bx.on = false
	th.check("an inactive object is not there", h.floor_ofs(210, 305, false, true) == 0)
	bx.on = true
	# a walker: floor tiles, the box standing on them
	for tx in h.w:
		h.set_type(tx, 24, 3)   # floor row y 384
	bx.r = Rect2(200.0, 300.0, 20.0, 84.0)
	h.invalidate_movers()
	var b := EnemyTerrain.new()
	b.pos = Vector2(120.0, 383.0)
	b.prev = b.pos
	b.add_foot(Vector2(0, 0))
	b.add_wall(Vector2(10, -16))
	for i in 120:
		b.vel.x = 60.0
		b.prev = b.pos
		b.move(DT)
		b.resolve(h, DT)
	th.check("a walker stops at the object", b.pos.x > 180.0 and b.pos.x + 11.0 <= 201.0 and b.wall_hit, str(b.pos))
	# death parts (0x82247fd0 -> 0x822486b0) and shots (0x82482ac0) meet it too
	var pp := Vector2(210.0, 280.0)
	var pv := Vector2(0.0, 200.0)
	var bounced := false
	for i in 60:
		var st := EnemyParts.step(h, pp, pv, 0.0, 0.5, 400.0, DT)
		pp = st.pos
		pv = st.vel
		bounced = bounced or (st.contact and pv.y < 0.0)
	th.check("a death part bounces on it", bounced and pp.y < 301.0, str(pp))
	th.check("a shot inside it has a contact, one beside it has none", h.shot_contact(210, 340) and not h.shot_contact(230, 340) and not h.shot_contact(190, 340))
	bx.solid = false
	th.check("a one-way top stops a shot too (floor probe, mask 1)", h.shot_contact(210, 305))
	bx.solid = true
	var far_ok := true   # the lookup grid answers like a plain walk over every object
	for x in range(180, 242, 3):
		for y in range(284, 400, 5):
			var want: bool = x >= bx.r.position.x and x <= bx.r.end.x and y >= bx.r.position.y and y <= bx.r.end.y
			if (h.box_at(x, y, 2) != null) != want: far_ok = false
	th.check("lookup grid: the same answer everywhere around it", far_ok)
	# a slanted quad (a stomped fafniFloor half): the probe lifts to the slope, not to the top of its outer box
	var q := GimmickFafniFloor.Quad.new()
	q.solid = true
	q.set_pts(PackedVector2Array([Vector2(400, 300), Vector2(464, 332), Vector2(464, 348), Vector2(400, 316)]))
	h.movers.append(q)
	h.invalidate_movers()
	var up := h.floor_ofs(432, 324, false, true)
	th.check("slanted quad: lifted to its slope", up <= -8 and up >= -10 and h.floor_ofs(432, 310, false, true) == 0, str(up))
	h.movers.erase(q)
	q.free()
	# walking on a wide solid object (Gergoth's arena floor, a lift): the wall probes stay above it, he is never thrown to its edge
	bx.r = Rect2(100.0, 368.0, 600.0, 16.0)
	h.invalidate_movers()
	var f := EnemyTerrain.new()
	f.pos = Vector2(300.0, 367.0)
	f.prev = f.pos
	f.add_foot(Vector2(0, 0))
	f.add_wall(Vector2(10, -4))
	f.add_wall(Vector2(10, -20))
	var jump := 0.0
	for i in 180:
		f.vel.x = 60.0
		f.prev = f.pos
		f.move(DT)
		f.resolve(h, DT)
		jump = maxf(jump, absf(f.pos.x - f.prev.x))
	th.check("a walker on a wide object walks on, no throw", absf(f.pos.x - 480.0) < 2.0 and jump < 1.5 and not f.in_air and absf(f.pos.y - 368.0) < 2.0, "%s %.1f" % [f.pos, jump])
	bx.r = Rect2(200.0, 300.0, 20.0, 84.0)
	h.invalidate_movers()
	var c := EnemyTerrain.new()
	c.pos = Vector2(210.0, 280.0)
	c.prev = c.pos
	c.add_foot(Vector2(0, 0))
	for i in 60:
		c.prev = c.pos
		c.move(DT)
		c.resolve(h, DT)
	th.check("a body dropped on it lands on its top", not c.in_air and absf(c.pos.y - 300.0) < 2.0, str(c.pos))

