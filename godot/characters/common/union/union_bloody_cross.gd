# Dual Crush Bloody Cross (union index 1, ctor 0x8250fa28, vtable 0x821ee340; PS3 Shot_BloodyCross; docs/attacks/union/bloody-cross.md). Read whole 2026-12-25; pixels, own pictures sp01_00..03.
# At the owner's body centre a tall thin four-pointed star rises 250 px up and 50 px down in 0.5 s; from 0.24 s on a second one crosses it 150 px up, 100 px to either side. It stands 3 s (or until the host's
# release +0x16d), then thins out in 0.2 s. Black shards rise from the ground round it.
# Every enemy it strikes gives off two of Soul Steal's sparkles (0x8253d6d0): one flies to the caster, one to the partner, and each gives back 1 HP.
# Values: union row 1; power d 130, flags 0x80220022, re-hit 0.834 s, knock 300, hit key 0x20. No own SE. Not breakable (rule 9).
class_name UnionBloodyCross extends UnionObject

const GROW := 0.5
const HOLD := 3.0
const FADE := 0.2
const UP := 250.0
const DOWN := 50.0
const RISE_ACC := 2000.0
const BAR_AT := 0.24                  # the crossbar starts
const BAR_ACC := 2958.58
const ARM := 100.0
const BAR_Y := 150.0
const POINTS := 96
const RED := Color8(0x96, 0, 0)       # aura +0x25c / +0x260
const RIM := Color8(255, 0, 0)        # +0x264 / +0x268, alpha up to 0x40
const RIM_W := 3.0
const SCROLL := 64.0
const SHARD_EVERY := 0.1
const SHARDS_MAX := 23
const SHARD_LIFE := 2.0

## A canvas layer of the cross with its own blend, drawn through a callable.
class Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

static var _tall: Array = []          # outline of the upright star: [point (y up), direction from its centre, |angle|]
static var _wide: Array = []          # the crossbar's
const TALL_C := Vector2(0.0, -21.0)
const WIDE_C := Vector2(0.0, BAR_Y)

var phase := 1                        # +0x2fc: 1 grows, 2 stands, 3 thins out
var t := 0.0
var time := 0.0                       # +0x254
var v_up := 0.0                       # +0x1d0
var v_speed := 0.0
var v_down := 0.0                     # +0x1dc as a positive length
var v_width := 0.0                    # +0x1e0
var arm := 0.0                        # +0x21c
var arm_speed := 0.0
var aura := 0.0                       # +0x26c
var star := 0.0                       # +0x278 / +0x27c
var star_light := 0.0                 # +0x274
var sx := 1.0                         # +0x1e4: the star thins
var sy := 1.0                         # +0x1e8: and doubles its height
var bar_scale := 1.0                  # +0x228
var tall_alpha := 1.0                 # +0x1fb
var bar_alpha := 0.0                  # +0x22f
var release := false
var shards: Array = []                # {pos (y up), v, acc, rot, spin, scale, cell, t}
var _shard_t := 0.0
var _side := false
var blood := BloodEffect.Attractor.new()   # +0x2cc: draws in all blood of the stage while the cross grows and stands
var _hit: StageHit = null
var _tex: Array = []
var _layers: Array = []

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	life_max = GROW + HOLD + FADE + SHARD_LIFE
	_hit = _owner_hit()

func _ready() -> void:
	super._ready()
	blood.pos = position
	BloodEffect.attractors.append(blood)
	z_index = DrawOrder.layer_depth(5, 0.0)
	_outlines()
	for i in 4:
		_tex.append(DraculaFx.tex("sp01_0%d" % i))
	var seen := ShaderMaterial.new()
	seen.shader = load("res://characters/common/union/union_bloody_cross.gdshader")
	var add := DraculaFx.add_material()
	# back to front by their depths 24999.971 .. 25000.006
	for l in [[seen, _aura_wide], [null, _rim_wide], [seen, _aura_tall], [null, _rim_tall], [add, _cores], [add, _star], [null, _shards]]:
		var n := Layer.new()
		n.material = l[0]
		n.fn = l[1]
		n.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		add_child(n)
		_layers.append(n)

