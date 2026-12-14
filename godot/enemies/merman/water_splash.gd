# Water splash effect 0x8223dd90 (124 B, vtable 0x821e12d0; docs/enemies/fm68.md, Actions "Splash"; read 2026-11-07 / 2026-11-15).
# Made by the Merman's splash call 0x822e1c88 and player water crossings with x = the owner's position and a type = the water volume index
# (0x822e1ec0: 0 / 1 = a volume of the water manager 0x8291d8fc, 2 = none). Type 2 also stores a surface y (0x8223eae0: the tile top of the
# water tile at the point or the one below it, else the point's y).
# - 2 column pieces (class 0x821e130c, maker 0x8223e348, init 0x8223e5a0, update 0x8223ecb8, draw 0x8223ef18): p_com00 FRAME 0x9f / 0xa1 / 0xa3
#   for type 0 / 1 / 2 and the frame after it, alternating (the first piece gets +1 when one frand(0, 1) > 0.5), at x - 8 s + 16 s i
#   (s = 1 / 0.5 / 0.25); scale (1, 1 or 1.2 for 0xa1 / 0xa2) grows and settles in three phases of the life (0.3 / 0.5 / 0.2), alpha fades in the last.
# - 5 droplet pieces (class 0x821e1310, init 0x8223e978 / 0x8223f5c0, update 0x8223f138, draw 0x8223f428): frame 0xb1, palette shift 0x6d,
#   random roll, fly up along -(0.785 + 0.314 i + frand(0, 0.157)) at 3 x speed px/s while the speed drops 19.62 /s and they sink 19.62 px/s;
#   back at the surface or after k x life they fade over life x 0.2.
# Both layer 5 (FRONT); columns depth 65.536, droplets depth 0 (columns in front). The effect waits until every piece's sprite is loaded, then
# starts them all (state 3) and draws; it is removed when no piece is alive. It keeps no link to its owner (x is taken in the ctor).
class_name WaterSplash extends Node2D

const DIR := "res://assets/fx/common/com00"
const COLUMN_FRAME := [0x9f, 0xa1, 0xa3]     # by type (0x8223e348)
const COLUMN_SPACE := [1.0, 0.5, 0.25]       # s (0x82102fdc / 0x82103838 / 0x82103a2c)
const DROP_SPACE := [2.0, 1.0, 0.5]          # s' (0x8223e978)
const LIFE := [0.8, 0.5, 0.4]                # 0x821c497c / 0x82103838 / 0x821c06c4 (columns by frame pair, droplets by type)
const DROP_FRAME := 0xb1
const DROP_SHIFT := 0x6d                     # sprite +0x54 palette shift
const G := 19.62                             # 0x821dfa1c / 0x821dfa20
const FADE_OUT := 0.05                       # 0x821bfa40: alpha per draw while the volume is gone
const SY_MIN := 0.1                          # 0x821037d8

var type := 2
var rects: Callable = Callable()   # () -> [Rect2 or null, Rect2 or null]: the water manager's two volumes (null = absent; 0x823772f0)
var cols: Array = []               # Dictionary per column piece
var drops: Array = []              # Dictionary per droplet piece
var started := false               # +0x40 draw / +0x44 == 2
var age := 0.0                     # +0x48

static var _data = null

static func _frame(n: int) -> Dictionary:
	if _data == null:
		if not FileAccess.file_exists(DIR + "/object.json"):
			return {}
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var f = _data.frames[n]
	var path := "%s/frames/%03d.png" % [DIR, n]
	if not ResourceLoader.exists(path):
		return {}
	return {"tex": load(path), "o": Vector2(f.ox, f.oy), "w": int(f.w), "h": int(f.h)}

# Splash at x for water volume `vtype` (0 / 1 / 2); surface_y = the type-2 surface (+0x50, 0 for types 0 / 1); vol_rects as `rects`.
static func spawn(parent: Node, x: float, vtype: int, surface_y: float, vol_rects: Callable, rng: RandomNumberGenerator) -> WaterSplash:
	if parent == null:
		return null
	var w := WaterSplash.new()
	w.type = clampi(vtype, 0, 2)
	w.rects = vol_rects
	w._make(x, surface_y, rng)
	parent.add_child(w)
	return w

