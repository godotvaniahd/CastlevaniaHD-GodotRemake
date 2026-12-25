# Dracula form 3 S8 ray fan (object 0x824bbdb8, 0x194 bytes, vtable 0x821eb348, base (com00, 2); Load 0x824bc020, Init 0x824bc0b0, update 0x824bc768, spawn slot +0x14 0x824bc358);
# docs/enemies/DRA3.md "RE pass 4" item R (CONFIRMED from the listings). At Q = P + (0, -8): three p_com00 sprites (anims 0x25 / 0x20 / 0x12, scale 2, additive; part 2 alpha 0.7, switched
# off at its anim end), SE_WAZA_OB1 (0x1ce). Stage 0 (charge): a warning pair of step n every 0.0625 s while n < 8, at t > 2.0 s -> t = n = 0, stage 1. Stage 1: when t >= 0.1 n the ray pair of
# step n is made, n += 1; n = 8 -> stage 2 (parts 0 / 1 turn pi/16 per update in opposite directions during stages 1 / 2). Stage 2: parts' alpha = (1.7 - t) x 255; t >= 1.7 and no ray alive ->
# removed with its rays / warnings. Angles of step n: k = n x (3 pi / 4) / 7; a1 = 5 pi / 4 - k, a2 = -pi / 4 + k (y-up; a2 only while n < 7): 15 rays 19.3 deg apart. Power = the union
# formula p' = p + (p / 64 + 0.25) x ATK with the fan base power p = the owner ATK (0x82481d60 copies owner +0xa8, CONFIRMED RE pass 5). Rule 9: NOT breakable (no bit 8, no HP); the rays are not breakable either.
class_name DraculaRayFan extends CharlotteSpellObj

const COM := "res://assets/fx/common/com00"
const SPR8 := "res://assets/fx/skill/sp/sp08"
const SE_START := "SE_WAZA_OB1"
const SE_IMPACT := "SE_WAZA_OB2"
const WARN_EVERY := 0.0625
const CHARGE := 2.0
const STEP := 0.1
const FADE_END := 1.7
const WARN_LEN := 300.0
const RAY_LIFE := 1.2
const HIT_LIFE := 0.2
const SPARK_W := PI / 2.0   # global 0x8292a6a0 = 1.5708, set by the static initializer 0x828346d0 (`stfs [0x8292a6a0]`, RE pass 7 R; CONFIRMED)
const TICK := 1.0 / 60.0

var boss: Node = null
var atk := 0.0
var flags := 0x40000102
var stage := 0
var t := 0.0
var wn := 0           # warning step counter
var wt := 0.0
var n := 0            # ray step counter
var parts: Array = []
var alpha := 1.0
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var rays: Array = []
var warns: Array = []
var _rot := 0.0
var _acc := 0.0
var room_at: Callable = Callable()

static func union_power(p: float, atk_: float) -> float:   # the union power formula
	return p + (p / 64.0 + 0.25) * atk_

## angles of step n (radians, y-up, wrapped 0..2 pi): [a1] or [a1, a2]
static func step_angles(step: int) -> Array:
	var k := float(step) * (3.0 * PI / 4.0) / 7.0
	var out := [fposmod(5.0 * PI / 4.0 - k, TAU)]
	if step < 7:
		out.append(fposmod(-PI / 4.0 + k, TAU))
	return out

static func dir_of(a: float) -> Vector2:   # y-up angle -> screen direction
	return Vector2(cos(a), -sin(a))

func _ready() -> void:
	z_index = DrawOrder.FRONT
	var add := OpdLoader.make_material(COM, OpdLoader.BLEND_ADD)
	for i in 3:
		var an: int = [0x25, 0x20, 0x12][i]
		var p := make_part(COM, an, i < 2)
		p.spr.material = add
		p.spr.scale = Vector2(2, 2)
		if i == 2:
			p.spr.modulate.a = 0.7
		parts.append(p)
	SePlayer.play_cue(SE_START, position)

func hit_rects() -> Array:
	return []   # the fan itself has no region; its rays hurt

func _owner_gone() -> bool:
	return boss == null or not is_instance_valid(boss) or boss.get("removed") == true

func _spawn(n_: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n_)
	elif get_parent() != null:
		get_parent().add_child(n_)

func _warn(step: int) -> void:
	for a in step_angles(step):
		var w := DraculaRayFan.WarnLine.new()
		w.start_pt = position
		w.dir = dir_of(a)
		w.z_index = DrawOrder.FRONT
		warns.append(w)
		if get_parent() != null:
			get_parent().add_child(w)