func request_release() -> void:
	release = true

func _drop_attractor() -> void:
	blood.active = false
	BloodEffect.attractors.erase(blood)

func _exit_tree() -> void:
	_drop_attractor()

# --- shapes (0x82511780, 0x82511a28) ---------------------------------------------------------------------------------------------------
static func _outlines() -> void:
	if not _tall.is_empty():
		return
	for i in POINTS:
		var q := i / 24
		var k := float(i % 24)
		var x: float = [k * 0.833333, 20.0 - k * 0.833333, -k * 0.833333, k * 0.833333 - 20.0][q]
		var y := pow(absf(x) - 20.0, 2.0) * (0.625 if q == 1 or q == 2 else -0.125)
		if absf(y) < 10.0:   # the waist follows an ellipse
			var w := sqrt(400.0 - y * y) * 0.8
			x = clampf(x, -w, w)
		_tall.append(_point(Vector2(x, y), TALL_C, false))
		var d: float = [k * 0.25 - 6.0, k * 0.25, 6.0 - k * 0.25, -k * 0.25][q]
		_wide.append(_point(Vector2(pow(absf(d) - 6.0, 2.0) * (2.77778 if q < 2 else -2.77778), d + BAR_Y), WIDE_C, true))

static func _point(p: Vector2, c: Vector2, wide: bool) -> Array:
	var n := (p - c).normalized()
	return [p, n, atan2(absf(n.x), absf(n.y) if wide else -n.y)]

## 0x82514fa0: the upright star cut to its present height and width.
func _cut_tall(p: Vector2) -> Vector2:
	var y := maxf(p.y - (UP - v_up), 0.0) if p.y >= 0.0 else minf(p.y + (DOWN - v_down), 0.0)
	return Vector2(clampf(p.x, -v_width, v_width), y)

func _cut_wide(p: Vector2) -> Vector2:   # 0x82515030
	return Vector2(signf(p.x) * maxf(absf(p.x) - (ARM - arm), 0.0), p.y)

func _tall_points() -> PackedVector2Array:
	var s := Vector2(sx, sy)
	var out := PackedVector2Array([_cut_tall(TALL_C * s)])
	for o in _tall:
		out.append(_cut_tall(o[0] * s))
	return out

func _wide_points() -> PackedVector2Array:
	var out := PackedVector2Array([WIDE_C])
	for o in _wide:
		out.append(_cut_wide(Vector2(o[0].x * bar_scale, o[0].y)))
	return out

## Aura outline and how far its picture is shifted: the points pushed out along their directions by a wave that runs round the cross once a second.
func _aura_points(wide: bool) -> Array:
	var base := _wide_points() if wide else _tall_points()
	var src: Array = _wide if wide else _tall
	var pts := PackedVector2Array([base[0]])
	var shift := PackedVector2Array([Vector2.ZERO])
	for i in POINTS:
		var p := base[i + 1]
		var n: Vector2 = src[i][1]
		var q: float = -src[i][2] * 20.0
		var off := 0.0
		var m := 0.0
		if wide:
			off = PI if i < 72 else 1.5 * PI
			m = sin(absf(p.x) * 0.01 * PI) * 2.0 + 1.0
		else:
			off = 0.0 if i < 48 else PI
			m = lerpf(12.0, 8.0, p.y * 0.004) if p.y > 0.0 else (p.y + 50.0) * 0.04
		m *= cos(time * PI + q + off) + 1.0
		if wide:
			pts.append(Vector2((aura * 0.15 + 1.0) * p.x + n.x * aura * m, (p.y - BAR_Y) * (aura + 1.0) + n.y * aura * m + BAR_Y))
		else:
			pts.append(Vector2((aura * 0.5 + 1.0) * p.x + n.x * aura * m, (aura * 0.1 + 1.0) * p.y + n.y * aura * m))
		shift.append(Vector2(sin(time * TAU + q), -sin(time * TAU + q + PI)) * 4.0)
	return [pts, shift]