func _make(x: float, sy0: float, rng: RandomNumberGenerator) -> void:
	# columns 0x8223e348 / 0x8223e5a0
	var odd := 1 if rng.randf_range(0.0, 1.0) > 0.5 else 0
	var s: float = COLUMN_SPACE[type]
	for i in 2:
		var fr: int = COLUMN_FRAME[type] + odd
		odd = (odd + 1) % 2
		var life: float = LIFE[0] if fr < 0xa1 else (LIFE[1] if fr < 0xa3 else LIFE[2])
		var c := {"frame": fr, "x": x - 8.0 * s + 16.0 * s * i, "y": sy0, "sx": 1.0, "sy": 1.2 if (fr == 0xa1 or fr == 0xa2) else 1.0,
			"sxr": rng.randf_range(1.2, 1.5), "syr": rng.randf_range(2.5, 3.0), "life": life, "alpha": 1.0, "t": 0.0, "state": 0}
		c.flip = rng.randf_range(0.0, 1.0) > 0.5
		c.decel = (c.syr + c.sy) * life * 0.3
		c.spr = _sprite(fr, DrawOrder.FRONT + 1, null)
		if c.flip and c.spr.texture != null:   # flip argument 2: mirrored about the frame pivot
			c.spr.flip_h = true
			c.spr.offset.x = -(c.spr.offset.x + float(c.spr.texture.get_width()))
		cols.append(c)
	# droplets 0x8223e708 / 0x8223e978
	var s2: float = DROP_SPACE[type]
	for i in 5:
		var d := {"x": x + 16.0 * s2 - 6.4 * s2 * i, "rel": Vector2.ZERO, "y": sy0, "alpha": 1.0, "t": 0.0, "state": 0, "life": LIFE[type]}
		d.speed = rng.randf_range(15.0, 25.0) if type == 0 else rng.randf_range(10.0, 20.0)
		d.angle = -(0.785 + 0.314 * i + rng.randf_range(0.0, 0.157))
		d.k = rng.randf_range(0.3, 0.5)
		d.vel = d.speed * Vector2(cos(d.angle), sin(d.angle))   # 0x8223f5c0
		d.spr = _sprite(DROP_FRAME, DrawOrder.FRONT, Dust.shift_material(DROP_SHIFT))
		d.spr.rotation = rng.randf_range(0.0, TAU)
		drops.append(d)

func _sprite(n: int, z: int, mat: Material) -> Sprite2D:
	var sp := Sprite2D.new()
	var f := _frame(n)
	if not f.is_empty():
		sp.texture = f.tex
		sp.offset = f.o
		sp.set_meta("h", f.h)
	sp.material = mat if mat != null else Dust.shift_material(0)
	sp.centered = false
	sp.z_index = z
	sp.visible = false
	add_child(sp)
	return sp

# The volume rect for `type` (0x823772f0), null when the manager has no such volume.
func _rect() -> Variant:
	if type == 2 or not rects.is_valid():
		return null
	var r: Array = rects.call()
	return r[type] if type < r.size() else null

# Water manager mode (+0x64 of 0x8291d8fc): 1 = volume 0 only, 3 = volume 1 only, 2 = both (0x82377280).
func _both() -> bool:
	if not rects.is_valid():
		return false
	var r: Array = rects.call()
	return r.size() >= 2 and r[0] != null and r[1] != null

func _physics_process(dt: float) -> void:
	var alive := false
	for c in cols:
		if _col_step(c, dt): alive = true
	var drop_alive := false
	for d in drops:
		if _drop_step(d, dt): drop_alive = true
	if not started:   # 0x8223e118: every piece loaded (Godot: at once) -> all to state 3, draw on
		for c in cols: c.state = 3
		for d in drops: d.state = 3
		started = true
		age = 0.0
	age += dt
	if not alive and not drop_alive:
		queue_free()
		return
	_draw_pieces()

