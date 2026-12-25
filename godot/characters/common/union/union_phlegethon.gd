# Dual Crush Phlegethon (union index 7, ctor 0x8252e370, vtable 0x821ef5c8; PS3 Shot_Phlegethon + Shot_PhlegethonProminence; docs/attacks/union/phlegethon.md). Read whole 2026-12-25; all in pixels, sprites =
# data/opd/skill/sp/p_sp07.opd (fx/skill/sp/sp07), additive, layer 5.
# From the owner's body centre a line goes 100 px down to the floor; the first flame of each side starts 15 px on the other side of that point, then every 0.02 s one more flame per side, 15 px on along the ground,
# up to 30 a side (so about 435 px each way): round outer corners, up walls, down slopes (GetNextFlameInfo 0x82530c10). A side ends early where no ground follows. 5 s after both sides are full (or the host's
# release) they burn out from the middle, 0.02 s apart. From 0.6 to 3.5 s after that point one "prominence" every 0.15 s, left list / right list in turn, from a random flame except the ten newest: a chain of up to
# 30 flame links 8 px apart that curls 8 to 15 degrees per link, always the same way.
# Values (skill base 0x82534a18, category 9, index 7): power d 40, FIRE, flags 0x80200102, re-hit 0.500 s, knock 200; flames and links share the hit key +0x9f = 0x20 and so one re-hit list. No SE. Not breakable (rule 9).
class_name UnionPhlegethon extends UnionObject

const DIR := "res://assets/fx/skill/sp/sp07"
const RAY := 100.0            # 0x821f8f10: floor search below the point
const STEP := 15.0            # 0x821f8a70: flame spacing and half thickness of the hit band
const PER_SIDE := 30          # 0x82900f64
const LAY := 0.02             # 0x821c2cb4
const BURN_AT := 5.0          # 0x821d8700, clock of state 2
const PROM_FROM := 0.6        # 30 x 0.02
const PROM_TO := 3.5          # 0x821ca2ac
const PROM_EVERY := 0.15      # 0x821c448c
const PROM_SKIP := 10         # the newest flames start none
const LINKS := 30
const LINK_STEP := 8.0
const LINK_LIFE := 0.65       # 0x821c2cb8
const LINK_HIT := 0.55
const SAFETY := 60.0

class Flame:
	var spr: StepSprite = null
	var spark: StepSprite = null      # +4: every fifth flame also plays anim 0
	var pos := Vector2.ZERO
	var side := 1.0
	var n := Vector2.UP               # ground normal, ZERO where the tile gave none
	var on_object := false            # +0x1c: laid on a moving object
	var adj := Vector2.ZERO           # +0x34: its ground offset when laid
	var t := 0.0
	var state := 0
	var ready := false
	var hit := true                   # +0x29
	var burn := false                 # +0x30
	var delay := -1.0                 # +0x44 / +0x40
	var spark_done := false
	var hidden := false
	var done := false                 # +0x3e

class Link:
	var spr: StepSprite = null
	var pos := Vector2.ZERO
	var sgn := 1.0
	var angle := 0.0                  # direction, y down
	var turn := 0.0
	var wait := 0.0                   # +0x184
	var acc := 0.0                    # +0x188
	var idx := 0
	var spawned := false
	var t := 0.0
	var dead := false

var dir := 1.0                        # +0x174: +1 (param 0) / -1 (param 1)
var state := 0
var clock := 0.0                      # +0x170
var lists := [[], []]                 # +0x188 (side dir) / +0x194 (side -dir)
var laying := [true, true]            # +0x1a0 / +0x1a1
var lay_acc := 0.0
var prom_acc := 0.0
var prom_second := false              # +0x17c
var links: Array = []
var release := false                  # +0x16d
var _hit: StageHit = null
var _sf: SpriteFrames = null
var _mat: Material = null

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	dir = 1.0 if param == 0 else -1.0
	life_max = SAFETY
	_hit = _owner_hit()