func _ray(step: int) -> void:
	for a in step_angles(step):
		var r := DraculaRayFan.FanRay.new()
		r.boss = boss
		r.atk = atk
		r.flags = flags
		r.position = position
		r.angle = a
		r.is_solid = is_solid
		if boss != null and boss.get("hit") is StageHit:
			r.stage_hit = boss.get("hit")
		r.z_index = DrawOrder.EFFECT_ORTHO
		rays.append(r)
		_spawn(r)

func _live_rays() -> int:
	rays = rays.filter(func(r): return is_instance_valid(r) and not r.dead)
	return rays.size()

func step(dt: float) -> void:
	if _owner_gone():
		_clear()
		dead = true
		return
	for p in parts:
		tick_part(p, dt)
	var p2: Dictionary = parts[2]
	if p2.spr.visible and not p2.steps.is_empty() and p2.t >= _anim_len(p2):
		p2.spr.visible = false   # vt+0x20(0) once its anim has ended
	t += dt
	match stage:
		0:
			wt += dt
			while wn < 8 and wt >= WARN_EVERY * float(wn + 1) - 0.0001:
				_warn(wn)
				wn += 1
			if t > CHARGE:
				t = 0.0
				n = 0
				stage = 1
		1, 2:
			_acc += dt
			while _acc >= TICK:
				_acc -= TICK
				_rot = wrapf(_rot + PI / 16.0, -PI, PI)
			(parts[0].spr as Sprite2D).rotation = _rot
			(parts[1].spr as Sprite2D).rotation = -_rot
			if stage == 1:
				while n < 8 and t >= STEP * float(n):
					_ray(n)
					n += 1
				if n >= 8:
					stage = 2
			else:
				alpha = maxf(1.7 - t, 0.0)
				for p in parts:
					p.spr.modulate.a = alpha * (0.7 if p == parts[2] else 1.0)
				if t >= FADE_END and _live_rays() == 0:
					_clear()
					dead = true

func _anim_len(p: Dictionary) -> float:
	var total := 0.0
	for st in p.steps:
		total += float(st.dur)
	return total

func _clear() -> void:
	for w in warns:
		if is_instance_valid(w):
			w.queue_free()
	for r in rays:
		if is_instance_valid(r):
			r.queue_free()

func _exit_tree() -> void:
	_clear()

# ---- warning line 0x824be1f8
static var _spark_mats := {}

static func spark_material(row: int) -> ShaderMaterial:   # additive p_sp08 with the palette shifted by `row` on every texel
	if not _spark_mats.has(row):
		var m := OpdLoader.make_material(SPR8, OpdLoader.BLEND_ADD)
		if m != null:
			m.set_shader_parameter("shift_all", true)
			m.set_shader_parameter("palette_offset", row)
		_spark_mats[row] = m
	return _spark_mats[row]

class WarnLine extends Node2D:
	var start_pt := Vector2.ZERO
	var dir := Vector2.DOWN
	var st := 0
	var wt := 0.0
	var f := 0.0
	var a := 0.0

	func _ready() -> void:
		material = DraculaFx.add_material()
		position = start_pt

	func _physics_process(delta: float) -> void:
		var dt := minf(delta, Player.DT_MAX)
		wt += dt
		if st == 0:
			f = minf(2.0 * wt * wt, 1.0)
			a = f * 128.0
			if f >= 1.0:
				st = 1
				wt = 0.0
		else:
			a = (1.0 - wt * wt) * 128.0
			if wt >= 1.0:
				queue_free()
				return
		queue_redraw()

	func _draw() -> void:
		var tip := dir * WARN_LEN * f
		var c0 := Color8(0xff, 0x88, 0xff, 0)
		var c1 := Color8(0xff, 0xff, 0xff, int(clampf(a, 0.0, 255.0)))
		var c3 := Color8(0xff, 0x00, 0xff, 0)
		var n := Vector2(1, 1)
		draw_polygon(PackedVector2Array([Vector2.ZERO, tip, tip + n, n]), PackedColorArray([c0, c1, c1, c3]))

