# Base enemy terrain step of the exe, ported 1:1 from the listing / decompile (2026-11-05, docs/enemies/gergoth.md "Base collision"):
#   move()    = vt+0x74 0x82241f10: pos += v dt, the step length capped at 8 px per 1/60 s (0x821c0328 x the frame-rate ratio) = 480 px/s.
#   resolve() = 0x82243ea8 (called from 0x822417e0 after Think when +0x125 is set): pushes the object point out of the tiles through three
#               probe lists and applies the airborne gravity; it never moves by the velocity itself.
# Probe lists (offsets relative to the object point +0x58 / +0x5c, registered by 0x82243ac0 / 0x82243a78 / 0x82243b90, each sets +0x125):
#   feet  +0x190 / +0x194, at most 3 (0x82243ac0 returns when the count > 2)
#   walls +0x140 / +0x144, at most 10 (0x82243a78 returns when the count > 9)
#   heads +0x130 / +0x134, one (0x82243b90 writes count 1)
# The record storage is kept when a count is cleared (the exe reads feet[0].y = +0x194 even with the count 0), so stale values are kept here too.
# Tile helpers are StageHit's ports: tile_px = 0x823c31d8, floor_ofs = 0x823c2d80, ceil_ofs = 0x823c29c8, edge_r = 0x823c2720, edge_l = 0x823c2468.
class_name EnemyTerrain
extends RefCounted

const EPS := 1e-5            # 0x8210378c
const STEP_CAP := 8.0        # 0x821c0328: px per 1/60 s
const GRAV_LIN := 600.0      # 0x821c6d4c
const GRAV_SQ := 0.8         # 0x821c497c (x 0.5 at 0x82103838)
const HEAD_UP := 1.0          # 0x821f8ab0: the ground branch tests 1 px above the head probe (the decompile text named the neighbour 0x821f8aa8 = 14)
const AHEAD := 16.0          # 0x821f89f0: slope look-ahead along the move (not 0x821f89e8 = 48)

var pos := Vector2.ZERO      # +0x58 / +0x5c (the exe object point)
var prev := Vector2.ZERO     # +0x70 / +0x74 (the point at the end of the last update)
var vel := Vector2.ZERO      # +0x80 / +0x84
var feet: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var walls: Array = []        # 10 slots
var heads: Array = [Vector2.ZERO]
var n_feet := 0              # +0x1b0
var n_walls := 0             # +0x1ac
var n_heads := 0             # +0x1a8
var registered := false      # +0x125
var movable := true          # +0x117
var gravity_on := true       # +0x11d (base ctor 0x8223fbb0 sets 1)
var uncapped := false        # the uncapped mover 0x82316cc8 (frank, asyu, puppet): pos += v dt, no cap, no +0x117 gate
var g := 1.0                 # +0xe8 (Gergoth load 0x8228ed28: 1.0)
var skip_oneway := false     # +0x12c
var air_t := 0.0             # +0x120
var in_air := false          # +0x126
var wall_hit := false        # +0x115
var edge := false            # +0x114 (ground found by a foot probe other than the first)
var slope := false           # +0x124
var foot_i := -1             # +0x128
var reverted := false        # Godot only: the last resolve put the point back on prev

func _init() -> void:
	walls.resize(10)
	walls.fill(Vector2.ZERO)

func clear() -> void:   # the states' "+0x125 = 0, +0x1a8 = +0x1ac = +0x1b0 = 0"
	registered = false
	n_heads = 0
	n_walls = 0
	n_feet = 0

func add_foot(p: Vector2) -> void:   # 0x82243ac0
	if n_feet > 2:
		return
	feet[n_feet] = p
	registered = true
	n_feet += 1

# Inline head add of buer / disk00 / evil / snip0 / axe_am: guard +0x1a8 < 2 (two records at most; the second is kept in the list, resolve reads head 0).
func add_head(p: Vector2) -> void:
	if n_heads > 1:
		return
	if heads.size() <= n_heads:
		heads.resize(n_heads + 1)
	heads[n_heads] = p
	registered = true
	n_heads += 1

# 0x82243b08 / the adjusted 0x82243b90 calls: a frame box {x, y, w, h} of the part (box 0 of frame n) with the top / bottom moved by dy_top / dy_bottom
# (minotaur +3 down, yorick +3, creature -44, une / plant -1 / -28 ...) goes to register_rect as (x, y + dy_top, x + w, y + h + dy_bottom).
func register_frame_box(box: Dictionary, dy_top := 0, dy_bottom := 0) -> void:
	var x := int(box.x)
	var y := int(box.y)
	register_rect(x, y + dy_top, x + int(box.w), y + int(box.h) + dy_bottom)