func _ready() -> void:
	super._ready()
	z_index = DrawOrder.layer_depth(5, 0.0)
	if FileAccess.file_exists(DIR + "/object.json"):
		_sf = OpdLoader.load_object(DIR, true)
		_sf.set_animation_loop("a000", false)   # once in a link; a spark starts it again
		_sf.set_animation_loop("a001", true)
		_sf.set_animation_loop("a002", true)
		_sf.set_animation_loop("a003", false)
		_mat = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)

func request_release() -> void:
	release = true

# --- ground (PS3 IsGround / GetAdjust / GetNormal / RotVector) -------------------------------------------------------------------------
enum { AIR, GROUND, OBJECT }

## 0x82531490: any slope cell (whole cell) or full tile; not a jump-through floor, not a half cell; else a room object that is solid from below.
func ground_at(x: int, y: int) -> int:
	if _hit == null:
		return AIR
	var t := _hit.tile_px(x, y)
	if (t & 0xc0) != 0:
		return GROUND
	if (t & 0x20) != 0 and (t & 0xc4) == 0:
		return AIR
	if (t & 4) != 0 and (t & 8) == 0:
		return AIR
	if (t & 1) != 0:
		return GROUND if (t & 2) != 0 else AIR
	return OBJECT if _hit.box_at(x, y, 3, true) != null else AIR

## 0x82531630: how far a point inside the ground has to move along `nrm` to be free.
func adjust(x: int, y: int, nrm: Vector2) -> Vector2:
	if _hit == null:
		return Vector2.ZERO
	var h := _hit.edge_l(x, y, true) if nrm.x >= 0.0 else _hit.edge_r(x, y, true)
	var v := _hit.ceil_ofs(x, y, true) if nrm.y >= 0.0 else _hit.floor_ofs(x, y, false, true)
	if absf(nrm.x) <= absf(nrm.y):
		if v < 0 and ground_at(x, y + v - 1) == AIR:
			return Vector2(0.0, v)
		return Vector2(h, 0.0) if ground_at(x, y + v) != AIR else Vector2(0.0, v)
	if h >= 0 or ground_at(x + h - 1, y) != AIR:
		return Vector2(h, 0.0) if ground_at(x + h + 1, y) == AIR else Vector2(0.0, v)
	return Vector2(h, 0.0)

## 0x82531a60: the ground normal at `p`, reached moving along `d`; ZERO without a direction, in water and where nothing around is free.
func normal_at(p: Vector2, d: Vector2, adj: Vector2) -> Vector2:
	if d.is_zero_approx() or _hit == null:
		return Vector2.ZERO
	var x := int(p.x)
	var y := int(p.y)
	var t := _hit.tile_px(x, y)
	if (t & 8) != 0:
		return Vector2.ZERO
	if (t & 0xc0) != 0:
		return StageHit.slope_normal(t)
	if d.x == 0.0 or d.y == 0.0:
		return -d.normalized()
	var h := _hit.edge_l(x, y, true) if d.x <= 0.0 else _hit.edge_r(x, y, true)
	var v := _hit.ceil_ofs(x, y, true) if d.y <= 0.0 else _hit.floor_ofs(x, y, false, true)
	var free_v := ground_at(x, y + v) == AIR
	var free_h := ground_at(x + h, y) == AIR
	var nh := Vector2(-signf(d.x), 0.0)
	var nv := Vector2(0.0, -signf(d.y))
	if free_v and free_h:
		var a := adj.normalized()
		return nv if a.dot(nh) <= a.dot(nv) else nh
	if free_v:
		return nv
	if free_h:
		return nh
	for q: int in [_hit.tile_px(x, y + v), _hit.tile_px(x + h, y)]:
		if (q & 0xc0) != 0:
			return StageHit.slope_normal(q)
	return Vector2.ZERO

static func tangent(side: float, n: Vector2) -> Vector2:   # 0x825313c0
	return Vector2(n.y, -n.x) if side < 0.0 else Vector2(-n.y, n.x)

