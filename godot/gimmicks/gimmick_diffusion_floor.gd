# diffusionFloor (00_05, 00_08; create 0x8238c548, vtable 0x821e6090, Init 0x8238c840, Update 0x8238ccd8, Draw 0x8238d018; docs/gimmicks/diffusionFloor.md "RE").
# One object per stage at (0, 0): records of five words {kind, x1, y1, x2, y2} = zone rects. A player inside a zone whose DLL state gives a strength > 0 kicks up
# debris (cosmetic only: no collision, no damage, no sound, no save, not breakable).
# - Sprite pools (Update state 1 0x8238c970): 140 OPD sprites per used group, layer 3 depth 5000 + i x 0.01 (DrawOrder.layer_depth -> behind enemies / players):
#   group 0 maobj0 (zone kind 0, anims), group 1 laaob (kinds 2 / 3, frames), group 2 bijou0 (kind 1, frames).
# - Trigger (state 2): per player record {state, cooldown, x, y, ready}; ready + inside a zone + strength > 0 -> burst, cooldown 0.5 s, ready off, state stored.
#   Re-arm 0x8238d1e8 each update: cooldown -= dt; stored state cleared when the player's state is not 2 / 5 / 0xb / 0x11..0x15 or changed; while the
#   cooldown runs it is zeroed when the player is > 20 px from the stored x; cooldown 0 and state cleared -> ready.
# - Burst 0x8238d460 / start 0x8238e1d8 + 0x8238d8b8 / 0x8238db80 / 0x8238deb0: counts, frames, life, angle, speed, time scale per kind and strength (tables below).
# - Step: kind 0 0x8238e2d0 (no tile test, slow fall k = 2), kinds 1..3 0x8238e498 (line test 0x823c37d0 mode 3, bounce factor 0.4 / 0.6 on flat tiles, the
#   slope branch with the surface angles 135 / 112.5 / 101.25 / 67.5 / 78.75 / 45 read from the exe constants, speed x 0.4 on slopes).
# - Draw 0x8238ecd0: alpha 0x80 for the first 0.2 s, fade 255 -> 0 over the last 0.2 s.
# Player state ids: the DLL states of docs/characters/soma.md (vt+0x3c0 = current, vt+0x3c4 = requested: 2 walk start, 3 walk, 5 turn, 6 back-dash, 10 slide, 0x11..0x14
# landings, 0x15 walk out of a light landing, 1 with request 0xb = jump take-off from standing). `Player.exe_state` / `exe_req_state` track them (pass 2); a stand-in without
# them falls back to `exe_state()` below. The walk-start / walk-out lengths are Soma's OPD 2 / 98 (other characters INFERRED the same).
class_name GimmickDiffusionFloor extends Node2D

const GROUP_DIRS := ["res://assets/gimmicks/maobj0", "res://assets/gimmicks/laaob", "res://assets/gimmicks/bijou0"]
const POOL := 140
const COOLDOWN := 0.5
const REARM_DX := 20.0
const GRAVITY_TERM := 4.905
const RAD := 0.01745329238474369
const LAAOB_K2 := [0x24, 0x25, 0x26, 0x27, 0x28, 0x29, 0x2a]                    # table 0x821d6dd4 (kind 2)
const LAAOB_K3 := [0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d]   # table 0x821d6df0 (kind 3)

var hit: StageHit = null
var players: Array = []
var zones: Array = []            # {kind, rect}
var records: Array = []          # per player slot {state, cd, x, y, ready}
var pools: Array = [[], [], []]  # group -> particle dicts (created on demand)
var layers: Array = [null, null, null]
var bursts := 0
var spawned := 0
var state_fn: Callable = Callable()   # tests: (player) -> exe state id
static var _cache := {}

static func add_to(so: Node, o: Dictionary) -> GimmickDiffusionFloor:
	var g := GimmickDiffusionFloor.new()
	g.hit = so.hit
	g.players = so.players
	var p: Array = o.params
	for i in range(0, p.size() - 4, 5):   # one zone per 20 bytes: kind (0 / 1 / 2 / >= 3 -> 3), rect corners
		var kind := int(p[i])
		g.zones.append({"kind": 3 if kind >= 3 else kind, "rect": Rect2(float(p[i + 1]), float(p[i + 2]), float(p[i + 3]) - float(p[i + 1]), float(p[i + 4]) - float(p[i + 2]))})
	g.z_index = DrawOrder.layer_depth(3, 5000.0)
	so.add_child(g)
	g.build()
	return g

static func group_of(kind: int) -> int:   # table 0x821d6dc8
	return 0 if kind == 0 else (2 if kind == 1 else 1)

