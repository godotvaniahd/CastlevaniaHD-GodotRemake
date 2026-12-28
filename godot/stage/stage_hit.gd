# Collision grid of a stage, decoded from .hit2 by tools/hit2bin.mjs (docs/STAGES.md).
# cell = (room id, collision type) per 16x16 px tile; bin = u16le W, u16le H, then W*H x (room, type).
class_name StageHit
const TILE := 16
var w := 0
var h := 0
var data := PackedByteArray()
# Dynamic tile overlay (hit map byte layer 0x823c21a8, read by 0x823c31d8): a W x H byte layer next to the grid; a non-zero byte is the tile type of the cell, 0 = the grid shows.
# Gimmicks write it (cell blocks, break walls, fafniFloor rows, shutters): writing 0 restores the grid type, it does not clear a solid grid cell. Allocated on the first write.
var overlay := PackedByteArray()

# Per-room .hit2 neighbour lists {room: [rooms]} (file header table from 0x10; hit2bin.mjs writes <stage>_rooms.json beside the bin). Empty = no list data: every box is in scope.
var hit2: Dictionary = {}:
	set(v):
		hit2 = v
		_scope_cache.clear()
var _scope_cache := {}   # M6/01: query room -> {region room: true}, built once per room (hit_rooms() made a new array on every scope test)

static func load_bin(path: String) -> StageHit:
	var s := StageHit.new()
	var b := FileAccess.get_file_as_bytes(path)
	s.w = b.decode_u16(0)
	s.h = b.decode_u16(2)
	s.data = b.slice(4)
	var rj := path.replace("_hit.bin", "_rooms.json")
	if rj != path and FileAccess.file_exists(rj):
		var d = JSON.parse_string(FileAccess.get_file_as_string(rj))
		if d is Dictionary:
			for k in d:
				s.hit2[int(k)] = d[k]
	return s

# Room scope of the box search 0x823c4e00 (CONFIRMED 2026-11-16, docs/stages/00_00.md fix 5): a query in room q tests the regions registered in room q, in every room of q's
# .hit2 list, and in room 0 (a 0 byte is appended to the list); other rooms are never tested. The lists are NOT symmetric (00_03 has 6 one-way pairs).
func hit_rooms(room: int) -> Array:
	var out := [room]
	var l = hit2.get(room, [])
	for r in l:
		out.append(int(r))
	out.append(0)
	return out

# Is a region registered in `region_room` seen by a query registered in `query_room`? (Region rooms 0 = stage-wide: seen from everywhere.) Without list data everything is in scope.
func scope_sees(query_room: int, region_room: int) -> bool:
	if hit2.is_empty():
		return true
	return scope_set(query_room).has(region_room)

# The rooms a query in `query_room` sees, as a set {room: true} (cached; hit_rooms() as a set).
func scope_set(query_room: int) -> Dictionary:
	var seen = _scope_cache.get(query_room)
	if seen == null:
		seen = {}
		for r in hit_rooms(query_room):
			seen[r] = true
		_scope_cache[query_room] = seen
	return seen

# The same test from two world points (a region's room byte 0 = the room at the centre point of its shape, 0x823c3150: high byte of the tile word, truncated ints).
func scope_sees_px(query_pt: Vector2, region_pt: Vector2) -> bool:
	if hit2.is_empty():
		return true
	return scope_sees(room_at(int(query_pt.x) >> 4, int(query_pt.y) >> 4), room_at(int(region_pt.x) >> 4, int(region_pt.y) >> 4))   # = room_px of the truncated point (TILE 16)