## 0x82530c10: the flame after `f`: [point, normal, on an object], or [] when the ground ends.
func next_flame(f: Flame) -> Array:
	var t := tangent(f.side, f.n)
	var p := f.pos + f.n * 4.0 + t * STEP
	var g := ground_at(int(p.x), int(p.y))
	if g != AIR:   # a wall or rising ground ahead
		var a := adjust(int(p.x), int(p.y), -t)
		return [p + a, normal_at(p + a - a.normalized() * 2.0, t, a), g == OBJECT]
	p -= f.n * 8.0
	g = ground_at(int(p.x), int(p.y))
	if g != AIR:   # the ground goes on
		var a := f.n * 4.0
		return [p + a, normal_at(p + a - a.normalized() * 2.0, -f.n, a), g == OBJECT]
	p -= t * STEP
	g = ground_at(int(p.x), int(p.y))
	if g == AIR:
		return []
	var c := adjust(int(p.x), int(p.y), t)   # an outer corner: round it
	return [p + c, normal_at(p + c - c.normalized() * 2.0, -t, c), g == OBJECT]

# --- flames ---------------------------------------------------------------------------------------------------------------------------
func _part(anim: int, at: Vector2, rot: float, flip: bool, start_s: float) -> StepSprite:
	if _sf == null:
		return null
	var s := FxPart.new()
	s.sprite_frames = _sf
	s.material = _mat
	s.centered = false
	s.flip = flip
	s.position = Vector2(int(position.x + at.x), int(position.y + at.y)) - position
	s.rotation = rot
	s.frame_changed.connect(s.place)
	add_child(s)
	s.start(anim, start_s)
	return s

class FxPart extends StepSprite:
	var flip := false
	func place() -> void:
		var o: Vector2 = sprite_frames.get_meta("offsets")[animation][frame]
		var tex := sprite_frames.get_frame_texture(animation, frame)
		flip_h = flip
		offset = Vector2(-o.x - tex.get_width(), o.y) if flip and tex != null else o
	func start(anim: int, start_s: float) -> void:
		var n := "a%03d" % anim
		play(n)
		var left := start_s * OpdLoader.TICK_RATE
		var k := 0
		while k < sprite_frames.get_frame_count(n) - 1 and left >= sprite_frames.get_frame_duration(n, k):
			left -= sprite_frames.get_frame_duration(n, k)
			k += 1
		set_frame_and_progress(k, clampf(left / maxf(sprite_frames.get_frame_duration(n, k), 0.001), 0.0, 0.99))
		place()

func _add_flame(li: int, side: float, at: Vector2, n: Vector2, on_object: bool) -> void:   # 0x8252fd18
	var f := Flame.new()
	f.pos = at
	f.side = side
	f.n = n
	f.on_object = on_object
	if on_object:
		f.adj = adjust(int(at.x - n.x * 4.0), int(at.y - n.y * 4.0), n)
	lists[li].append(f)

func _init_flame(f: Flame) -> void:   # 0x82530838
	f.ready = true
	var rot := 0.0 if f.n == Vector2.ZERO else f.n.angle() + PI / 2.0   # the exe angle -atan2(n) - pi/2 is counter-clockwise
	var flip := randi() % 255 > 127
	f.spr = _part(1, f.pos - position + _jitter(), rot - randf_range(-PI / 4.0, PI / 4.0), flip, randf_range(0.0, 0.2))
	if randi() % 255 < 51:
		f.spark = _part(0, f.pos - position + _jitter(), rot - randf_range(-PI / 4.0, PI / 4.0), flip, randf_range(0.0, 0.6))
		if f.spark != null:
			f.spark.animation_finished.connect(f.spark.start.bind(0, 0.0))

func _jitter() -> Vector2:
	return Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))

func _burn_from(list: Array, from: int) -> void:   # 0x825306c8: this flame and the later ones, 0.02 s apart
	for i in range(from, list.size()):
		list[i].delay = (i - from) * LAY

func _end_flame(f: Flame) -> void:
	if f.spr != null:
		f.spr.start(3, 0.0)
	f.t = 0.0
	f.state = 3
	f.hit = false