func add_wall(p: Vector2) -> void:   # 0x82243a78
	if n_walls > 9:
		return
	walls[n_walls] = p
	registered = true
	n_walls += 1

# 0x82243b90 (listing, 2026-11-06): the three lists from a body rect of four ints (a, b, c, d) = (left, top, right, bottom) relative to the object point.
# The DLC DLL enemies hand it over as +0x29c..+0x2a8 = (int rect0, int rect1 + 1, int rect2, int rect3 + 1) of the part's first frame box (host flag
# +0x2b0 -> vt+0x124 -> 0x82243b90), so their gravity and tile push-out run through resolve() like every base enemy.
#   head  = (floor((a + c) / 2), b + 1)                        count 1
#   feet  = (cx, d - 1), (max(floor(a - (a + c) / 2), -25), d - 1), (min(floor(c - (a + c) / 2), 25), d - 1)     (0x821be624 = -25, 0x821bd494 = 25)
#   walls = n = int((|b - d| - 4) / 16) (0x821c070c = 4, 0x821d6564 = 1/16): n = 0: one wall (|left foot x|, floor((b + d) / 2));
#           else (|left foot x|, d - 4) and n more at (min(|left foot x|, 25), d - 16 i - 4), i = 1..n (n capped at 10 in the exe, whose 11th record would
#           overwrite feet[0]; capped at 9 here)
func register_rect(a: int, b: int, c: int, d: int) -> void:
	var mid := float(a + c) * 0.5
	var cx := floorf(mid)
	heads[0] = Vector2(cx, float(b + 1))
	n_heads = 1
	var fy := float(d - 1)
	var lx := maxf(floorf(float(a) - mid), -25.0)
	var rx := minf(floorf(float(c) - mid), 25.0)
	feet[0] = Vector2(cx, fy)
	feet[1] = Vector2(lx, fy)
	feet[2] = Vector2(rx, fy)
	n_feet = 3
	var n := int((absf(float(b - d)) - 4.0) * 0.0625)
	if n <= 0:
		walls[0] = Vector2(absf(lx), floorf(float(b + d) * 0.5))
		n_walls = 1
	else:
		n = mini(n, 9)
		walls[0] = Vector2(absf(lx), float(d) - 4.0)
		for i in range(1, n + 1):
			walls[i] = Vector2(minf(absf(lx), 25.0), float(d) - 16.0 * float(i) - 4.0)
		n_walls = n + 1
	registered = true

# vt+0x74 (0x82241f10): if |v| dt <= cap the step is v dt, else unit(v) x cap; cap = dt x 60 x 8.
func move(dt: float) -> void:
	if uncapped:
		pos += vel * dt
		return
	if not movable:
		return
	var cap := dt * 60.0 * STEP_CAP
	var l := vel.length()
	if l * dt <= cap:
		pos += vel * dt
	elif l > 0.0:
		pos += vel / l * cap

# Slope kinds per tile type, one table for all walkers (these are asked up to ten times per walker and frame): 1 = floor slope (t == 0x45 or 0x82245998),
# 2 = ceiling slope (t == 0x47 or 0x82245a80).
const FLOOR_SLOPES := [0x45, 0x41, 0x85, 0xa5, 0x81, 0xa1, 0xf5, 0xe5, 0xd5, 0xc5, 0xf1, 0xe1, 0xd1, 0xc1, 0x49, 0x4d, 0x89, 0xa9, 0xad, 0x8d,
	0xc9, 0xd9, 0xe9, 0xf9, 0xcd, 0xdd, 0xed, 0xfd]
const CEIL_SLOPES := [0x47, 0x43, 0x87, 0xa7, 0x83, 0xa3, 0xf7, 0xe7, 0xd7, 0xc7, 0xf3, 0xe3, 0xd3, 0xc3]
static var _slopes := _make_slopes()

static func _make_slopes() -> PackedByteArray:
	var k := PackedByteArray()
	k.resize(256)
	for t: int in FLOOR_SLOPES:
		k[t] = 1
	for t: int in CEIL_SLOPES:
		k[t] = 2
	return k

static func _sf(t: int) -> bool:
	return _slopes[t & 0xff] == 1

static func _sc(t: int) -> bool:
	return _slopes[t & 0xff] == 2

