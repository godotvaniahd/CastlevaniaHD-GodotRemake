# Dual Crush Cocytus (union index 6, parent ctor 0x82518020, ice crystal 0x82519db8 (vtable 0x821ee780), shard vtable 0x821ee6e0, broken piece vtable 0x821ee818; docs/attacks/union/cocytus.md). Read whole
# 2026-12-25; everything is in pixels with the sprites of data/opd/skill/sp/p_sp06.opd (fx/skill/sp/sp06), additive.
# A cluster of ice grows at the owner's body centre, 48 px up and 12 px behind (param 0 faces right, param 1 left), in 1.218 s (anim 0 "ice"), stands 0.2 s, then runs backwards at 0.4 x speed: 2.17 s at full
# size and 0.88 s breaking up. During those 3.04 s 150 shards fly out ahead (240..360 px/s, +-7.5 degrees, 1 s) and a wind line every 0.2 s. The cluster hits wherever its full frame 7 shows (0.35 s to 3.6 s);
# snowflakes hit 8 px each way, ice bits 4 px (two of the thirteen looks do not hit). A shard that hits something or a wall stops and melts in 0.5 s. All share the hit key 0x20 = one re-hit list.
# Values (skill base 0x82534a18, category 9, index 6): power d 40, ICE (no status), flags 0x80200202, re-hit 0.2003 s, knock 300. Not breakable (rule 9).
class_name UnionCocytus extends UnionObject

const DIR := "res://assets/fx/skill/sp/sp06"
const POINT_X := 12.0                 # 0x821f8a00
const LIFT := 48.0                    # 0x821f89e0
const SE_RISE := 0x1cb                # SE_WAZA_COCYTUS1
const SE_FIELD := 0x1cc               # SE_WAZA_COCYTUS2, cut when the crystal is gone
const TICK_S := 1.0 / 59.94
const CLIP := 73.0 * TICK_S           # anim 0: 7 frames of 3 ticks, then frame 7 for 52
const WAIT := 0.2
const SLOW := 0.4                     # 0x82900a54
const STORM := CLIP / SLOW            # 3.0447 s
const STORM_AT := CLIP + WAIT
const SHARDS := 150                   # int(0.2 / 0.4 x 300), 0x8292cb50
const FULL := 7                       # the frame with the hit box
const SHARD_LIFE := 1.0
const MELT := 0.5
const BIT_FRAMES := [22, 23, 24, 25, 26, 27, 28]           # 0x821c3efc; 29 and 30 (0x821c3f1c) are the two looks without a box
const DUST_ALPHA := 0x40
const WIND_EVERY := 0.2
const WIND_LIFE := 1.5
const WIND_SPEED := 480.0
const WIND_NEW := 0x88eeff80
const WIND_OLD := 0xffffff00

class Shard:
	var spr: Node2D = null
	var trail: AfterimageTrail = null
	var kind := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var spin := 0.0
	var half := 8.0
	var t := 0.0
	var melting := false
	var dead := false

class Piece:
	var spr: Sprite2D = null
	var vel := Vector2.ZERO
	var spin := 0.0
	var t := 0.0

class Wind:
	var rib: EdgeRibbon = null
	var pos := Vector2.ZERO
	var cut := Vector2.ZERO           # half thickness vector
	var vx := 0.0
	var t := 0.0

var facing := 1
var frame := -1                       # of the crystal, -1 = gone
var shards: Array = []
var launched := 0
var pieces: Array = []
var winds: Array = []
var _dust := 0
var _wind_t := 0.0
var _se: Node = null
var _storm := false
var _hit: StageHit = null
var _frames: Array = []
var _sf: SpriteFrames = null
var _add: Material = null
var _plain: Material = null
var _ice: Sprite2D = null

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	facing = 1 if param == 0 else -1
	position += Vector2(-POINT_X * facing, -LIFT)
	life_max = STORM_AT + STORM + SHARD_LIFE + MELT + 1.0   # a cap; the real end is "no shard and no piece left"
	_hit = _owner_hit()

func _ready() -> void:
	super._ready()
	if FileAccess.file_exists(DIR + "/object.json"):
		_sf = OpdLoader.load_object(DIR, true)
		_frames = _sf.get_meta("frames")
		_add = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
		_plain = OpdLoader.make_material(DIR)
		_ice = _sprite(0, Vector2.ZERO)
	SePlayer.play(SE_RISE, position)
	_set_frame(0)

func _tex(fi: int) -> Texture2D:
	return load("%s/%s" % [DIR, _frames[fi].png])

func _sprite(fi: int, at: Vector2) -> Sprite2D:   # a static frame, additive
	var s := Sprite2D.new()
	s.centered = false
	s.material = _add
	s.position = at
	s.texture = _tex(fi)
	s.offset = Vector2(_frames[fi].ox, _frames[fi].oy)
	add_child(s)
	return s