static func _data(group: int) -> Dictionary:
	if _cache.has(group):
		return _cache[group]
	var dir: String = GROUP_DIRS[group]
	var d := {"frames": [], "anims": [], "mat": null}
	if FileAccess.file_exists(dir + "/object.json"):
		var j: Dictionary = JsonCache.read(dir + "/object.json")
		for f in j.frames:
			d.frames.append({"tex": load(dir + "/" + f.png), "ox": int(f.ox), "oy": int(f.oy)})
		d.anims = j.anims
		d.mat = OpdLoader.make_material(dir)
	_cache[group] = d
	return d

class Layer extends Node2D:
	var g: GimmickDiffusionFloor
	var group := 0
	var data: Dictionary
	func _draw() -> void:
		var pool: Array = g.pools[group]
		for p in pool:
			if not p.active:
				continue
			var a := 1.0
			if p.age <= 0.2:
				a = 128.0 / 255.0    # 0x82103d38 = 0.2: iVar3 = (int(age x 640) & 0x80) - 0x80 -> colour alpha 0x80
			if p.life - p.age <= 0.2:
				a = clampf(maxf(p.life - p.age, 0.0) * 1275.0, 0.0, 255.0) / 255.0   # (life - age) x 1275, low byte
			var fi := int(p.frame)
			if p.anim:
				fi = g.anim_frame(data, int(p.frame), p.clock)
			if fi < 0 or fi >= data.frames.size():
				continue
			var fr: Dictionary = data.frames[fi]
			draw_set_transform(Vector2(p.ix, p.iy), deg_to_rad(p.rot), Vector2.ONE)
			draw_texture(fr.tex, Vector2(fr.ox, fr.oy), Color(1, 1, 1, a))

func build() -> void:
	records.clear()
	for i in 6:
		records.append({"state": 0, "cd": 0.0, "x": 0.0, "y": 0.0, "ready": true})
	var used := {}
	for z in zones:
		used[group_of(z.kind)] = true
	for grp in used.keys():
		var d := _data(grp)
		for i in POOL:
			pools[grp].append({"active": false, "anim": grp == 0, "frame": 0, "clock": 0.0, "x0": 0.0, "y0": 0.0, "x": 0.0, "y": 0.0, "ix": 0, "iy": 0, "age": 0.0, "life": 0.0, "t": 0.0, "k": 1.0, "v": 0.0, "a": 0.0, "rot": 0.0, "spin": 0.0, "bounce": 0.0, "kind": 0})
		var l := Layer.new()
		l.g = self
		l.group = grp
		l.data = d
		if d.mat != null:
			l.material = d.mat
		add_child(l)
		layers[grp] = l

func anim_frame(data: Dictionary, anim: int, clock: float) -> int:
	if anim < 0 or anim >= data.anims.size():
		return -1
	var steps: Array = data.anims[anim].steps
	var total := 0.0
	for s in steps:
		total += float(s.dur) / 60.0
	total -= 1.0 / 60.0   # 0x823d3330
	if total <= 0.0:
		return -1
	var c := fposmod(clock, total)
	for s in steps:
		c -= float(s.dur) / 60.0
		if c < 0.0:
			return int(s.frame)
	return int(steps[steps.size() - 1].frame)

# ---- player state (see the header: INFERRED derivation from the Player fields)
func exe_state(p: Node) -> int:
	if state_fn.is_valid():
		return state_fn.call(p)
	if p.get("exe_state") != null:
		return 0 if p.get("dead") else int(p.exe_state)
	if p.get("dead") or not p.get("on_ground"):
		return 0
	var land: int = p.get("land") if p.get("land") != null else 0
	if land != 0:
		return land
	if p.get("slide_t") != null and p.slide_t >= 0.0:
		return 10
	if p.get("dash_t") != null and p.dash_t >= 0.0:
		return 6
	if p.get("turn_t") != null and p.turn_t > 0.0:
		return 5
	if p.get("moving"):
		return 3
	return 1

static func strength_of(s: int, req := 0) -> int:   # the Update state 2 table: s 1 with the requested state 0xb (jump take-off from standing, vt+0x3c4) = 3
	if s == 1 and req == 0xb:
		return 3
	if s == 2 or s == 0x15:
		return 1
	if s == 3 or s == 5:
		return 2
	if s == 6 or s == 10 or s == 0x11:
		return 3
	if s == 0x12:
		return 4
	if s == 0x13 or s == 0x14:
		return 5
	return 0