const UPHILL_LEFT := [0x41, 0x81, 0xa1, 0xf1, 0xe1, 0xd1, 0xc1]
const UPHILL_RIGHT := [0x45, 0x85, 0xa5, 0xf5, 0xe5, 0xd5, 0xc5]
const HALF_SLOPES := [0x81, 0xa1, 0xa5, 0x85]
const QUARTER_SLOPES := [0xc1, 0xd1, 0xe1, 0xf1, 0xc5, 0xd5, 0xe5, 0xf5]

func _uphill(t: int) -> bool:   # 0x82245890: moving into the rising side of the slope
	if absf(vel.x) < EPS:
		return false
	t &= 0xff
	if vel.normalized().x <= 0.0:
		return UPHILL_LEFT.has(t)
	return UPHILL_RIGHT.has(t)

func _rev() -> void:
	pos = prev
	reverted = true

# 0x82243ea8 (dt in f1). Returns nothing; pos / vel / flags change.
func resolve(hit: StageHit, dt: float) -> void:
	var bx := hit.boxes_near(pos)   # room objects (Bone Pillar, shutter, moving floor ...) stop and carry like tiles
	reverted = false
	slope = false
	wall_hit = false
	edge = false
	foot_i = -1
	var stuck_a := false
	var stuck_b := false
	var dx := 0.0
	var dirv := vel.normalized()
	var ux := dirv.x
	var s := 1.0 if ux > 0.0 else (-1.0 if ux < 0.0 else 0.0)
	var uy := dirv.y
	var fy0 := 0
	var ch := 0
	if n_feet != 0:
		fy0 = hit.floor_ofs(int(pos.x + feet[0].x), int(pos.y + feet[0].y) + 1, skip_oneway, bx)
		if fy0 < -16:
			fy0 = 0
	if n_heads != 0:
		ch = hit.ceil_ofs(int(pos.x + heads[0].x), int(pos.y + heads[0].y) - 1, bx)
		if ch > 16:
			ch = 0
	if fy0 < 0:
		if ch > 0 and uy <= 0.0:
			fy0 = ch if uy < 0.0 else 0
	else:
		fy0 = ch if ch > 0 else 0
	var dy := float(fy0)
	# side probes
	if s == 0.0:
		var found := false
		for i in n_walls:
			var w: Vector2 = walls[i]
			var tx := int(pos.x + (w.x + 1.0))
			var ty := int(pos.y + w.y) + fy0
			if hit.tile_px(tx, ty) != 0:
				var e := hit.edge_r(tx, ty, bx)
				if e > -16:
					found = true
					dx = float(e)
					break
				stuck_a = true
		if not found:
			for i in n_walls:
				var w: Vector2 = walls[i]
				var tx := int(pos.x - (w.x + 1.0))
				var ty := int(pos.y + w.y) + fy0
				if hit.tile_px(tx, ty) != 0:
					var e := hit.edge_l(tx, ty, bx)
					if e < 16:
						dx = float(e) + dx
						break
					stuck_a = true
	else:
		for i in n_walls:
			var w: Vector2 = walls[i]
			var tx := int(pos.x + (w.x + 1.0) * s)
			var ty := int(pos.y + w.y) + fy0
			var prev_dx := dx
			var t := hit.tile_px(tx, ty)
			if _slopes[t & 0xff] != 0:
				continue
			var t2 := hit.tile_px(int(tx - s * 16.0), ty)
			dx = 0.0
			if _slopes[t2 & 0xff] != 0:
				continue
			if (t2 & 0xff) == 3:
				var t3 := hit.tile_px(int(tx - s * 16.0), ty - 16)
				var t4 := hit.tile_px(int(tx - s * 32.0), ty)
				if _sf(t4) or _sc(t4) or _sf(t3) or _sc(t3):
					continue
			var e := hit.edge_l(tx, ty, bx) if s <= 0.0 else hit.edge_r(tx, ty, bx)
			dx = float(e) + prev_dx
			if dx != 0.0:
				break
	if not stuck_a and dx != 0.0:
		wall_hit = true
	# foot probes
	var airborne := true
	for i in n_feet:
		var f: Vector2 = feet[i]
		var r := hit.floor_ofs(int(float(int(pos.x + f.x)) + dx), int(pos.y + f.y) + 1, skip_oneway, bx)
		if r < 0:
			if i == 0:
				dy += 1.0
			airborne = false
			if i != 0:
				edge = true
			foot_i = i
			break
	if airborne:
		in_air = true
		for i in n_heads:
			var h: Vector2 = heads[i]
			var hx := int(float(int(pos.x + h.x)) + dx)
			var c := hit.ceil_ofs(hx, int(float(int(pos.y + h.y)) + dy - 1.0), bx)
			if c > 0:
				if c < 16:
					dy += float(c)
					var fy := int(float(int(pos.y + feet[0].y)) + dy)
					var r := hit.floor_ofs(hx, fy, false, bx)
					if r >= 0:
						break
					var t := hit.tile_px(hx, fy)
					if t != 3 and not _sf(t):
						break
					pos = prev + Vector2(0.0, (r + c) * 0.5)   # squeezed between floor and ceiling
					return
				stuck_b = true
		if gravity_on:
			air_t += dt
			vel.y += g * GRAV_SQ * air_t * air_t * 0.5 + g * dt * GRAV_LIN
		_final(dx, dy, stuck_a, stuck_b)
		return
	# on the ground
	air_t = 0.0
	if in_air:
		vel.y = 0.0
		air_t = 0.0
	in_air = false
	for i in n_heads:
		var h: Vector2 = heads[i]
		var hx := int(float(int(pos.x + h.x)) + dx)
		var hy := int(pos.y + h.y - HEAD_UP)
		var c := hit.ceil_ofs(hx, int(float(hy) + dy), bx)
		if c > 0:
			if c < 16:
				dy += float(c)
				var fy := int(float(int(pos.y + feet[0].y)) + dy)
				var r2 := hit.floor_ofs(hx, fy, false, bx)
				if r2 < 0:
					var t := hit.tile_px(hx, fy)
					if t == 3 or _sf(t):
						_rev()
						return
				break
			stuck_b = true
	var ff: Vector2 = feet[foot_i]
	var fyf := float(int(pos.y + ff.y)) + dy
	var fx := int(float(int(pos.x + ff.x)) + dx)
	var fyi := int(fyf)
	var r_last := hit.floor_ofs(fx, fyi, false, bx)
	var t := hit.tile_px(fx, fyi)
	if r_last < 0:
		if r_last < -15:
			stuck_b = true
		else:
			dy += float(r_last)
	if absf(vel.x) > EPS and absf(dx) < EPS and vel.y >= 0.0:
		if (t & 0xc0) == 0:
			var ta := hit.tile_px(int(ux * AHEAD) + fx, int(float(fyi) + dy))
			if (ta & 0xff) == 3:
				var tb := hit.tile_px(fx, fyi - 16)
				if (tb & 0xff) != 3 and (tb & 0xff) != 0:
					t = tb
			elif (ta & 0xff) != 0:
				t = ta
			else:
				for k in range(1, 16):
					var tk := hit.tile_px(fx, k + fyi)
					if (tk & 0xff) != 0:
						t = tk
						break
		var tt := t & 0xff
		if (t & 0xc0) == 0:
			for i in range(foot_i, n_feet):
				var f: Vector2 = feet[i]
				fx = int(float(int(pos.x + f.x)) + dx)
				var fyy := int(float(int(pos.y + f.y)) + dy)
				r_last = hit.floor_ofs(fx, fyy, false, bx)
				var ti := hit.tile_px(fx, fyy)
				if (ti & 0xc0) == 0 and r_last < 0:
					if r_last < -15:
						stuck_b = true
					else:
						dy += float(r_last)
					break
		else:
			var k := 0.0
			if tt == 0x41 or tt == 0x45:
				k = 1.0
			elif HALF_SLOPES.has(tt):
				k = 0.5    # 0x821f88c0
			elif QUARTER_SLOPES.has(tt):
				k = 0.25   # 0x821f8bb0
			if k > 0.0:
				if not _uphill(t):
					dy += k * absf(vel.x) * dt   # follow the slope down
				slope = true
	if n_heads != 0:
		var hy2 := int(float(int(pos.y + heads[0].y)) + dy)
		var c2 := hit.ceil_ofs(fx, hy2, bx)
		if c2 > 0:
			var t2 := hit.tile_px(fx, hy2)
			var go_on := t2 == 3 or t2 == 0x47 or _sc(t2)
			if go_on:
				var tt2 := t & 0xff
				if tt2 == 1 or tt2 == 0x21 or tt2 == 0x31:
					pos += Vector2(dx, dy - r_last)
					return
				if tt2 == 3 or tt2 == 0x45 or _sf(tt2):
					_rev()
					return
	_final(dx, dy, stuck_a, stuck_b)

func _final(dx: float, dy: float, stuck_a: bool, stuck_b: bool) -> void:
	if dx > 0.0:
		dx -= 1.0
	elif dx < 0.0:
		dx += 1.0
	if dy < 0.0:
		dy += 1.0
	if stuck_a or stuck_b:
		_rev()
	else:
		pos += Vector2(dx, dy)