func _set_frame(fi: int) -> void:
	if fi == frame:
		return
	frame = fi
	if _ice == null:
		return
	_ice.visible = fi >= 0
	if fi >= 0:
		_ice.texture = _tex(fi)
		var ox := float(_frames[fi].ox)
		_ice.flip_h = facing < 0
		_ice.offset = Vector2(ox if facing > 0 else -ox - _ice.texture.get_width(), _frames[fi].oy)

static func clip_frame(s: float) -> int:   # anim 0 at clip time s
	return clampi(int(s / TICK_S / 3.0), 0, FULL)

## Middle points of the sprite parts of a crystal frame (0x823d5918), from the crystal's point.
func part_points(fi: int) -> Array:
	var out: Array = []
	if fi < 0 or _frames.is_empty():
		return out
	var f: Dictionary = _frames[fi]
	for p in f.parts:
		out.append(Vector2((float(f.ox) + p[0] + p[2] * 0.5) * facing, float(f.oy) + p[1] + p[3] * 0.5))
	return out

## The crystal's own box: frame 7's hit box, mirrored with the picture.
func regions() -> Array:
	return [Rect2(position + Vector2(-29.0 if facing > 0 else -27.0, -48.0), Vector2(56.0, 96.0))] if frame == FULL else []

func shard_rect(s: Shard) -> Rect2:
	return Rect2(s.pos - Vector2(s.half, s.half), Vector2(2.0 * s.half, 2.0 * s.half))

func shard_rects() -> Array:   # 0x82519878
	var out: Array = []
	for s: Shard in shards:
		if s.kind < 11 and not s.melting:
			out.append(shard_rect(s))
	return out

func _life_step(dt: float) -> bool:
	if life < STORM_AT:
		_set_frame(clip_frame(life))
		_rise_dust()
	elif life < STORM_AT + STORM:
		if not _storm:
			_storm = true
			_se = SePlayer.play_loop(SE_FIELD, position)
		_storm_step(dt)
	elif frame >= 0:
		_break(part_points(frame))
		_set_frame(-1)
		SePlayer.stop(_se)
	_step_shards(dt)
	_step_pieces(dt)
	_step_winds(dt)
	return frame < 0 and shards.is_empty() and pieces.is_empty() and winds.is_empty()

## State 1: 20 pairs of mist puffs over the first half of the growth, above and below the point, spreading as a quarter sine to 20 x 48 px.
func _rise_dust() -> void:
	while _dust < 20 and life < CLIP and _dust * CLIP * 0.5 * 0.05 <= life:
		var a := sin(_dust * PI / 2.0 * 0.05)
		var s0 := randf_range(0.8, 1.5)
		for y in [-1.0, 1.0]:
			_puff(Vector2(randf_range(-1.0, 1.0) * a * 20.0, y * a * 48.0), s0, s0 + 0.5, 0xc0, Vector2.ZERO)
		_dust += 1

func _puff(at: Vector2, s0: float, s1: float, alpha: int, v: Vector2) -> void:   # 0x82497748 / 0x82497800: p_com00 smoke, palette row 5, layer 5
	var sm := FxSprite.smoke(self, at, randf_range(0.5, 1.0), s0, s1, 0.0, alpha)
	if sm != null:
		sm.vel = v
		sm.z_index = 0
		if sm.material is ShaderMaterial:
			sm.material = _dust_material(sm.material)

static func _dust_material(m: ShaderMaterial) -> ShaderMaterial:
	if not m.has_meta("row5"):
		var d: ShaderMaterial = m.duplicate()
		d.set_shader_parameter("palette_offset", 5)
		d.set_shader_parameter("shift_all", true)
		m.set_meta("row5", d)
	return m.get_meta("row5")

## State 4: the clip backwards at 0.4 x; each frame it loses breaks into pieces, shards and wind lines leave it.
func _storm_step(dt: float) -> void:
	var st := life - STORM_AT
	var fi := clip_frame(maxf(CLIP - TICK_S - st * SLOW, 0.0))
	var pts := part_points(fi)
	if fi != frame:
		_break(part_points(frame).slice(pts.size()))
		_set_frame(fi)
	var lo := -8.0 if pts.is_empty() else 0.0
	var hi := 8.0 if pts.is_empty() else 0.0
	for p: Vector2 in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	_wind_t += dt
	if _wind_t >= WIND_EVERY:
		_wind_t -= WIND_EVERY
		_add_wind((hi - lo) * 0.5, st)
	while launched < SHARDS and launched * STORM / SHARDS < st:
		var x := sin(launched * PI / 2.0 / SHARDS) * 20.0 * cos(randf_range(0.0, PI / 2.0)) * facing
		_launch(position + Vector2(x, randf_range(lo, hi)))
		launched += 1