# ---- one ray 0x824bca80
class FanRay extends CharlotteSpellObj:
	var boss: Node = null
	var atk := 0.0
	var flags := 0x40000102
	var angle := 0.0                 # y-up
	var is_solid: Callable = Callable()
	var stage_hit: StageHit = null
	var q := Vector2.ZERO            # start (world)
	var e := Vector2.ZERO            # end (world)
	var rt := 0.0
	var impact: Dictionary = {}
	var impact_dead := false
	var normal_a := 0.0
	var sparks: Array = []           # {part, pos, vel}
	var _acc := 0.0
	var built := false

	func _ready() -> void:
		q = position
		_march()
		var add := OpdLoader.make_material(DraculaRayFan.SPR8, OpdLoader.BLEND_ADD)
		impact = make_part(DraculaRayFan.SPR8, 3, false)
		impact.spr.material = add
		impact.spr.modulate.a = 0.6
		impact.spr.rotation = normal_a
		for i in 8:
			var row: int = [0xd, 0xe, 0xf][randi() % 3]   # table 0x821c8150 -> 0x82483918 = a FRAME part (class 0x8223f810, list +0xc4): p_sp08 FRAME 13 / 14 / 15 (RE pass 8)
			var s := make_part(DraculaRayFan.SPR8, 0, false)
			s.steps = [{"frame": row, "dur": 1.0}]
			s.loop = true
			s.cur = -1
			_show(s, 0.0)
			s.spr.material = DraculaRayFan.spark_material(0)
			var sp := randf_range(16.0, 32.0)
			var ang := angle + PI + randf_range(-DraculaRayFan.SPARK_W * 0.5, DraculaRayFan.SPARK_W * 0.5)
			sparks.append({"part": s, "row": row, "pos": e, "vel": DraculaRayFan.dir_of(ang) * sp})
		impact.spr.position = e - q
		for s in sparks:
			s.part.spr.position = e - q
		SePlayer.play_cue(DraculaRayFan.SE_IMPACT, e)
		built = true

	func _solid(p: Vector2) -> bool:
		return is_solid.is_valid() and bool(is_solid.call(p))

	static func _blocks(t: int) -> bool:   # the march's stop test (0x8250ac98 state 0)
		return (t & 0xc0) != 0 or ((t & 2) != 0 and not ((t & 8) != 0 and (t & 1) == 0))

	static func _slope_angle(t: int) -> float:   # surface tilt of a slope tile (y-up): atan(1), atan(1/2), atan(1/4), mirrored by bit 4
		var kind := (t & 0xff) >> 6
		if kind == 0:
			return 0.0
		return (1.0 if (t & 4) != 0 else -1.0) * atan(1.0 / float([1, 2, 4][kind - 1]))

	## State 0 of 0x824bce28 (Dracula) and 0x8250ac98 (Aura Blast), the same code twice: 16 px steps on the major axis to the first blocking tile, then the exe's probes snap the end to the surface.
	## Sets e (end) and normal_a (the end sprite's angle, Godot y-down).
	func _march() -> void:
		e = q
		if stage_hit == null:
			_march_points()
			return
		var d := DraculaRayFan.dir_of(angle)
		var vertical := absf(cos(angle)) <= 1e-5
		var step_v := Vector2(0.0, 16.0 * signf(d.y))
		if not vertical:
			step_v = Vector2(16.0 * signf(d.x), 16.0 * d.y / absf(d.x))
			if absf(step_v.y) > 16.0:
				step_v = Vector2(16.0 * d.x / absf(d.y), 16.0 * signf(d.y))
		var at := q
		var t := 0
		for _i in 2048:   # the map border reads as solid, so the march always ends
			at += step_v
			t = stage_hit.tile_px(int(at.x), int(at.y))
			if _blocks(t):
				break
		var x := int(at.x)
		var y := int(at.y)
		var up := step_v.y <= 0.0
		var surface := 0.0   # y-up: 0 = floor, PI = ceiling, +-PI/2 = walls
		if vertical:
			e = Vector2(at.x, at.y + float(stage_hit.ceil_ofs(x, y, true) if up else stage_hit.floor_ofs(x, y, false, true)))
			surface = (PI if up else 0.0) + _slope_angle(t)
		else:
			var ofs := stage_hit.edge_l(x, y, true) if step_v.x <= 0.0 else stage_hit.edge_r(x, y, true)
			e = Vector2(at.x + ofs, at.y + float(ofs) / step_v.x * step_v.y)
			if (t & 0xc0) != 0:
				surface = (PI if (t & 2) != 0 else 0.0) + _slope_angle(t)
			elif _blocks(stage_hit.tile_px(int(e.x) - 1, int(e.y))) == _blocks(stage_hit.tile_px(int(e.x) + 1, int(e.y))):
				# both sides alike: a floor or ceiling, not a wall
				var v := stage_hit.ceil_ofs(x, y, true) if up else stage_hit.floor_ofs(x, y, false, true)
				e = Vector2(at.x + (float(v) / step_v.y * step_v.x if step_v.y != 0.0 else 0.0), at.y + v)
				surface = PI if up else 0.0
			else:
				surface = PI * 0.5 if step_v.x > 0.0 else -PI * 0.5
		normal_a = -surface

	func _march_points() -> void:   # without a stage grid (tests): 16 px steps to the first solid point, then bisected
		var d := DraculaRayFan.dir_of(angle)
		var prev := q
		var cur := q
		var dist := 0.0
		var hit := false
		while dist < 2400.0:
			dist += 16.0
			prev = cur
			cur = q + d * dist
			if _solid(cur):
				hit = true
				break
		if not hit:
			e = cur
		else:
			var lo := prev
			var hi := cur
			for i in 5:   # bisect to ~0.5 px
				var mid := (lo + hi) * 0.5
				if _solid(mid):
					hi = mid
				else:
					lo = mid
			e = hi
		var nrm := Vector2.ZERO
		for k in 8:
			var o := Vector2.from_angle(float(k) * PI / 4.0) * 6.0
			if not _solid(e + o - d * 2.0):
				nrm += o
		normal_a = (nrm.angle() + PI * 0.5) if nrm != Vector2.ZERO else 0.0

	func hit_rects() -> Array:
		if dead or rt > DraculaRayFan.HIT_LIFE:
			return []
		return [Rect2(q, Vector2.ZERO).expand(e).grow(1.0)]

	## 0x824bdd90 / 0x8250bb38: the beam while the ray's clock <= 0.2 s, and the end sprite's frame box whenever the frame has one.
	func shapes() -> Array:
		var out := []
		if dead:
			return out
		if rt <= DraculaRayFan.HIT_LIFE:
			var l := e - q
			if minf(absf(l.x), absf(l.y)) > 4.0:
				var n := Vector2(-l.y, l.x).normalized()
				out.append(HitQuad.new(PackedVector2Array([q + n, e + n, e - n, q - n])))
			else:
				out.append(Rect2(q, Vector2.ZERO).expand(e).grow(1.0))
		if not impact.is_empty() and impact.spr.visible and impact.cur >= 0 and impact.cur < impact.frames.size():
			var xf := Transform2D(impact.spr.rotation, impact.spr.scale, 0.0, e)
			for b in impact.frames[impact.cur].boxes:
				var r := Rect2(b.x, b.y, b.w, b.h)
				out.append(HitQuad.new(PackedVector2Array([xf * r.position, xf * Vector2(r.end.x, r.position.y), xf * r.end, xf * Vector2(r.position.x, r.end.y)])))
		return out

	func hits_rect(r: Rect2) -> bool:
		return shapes().any(func(s): return HitCheck.overlap(r, s))

	func step(dt: float) -> void:
		if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
			dead = true
			return
		rt += dt
		if rt > DraculaRayFan.RAY_LIFE:
			dead = true
			return
		if not impact.is_empty():
			tick_part(impact, dt)
			var tot := 0.0
			for st in impact.steps:
				tot += float(st.dur)
			if impact.t >= tot:
				impact.spr.visible = false
			else:
				var fc := float(maxi(impact.steps.size(), 1))
				var cur_step := 0
				var acc := 0.0
				for i in impact.steps.size():
					acc += float(impact.steps[i].dur)
					if impact.t < acc:
						cur_step = i
						break
				impact.spr.scale = Vector2.ONE * (1.0 + float(cur_step) / fc)
				if tot > 0.0:   # it turns from back along the ray to the surface over its anim
					impact.spr.rotation = lerp_angle(-(angle + PI * 0.5), normal_a, clampf(impact.t / tot, 0.0, 1.0))
		# 0x824bce28 state 1: the frame-part sparks move only while the impact anim plays; afterwards they stay where they stopped, shown, until the ray ends (1.2 s)
		var moving: bool = not impact.is_empty() and impact.spr.visible
		_acc += dt
		while _acc >= DraculaRayFan.TICK:
			_acc -= DraculaRayFan.TICK
			if moving:
				for s in sparks:
					s.pos += s.vel * DraculaRayFan.TICK
					s.vel *= 0.9
		for s in sparks:
			s.part.spr.position = s.pos - q
		queue_redraw()

	func _draw() -> void:
		var a := 1.0
		if rt > 0.2:
			a = maxf(1.0 - (rt - 0.2), 0.0)
		var d := (e - q)
		if d.length() < 0.5:
			return
		var nv := Vector2(-d.y, d.x).normalized()
		var c0 := Color8(0xff, 0xff, 0xff, int(0x88 * a))
		var c1 := Color8(0xff, 0x88, 0xff, int(0x44 * a))
		var c2 := Color8(0xff, 0x00, 0xff, int(0x44 * a))
		var l := e - q
		var o := Vector2.ZERO
		draw_polygon(PackedVector2Array([o, l, l + nv, o + nv]), PackedColorArray([c0, c1, c2, c0]))
		draw_polygon(PackedVector2Array([o, l, l - nv, o - nv]), PackedColorArray([c0, c1, c2, c0]))
