# The shell's shot body mover 0x82484eb0, shared by the Yorick skull, the Rock boulder and the DLC walker souls (SO-G1; docs/attacks/soul/r-black-leopard.md "Shell terrain mover").
# One pass after the position step: push out of side walls (<= 16 px), push down out of a ceiling while rising, then the floor probe: no floor -> airborne;
# a floor point is lifted out of the floor (<= 16 px), a one-way ledge snaps the probe onto its top row. The probe points come from the owner's rect:
# floor at pos + floor_off, ceiling at pos + ceil_off, sides at pos.x +- side_half, pos.y + side_y. `lead` != 0 (the sign of vx): only the leading side is probed,
# plus a second probe 16 px back toward the centre when the first finds no slope bits 0xc0. `exe_floor` (DLL walkers): the floor test is the exe probe `floor_ofs`.
class_name ShellMover

const LIFT_MAX := 16
const PUSH_MAX := 16
const SECOND_PROBE := 16.0

## One tile type under p (a StageHit, or the fallback solid test as a full block).
static func type_at(hit: StageHit, solid_fn: Callable, p: Vector2) -> int:
	if hit != null:
		return hit.type_at(floori(p.x) >> 4, floori(p.y) >> 4)
	return 3 if solid_fn.is_valid() and solid_fn.call(p) else 0

static func solid(hit: StageHit, solid_fn: Callable, p: Vector2) -> bool:
	if hit != null:
		return hit.solid(floori(p.x), floori(p.y))
	return solid_fn.is_valid() and bool(solid_fn.call(p))

## Side-blocking point (0x823c2468 / 0x823c2720: bit 0x02, slopes give 0).
static func wall(hit: StageHit, solid_fn: Callable, p: Vector2) -> bool:
	var t := type_at(hit, solid_fn, p)
	if t == 0xff:   # type 0xff = a full wall for the edge probe 0x823c2720 (soma.md SO-P6-1)
		return true
	return t & 2 != 0 and t & 0xc0 == 0 and solid(hit, solid_fn, p)

## Feet point in a floor (0x823c2d80: bit 0x01; a one-way ledge only when entered from above).
static func floor_at(hit: StageHit, solid_fn: Callable, p: Vector2, prev_y: float) -> bool:
	if solid(hit, solid_fn, p):
		return true
	return StageHit.is_oneway(type_at(hit, solid_fn, p)) and floori(prev_y) <= (floori(p.y) & ~15)

## Old approximation, kept only for callers with no StageHit (a bare solid test). Returns {pos, airborne, type}.
static func run_legacy(hit: StageHit, solid_fn: Callable, pos: Vector2, vel_y: float, prev_probe_y: float, floor_off: Vector2, ceil_off: Vector2,
		side_half: float, side_y := 0.0, lead := 0, exe_floor := false) -> Dictionary:
	var sides := [] if side_half < 0.0 else ([-1.0, 1.0] if lead == 0 else [float(signi(lead))])   # side_half < 0: no side probes
	for s in sides:
		var n := 0
		var off := Vector2(s * side_half, side_y)
		while n < PUSH_MAX and wall(hit, solid_fn, pos + off):
			pos.x -= s
			n += 1
		if lead != 0 and n == 0 and type_at(hit, solid_fn, pos + off) & 0xc0 == 0:
			var off2 := Vector2(s * (side_half - SECOND_PROBE), side_y)
			while n < PUSH_MAX and wall(hit, solid_fn, pos + off2):
				pos.x -= s
				n += 1
	if vel_y < 0.0:
		var n := 0
		while n < PUSH_MAX and wall(hit, solid_fn, pos + ceil_off):
			pos.y += 1.0
			n += 1
	var feet := pos + floor_off
	if exe_floor and hit != null:   # DLL walkers: the floor probe 0x823c2d80 itself (any point inside a floor cell, one-way included); the lift leaves the probe on the first floor row
		var d := hit.floor_ofs(floori(feet.x), floori(feet.y), false, true)
		if d >= 0:
			return {"pos": pos, "airborne": true, "type": 0}
		pos.y += maxf(float(d + 1), -float(LIFT_MAX))
		return {"pos": pos, "airborne": false, "type": hit.type_at(floori(feet.x) >> 4, floori(feet.y) >> 4)}
	if not floor_at(hit, solid_fn, feet, prev_probe_y):
		return {"pos": pos, "airborne": true, "type": 0}
	var t := type_at(hit, solid_fn, feet)
	if solid(hit, solid_fn, feet):   # feet on the top solid row (BodyProbe convention), lifted at most 16 px like the exe probes
		var up := 0
		while up < LIFT_MAX and solid(hit, solid_fn, feet - Vector2(0, up + 1)):
			up += 1
		pos.y -= up
	else:                            # one-way ledge: feet on its top row
		pos.y = float(floori(feet.y) & ~15) - floor_off.y
	return {"pos": pos, "airborne": false, "type": t}