func _launch(at: Vector2) -> void:   # shard state 0 (0x82518760)
	var s := Shard.new()
	s.kind = randi_range(0, 12)
	s.pos = at
	var a := randf_range(-0.1309, 0.1309) + (0.0 if facing > 0 else PI)
	s.vel = Vector2.from_angle(a) * randf_range(240.0, 360.0)
	s.spin = randf_range(PI / 2.0, TAU) * facing
	s.half = 8.0 if s.kind < 4 else 4.0
	if _sf != null:
		if s.kind < 4:
			var p := StepSprite.new()
			p.sprite_frames = _sf
			p.centered = false
			p.material = _add
			add_child(p)
			var first := "a%03d" % (2 + s.kind * 2)
			var loop := "a%03d" % (3 + s.kind * 2)
			_sf.set_animation_loop(first, false)
			_sf.set_animation_loop(loop, true)
			var place := func(): p.offset = _sf.get_meta("offsets")[p.animation][p.frame]
			p.frame_changed.connect(place)
			p.animation_finished.connect(func():
				p.play(loop)
				place.call())
			p.play(first)
			place.call()
			s.spr = p
			s.trail = AfterimageTrail.new()
			add_child(s.trail)
			s.trail.setup(_sf, 2 + s.kind * 2, _plain)
			s.trail.start(0.2, 1.0, 0.05)
		else:
			s.spr = _sprite(BIT_FRAMES[s.kind - 4] if s.kind < 11 else s.kind + 18, Vector2.ZERO)
		s.spr.position = at - position
		s.spr.rotation = randf_range(-PI, PI)
	var sc := randf_range(0.8, 1.5)
	for i in 3:
		_puff(at - position + (Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)) if i > 0 else Vector2.ZERO), sc, sc, DUST_ALPHA, s.vel * 0.25)
	shards.append(s)

func _at_wall(s: Shard) -> bool:
	if _hit == null:
		return false
	var x := int(s.pos.x)
	var y := int(s.pos.y)
	return _hit.ceil_ofs(x, int(s.pos.y - s.half), true) != 0 or _hit.floor_ofs(x, int(s.pos.y + s.half), false, true) != 0 \
		or _hit.edge_l(int(s.pos.x - s.half), y, true) != 0 or _hit.edge_r(int(s.pos.x + s.half), y, true) != 0

func _melt(s: Shard, with_puff: bool) -> void:   # 0x82519bd8; a contact also shows the smoke 0x82519c70
	s.melting = true
	s.t = 0.0
	if s.trail != null:
		s.trail.free_when_done = true
		s.trail.stop()
		s.trail = null
	if with_puff:
		var p := FxSprite.spawn(self, 0x21, s.pos - position, true)
		if p != null:
			p.material = FxSprite.spark_material(0)
			p.rotation = randf_range(-PI, PI)
			p.speed_scale = 1.0 + randf_range(-0.5, 0.5)
			p.life = MELT
			p.fade_out = true
			p.vel = s.vel
			p.z_index = 0

func _push_out(s: Shard) -> void:
	if _hit == null:
		return
	var x := int(s.pos.x)
	var y := int(s.pos.y)
	var up := _hit.ceil_ofs(x, int(s.pos.y - s.half), true)
	var down := _hit.floor_ofs(x, int(s.pos.y + s.half), false, true)
	s.pos.x += _hit.edge_l(int(s.pos.x - s.half), y, true) + _hit.edge_r(int(s.pos.x + s.half), y, true)
	s.pos.y += up + down

func _step_shards(dt: float) -> void:
	var near := _near_targets()
	for s: Shard in shards:
		s.pos += s.vel * dt
		if s.spr != null:
			s.spr.rotation += s.spin * dt
		if not s.melting and s.t > 0.0 and _at_wall(s):
			_melt(s, true)
		s.t += dt
		if s.melting:
			_push_out(s)
			if s.spr != null:
				s.spr.modulate.a = clampf(1.0 - s.t / MELT, 0.0, 1.0)
			if s.t >= MELT:
				s.dead = true
				if s.spr != null:
					s.spr.queue_free()
		else:
			if s.trail != null:
				s.trail.record(s.pos)
			if s.kind < 11 and _shard_hits(s, near):
				s.vel = Vector2.ZERO
				_melt(s, true)
			elif s.t >= SHARD_LIFE:
				_melt(s, false)
		if s.spr != null:
			s.spr.position = s.pos - position
	shards = shards.filter(func(s): return not s.dead)