func zone_at(pos: Vector2) -> int:
	for z in zones:
		var r: Rect2 = z.rect
		if pos.x >= r.position.x and pos.x <= r.end.x and pos.y >= r.position.y and pos.y <= r.end.y:
			return int(z.kind)
	return -1

func _rearm(rec: Dictionary, cur: int, pos: Vector2, dt: float) -> void:   # 0x8238d1e8
	rec.cd = maxf(rec.cd - dt, 0.0)
	if rec.state != 0 and (not (cur == 2 or cur == 5 or cur == 0xb or (cur >= 0x11 and cur <= 0x15)) or cur != rec.state):
		rec.state = 0
	if rec.cd > 0.0 and absf(pos.x - rec.x) > REARM_DX:
		rec.cd = 0.0
	if rec.cd == 0.0 and rec.state == 0:
		rec.ready = true

# ---- burst 0x8238d460
func _ri(lo: int, hi: int) -> int:   # integer in [lo, hi]
	return lo + randi() % (hi - lo + 1)

func _count(kind: int, s: int) -> int:
	match kind:
		0:
			return _ri(0, 1) if s == 1 else (_ri(1, 2) if s == 2 else (_ri(2, 4) if s <= 4 else _ri(13, 20)))
		1:
			return _ri(1, 2) if s <= 2 else (_ri(2, 4) if s <= 4 else _ri(20, 24))
		2:
			return _ri(1, 2) if s <= 2 else (_ri(1, 3) if s == 3 else (_ri(2, 4) if s == 4 else _ri(18, 22)))
	return _ri(1, 2) if s <= 2 else (_ri(1, 3) if s == 3 else (_ri(2, 4) if s == 4 else _ri(20, 24)))

func burst(pos: Vector2, kind: int, s: int) -> int:
	var grp := group_of(kind)
	if pools[grp].is_empty():
		return 0
	var x := pos.x
	var y := pos.y
	if hit != null:   # raise loop 0x8238d460: the first free row (type & 3 == 0) among n 0..15 above the point; none free: y stays (floats, whole rows only in the step)
		for n in 16:
			if (hit.type_at(int(x) >> 4, (int(y) - n) >> 4) & 3) == 0:
				y -= n
				break
	var cnt := _count(kind, s)
	var fr := 0
	match kind:
		0: fr = randi() & 3
		1: fr = randi() & 7
		2: fr = randi() % 7
		_: fr = randi() % 11
	var made := 0
	bursts += 1
	for i in cnt:
		var p = null
		for q in pools[grp]:
			if not q.active:
				p = q
				break
		if p == null:
			break   # no free sprite: the burst stops
		match kind:
			0:
				p.frame = fr
				fr = (fr + 1) & 3
			1:
				p.frame = fr
				fr = (fr + 1) & 7
			2:
				p.frame = LAAOB_K2[fr]
				fr = (fr + 1) % 7
			_:
				p.frame = LAAOB_K3[fr]
				fr = (fr + 1) % 11
		_start(p, kind, s, x, y - float(randi() % 5))
		made += 1
		spawned += 1
	return made

func _start(p: Dictionary, kind: int, s: int, x: float, y: float) -> void:   # 0x8238e1d8 + per-kind setup
	p.active = true
	p.kind = kind
	p.age = 0.0
	p.t = 0.0
	p.x0 = x
	p.y0 = y
	p.x = x
	p.y = y
	p.ix = int(x)
	p.iy = int(y)
	p.clock = float(randi() % 1000) * 0.001
	p.rot = 0.0
	p.spin = 0.0
	var a: float
	var v: float
	var k: float
	if kind == 0:   # 0x8238d8b8
		p.life = float(randi() & 7) * 0.1 + 0.8
		a = float(randi() % 141 + 20)
		if s <= 3:
			v = float(_ri(26, 30))
		elif s == 4:
			v = float(_ri(36, 39))
		else:
			a = float(randi() % 121 + 30)
			v = float(_ri(36, 54))
		k = float(_ri(4, 12)) if (v > 36.0 and a >= 45.0 and a <= 135.0) else float(_ri(4, 8))
		p.bounce = 0.0
	else:   # 0x8238db80 (kinds 1 / 2) / 0x8238deb0 (kind 3)
		p.life = 0.7 + 0.1 * float(randi() % 7)
		p.rot = float(randi() % 360)
		p.spin = 0.1 - float(randi() % 21) * 0.01
		a = float(randi() % 161 + 10)
		if kind == 3:
			p.bounce = 0.6
			v = (21.0 + 0.1 * float(randi() % 6)) if s <= 3 else ((24.0 + 0.1 * float(randi() % 11)) if s == 4 else (31.0 + 0.1 * float(randi() % 201)))
			k = float(_ri(5, 9)) if (v > 31.0 and a >= 45.0 and a <= 135.0) else float(_ri(5, 7))
		else:
			p.bounce = 0.4
			v = (19.0 + 0.1 * float(randi() % 6)) if s <= 3 else ((22.0 + 0.1 * float(randi() % 11)) if s == 4 else (29.0 + 0.1 * float(randi() % 101)))
			k = float(_ri(6, 8)) if (v > 29.0 and a >= 45.0 and a <= 135.0) else float(_ri(4, 6))
	p.a = a
	p.v = v
	p.k = k