# ---- exact port of the shell body mover 0x82484eb0 (succ.md "Body mover" steps (1)..(6), soma.md SO-P6-1) ----
const SLOPE_K := {0x41: 1.0, 0x45: 1.0, 0x81: 0.5, 0x85: 0.5, 0xa1: 0.5, 0xa5: 0.5, 0xc1: 0.25, 0xc5: 0.25, 0xd1: 0.25, 0xd5: 0.25, 0xe1: 0.25, 0xe5: 0.25, 0xf1: 0.25, 0xf5: 0.25}

static func _edge(hit: StageHit, s: int, x: int, y: int) -> int:   # 0x823c2720 for s > 0, 0x823c2468 for s < 0 (type 0xff = full wall)
	return hit.edge_r(x, y, true) if s > 0 else hit.edge_l(x, y, true)

## One pass after the position step (pos already moved by vel * dt). `rect` = (r0, r1, r2, r3) = shell +0x11c..+0x128: floor / ceiling probe x offset, half height, half width, side y offset.
## `sides` false = no side probes (callers whose exe rect leaves the side term off). `grav` = {"on": bool, "t": float}: the mover's own gravity (shell +0x106 / +0x108); null = off.
## Returns {pos, airborne, type, blocked}: `type` = the tile type handed to the floor handler (vt+0x6c).
static func run(hit: StageHit, solid_fn: Callable, pos: Vector2, vel: Vector2, dt: float, rect: Vector4, sides := true, grav = null) -> Dictionary:
	if hit == null:   # no stage grid: the old approximation on a bare solid test
		var prev := pos.y - vel.y * dt + rect.y + 1.0
		return run_legacy(null, solid_fn, pos, vel.y, prev, Vector2(rect.x, rect.y + 1.0), Vector2(rect.x, -rect.y - 1.0), (rect.z + 1.0) if sides else -1.0, rect.w,
				0 if vel.x == 0.0 else (1 if vel.x > 0.0 else -1), false)
	var x := int(pos.x)
	var y := int(pos.y)
	var r0 := int(rect.x)
	var r1 := int(rect.y)
	var r2 := int(rect.z)
	var r3 := int(rect.w)
	var s := 0 if vel.x == 0.0 else (1 if vel.x > 0.0 else -1)
	var uvy := 0.0 if vel.length_squared() < 1e-12 else vel.normalized().y
	var res := {"pos": pos, "airborne": false, "type": 0, "blocked": false}
	# (2) vertical term
	var f := hit.floor_ofs(x + r0, y + r1 + 1, false, true)
	if f < -16:
		f = 0
	var c := hit.ceil_ofs(x + r0, y - r1 - 1, true)
	if c >= 16:
		c = 0
	var dy := 0.0
	if f < 0:
		dy = float(f)
		if c > 0:
			if uvy < 0.0:
				dy = float(c)
			elif uvy == 0.0:
				dy = 0.0
	elif c > 0:
		dy = float(c)
	# (3) side term
	var dx := 0.0
	var sy := y + int(dy) + r3
	if sides:
		if s == 0:
			var px := x + r2 + 1
			if hit.tile_px(px, sy) != 0:
				dx = float(hit.edge_r(px, sy, true))
				if dx <= -16.0:
					return _blocked(pos, res)
			else:
				px = x - r2 - 1
				if hit.tile_px(px, sy) != 0:
					dx = float(hit.edge_l(px, sy, true))
					if dx >= 16.0:
						return _blocked(pos, res)
		else:
			var xl := x + s * (r2 + 1)
			var t1 := hit.tile_px(xl, sy)
			if t1 & 0xc0 == 0:
				var t2 := hit.tile_px(xl - 16 * s, sy)
				var push := true
				if t2 & 0xc0 != 0:
					push = false
				elif t2 == 3:
					var ta := hit.tile_px(xl - 16 * s, sy - 16)
					var tb := hit.tile_px(xl - 32 * s, sy)
					if ta & 0xc0 != 0 or tb & 0xc0 != 0:
						push = false
				if push:
					dx = float(_edge(hit, s, xl, sy))
					if (s > 0 and dx <= -16.0) or (s < 0 and dx >= 16.0):
						return _blocked(pos, res)
	# (4) floor test 2 at (x + r0 + dx, y + r1 + 1)
	var fx := x + r0 + int(dx)
	var f2 := hit.floor_ofs(fx, y + r1 + 1, false, true)
	var t := 0
	if f2 >= 0:   # airborne branch
		res.airborne = true
		var c2 := hit.ceil_ofs(fx, y - r1 + int(dy) - 1, true)
		if c2 > 15:
			return _blocked(pos, res)
		if c2 >= 1:
			dy += float(c2)
			var f5 := hit.floor_ofs(fx, y + r1 + int(dy), false, true)
			if f5 < 0:   # squeezed between the ceiling and a floor: pos.y += (floor + c2) x 0.5, x unchanged, no step
				pos.y += (float(f5) + float(c2)) * 0.5
				res.pos = pos
				return res
		if grav != null and grav.get("on", false):
			grav["t"] = float(grav.get("t", 0.0)) + dt
			dy += 4.9 * float(grav["t"]) * float(grav["t"])
	else:   # ground branch
		if grav != null:
			grav["t"] = 0.0
		var f4 := hit.floor_ofs(fx, y + r1 + int(dy), false, true)
		if (dy > 0.0 and f4 < 0) or f4 < -15:
			return _blocked(pos, res)
		if f4 < 0:
			dy += float(f4)
		var fy := y + r1 + int(dy)
		t = hit.tile_px(fx, fy)
		if t == 0 or t == 3:   # look-ahead: 16 px ahead, 16 px above, 1..15 px below (the type for the handler and the slope term)
			var la := hit.tile_px(fx + 16 * s, fy)
			if la == 3:
				var up := hit.tile_px(fx, fy - 16)
				if up != 0 and up != 3:
					t = up
			elif la != 0:
				t = la
			else:
				for k in range(1, 16):
					var below := hit.tile_px(fx, fy + k)
					if below != 0:
						t = below
						break
		if absf(vel.x) > 1e-5 and absf(dx) < 1e-5:
			if t == 0:
				var f6 := hit.floor_ofs(fx, y + r1, false, true)
				if f6 <= -16:
					return _blocked(pos, res)
				if f6 < 0:
					dy += float(f6)
			elif SLOPE_K.has(t):
				var term: float = float(SLOPE_K[t]) * absf(vel.x) * dt
				var climbing := (vel.x > 0.0 and t & 4 != 0) or (vel.x < 0.0 and t & 4 == 0)
				dy += -term if climbing else term
		res.type = t
	# (5) step: dx 1 toward 0, a negative dy + 1, then the float position moves
	if dx < 0.0:
		dx += 1.0
	elif dx > 0.0:
		dx -= 1.0
	if dy < 0.0:
		dy += 1.0
	pos += Vector2(dx, dy)
	res.pos = pos
	return res

static func _blocked(pos: Vector2, res: Dictionary) -> Dictionary:   # (6) a probe out of range: the position truncates, no push
	res.pos = Vector2(float(int(pos.x)), float(int(pos.y)))
	res.blocked = true
	return res