# --- drawing --------------------------------------------------------------------------------------------------------------------------
static func _fan(l: Node2D, pts: PackedVector2Array, uvs: PackedVector2Array, col: Color, tex: Texture2D = null) -> void:   # y up -> screen
	var v := PackedVector2Array()
	for p in pts:
		v.append(Vector2(p.x, -p.y))
	var idx := PackedInt32Array()
	for i in POINTS:
		idx.append_array([0, i + 1, (i + 1) % POINTS + 1])
	RenderingServer.canvas_item_add_triangle_array(l.get_canvas_item(), idx, v, PackedColorArray([col]), uvs, PackedInt32Array(), PackedFloat32Array(), tex.get_rid() if tex != null else RID())

func _aura_wide(l: Node2D) -> void:
	if arm > 0.0 and bar_alpha > 0.0:
		var a := _aura_points(true)
		_fan(l, a[0], a[1], Color(RED, bar_alpha))

func _aura_tall(l: Node2D) -> void:
	if v_up > 0.0 and tall_alpha > 0.0:
		var a := _aura_points(false)
		_fan(l, a[0], a[1], Color(RED, tall_alpha))

func _rim(l: Node2D, wide: bool, strength: float) -> void:   # 0x82513758 / 0x82514598: a soft red line 3 px to either side of the aura's edge
	if phase < 2 or strength <= 0.0:
		return
	var pts: PackedVector2Array = _aura_points(wide)[0]
	var tips := [0, 47, 48, 95] if not wide else [23, 24, 71, 72]   # the points of the star have no width
	var side := PackedVector2Array()
	var cols := PackedColorArray()
	for i in POINTS:
		var a := pts[posmod(i - 1, POINTS) + 1]
		var b := pts[(i + 1) % POINTS + 1]
		side.append(Vector2.ZERO if i in tips else (b - a).normalized().orthogonal() * RIM_W)
		var s := strength
		if not wide and absf(pts[i + 1].y - BAR_Y) < 12.0:   # open where the bar crosses
			s *= absf(pts[i + 1].y - BAR_Y) / 12.0
		cols.append(Color(RIM, s * 64.0 / 255.0))
	var none := Color(RIM, 0.0)
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for i in POINTS:
		for q in [pts[i + 1] - side[i], pts[i + 1], pts[i + 1] + side[i]]:
			v.append(Vector2(q.x, -q.y))
		c.append_array([none, cols[i], none])
		var j := (i + 1) % POINTS
		idx.append_array([i * 3, i * 3 + 1, j * 3 + 1, i * 3, j * 3 + 1, j * 3, i * 3 + 1, i * 3 + 2, j * 3 + 2, i * 3 + 1, j * 3 + 2, j * 3 + 1])
	RenderingServer.canvas_item_add_triangle_array(l.get_canvas_item(), idx, v, c)

func _rim_wide(l: Node2D) -> void:
	_rim(l, true, aura)

func _rim_tall(l: Node2D) -> void:
	_rim(l, false, aura if phase == 2 else tall_alpha)

func _cores(l: Node2D) -> void:   # 0x82513ba8, 0x82513e38, 0x82512c50, 0x82512f40: a red gradient and running veins in each star
	if _tex.is_empty() or _tex[0] == null or _tex[1] == null:
		return
	var run := -SCROLL * time
	if arm > 0.0 and bar_alpha > 0.0:
		var p := _wide_points()
		var u0 := PackedVector2Array([Vector2(0.5, 0.0)])
		var u1 := PackedVector2Array([Vector2(0.0, run / 64.0)])
		for i in range(1, p.size()):
			u0.append(Vector2(1.0, p[i].x / 24.0))
			u1.append(Vector2((p[i].y - BAR_Y) / 64.0, (run + p[i].x * (1.0 if i <= 48 else -1.0)) / 64.0))
		_fan(l, p, u0, Color(1, 1, 1, bar_alpha), _tex[0])
		_fan(l, p, u1, Color(1, 1, 1, bar_alpha), _tex[1])
	if v_up > 0.0 and tall_alpha > 0.0:
		var p := _tall_points()
		var u0 := PackedVector2Array()
		var u1 := PackedVector2Array()
		for q in p:
			u0.append(Vector2(0.5 if q.x == 0.0 else (1.0 if q.x > 0.0 else 0.0), q.y / 24.0))
			u1.append(Vector2(q.x / 64.0, (run + q.y) / 64.0))
		_fan(l, p, u0, Color(1, 1, 1, tall_alpha), _tex[0])
		_fan(l, p, u1, Color(1, 1, 1, tall_alpha), _tex[1])