func _update_flames(list: Array, dt: float) -> void:   # 0x82530138, then 0x82530748
	var count := list.size()
	for i in count:
		var f: Flame = list[i]
		if not f.ready:
			_init_flame(f)
		var sc := 1.0 if i == 0 else clampf((count - i) * 0.1, 0.0, 1.0) * 0.7 + 0.3
		for s in [f.spr, f.spark]:
			if s != null:
				s.scale = Vector2.ONE * sc
		if not f.burn and f.delay >= 0.0:
			f.delay -= dt
			if f.delay < 0.0:
				f.burn = true
		if i > 0 and list[i - 1].done:
			f.burn = true
		match f.state:
			0, 1:
				f.state = 1
				if f.burn:
					_end_flame(f)
				else:
					f.t += dt
					if f.t >= 0.07:
						if f.spr != null:
							f.spr.start(2, randf_range(0.0, 0.1))
						f.t = 0.0
						f.state = 2
			2:
				f.t += dt
				if f.t >= 20.0:
					_end_flame(f)
				if f.on_object and adjust(int(f.pos.x - f.n.x * 4.0), int(f.pos.y - f.n.y * 4.0), f.n) != f.adj:
					_burn_from(list, i)   # the object under it moved
				if f.state != 3 and (f.burn or (i == 0 and state == 2 and count < 2)):
					_end_flame(f)
			3:
				f.t += dt
				if f.spark != null:
					f.spark.visible = false
				if f.t >= 0.23:
					if f.spr != null:
						f.spr.visible = false
					f.done = true
	while not list.is_empty() and list[-1].done:
		_free_flame(list.pop_back())

func _free_flame(f: Flame) -> void:
	for s in [f.spr, f.spark]:
		if s != null and is_instance_valid(s):
			s.queue_free()

func _start() -> void:   # state 0
	var p := position
	if _hit != null:
		var h := _hit.ray_cast(p, p + Vector2(0.0, RAY), 3, true)
		if h != Vector2.INF:
			p.y += h.y - int(p.y)
			p.y += _hit.floor_ofs(int(p.x), int(p.y), false, true)
	for li in 2:
		var side := dir if li == 0 else -dir
		_add_flame(li, side, p - Vector2(side * STEP, 0.0), Vector2.UP, true)

func _lay(dt: float) -> void:   # state 1
	if lists[0].is_empty() or lists[1].is_empty() or not (laying[0] or laying[1]):
		return
	lay_acc += dt
	for _k in 10:
		if lay_acc <= LAY:
			break
		lay_acc -= LAY
		for li in 2:
			if not laying[li]:
				continue
			var nx: Array = next_flame(lists[li][-1]) if lists[li].size() < PER_SIDE else []
			if nx.is_empty():
				laying[li] = false
			else:
				_add_flame(li, lists[li][-1].side, nx[0], nx[1], nx[2])

# --- prominences ----------------------------------------------------------------------------------------------------------------------
func _spawn_prominences(dt: float) -> void:   # 0x8252e620 -> 0x8252f000
	if state != 2 or clock >= PROM_TO or clock <= PROM_FROM:
		return
	prom_acc += dt
	if prom_acc <= PROM_EVERY:
		return
	prom_acc -= PROM_EVERY
	var list: Array = lists[1 if prom_second else 0]
	prom_second = not prom_second
	if list.size() - PROM_SKIP < 1:
		return
	var f: Flame = list[randi() % (list.size() - PROM_SKIP)]
	if f.ready:
		var a := 0.0 if f.n == Vector2.ZERO else f.n.angle()
		_add_link(f.pos + f.n * 16.0, -1.0 if randi() % 255 < 128 else 1.0, a, randf_range(0.139626, 0.261799), 0.0, randf_range(0.01, 0.02), 0)

func _add_link(at: Vector2, sgn: float, angle: float, turn: float, acc: float, wait: float, idx: int) -> void:   # 0x82532528
	var l := Link.new()
	l.pos = at
	l.sgn = sgn
	l.angle = angle
	l.turn = turn
	l.acc = acc
	l.wait = wait
	l.idx = idx
	l.spr = _part(0, at - position, angle - PI / 2.0, idx % 2 == 0, 0.0)   # the exe angle pi/2 - a: the picture points back along the chain
	if l.spr != null:
		l.spr.scale = Vector2.ZERO
	links.append(l)
	if idx < LINKS and l.acc > l.wait:
		_next_link(l, 0.0)