func type_at(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return 3  # outside the atlas is solid
	var i := ty * w + tx
	if not overlay.is_empty() and overlay[i] != 0:
		return overlay[i]
	return data[i * 2 + 1]

## 0x823c2230: the dynamic overlay byte under a pixel (0 without an overlay, outside the map, or on a plain grid cell).
## The loader 0x823c1db8 zero-fills the layer; only gimmicks write it (0x823c21a8 = set_type). Plain grid walls read 0 (AL-I-2).
func overlay_px(x: int, y: int) -> int:
	var tx := x >> 4   # arithmetic shift = the exe's round-down
	var ty := y >> 4
	if overlay.is_empty() or tx < 0 or ty < 0 or tx >= w or ty >= h:
		return 0
	return overlay[ty * w + tx]

func overlay_point(p: Vector2) -> bool:
	return overlay_px(int(p.x), int(p.y)) != 0

# Writes one tile's overlay type (gimmicks that change the grid: fafniFloor row, cells, break walls, shutters); 0 gives the grid type back (0x823c21a8).
func set_type(tx: int, ty: int, t: int) -> void:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return
	if overlay.is_empty():
		if t == 0:
			return
		overlay.resize(w * h)
	overlay[ty * w + tx] = t

# Rewrites the grid byte itself (tests / tools that carve a clean arena out of a real stage; gimmicks use set_type, which only writes the overlay).
func set_grid_type(tx: int, ty: int, t: int) -> void:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return
	data[(ty * w + tx) * 2 + 1] = t

# The grid byte under the overlay (tests, tools).
func grid_type_at(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return 3
	return data[(ty * w + tx) * 2 + 1]

func room_at(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return 0
	return data[(ty * w + tx) * 2]

func room_px(p: Vector2) -> int:   # 0x823c3150(stage, x, y): room id of the tile under a pixel
	return room_at(floori(p.x / TILE), floori(p.y / TILE))

# Type bits (floor probe 0x823c2d80 / ceiling-wall probe 0x823c29c8): 0x01 = floor (stood on from above),
# 0x02 = blocks from below/sides, 0xc0 = slope. Floor-only tiles (bit 0x01 without 0x02, no slope) are one-way
# (jump-through, drop-through ignores them): 0x01 thin ledges, 0x21, 0x25, 0x35.
static func is_oneway(t: int) -> bool:
	return (t & 0xc3) == 0x01

# Is pixel (px,py) inside solid geometry? One-way platforms are excluded (see player.gd).
func solid(px: int, py: int) -> bool:
	var t := type_at(px >> 4, py >> 4)
	if not movers.is_empty() and mover_solid(px, py):
		return true
	if t == 3:
		return true
	if (t & 0xc0) == 0:
		return false
	var s := slope_row(t, px)
	if (t & 2) == 0:
		return (py & 15) >= s   # floor slope: solid from its surface row down (0x823c2d80)
	return (py & 15) <= s       # ceiling slope: solid down to its surface row (0x823c29c8)

# Surface row of a slope cell at pixel column x, CONFIRMED from the floor probe 0x823c2d80 and the ceiling probe 0x823c29c8 (2026-10-31):
# kind = t >> 6 (1 = 1:1, 2 = 1:2, 3 = 1:4), bit 0x04 mirrors the column (15 - x: "/" floor, "/" ceiling), bits 0x10 / 0x20 add 4 / 8 rows
# so a 1:2 slope is two cells (0x81 + 0xa1) and a 1:4 slope four (0xc1, 0xd1, 0xe1, 0xf1). Floor slopes (no bit 0x02) are solid at rows
# >= the surface, ceiling slopes (bit 0x02) at rows <= it. 0x41 / 0x45 / 0x43 / 0x47 give the old 45 deg rules.
static func slope_row(t: int, x: int) -> int:
	var c := (15 - x) if (t & 4) != 0 else x
	return ((c & 15) >> ((t >> 6) - 1)) + ((t >> 2) & 0xc)

# Tile water, the tile part of 0x823c2340 (CONFIRMED 2026-11-15, docs/stages/00_09.md step 2): a tile with bit 0x08 is water; on a slope cell only the empty
# side (floor slope: above the surface row, ceiling slope: below it; t & 1 picks the side as the exe does). The sluiceWater type 8 colliders are separate (GimmickSluiceWater).
func is_water(x: int, y: int) -> bool:
	var t := tile_px(x, y)
	if (t & 8) == 0:
		return false
	if (t & 0xc0) == 0:
		return true
	var row := slope_row(t, x)
	var d := (row - (y & 15)) if (t & 2) == 0 else ((y & 15) - row)
	return d >= 0 if (t & 1) != 0 else d <= 0

# --- exe terrain probes ---------------------------------------------------------------------------------------------------------------
# Every probe below asks for a room object at the point first (0x823c3f30 -> 0x823c3fb8) and reads the tile only when there is none. Here that is opt-in
# (`boxes` = true): every caller but player.gd (queue group 6), the balance pans and push boxes (they would find themselves) and the one-time placing of
# objects (snap_floor / snap_ceil). Room scope: not modelled, as `mover_solid`.
# 0x823c3fb8: the first registered object whose kind shares a bit with `mask` (floor probe 1, walls / ceiling 2) and holds the point, all edges inclusive (0x825ffa78);
# skip_oneway passes over one-way tops (kind bit 0x02 clear).
func box_at(x: int, y: int, mask: int, skip_oneway := false) -> Object:
	if movers.is_empty():
		return null
	_ensure_cands()
	var near: Variant = _cand_cells.get(Vector2i(x >> 6, y >> 6))
	if near == null:
		return null
	var p := Vector2(x, y)
	for i: int in near:
		if not _cand_rects[i].has_point(p):
			continue
		var m = movers[i]
		if not is_instance_valid(m) or not m.active():
			continue
		var kind := 3 if m.solid_kind() else 1
		if (kind & mask) == 0 or (skip_oneway and (kind & 2) == 0):
			continue
		if _box_holds(m, p):
			return m
	return null

# Is an object within a walker's probe reach of this point at all? One lookup for a caller that is about to run many probes (every walker, every frame).
func boxes_near(p: Vector2) -> bool:
	if movers.is_empty():
		return false
	_ensure_cands()
	return _near_cells.has(Vector2i(int(p.x) >> 6, int(p.y) >> 6))

static func _box_holds(m: Object, p: Vector2) -> bool:
	if m.has_method("probe_contains"):   # the exact shape where the player collision uses a stand-in rect (a stomped fafniFloor)
		return m.probe_contains(p)
	if m.has_method("contains"):   # quad / circle shapes
		return m.contains(p)
	var r: Rect2 = m.rect()
	if p.x < r.position.x or p.y < r.position.y or p.x > r.end.x or p.y > r.end.y:
		return false
	if m.has_method("oneway_y"):   # a tilted slab (chandelier, clock hand): solid from its top row down (its lower edge INFERRED = the rect)
		var top: int = m.oneway_y(int(p.x))
		return top >= 0 and p.y >= float(top)
	return true

static func _box_shaped(m: Object) -> bool:   # not a plain rect
	return m.has_method("probe_contains") or m.has_method("contains") or m.has_method("oneway_y")

const BOX_DEPTH := 40   # more than any caller's 16 px limit
# Whole pixels from a point inside the object to its edge along `dir` = int(distance), the exe's (int) cast of the edge projection (rect: edge minus point;
# quad 0x823c4708 / circle 0x823c44d0: the crossing of the probe line).
static func _box_depth(m: Object, x: int, y: int, dir: Vector2i) -> int:
	if not _box_shaped(m):
		var r: Rect2 = m.rect()
		if dir.x != 0:
			return int(r.end.x - x) if dir.x > 0 else int(x - r.position.x)
		return int(r.end.y - y) if dir.y > 0 else int(y - r.position.y)
	var k := 0
	while k < BOX_DEPTH and _box_holds(m, Vector2(x + dir.x * (k + 1), y + dir.y * (k + 1))):
		k += 1
	return k

# 0x823c5e20 (run in the emulator, 2026-12-28): where the segment enters the box. A line that only grazes an edge or a corner goes past it, unless one of its
# ends lies on the box (edges inclusive).
static func rect_entry(a: Vector2, b: Vector2, r: Rect2) -> Vector2:
	var lo := r.position
	var hi := r.end
	if a.x >= lo.x and a.x <= hi.x and a.y >= lo.y and a.y <= hi.y:
		return a
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for i in 2:
		if d[i] == 0.0:
			if a[i] < lo[i] or a[i] > hi[i]:
				return Vector2.INF
			continue
		var u := (lo[i] - a[i]) / d[i]
		var v := (hi[i] - a[i]) / d[i]
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	if t0 > t1:
		return Vector2.INF
	if not (b.x >= lo.x and b.x <= hi.x and b.y >= lo.y and b.y <= hi.y):
		var mid := a + d * ((t0 + t1) * 0.5)
		if t0 == t1 or mid.x <= lo.x or mid.x >= hi.x or mid.y <= lo.y or mid.y >= hi.y:
			return Vector2.INF
	return a + d * t0

# Entry of the segment into the nearest object (0x823c3d40 / 0x823c5e20): the start point itself when it lies inside one, else the nearest crossing; INF = none.
func _box_ray(a: Vector2, b: Vector2, bits: int) -> Vector2:
	if movers.is_empty():
		return Vector2.INF
	_ensure_cands()
	var seg := Rect2(a, Vector2.ZERO).expand(b)
	var best := Vector2.INF
	var best_d := INF
	for i: int in _cands_in(seg):
		if not _cand_rects[i].intersects(seg, true):
			continue
		var m = movers[i]
		if not is_instance_valid(m) or not m.active() or ((3 if m.solid_kind() else 1) & bits) == 0:
			continue
		if _box_holds(m, a):
			return a
		var h := Vector2.INF
		if _box_shaped(m):   # whole pixels along the segment
			var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
			for k in range(1, n + 1):
				var q := (a + (b - a) * (float(k) / n)).floor()
				if _box_holds(m, q):
					h = q
					break
		else:
			h = rect_entry(a, b, m.rect())
		if h != Vector2.INF and a.distance_squared_to(h) < best_d:
			best_d = a.distance_squared_to(h)
			best = h
	return best

# 0x823c31d8: tile type under a pixel (3 outside the map).
func tile_px(x: int, y: int) -> int:
	return type_at(x >> 4, y >> 4)

# 0x823c2d80(x, y, out, skip_oneway): floor probe. Returns <= 0, the y offset that lifts (x, y) out of the floor to the free row above it:
# a floor-bit cell (0x01) moves up to the row above the cell (-1 - (y & 15)) and the walk repeats; it stops on a free cell or once the sum
# is below -16; a floor slope returns min(sum + surface - (y & 15) - 1, 0); a ceiling slope or a non-floor cell ends it; half cells
# (0x20 without 0xc4; 0x10 = lower half) count from row 8. skip_oneway: floor-only cells (no 0x02) end the walk. CONFIRMED (decompile).
func floor_ofs(x: int, y: int, skip_oneway := false, boxes := false) -> int:
	var acc := 0
	while true:
		var m: Object = box_at(x, y, 1, skip_oneway) if boxes else null
		if m != null:   # -1 - int(y - top), added up like a cell
			var up := -1 - _box_depth(m, x, y, Vector2i(0, -1))
			acc += up
			y += up
			if acc < -16:
				return acc
			continue
		var t := tile_px(x, y)
		if (t & 1) == 0 or (skip_oneway and (t & 2) == 0):
			return acc
		var d := -1 - (y & 15)
		if t != 0xff:
			if (t & 0xc0) != 0:
				if (t & 2) != 0:
					return acc
				return mini(acc + slope_row(t, x) - (y & 15) - 1, 0)
			var half := 0
			if (t & 0xc4) == 0 and (t & 0x20) != 0:
				half = 2 if (t & 0x10) != 0 else 1
			if half == 2:
				if d > -8:
					return acc
				return acc + d + 8
			if half == 1 and d < -8:
				return acc
		acc += d
		y += d
		if acc < -16:
			return acc
	return acc

# 0x823c29c8(x, y): ceiling probe. Returns >= 0, the y offset that pushes (x, y) down out of a ceiling to the free row below: a cell with
# bit 0x02 moves to the next cell top (16 - (y & 15)) and repeats until free or the sum passes 16; a slope returns max(sum + surface -
# (y & 15) + 1, 0); half cells from row 8. CONFIRMED (decompile).
func ceil_ofs(x: int, y: int, boxes := false) -> int:
	var acc := 0
	while true:
		var m: Object = box_at(x, y, 2) if boxes else null
		if m != null:   # int(bottom - y) + 1, added up like a cell
			var down := _box_depth(m, x, y, Vector2i(0, 1)) + 1
			acc += down
			y += down
			if acc > 16:
				return acc
			continue
		var t := tile_px(x, y)
		if (t & 2) == 0:
			return acc
		var d := 16 - (y & 15)
		if t != 0xff:
			if (t & 0xc0) != 0:
				return maxi(acc + slope_row(t, x) - (y & 15) + 1, 0)
			var half := 0
			if (t & 0xc4) == 0 and (t & 0x20) != 0:
				half = 2 if (t & 0x10) != 0 else 1
			if half == 1:
				return 0 if d < 8 else acc + d - 8
			if half == 2:
				return 0 if d > 8 else acc + d
		acc += d
		y += d
		if acc > 16:
			return acc
	return acc

# 0x823c2720(x, y, out, slope=0): right-side wall edge. A cell with bit 0x02 (not a slope) gives -1 - (x & 15) (the last free column left
# of it); a half-wall cell in its open half, a slope, a cell without 0x02: 0. CONFIRMED (decompile; 0xff taken as solid).
func edge_r(x: int, y: int, boxes := false) -> int:
	var m: Object = box_at(x, y, 2) if boxes else null
	if m != null:
		return -1 - _box_depth(m, x, y, Vector2i(-1, 0))
	var t := tile_px(x, y)
	if (t & 2) == 0 or (t != 0xff and (t & 0xc0) != 0):
		return 0
	if t != 0xff and _half_open(t, y):
		return 0
	return -1 - (x & 15)

# 0x823c2468(x, y, out, slope=0): left-side wall edge, 16 - (x & 15) (the first free column right of the cell); same rules as edge_r.
func edge_l(x: int, y: int, boxes := false) -> int:
	var m: Object = box_at(x, y, 2) if boxes else null
	if m != null:   # int(right - x), without the + 1 of the cell rule (0x823c2468)
		return _box_depth(m, x, y, Vector2i(1, 0))
	var t := tile_px(x, y)
	if (t & 2) == 0 or (t != 0xff and (t & 0xc0) != 0):
		return 0
	if t != 0xff and _half_open(t, y):
		return 0
	return 16 - (x & 15)

func _half_open(t: int, y: int) -> bool:   # half-wall cell (0x20, no 0xc4; 0x10 = side 2): open half by the row
	if (t & 0xc4) != 0 or (t & 0x20) == 0:
		return false
	var side := 2 if (t & 0x10) != 0 else 1
	return side == 2 if (y & 15) < 9 else side == 1

# Surface for wall/ceiling crawlers (spittle bone): solid plus the top ONEWAY_PX rows of a one-way ledge tile, so the crawler follows the
# thin plates it meets (V 2026-10-25: it passed through them). Plate thickness INFERRED (art is a thin plate on the tile's top rows).
const ONEWAY_PX := 8
func crawl_point(p: Vector2) -> bool:
	var px := int(p.x)
	var py := int(p.y)
	if solid(px, py):
		return true
	return (py & 15) < ONEWAY_PX and is_oneway(type_at(px >> 4, py >> 4))

# 0x823c37d0(result, x0, y0, x1, y1, mode) line probe, CONFIRMED from the decompile: it walks the integer point from (x0, y0) to (x1, y1)
# from one tile boundary to the next (axis lines: whole 16 px steps; else the nearer of the next x / y boundary, the other axis by the
# integer slope, C truncation), clamps the last step to the end point and tests every cell it lands on, start and end included:
# a hit is a cell whose tile type (0x823c31d8) has a bit of mode & 0xb (mode 3 = floor-only, solid and slope tiles alike; the whole
# 16 x 16 cell counts, no sub-tile slope test). Entering a new room it also tests that room's registered boxes (0x823c3d40) whose
# flags share a bit of mode; Godot tests the movers (solid box = 0x20000003, one-way top = 0x20000001) the segment crosses, wherever
# they are (room filter not kept). Mode bits 0x100 (skip room boxes) / 0x200 (skip tiles) are honoured. Returns true on a hit.
func ray_hit(a: Vector2, b: Vector2, mode := 3) -> bool:
	if (mode & 0x300) != 0x100 and _movers_cross(a, b, mode & 0xb):
		return true
	return ray_cast(a, b, mode) != Vector2.INF

# The tile part of ray_hit with the point where it stopped: the integer point of the first cell hit (start cell included), Vector2.INF when
# nothing is hit. Room boxes / movers are not tested (ray_hit does that first) unless `boxes` is set: then the nearer of object and tile wins, the object on a tie.
func ray_cast(a: Vector2, b: Vector2, mode := 3, boxes := false) -> Vector2:
	if boxes and (mode & 0x300) != 0x100:
		var o := Vector2(int(a.x), int(a.y))
		var bh := _box_ray(o, Vector2(int(b.x), int(b.y)), mode & 0xb)
		if bh == o:
			return bh
		var th := ray_cast(a, b, mode)
		if bh == Vector2.INF or (th != Vector2.INF and o.distance_squared_to(th) < o.distance_squared_to(bh)):
			return th
		return bh
	var tile_bits := mode & 0xb
	var x := int(a.x)
	var y := int(a.y)
	var ex := int(b.x)
	var ey := int(b.y)
	var dx := ex - x
	var dy := ey - y
	var sx := -1 if dx < -1 else (1 if dx >= 2 else dx)
	var sy := -1 if dy < -1 else (1 if dy >= 2 else dy)
	var k := 0
	if dx != 0 and dy != 0:
		k = 1 if dx * dy >= 0 else -1
	var done := dx == 0 and dy == 0   # the exe never stops on a zero segment; Godot tests the one cell
	while true:
		if (mode & 0x300) != 0x200 and (type_at(x >> 4, y >> 4) & tile_bits) != 0:
			return Vector2(x, y)
		if done:
			return Vector2.INF
		var stx := 0
		var sty := 0
		if dx == 0 or dy == 0:
			stx = sx * 16
			sty = sy * 16
		else:
			var ux := x & 15
			if sx >= 0: ux = 15 - ux
			var uy := y & 15
			if sy >= 0: uy = 15 - uy
			var ka := (ux + 1) * k
			var kb := (uy + 1) * k
			if (ka * dy) / dx < (kb * dx) / dy:
				stx = (ux + 1) * sx
				sty = (ka * sy * dy) / dx
			else:
				sty = (uy + 1) * sy
				stx = (kb * sx * dx) / dy
		x += stx
		y += sty
		if (sx < 0 and x < ex) or (sx > 0 and ex < x):
			done = true
			x = ex
		if (sy < 0 and y < ey) or (sy > 0 and ey < y):
			done = true
			y = ey
	return Vector2.INF

# Gergoth beam row 0x824b6058(out, point, dir): line probe 0x823c37d0 mode 3 from (x0, y) to x0 + dir x 8192 (axis line: 16 px steps from x0,
# last step clamped, start cell tested; floor-only, solid and slope cells all hit), then the hit x is moved to the cell face by the edge
# helper (dir > 0: 0x823c2720, dir <= 0: 0x823c2468, both with the slope flag 0): only cells with bit 0x02 move (floor-only cells and slopes
# keep the landing point); a half-wall cell (0x20 set, 0xc4 clear; 0x10 picks the side) keeps the landing point in its open half
# (row y & 15 < 9 with side 2, else side 1); else dir > 0 -> -1 - (x & 15), dir < 0 -> 16 - (x & 15). Returns (hit x - x0) x dir, 8192 when
# nothing is hit. CONFIRMED from the decompile 2026-10-31 except: type 0xff in 0x823c2720 (branch not decompiled, taken as solid) and the
# box test 0x823c3f30 / room boxes (movers not tested here).
## SO-P7-7: the row probe 0x823c37d0 mode 3 also hits room boxes (movers: solid 0x20000003 and one-way 0x20000001 share the mode); the nearest active mover whose rect spans row y
## and whose near edge lies ahead of x0 within the tile hit distance ends the row at (near edge - 1) for dir > 0 / (near edge + 1) for dir < 0 (the face push of a kind-2 collider).
func beam_row(x0: float, y: float, dir: int) -> float:
	var d := _beam_row_tiles(x0, y, dir)
	for m in movers:
		if not is_instance_valid(m) or not m.active():
			continue
		var r: Rect2 = m.rect()
		if y < r.position.y or y >= r.end.y:
			continue
		var gap: float
		if dir > 0:
			if r.position.x <= x0:
				continue
			gap = r.position.x - 1.0 - x0
		else:
			if r.end.x > x0:
				continue
			gap = x0 - (r.end.x + 1.0)
		if gap < d:
			d = gap
	return d

func _beam_row_tiles(x0: float, y: float, dir: int) -> float:
	var x := int(x0)
	var yi := int(y)
	var ex := x + dir * 8192
	while true:
		var t := type_at(x >> 4, yi >> 4)
		if (t & 3) != 0:
			var off := 0
			if (t & 2) != 0 and (t == 0xff or (t & 0xc0) == 0):
				off = (-1 - (x & 15)) if dir > 0 else (16 - (x & 15))
				if t != 0xff and (t & 0xc4) == 0 and (t & 0x20) != 0:
					var side := 2 if (t & 0x10) != 0 else 1
					if (side == 2) if (yi & 15) < 9 else (side == 1):
						off = 0
			return float((x + off - int(x0)) * dir)
		if x == ex:
			return 8192.0
		x += 16 * dir
		if (dir > 0 and x > ex) or (dir < 0 and x < ex):
			x = ex
	return 8192.0

func _movers_cross(a: Vector2, b: Vector2, bits: int) -> bool:
	_ensure_cands()
	var seg := Rect2(a, Vector2.ZERO).expand(b)   # M6/01: only movers whose padded cached rect meets the segment's box get the exact test (unchanged)
	for i: int in _cands_in(seg):
		if not _cand_rects[i].intersects(seg, true):
			continue
		var m = movers[i]
		if not is_instance_valid(m) or not m.active():
			continue
		var kind := 0x3 if m.solid_kind() else 0x1
		if (kind & bits) == 0:
			continue
		var r: Rect2 = m.rect()
		if rect_entry(a, b, r) != Vector2.INF:
			return true
	return false

func point(p: Vector2) -> bool:   # solid() for a Vector2: the `solid` Callable of BodyProbe (body_probe.gd)
	return solid(int(p.x), int(p.y))

# ---- moving colliders (gimmicks: moveFloor, elevator, drawBridge ...). Each mover: rect() -> Rect2 world, solid_kind() -> bool
# (true = 0x20000003 solid box, false = 0x20000001 one-way top, INFERRED from the moveFloor p2 kinds), active() -> bool.
var movers: Array = []

# Performance (V 2026-10-26, lag): solid() runs many times per enemy per frame and each call used to ask every mover (12+ move floors, elevators ...)
# active() / solid_kind() / rect() through method calls. The rects (grown by MOVER_PAD, more than any mover travels in one frame) are cached and rebuilt on the first probe after
# `invalidate_movers()` (StageObjects calls it right after the movers update), on a new physics frame or when the mover list changed; only the
# movers whose rect holds the point get the exact test, which is unchanged (state is never cached).
const MOVER_PAD := 24.0   # covers the per-frame motion of a mover that updates after the cache was built
var _cand_rects: Array = []
var _cand_cells: Dictionary = {}   # 64 px cell -> indices of the cached rects that meet it (box_at: particles probe many times a frame)
const NEAR_X := 64.0    # farther than any registered probe of a walker: |x| <= 57, y -109 .. +80 from its point
const NEAR_Y := 112.0
var _near_cells: Dictionary = {}   # 64 px cells within that reach of an object
var _cand_sig := PackedInt64Array()
var _cand_frame := -1
var _cand_count := -1
func invalidate_movers() -> void:
	_cand_frame = -1

func _ensure_cands() -> void:
	if _cand_frame == Engine.get_physics_frames() and _cand_count == movers.size():
		return
	_cand_frame = Engine.get_physics_frames()
	_cand_count = movers.size()
	_cand_rects.clear()
	var sig := PackedInt64Array()   # which object covers which cells: the two grids are rebuilt only when this changes (most objects stand still)
	for m in movers:
		var ok := is_instance_valid(m)
		var r: Rect2 = m.rect().grow(MOVER_PAD) if ok else Rect2()
		_cand_rects.append(r)
		sig.append(m.get_instance_id() if ok and r.has_area() else 0)
		sig.append((int(r.position.x) >> 6) << 48 | ((int(r.position.y) >> 6) & 0xffff) << 32 | ((int(r.end.x) >> 6) & 0xffff) << 16 | ((int(r.end.y) >> 6) & 0xffff))
		sig.append(((int(r.position.x - NEAR_X) >> 6) & 0xffff) << 48 | ((int(r.position.y - NEAR_Y) >> 6) & 0xffff) << 32 | ((int(r.end.x + NEAR_X) >> 6) & 0xffff) << 16 | ((int(r.end.y + NEAR_Y) >> 6) & 0xffff))
	if sig == _cand_sig:
		return
	_cand_sig = sig
	_cand_cells.clear()
	_near_cells.clear()
	for i in _cand_rects.size():
		var r: Rect2 = _cand_rects[i]
		if not r.has_area():
			continue
		for cy in range(int(r.position.y) >> 6, (int(r.end.y) >> 6) + 1):
			for cx in range(int(r.position.x) >> 6, (int(r.end.x) >> 6) + 1):
				var c := Vector2i(cx, cy)
				if not _cand_cells.has(c):
					_cand_cells[c] = PackedInt32Array()
				_cand_cells[c].append(i)
		for cy in range(int(r.position.y - NEAR_Y) >> 6, (int(r.end.y + NEAR_Y) >> 6) + 1):
			for cx in range(int(r.position.x - NEAR_X) >> 6, (int(r.end.x + NEAR_X) >> 6) + 1):
				_near_cells[Vector2i(cx, cy)] = true

# Indices of the objects whose cached rect can meet the box, in registration order: from the cells it covers when it is short, else all of them.
func _cands_in(box: Rect2) -> Variant:
	var x0 := int(box.position.x) >> 6
	var y0 := int(box.position.y) >> 6
	var x1 := int(box.end.x) >> 6
	var y1 := int(box.end.y) >> 6
	if x0 == x1 and y0 == y1:
		return _cand_cells.get(Vector2i(x0, y0), _NONE)
	if (x1 - x0 + 1) * (y1 - y0 + 1) > 6:
		return _cand_rects.size()
	var out := PackedInt32Array()
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			for i: int in _cand_cells.get(Vector2i(cx, cy), _NONE):
				if not out.has(i):
					out.append(i)
	out.sort()
	return out
static var _NONE := PackedInt32Array()

func mover_solid(px: int, py: int) -> bool:
	_ensure_cands()
	var on: Variant = _cand_cells.get(Vector2i(px >> 6, py >> 6))
	if on == null:
		return false
	var p := Vector2(px, py)
	for i: int in on:
		if _cand_rects[i].has_point(p):
			var m = movers[i]
			if m.active() and m.solid_kind() and (m.contains(p) if m.has_method("contains") else m.rect().has_point(p)):
				return true
	return false

## WA-AL09i (weapon-art-alucard.md "kind words"): the tile slot 0x823c4300 mask 3 of a Daybreak unit: the first active mover (list = registration order) whose rect contains the
## point with all four edges inclusive (box shape test 0x825ffa78) decides; its kind-word bit 29 (`moving_flag`) is returned. Room scoping is not modelled (as `mover_solid`).
func moving_collider_at(px: int, py: int) -> bool:
	for m in movers:
		if not m.active():
			continue
		var r: Rect2 = m.rect()
		if float(px) >= r.position.x and float(px) <= r.end.x and float(py) >= r.position.y and float(py) <= r.end.y:
			return m.moving_flag
	return false

# Row of a one-way tile that is its standing surface: 0, except the lower-half cell 0x31 (bits 0x20 + 0x10, no slope / 0x04), whose surface is row 8
# (floor_ofs: the floor probe of 0x823c2d80 lifts out of it by `d + 8`; the organ-pipe tops of 00_05, 70 cells, were stood on 8 px too high). CONFIRMED (decompile).
static func oneway_surface_row(t: int) -> int:
	if (t & 0xc4) == 0 and (t & 0x30) == 0x30:
		return 8
	return 0

# One-way floor directly at feet row py: tile rule (row = top of a jump-through tile) or the top row of a one-way mover.
func oneway_floor(px: int, py: int) -> bool:
	var t := type_at(px >> 4, py >> 4)
	if (py & 15) == oneway_surface_row(t) and is_oneway(t):
		return true
	for m in movers:
		if m.active() and not m.solid_kind():
			if m.has_method("oneway_y"):   # a tilted slab (chandelier): the top row depends on px
				if py == m.oneway_y(px):
					return true
				continue
			var r: Rect2 = m.rect()
			if py == int(floor(r.position.y)) and px >= r.position.x and px < r.end.x:
				return true
	return false

# The shot base tile test at pixel (x, y) (base update 0x824823a0 -> contact check 0x82482ac0, slots +0x15e / +0x160 = 0; Alucard's Tulkas fireball and Shotel, the DLL shots
# through SomaDllShot.shell_tile): t = the tile type; t = 0 -> contact only on a floor / right-edge probe hit (both see the room objects); t != 0 -> none on a water tile with t & 3 == 0,
# none for half-cell bits 0x30 without slope bits 0xc0, else contact.
func shot_contact(x: int, y: int) -> bool:
	return shot_type(x, y) != 0

const ROOM_OBJECT := 0x100

## The same test with the tile byte the shot's own slot vt+0x6c gets, 0 = no contact, ROOM_OBJECT = a room object in an empty cell (the slot gets byte 0 there). The whole cell counts: a jump-through floor
## (type 1) and a slope cell are contacts on all 16 rows; the classes that let types 1 and 8 pass test the byte themselves.
func shot_type(x: int, y: int) -> int:
	var tt := tile_px(x, y) & 0xff
	if tt == 0:
		return ROOM_OBJECT if floor_ofs(x, y, false, true) != 0 or edge_r(x, y, true) != 0 else 0
	if is_water(x, y) and (tt & 3) == 0:
		return 0
	if (tt & 0xc0) == 0 and (tt & 0x30) != 0:
		return 0
	return tt

# Normal of a slope cell by its byte (0x82532148), y down.
static func slope_normal(t: int) -> Vector2:
	var up := (t & 2) == 0
	var sx := -1.0 if ((t & 4) != 0) == up else 1.0
	return Vector2(sx, (-1.0 if up else 1.0) * float(1 << ((t >> 6) - 1))).normalized()

# Tile normal of the Shotel's wall bounce (0x8224f660, weapon-art-alucard.md row 15), y down (a floor gives (0, -1)); ZERO when the tile gives none.
func tile_normal(x: int, y: int) -> Vector2:
	var t := tile_px(x, y)
	if t == 0 or (t & 8) != 0:
		return Vector2.ZERO
	if (t & 0xc0) != 0:
		return slope_normal(t)
	var fl := floor_ofs(x, y)
	var ce := ceil_ofs(x, y)
	var el := edge_l(x, y)
	var er := edge_r(x, y)
	if fl == 0 or ce == 0 or el == 0 or er == 0:
		return Vector2.ZERO
	var v := ce if ce * ce <= fl * fl else fl
	var h := er if er * er < el * el else el
	if v * v < h * h:
		return Vector2(0.0, -1.0 if v < 0 else 1.0)
	return Vector2(-1.0 if h < 0 else 1.0, 0.0)