const REACH := 200.0
## The outlines of everything the shards could touch this frame. The full target walk (0.4 ms in a busy stage) runs only for a shard inside one of them.
func _near_targets() -> Array:
	var out: Array = []
	if walker == null or not is_instance_valid(walker) or shards.is_empty():
		return out
	var area := Rect2(shards[0].pos, Vector2.ZERO)
	for s: Shard in shards:
		area = area.expand(s.pos)
	area = area.grow(8.0)
	var wide := area.grow(REACH)
	var all: Array = walker._targets().duplicate()
	if walker.stage != null:
		all.append_array(walker.stage.candles)
		all.append_array(walker.stage.bones)
	for e in all:
		if not is_instance_valid(e) or (e is Node2D and not wide.has_point(e.position)):
			continue
		var r := _outline(e)
		if r.intersects(area, true):
			out.append(r)
	return out

static func _outline(e: Object) -> Rect2:
	if e.has_method("weapon_query_parts"):   # armour parts outside its hurt boxes
		return Rect2(e.position - Vector2(REACH, REACH), Vector2(REACH, REACH) * 2.0)
	for m: String in ["hurt_shapes", "hurt_boxes", "hurt_rects", "shapes", "hit_rects", "hurt_rect", "rect"]:
		if not e.has_method(m):
			continue
		var v: Variant = e.call(m)
		var r := Rect2()
		for q in (v if v is Array else [v]):
			var b: Rect2 = q if q is Rect2 else (q.bounds() if q is Object and q.has_method("bounds") else Rect2())
			if b.size != Vector2.ZERO:
				r = b if r.size == Vector2.ZERO else r.merge(b)
		if r.size != Vector2.ZERO:
			return r.grow(2.0)
	return Rect2(e.position - Vector2(REACH, REACH), Vector2(REACH, REACH) * 2.0) if e is Node2D else Rect2()

## One shard against the targets; true when it landed on one (the shared re-hit list lets one shard per 0.2 s hit the same target).
func _shard_hits(s: Shard, near: Array) -> bool:
	var box := shard_rect(s)
	if not near.any(func(r): return r.intersects(box, true)):
		return false
	var before := rehit_list.duplicate()
	done = {}   # each shard is its own object
	apply_hits([box])
	if not done.is_empty():
		return true
	for e in rehit_list:
		if rehit_list[e] > before.get(e, 0.0):
			return true
	return false

func _break(points: Array) -> void:   # 0x8251b2d8: 8 pieces per lost part
	if _sf == null:
		return
	for at: Vector2 in points:
		for i in 8:
			var p := Piece.new()
			p.spr = _sprite(BIT_FRAMES[randi_range(0, 6)], at)
			p.spr.rotation = randf_range(0.0, TAU)
			if randi() % 2 == 1:
				p.spr.flip_h = true
				p.spr.offset.x = -p.spr.offset.x - p.spr.texture.get_width()
			var a := randf_range(TAU * 0.375, TAU * 1.125)
			p.vel = Vector2(cos(a) * 0.5, sin(a)) * randf_range(64.0, 96.0)
			p.spin = randf_range(-PI / 2.0, PI / 2.0)
			pieces.append(p)

func _step_pieces(dt: float) -> void:   # 0x8251b580: 0.3 s, then a fade of 1 s
	for p: Piece in pieces:
		p.t += dt
		p.spr.position += p.vel * dt
		p.vel.y += 9.8 * p.t   # +0x106: the base gravity 0x824822b8, per update
		p.spr.rotation += p.spin * dt
		p.spr.modulate.a = clampf(1.3 - p.t, 0.0, 1.0)
		if p.t >= 1.3:
			p.spr.queue_free()
	pieces = pieces.filter(func(p): return p.t < 1.3)

func _add_wind(amp: float, st: float) -> void:   # class 0x821ee8a8
	var w := Wind.new()
	var th := st * PI / 2.0 * 5.0 + position.y
	w.pos = position + Vector2(0.0, amp * cos(th))
	w.cut = Vector2(cos(th), sin(th)) * 2.0
	w.vx = WIND_SPEED * facing
	w.rib = EdgeRibbon.make(self, 65535.0, [WIND_NEW, WIND_OLD, WIND_NEW, WIND_OLD], 0.5, 0.1)
	w.rib.add(w.pos - w.cut, w.pos + w.cut)
	winds.append(w)

func _step_winds(dt: float) -> void:
	for w: Wind in winds:
		w.t += dt
		if w.t < WIND_LIFE and is_instance_valid(w.rib):
			w.pos.x += w.vx * dt
			w.rib.c0.a = 0.5 * (1.0 - w.t / WIND_LIFE)
			w.rib.c2.a = w.rib.c0.a
			w.rib.add(w.pos - w.cut, w.pos + w.cut)
	winds = winds.filter(func(w): return w.t < WIND_LIFE + 0.6)

func _exit_tree() -> void:
	SePlayer.stop(_se)

func _draw() -> void:
	pass   # the sprites draw themselves