# ---- particle steps
func _step_flat(p: Dictionary, dt: float) -> void:   # kind 0, 0x8238e2d0
	p.age += dt
	if p.age >= p.life:
		p.active = false
		return
	p.clock += dt
	var t2: float = p.k * dt + p.t
	var ny := int(p.y0 - (p.v * sin(p.a * RAD) * t2 - t2 * t2 * GRAVITY_TERM))
	if ny > p.iy:   # starting to fall: k = 2 (recomputed with the old t squared, as the exe does)
		p.k = 2.0
		t2 = dt * 2.0 + p.t
		ny = int(p.y0 - (p.v * sin(p.a * RAD) * t2 - p.t * p.t * GRAVITY_TERM))
	p.iy = ny
	p.t = t2
	p.ix = int(cos(p.a * RAD) * p.v * t2 * 0.4 + p.x0)

func _step_bounce(p: Dictionary, dt: float) -> void:   # kinds 1..3, 0x8238e498
	p.age += dt
	if p.age >= p.life:
		p.active = false
		return
	var t2: float = p.k * dt + p.t
	var ny: float = p.y0 - (p.v * sin(p.a * RAD) * t2 - t2 * t2 * GRAVITY_TERM)
	var nx: float = cos(p.a * RAD) * p.v * t2 * 0.7 + p.x0
	var cross := Vector2.INF
	if (int(nx) != p.ix or int(ny) != p.iy) and hit != null:
		cross = hit.ray_cast(Vector2(p.ix, p.iy), Vector2(int(nx), int(ny)), 3, true)
	if cross == Vector2.INF:
		p.t = t2
		p.iy = int(ny)
		p.ix = int(nx)
	else:
		_bounce(p, dt, nx, ny, cross)
	var spin: float = p.rot + p.spin
	if spin < 360.0:
		if spin < 0.0:
			spin += 360.0
	else:
		spin -= 360.0
	p.rot = spin

func _tile_at(x: float, y: float) -> int:
	return hit.type_at(int(x) >> 4, int(y) >> 4) if hit != null else 0

func _bounce(p: Dictionary, dt: float, nx: float, ny: float, cross: Vector2) -> void:
	var tile := _tile_at(cross.x, cross.y)
	var kdt: float = p.k * dt
	var a_in := rad_to_deg(atan2(-(ny - p.iy), nx - p.ix))   # FUN_825c0408(-(dy), dx) x 57.2958
	if a_in < 0.0:
		a_in += 360.0
	var v: float = p.v
	var spin_stop := false
	if (tile & 0xc0) == 0:   # flat tile: the factor 0.4 / 0.6 in p[8]
		v = p.bounce * v
		p.v = v
		p.t = 0.0
		var a_a := 360.0 - a_in    # mirror about the horizontal (floor / ceiling)
		var ax := cos(a_a * RAD) * (kdt * 2.0) * v * 0.7 + cross.x
		var ay := cross.y - (sin(a_a * RAD) * (kdt * 2.0) * v - kdt * kdt * GRAVITY_TERM)
		var a_free := (_tile_at(ax, ay) & 3) == 0
		var a_b := (180.0 if a_in <= 180.0 else 540.0) - a_in   # mirror about the vertical (wall)
		var bx := cos(a_b * RAD) * (kdt * 2.0) * v * 0.7 + cross.x
		var by := cross.y - (sin(a_b * RAD) * (kdt * 2.0) * v - kdt * kdt * GRAVITY_TERM)
		var b_blocked := (_tile_at(bx, by) & 3) != 0
		var ang: float
		if b_blocked and a_free:
			ang = a_a
			p.ix = int(ax)
			p.iy = int(ay)
		elif b_blocked:   # both blocked: straight back
			ang = a_in + 180.0
			if ang >= 360.0:
				ang = a_in - 180.0
		else:
			if a_free and (randi() & 1) == 0:
				ang = a_a
				p.ix = int(ax)
				p.iy = int(ay)
			else:
				ang = a_b
				p.ix = int(bx)
				p.iy = int(by)
		p.a = ang
		p.x0 = p.ix
		p.y0 = p.iy
		spin_stop = v < 5.0
	else:   # slope tile (0xc0 bits): reflect about the surface when the point is under it; else the normal advance
		var lx := float(int(cross.x) & 15)
		var ly := float(15 - (int(cross.y) & 15))
		var surf := _slope_surface(tile, lx, ly)
		if surf < 0.0:
			var t2: float = p.k * dt + p.t   # no hit on the slope: the plain advance
			p.t = t2
			p.iy = int(ny)
			p.ix = int(nx)
			return
		v = p.v * 0.4
		p.v = v
		p.t = 0.0
		var rev := a_in + 180.0
		if rev >= 360.0:
			rev = a_in - 180.0
		var out := (surf - rev) * 2.0 + rev
		if out + 360.0 < 360.0:
			out += 360.0
		var step := kdt * 2.0
		p.a = out
		p.ix = int(cos(out * RAD) * step * v * 0.7 + cross.x)
		p.iy = int(cross.y - (sin(out * RAD) * step * v - step * step * GRAVITY_TERM))
		p.x0 = p.ix
		p.y0 = p.iy
		spin_stop = v < 5.0
	# spin follows the new direction: <= 0 when heading right (a < 90 or >= 270), >= 0 otherwise
	var sp: float = p.spin
	if p.a < 90.0 or p.a >= 270.0:
		if sp > 0.0:
			p.spin = -sp
	elif sp < 0.0:
		p.spin = -sp
	if spin_stop:
		p.spin = 0.0