func _next_link(l: Link, dt: float) -> void:
	l.acc -= l.wait
	l.spawned = true
	var ahead := l.pos + Vector2.from_angle(l.angle) * 4.0
	if ground_at(int(ahead.x), int(ahead.y)) != AIR:
		return
	if dt > 0.0 and l.idx > 4:
		l.wait = minf(l.wait + dt, 0.1)
	var a := l.angle + l.sgn * l.turn
	_add_link(l.pos + Vector2.from_angle(a) * LINK_STEP, l.sgn, a, l.turn, l.acc, l.wait, l.idx + 1)

func _update_links(dt: float) -> void:   # 0x825329e0 + 0x82532b48
	for l: Link in links.duplicate():
		if l.t > 0.0 and l.t < LINK_LIFE and l.idx < LINKS and not l.spawned:
			l.acc += dt
			if l.acc > l.wait:
				_next_link(l, dt)
		if l.t >= LINK_LIFE:
			l.dead = true
			if l.spr != null:
				l.spr.queue_free()
			continue
		l.t += dt
		if l.spr != null:
			l.spr.scale = Vector2.ONE * link_scale(l)
	links = links.filter(func(l): return not l.dead)

static func link_scale(l: Link) -> float:
	return 1.0 if l.t >= LINK_LIFE else clampf(l.t * 2.22222, 0.0, 1.0)

# --- object ---------------------------------------------------------------------------------------------------------------------------
func _life_step(dt: float) -> bool:
	_spawn_prominences(dt)
	_update_links(dt)
	if state == 0:
		_start()
		clock = 0.0
		state = 1
	if state < 4:
		for li in 2:
			_update_flames(lists[li], dt)
		if state == 1:
			_lay(dt)
			clock += dt
			if clock >= (PER_SIDE + 2) * LAY or not (laying[0] or laying[1]):
				clock = 0.0
				state = 2
		else:
			if state == 2:
				clock += dt
				if clock >= BURN_AT:
					_burn_all()
			if lists[0].is_empty() and lists[1].is_empty():
				state = 4   # the field is gone; its last links burn on by themselves
	if release and state < 3:
		_burn_all()
	return life > SAFETY or (state == 4 and links.is_empty())

func _burn_all() -> void:   # 0x82530ba8
	state = 3
	clock = 0.0
	_burn_from(lists[0], 0)
	_burn_from(lists[1], 0)

static func _axis(n: Vector2) -> bool:
	return (absf(n.x) == 1.0 and n.y == 0.0) or (n.x == 0.0 and absf(n.y) == 1.0)

## 0x8252f328: flames in a row on the same straight ground are one band 15 px thick each way; on a slope every second flame has its own 30 x 30 box.
func _field_boxes(list: Array, out: Array) -> void:
	if list.is_empty():
		return
	var open: Flame = null
	var last: Flame = null
	var k := 0
	for f: Flame in list:
		if not f.ready or not f.hit:
			continue
		var pn := last.n if last != null else Vector2.ZERO
		if _axis(f.n):
			if open != null and pn != f.n:
				out.append(_band(open, last))
				open = null
			if open == null:
				open = f
		else:
			if open != null:
				out.append(_band(open, last))
				open = null
			k += 1
			if pn != f.n or k > 1:
				out.append(_square(f.pos, STEP))
				k = 0
		last = f
	if open != null:
		out.append(_band(open, last))
	elif last != null:
		out.append(_square(last.pos, STEP))

static func _square(p: Vector2, r: float) -> Rect2:
	return Rect2(p - Vector2(r, r), Vector2(2.0 * r, 2.0 * r))

static func _band(a: Flame, b: Flame) -> Rect2:   # 0x8252f858
	var t := tangent(a.side, a.n)
	return Rect2(a.pos + (a.n - t) * STEP, Vector2.ZERO).expand(b.pos + (t - a.n) * STEP)

func regions() -> Array:
	var out: Array = []
	for list in lists:
		_field_boxes(list, out)
	for l: Link in links:   # 0x82532e30: every third link, 16 px x its scale, until 0.55 s
		if l.idx % 3 == 0 and l.t > 0.0 and l.t <= LINK_HIT:
			out.append(_square(l.pos, 16.0 * link_scale(l)))
	return out

func _draw() -> void:
	pass   # the sprites draw themselves