func _star(l: Node2D) -> void:   # 0x82514988: where the two cross, 64 x 64 px, bright in the middle only
	if _tex.is_empty() or _tex[3] == null or star <= 0.0 or star_light <= 0.0:
		return
	var c := Color(star_light, star_light, star_light)
	var h := 32.0 * star
	for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var o := Vector2(0.0, -BAR_Y)
		l.draw_primitive(PackedVector2Array([o, o + Vector2(q.x * h, 0), o + q * h, o + Vector2(0, q.y * h)]), PackedColorArray([c, Color.BLACK, Color.BLACK, Color.BLACK]),
			PackedVector2Array([Vector2(0.5, 0.5), Vector2(0.5 + q.x * 0.5, 0.5), Vector2(0.5, 0.5) + q * 0.5, Vector2(0.5, 0.5 + q.y * 0.5)]), _tex[3])

func _shards(l: Node2D) -> void:   # 0x82514c00
	if _tex.is_empty() or _tex[2] == null:
		return
	for s in shards:
		var a := clampf(s.t * 2.0, 0.0, 1.0) if s.t < 0.5 else clampf((SHARD_LIFE - s.t) * 3.33333, 0.0, 1.0)
		l.draw_set_transform(Vector2(s.pos.x, -s.pos.y), -s.rot, Vector2.ONE * s.scale)
		l.draw_texture_rect_region(_tex[2], Rect2(-16, -16, 32, 32), Rect2(32 * (s.cell % 4), 32 * (s.cell / 4), 32, 32), Color(1, 1, 1, a))
	l.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	pass   # the layers draw

# --- course (0x82510768) ----------------------------------------------------------------------------------------------------------------
func _life_step(dt: float) -> bool:
	t += dt
	time += dt
	match phase:
		1:
			blood.pos = position - Vector2(0.0, minf(v_up, BAR_Y))   # 0x825115d0
			if t >= GROW:
				phase = 2
				t = 0.0
				v_up = UP
				v_down = DOWN
				v_width = 20.0
				arm = ARM
				aura = 1.0
				star = 1.0
				star_light = 1.0
				bar_alpha = 1.0
			else:
				v_speed += RISE_ACC * dt
				v_up = minf(v_up + v_speed * dt, UP)
				v_down = minf(v_up * 0.2, DOWN)
				v_width = clampf(20.0 - sqrt((UP - v_up) * 1.6), 0.0, 20.0)
				if t > BAR_AT:
					bar_alpha = 1.0
					star_light = 1.0
					arm_speed += BAR_ACC * dt
					arm = minf(arm + arm_speed * dt, ARM)
					aura = clampf((t - BAR_AT) * 3.84615, 0.0, 1.0)
					star = aura
		2:
			_shard_t += dt
			while _shard_t > SHARD_EVERY:
				_shard_t -= SHARD_EVERY
				_add_shard()
			if t >= HOLD or release:
				phase = 3
				t = 0.0
				_drop_attractor()
		3:
			var f := clampf(t * 5.0, 0.0, 1.0)
			tall_alpha = 1.0 - f
			sx = 1.0 - f
			sy = 1.0 + f
			aura = clampf(1.0 - t * 10.0, 0.0, 1.0)
			bar_scale = aura
			bar_alpha = aura
			star_light = aura
	_step_shards(dt)
	for l in _layers:
		l.queue_redraw()
	return phase == 3 and t >= FADE and shards.is_empty()