# The slope branch's surface angle (deg), or -1 when the point is not under the surface. lx = x & 15, ly = 15 - (y & 15).
static func _slope_surface(tile: int, lx: float, ly: float) -> float:
	if (tile & 0x45) == 0x45:
		return 135.0 if ly <= lx else -1.0
	if (tile & 0xa5) == 0xa5:
		return 112.5 if ly <= lx * 0.5 else -1.0
	if (tile & 0x85) == 0x85:
		return 112.5 if ly <= lx * 0.5 + 8.0 else -1.0
	if (tile & 0xf5) == 0xf5:
		return 101.25 if ly <= lx * 0.25 else -1.0
	var add := -1.0
	if (tile & 0xe5) == 0xe5:
		add = 4.0
	elif (tile & 0xd5) == 0xd5:
		add = 8.0
	elif (tile & 0xc5) == 0xc5:
		add = 12.0
	if add >= 0.0:
		return 101.25 if ly <= lx * 0.25 + add else -1.0
	if (tile & 0x41) != 0x41:
		if (tile & 0xa1) == 0xa1:
			return 67.5 if ly <= -(lx * 0.5 - 8.0) else -1.0
		if (tile & 0x81) == 0x81:
			return 67.5 if ly <= -(lx * 0.5 - 16.0) else -1.0
		var sub := -1.0
		if (tile & 0xf1) == 0xf1:
			sub = 4.0
		elif (tile & 0xe1) == 0xe1:
			sub = 8.0
		elif (tile & 0xd1) == 0xd1:
			sub = 12.0
		elif (tile & 0xc1) == 0xc1:
			sub = 16.0
		if sub >= 0.0 and ly <= -(lx * 0.25 - sub):
			return 78.75
		return -1.0
	return 45.0 if ly <= 16.0 - lx else -1.0

func live_count() -> int:
	var n := 0
	for grp in pools:
		for p in grp:
			if p.active:
				n += 1
	return n

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	for i in mini(players.size(), records.size()):
		var pl = players[i]
		if not is_instance_valid(pl) or pl.get("dead"):
			continue
		var rec: Dictionary = records[i]
		var pos: Vector2 = pl.position
		var cur := exe_state(pl)
		_rearm(rec, cur, pos, dt)
		if not rec.ready:
			continue
		var kind := zone_at(pos)
		if kind < 0:
			continue
		var req: int = int(pl.exe_req_state) if pl.get("exe_req_state") != null else 0
		var s := strength_of(cur, req)
		if s == 0:
			continue
		burst(pos, kind, s)
		rec.cd = COOLDOWN
		rec.ready = false
		rec.state = cur
		rec.x = pos.x
		rec.y = pos.y
	for grp in 3:
		for p in pools[grp]:
			if p.active:
				if p.kind == 0:
					_step_flat(p, dt)
				else:
					_step_bounce(p, dt)
		if layers[grp] != null:
			layers[grp].queue_redraw()