# Column update 0x8223ecb8; returns t < life.
func _col_step(c: Dictionary, dt: float) -> bool:
	match int(c.state):
		0:
			c.state = 1   # layer 5, depth 65.536, loaded flag
		3:
			var T: float = c.life * 0.3
			c.sy += c.syr * dt / T
			c.syr -= c.decel * dt / T
			c.sy = maxf(c.sy, SY_MIN)
			c.t += dt
			if c.t >= T or c.syr <= 0.0:
				c.state = 4
		4:
			var T: float = c.life * 0.5
			c.sy -= c.syr * dt / T
			c.sx += c.sxr * dt / T
			c.syr += c.decel * dt / T
			c.sy = maxf(c.sy, SY_MIN)
			c.t += dt
			if c.t >= c.life * 0.8:
				c.state = 5
		5:
			var T: float = c.life * 0.2
			c.sy -= c.syr * dt / T
			c.sx += c.sxr * dt / T
			c.syr += c.decel * dt / T
			c.sy = maxf(c.sy, SY_MIN)
			c.alpha = maxf(c.alpha - dt / T, 0.0)
			c.t += dt
	return c.t < c.life

# Droplet update 0x8223f138; returns t < life.
func _drop_step(d: Dictionary, dt: float) -> bool:
	match int(d.state):
		0:
			d.state = 1   # layer 5, palette shift 0x6d, scale 1, depth 0, frame 0xb1 size
		3:
			d.rel += d.vel * 3.0 * dt
			d.speed -= G * dt
			d.vel = d.speed * Vector2(cos(d.angle), sin(d.angle))
			d.rel.y += G * dt
			if d.rel.y > 0.0:
				d.state = 5
				d.rel.y = 0.0
			d.t += dt
			if d.t >= d.k * d.life:
				d.state = 5
		5:
			d.rel += d.vel * dt
			d.speed -= G * dt
			d.vel = d.speed * Vector2(cos(d.angle), sin(d.angle))
			d.rel.y = minf(d.rel.y + G * dt, 0.0)
			d.alpha = maxf(d.alpha - dt / (d.life * 0.2), 0.0)
			d.t += dt
	return d.t < d.life

func _draw_pieces() -> void:
	var r = _rect()
	var add := 1.0
	if r != null and _both():
		add = 2.0 if type == 0 else 0.0
	for c in cols:   # 0x8223ef18
		var sp: Sprite2D = c.spr
		if type != 2:
			if r == null:
				c.alpha = maxf(c.alpha - FADE_OUT, 0.0)
			else:
				c.y = (r as Rect2).position.y + add
		sp.visible = true
		sp.position = Vector2(int(c.x), int(c.y))
		sp.scale = Vector2(c.sx, c.sy)
		sp.modulate.a = float(int(c.alpha * 255.0)) / 255.0
	for d in drops:   # 0x8223f428
		var sp: Sprite2D = d.spr
		if type != 2:
			if r == null:
				if d.alpha <= 0.0:
					d.alpha = 0.0
					sp.visible = false
					continue
				d.alpha -= FADE_OUT
			else:
				d.y = (r as Rect2).position.y
		sp.visible = true
		var h: int = sp.get_meta("h", 16)
		sp.position = Vector2(int(d.x + d.rel.x), int(d.y + d.rel.y) - int(h * 0.5))
		sp.modulate.a = float(int(clampf(d.alpha, 0.0, 1.0) * 255.0)) / 255.0

# Type-2 surface y 0x8223eae0: the top of the water tile (bit 0x08) at p, else of the one below, else p.y.
static func tile_surface(hit: StageHit, p: Vector2) -> float:
	var x := int(p.x)
	var y := int(p.y)
	if hit == null:
		return float(y)
	if (hit.tile_px(x, y) & 8) != 0:   # srawi 4 / addze / slwi 4: truncated toward zero
		return float(int(y / 16.0) * 16)
	if (hit.tile_px(x, y + 16) & 8) != 0:
		return float(int((y + 16) / 16.0) * 16)
	return float(y)