func _add_shard() -> void:   # 0x82510e78: from the floor within 64 px of the cross's height, left and right in turn
	if shards.size() >= SHARDS_MAX or _hit == null:
		return
	_side = not _side
	var x := randf_range(0.0, 120.0) * (-1.0 if _side else 1.0)
	var px := int(position.x + x)
	var py := int(position.y)
	var up := _hit.floor_ofs(px, py, false, true)
	var down := 0.0
	if up < 0:
		var sum := up
		var n := 0
		while up != 0 and n < 4:
			py += up
			up = _hit.floor_ofs(px, py, false, true)
			sum += up
			n += 1
		if n == 4 or sum < -64:
			return
		down = float(sum)
	else:
		var h := _hit.ray_cast(Vector2(px, py), Vector2(px, py + 64), 3, true)
		if h == Vector2.INF:
			return
		down = h.y - py
	shards.append({"pos": Vector2(x, -down), "v": 0.0, "acc": randf_range(20.0, 120.0), "rot": randf_range(-TAU, TAU), "spin": randf_range(-PI / 2.0, PI / 2.0), "scale": randf_range(0.5, 0.7), "cell": randi() % 7, "t": 0.0})

func _step_shards(dt: float) -> void:   # 0x82511220
	for s in shards:
		s.v += s.acc * dt
		s.pos.y += s.v * dt
		s.rot += s.spin * dt
		s.t += dt
	shards = shards.filter(func(s): return s.t < SHARD_LIFE)

# --- hits -------------------------------------------------------------------------------------------------------------------------------
static func _box(l: float, top: float, r: float, b: float) -> Rect2:
	return Rect2(l, top, r - l, b - top)

func boxes() -> Array:   # 0x82515088, from the point
	if phase == 2:
		return [_box(-50, -165, 50, -135), _box(-115, -156, 115, -144), _box(-15, -275, 15, -150), _box(-21, -150, 21, -70), _box(-32, -70, 32, 0), _box(-20, 0, 20, 55)]
	if phase != 1:
		return []
	var out: Array = []
	if arm > 0.0:
		var a := clampf(arm * 0.01, 0.0, 1.0)
		if arm > 50.0:
			out.append(_box(50.0 - arm, -BAR_Y - 15.0 * a, arm - 50.0, -BAR_Y + 15.0 * a))
		var w := (aura * 0.15 + 1.0) * arm
		out.append(_box(-w, -BAR_Y - 6.0 * a, w, -BAR_Y + 6.0 * a))
	var v := clampf(v_up * 0.004, 0.0, 1.0)
	var k := aura * 0.1 + 1.0
	var m := maxf(v_up - 100.0, 0.0)
	var n := maxf(v_up - 180.0, 0.0)
	out.append(_box(-15.0 * v, -k * v_up, 15.0 * v, -m))
	if m > 0.0:
		out.append(_box(-21.0 * v, -m, 21.0 * v, -n))
	if n > 0.0:
		out.append(_box(-32.0 * v, -n, 32.0 * v, 0.0))
	out.append(_box(-20.0 * v, 0.0, 20.0 * v, k * v_down))
	return out

func regions() -> Array:
	return boxes().map(func(r): return Rect2(r.position + position, r.size))

## Every hit on an enemy (0x82510cc0 -> 0x82510548): a sparkle for the caster and one for the partner from the point of contact.
func apply_hits(shapes: Array) -> bool:
	var before := rehit_list.duplicate()
	var touched := super.apply_hits(shapes)
	for e in rehit_list:
		if rehit_list[e] <= before.get(e, 0.0) or not is_instance_valid(e) or not e.has_method("hurt_boxes"):
			continue
		var at: Vector2 = AlucardSpirit._aim_point(e)
		for h in e.hurt_boxes():
			var a: Variant = HitCheck.first(shapes, h)
			if a != null:
				at = HitCheck.contact_point(a, h)
				break
		for p in [owner_player, partner]:
			if p != null and is_instance_valid(p) and get_parent() != null:
				var s := AlucardSoulParticle.new()
				s.setup(at, p)
				s.set_meta(NetVisuals.LOCAL, true)
				get_parent().add_child(s)
	return touched
