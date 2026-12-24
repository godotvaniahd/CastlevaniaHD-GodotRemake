# Shared point probes of a body against the stage collision (task 65; the only copy, do not re-implement in callers).
# `solid` is a Callable(p: Vector2) -> bool, normally StageHit.point (tile grid + solid movers; one-way floors excluded, as StageHit.solid).
# Convention: an enemy/pickup "stands" when the pixel at its feet row y (or y+1) is solid; landing puts the feet on the first solid row.
# The exe probes (floor 0x823c2d80, ceiling/wall 0x823c29c8) scan 16 px tile cells with the 8 px half-tile slope rules of StageHit.solid
# (PLAYER_AUDIT.md, FACTS.md); the scans here step 1 px so no fall speed can skip a floor row. Player box probes stay in player.gd (one user).
class_name BodyProbe

static func on_floor(solid: Callable, p: Vector2) -> bool:   # feet row or the row below is solid
	return solid.call(p) or solid.call(p + Vector2(0, 1))

# First solid row in [y0, y1] at column x (top-down scan), or -1. Swept landing for any fall step from y0 to y1.
static func land_row(solid: Callable, x: float, y0: int, y1: int) -> int:
	for y in range(y0, y1 + 1):
		if solid.call(Vector2(x, y)):
			return y
	return -1

# Vertical fall step from pos with speed vy over dt: returns the new y, stopped on the first solid row crossed (no tunnelling).
static func fall_y(solid: Callable, pos: Vector2, vy: float, dt: float) -> float:
	var ny := pos.y + vy * dt
	if vy <= 0.0:
		return ny
	var r := land_row(solid, pos.x, int(floor(pos.y)), int(floor(ny)))
	return float(r) if r >= 0 else ny

# Pixels a point inside solid ground must move up to be free (0 = already free), -1 when still solid after max_up.
static func lift_out(solid: Callable, p: Vector2, max_up: int) -> int:
	for d in max_up + 1:
		if not solid.call(p - Vector2(0, d)):
			return d
	return -1

# Spawn drop-to-floor (base 0x82243b08/b90, probe INFERRED): lift a point out of the ground (up to `lift` px), then feet y on the first
# solid row within `probe` px below; unchanged y when there is none.
static func drop_to_floor(solid: Callable, p: Vector2, probe := 512, lift := 0) -> float:
	var y := p.y
	if lift > 0:
		var up := lift_out(solid, p, lift)
		y -= float(up if up >= 0 else lift)
	var r := land_row(solid, p.x, int(y), int(y) + probe - 1)
	return float(r) if r >= 0 else y

static func wall_side(solid: Callable, p: Vector2) -> bool:   # solid 1 px right or left (shot bounce: horizontal normal)
	return solid.call(p + Vector2(1, 0)) or solid.call(p - Vector2(1, 0))

# First-frame floor drop of the base update 0x82240cb0 (listing 0x82240e1c..0x82241124; docs/enemies/ENEMY_AI.md, FACTS.md): when +0x11d != 0 and the
# probe count +0x1b0 != 0, a 100 px ray (0x823c37d0 mode 3: one-way, solid and slope cells all count) runs down from the ORIGIN. Hit: the floor
# probe 0x823c2d80 at the hit point gives the surface and the probe point (box bottom - 1) goes on it. No hit: y += 100 - P.
# `p_off` = the probe point's y relative to the origin in Godot coordinates. The +-1 px between "box bottom - 1 on the surface" and Godot's
# "box bottom on the first solid row" is INFERRED (p_off is the Godot box bottom). Returns the new origin y.
## A miss can use the native probe offset even when a hit already includes the floor correction.
static func exe_drop(hit: StageHit, origin: Vector2, p_off: float, miss_adjust: float = 0.0) -> float:
	var h := hit.ray_cast(origin, origin + Vector2(0, 100), 3, true)
	if h == Vector2.INF:
		return origin.y + 100.0 - p_off + miss_adjust
	return _floor_surface(hit, h, origin) - p_off

# Placement ray 0x8224ecc8 (Dullahan, Final Guard driver Init): a ray of `length` px straight down from `origin` (0x823c37d0 mode 3). Hit: the point
# (int hit x, floor surface at the hit, found as in exe_drop). No hit: `origin` unchanged (the base gravity then drops the body).
static func exe_place(hit: StageHit, origin: Vector2, length: float) -> Vector2:
	var p: Variant = exe_place_hit(hit, origin, length)
	return origin if p == null else p

# exe_place that reports the miss: the placed point, or null when the ray hits nothing (the exe writes nothing then).
static func exe_place_hit(hit: StageHit, origin: Vector2, length: float) -> Variant:
	var h := hit.ray_cast(origin, origin + Vector2(0, length), 3, true)
	if h == Vector2.INF:
		return null
	return Vector2(float(int(h.x)), _floor_surface(hit, h, origin))

# Floor surface y at the ray hit `h` (the floor probe 0x823c2d80): top of the hit cell, or the first solid row of a slope cell.
static func _floor_surface(hit: StageHit, h: Vector2, origin: Vector2) -> float:
	var x := int(h.x)
	if hit.box_at(x, int(h.y), 1) != null:   # the ray stopped at a room object
		return float(int(h.y) + hit.floor_ofs(x, int(h.y), false, true) + 1)
	var ty := int(h.y) >> 4
	while ty > 0 and (hit.type_at(x >> 4, ty - 1) & 3) != 0 and (hit.type_at(x >> 4, ty) & 3) != 0 and int(h.y) == int(origin.y):
		ty -= 1   # the origin starts inside the ground: surface = top of the stack of ground cells (INFERRED, 0x823c2d80 lifts out)
	var top := ty << 4
	var surf := float(top)
	if hit.type_at(x >> 4, ty) & 0xc0:   # all slope kinds, including 1:2 (0x80); native floor probe 0x823c2d80
		for ly in 16:
			if hit.solid(x, top + ly):
				surf = float(top + ly)
				break
	return surf
