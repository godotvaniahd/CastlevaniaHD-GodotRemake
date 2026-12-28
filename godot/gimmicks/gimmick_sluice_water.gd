# sluiceWater (class 43): see gimmick_sluice.gd for the chain and gaps. Level 1 -> 0 over 5 s (0x821d8700 = 5), 0.3 s tail.
# Water volumes (docs/gimmicks/sluice.md "Water volumes"): load 0x823b54d0 fills two 16-byte rects from .rdata 0x821f9500..0x821f9570
# (CONFIRMED values): pool A x 1104..1392 y 1408..1568, lower room B x 1296..1712 y 1776..1904; collider update 0x823b5898 makes each
# a type 8 collider (point test 0x823c4300 mask 8, used by the Merman only). Record A carries the drain level (+0x100, 1 -> 0),
# record B the second value (+0x128, (t - base) * 0.2 clamped, 0 -> 1), the pool that fills. Water in a rect is the part under its
# surface y1 - level * (y1 - y0) (both CONFIRMED by the rect writer 0x823b6400).
# Drain time T = 5 s + the length of the waterfall "start" anim (+0x148 = +0x14c + 5; +0x14c = anim 3 length, 0x823b6298 via 0x823d3460):
# level = 1 - t / T, fill = (t - start length) x 0.2, both clamped 0..1 (update 0x823b5b60).
class_name GimmickSluiceWater extends Node2D
const DRAIN := 5.0
const FILL_RATE := 0.2     # 0x82103d38, (t - 0) * 0.2 (+0x128)
const POOL_A := Rect2(1104, 1408, 288, 160)
const POOL_B := Rect2(1296, 1776, 416, 128)
var state := 1
var t := 0.0
var level := 1.0           # +0x100
var fill := 0.0            # +0x128
var start_len := 0.5       # +0x14c: anim 3 "start" = 30 ticks; read from the OPD in _ready

static func add_to(so: Node, _o: Dictionary) -> GimmickSluiceWater:
	var w := GimmickSluiceWater.new()
	so.add_child(w)
	so.waters.append(w)
	return w

func message(on = null) -> void:
	if state == 1 and (on == null or bool(on)):
		state = 2   # drift pieces flagged to sink, SE_GM_WATER_NAGARE 0x19c loop
		t = 0.0
		_set_fall(A_START)   # +0x150 = 3, +0x15c splash off
		loop_h = SePlayer.play_loop(SE_NAGARE, FALL_POS)   # loop 0x19c at (0x530, 0x620)

# Surface y of a pool for a level 0..1 (full level = rect top).
static func surface(r: Rect2, lv: float) -> float:
	return r.end.y - lv * r.size.y

# Is world point p inside a water collider (type 8 box, mask 8 of 0x823c4300)?
# Edges count (a Merman standing on room B's floor y 1904 = the rect bottom is in water; INFERRED inclusive point test); an empty pool has none.
func is_water(p: Vector2) -> bool:
	return _in_pool(POOL_A, level, p) or _in_pool(POOL_B, fill, p)

# The Merman's volume pick 0x822e1ec0 / rect read 0x823772f0: the surface (rect top) of the volume holding p, NAN when none.
func water_top(p: Vector2) -> float:
	if _in_pool(POOL_A, level, p):
		return surface(POOL_A, level)
	if _in_pool(POOL_B, fill, p):
		return surface(POOL_B, fill)
	return NAN

static func _in_pool(r: Rect2, lv: float, p: Vector2) -> bool:
	return lv > 0.0 and p.x >= r.position.x and p.x <= r.end.x and p.y >= surface(r, lv) and p.y <= r.end.y

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	_emit(dt)
	_step_drift(dt)
	match state:
		2:
			t += dt
			_step_fall(dt)
			level = clampf(1.0 - t / (DRAIN + start_len), 0.0, 1.0)
			fill = clampf((t - start_len) * FILL_RATE, 0.0, 1.0)
			if fall_anim == A_START and _fall_done():
				_set_fall(A_LOOP)   # +0x150 = 4, splash (+0x15c) and the 0x823b6538 effect (+0x15d) on
				splash = true
				emitting = true
			if t >= DRAIN + start_len:
				state = 3; t = 0.0
				_set_fall(A_END)    # +0x150 = 8, splash off, SE stopped
				splash = false
				SePlayer.stop(loop_h)
				loop_h = null
		3:
			t += dt   # +0x15d effect off after 0.3 s (0x821c1240)
			if t >= 0.3:
				emitting = false
			_step_fall(dt)
			if fall_anim == A_END and _fall_done():
				_set_fall(-1)
				state = 4

# ---- look (V 2026-10-24: "the water is still not there"). p_hd_sluice0 anims wave0 (frames 3..10, 288x8, 7 ticks each = pool A width) and wave1
# (frames 11..18, 416x8, 5 ticks = pool B width) are the surface strips (CONFIRMED widths = pool widths); the body below the strip is the
# translucent constant-colour quad (BODY).
const SPR_DIR := "res://assets/gimmicks/sluice"
const BODY := Color(0.0, 68.0 / 255.0, 128.0 / 255.0, 76.0 / 255.0)   # constant-colour quad word 0x0044804c (draw 0x823b5db0 via 0x82474098): RGBA, low byte alpha = (0, 68, 128, 76) (sluice.md fix 8); the shader's alpha handling is INFERRED plain
const SE_NAGARE := 0x19c   # SE_GM_WATER_NAGARE loop at (0x530, 0x620)
const DRIFT_DIR := "res://assets/gimmicks/ahiru"
const DRIFT_ANIM := 3      # "hiyoko" (0x823b71b0: p_drift anim 3)
const DRIFT_COUNT := 3
var loop_h = null          # +0x170 loop SE handle
var drift: Array = []      # [Node2D holder, Duck]: the exe drift ducks (fix 9)
var _drift_frames: Array = []   # [[texture, offset]]
var _drift_anim: Array = []     # [[frame, dur ticks]]
var _strip_a: Sprite2D = null
var _strip_b: Sprite2D = null
var _frames: Array = []
var _clock := 0.0

# ---- gate waterfall (draw 0x823b5db0): parts 2 and 3 play anim +0x150 at (0x530, 0x620) = the gate; anim 3 "start", then 4 "loop2" while
# draining, 8 "end" after, then nothing (+0x154 = anim finished). During loop2 the quad is cut to the fall length +0x158 (v scaled the same,
# so the art is cropped, not stretched) and part 3 insets its u by 0.08 per side (0x821c5f20). Part 4 = anim 0 "shibuki" splash while +0x15c,
# part 5 = anim 9 "awa" foam while loop2, both at x 0x550 = 1360. Fall length and splash / foam y = pool B's current surface (CONFIRMED,
# 0x823b6400); the loop2 art is 336 px = gate 1568 .. B floor 1904.
const FALL_POS := Vector2(1328, 1568)
const SPLASH_X := 1360.0
const A_SHIBUKI := 0
const A_START := 3
const A_LOOP := 4
const A_END := 8
const A_AWA := 9
const UV_INSET := 0.08
var fall_anim := -1        # +0x150
var fall_tick := 0.0       # ticks into fall_anim
var splash := false        # +0x15c
var emitting := false      # +0x15d: the splash emitter 0x823b6538 (on from the end of the start anim to 0.3 s after the end anim starts)
var _emit_acc := 0.0
const SPLASH_RNG := Vector2(1360.0, 1568.0)
var _anims: Array = []     # OPD anims: [[frame, dur], ...]
var _offs: Array = []      # OPD frame ox/oy
var _all: Array = []       # OPD frame textures by index
var _fall_a: Sprite2D = null
var _fall_b: Sprite2D = null
var _splash_spr: Sprite2D = null
var _foam_spr: Sprite2D = null

# Splash emitter 0x823b6538 (docs/gimmicks/sluice.md "Splash emitter and particle class read"): one p_com00 smoke puff (anim 0x21, life 0.6 s) per 60 Hz frame while +0x15d.
# x = 1360 + a, a = rand(-30, 30); y = 1568 + fall length (+0x158) + rand(-5, 5); s0 = rand(1, 1.5), s1 = rand(1.5, 2.5); vy = rand(-30, 20); vx = rand(10, 60) with the sign of a;
# spin rate w = rand(-pi/2, pi/2) rad/s, the angle += w x age every frame; colour 0xffffffd0 (alpha 208 -> 0 linear). Layer 3, depth 65535 (0x823b6688; sluice.md "Reads 2026-12-05").
func _emit(dt: float) -> void:
	if not emitting:
		_emit_acc = 0.0
		return
	_emit_acc += dt * 60.0
	while _emit_acc >= 1.0:
		_emit_acc -= 1.0
		emit_particle()

func emit_particle(rng: RandomNumberGenerator = null) -> FxSprite:
	var r := rng if rng != null else _rng
	var a := r.randf_range(-30.0, 30.0)
	var b := r.randf_range(-5.0, 5.0)
	var s0 := r.randf_range(1.0, 1.5)
	var s1 := r.randf_range(1.5, 2.5)
	var vy := r.randf_range(-30.0, 20.0)
	var v := r.randf_range(10.0, 60.0)
	var w := r.randf_range(-PI / 2.0, PI / 2.0)
	var at := Vector2(SPLASH_RNG.x + a, SPLASH_RNG.y + fall_length() + b)
	var par := get_parent()
	var f := FxSprite.smoke(par if par != null else self, at, 0.6, s0, s1, 0.0, 208)   # outlives the gimmick: owned by the stage
	if f == null:
		return null
	f.vel = Vector2(v if a >= 0.0 else -v, vy)
	f.spin = w
	f.spin_accumulates = true   # fix 12
	f.set_meta("sluice_splash", true)
	f.z_index = DrawOrder.layer_depth(3, 65535.0)   # in front of the players (fix 11)
	return f

var _rng := RandomNumberGenerator.new()

func _set_fall(a: int) -> void:
	fall_anim = a
	fall_tick = 0.0

func _step_fall(dt: float) -> void:
	if fall_anim >= 0:
		fall_tick += dt * 60.0

func _anim_ticks(a: int) -> int:
	var n := 0
	if a >= 0 and a < _anims.size():
		for st in _anims[a]: n += int(st[1])
	return n

func _fall_done() -> bool:
	return fall_tick >= float(_anim_ticks(fall_anim) - 1)

# OPD frame index of anim a at tick tk (looping).
func _frame_at(a: int, tk: float) -> int:
	var total := _anim_ticks(a) - 1   # the clock 0x823d3330 wraps one tick early
	if total < 0:
		return -1
	var k := fmod(tk, float(total)) if total > 0 else 0.0
	for st in _anims[a]:
		k -= float(st[1])
		if k < 0.0:
			return int(st[0])
	return int(_anims[a][-1][0])

func fall_length() -> float:
	return clampf(surface(POOL_B, fill) - FALL_POS.y, 0.0, POOL_B.end.y - FALL_POS.y)

func _ready() -> void:
	z_index = DrawOrder.layer_depth(3, 0.0)   # strips / waterfall / splash / foam keep the sprite default layer 3, depth 0 (fix 10): behind enemies and players
	body_node = Node2D.new()   # the constant-colour quad 0x82474098: layer 3, depth [0x82923d9c] = 20262.152 (read 2026-11-16), colour word 0x0044804c
	body_node.z_index = DrawOrder.layer_depth(3, 20262.152)
	body_node.z_as_relative = false
	body_node.draw.connect(_draw_body)
	add_child(body_node)
	var data = JsonCache.read(SPR_DIR + "/object.json")
	if data == null:
		return
	var mat := OpdLoader.make_material(SPR_DIR)
	for i in range(3, 19):
		_frames.append(load(SPR_DIR + "/" + data.frames[i].png))
	for f in data.frames:
		_all.append(load(SPR_DIR + "/" + f.png) if f.png != null else null)
		_offs.append(Vector2(f.ox, f.oy))
	for a in data.anims:
		_anims.append(a.steps.map(func(st): return [int(st.frame), int(st.dur)]))
	start_len = (_anim_ticks(A_START) - 1) / 60.0
	_fall_a = Sprite2D.new()
	_fall_b = Sprite2D.new()
	_splash_spr = Sprite2D.new()
	_foam_spr = Sprite2D.new()
	for s in [_fall_a, _fall_b, _splash_spr, _foam_spr]:
		s.centered = false
		s.material = mat
		s.visible = false
		add_child(s)
	_strip_a = Sprite2D.new()
	_strip_b = Sprite2D.new()
	for s in [_strip_a, _strip_b]:
		s.centered = false
		s.material = mat
		add_child(s)
	_make_drift()
	move_child(body_node, -1)   # same z as the ducks: the translucent body quad is sorted after them and covers them (fix 13)

# Drift ducks (docs/gimmicks/sluice.md "Drift ducks RE": record 0x70, count 0x823b68f8, init 0x823b72c0, step 0x823b6a50, draw 0x823b71b0).
class Duck:
	var state := 1
	var timer := 0.0
	var visible := true
	var x := 0.0
	var y := 0.0
	var sink := false         # +0x20: set when the drain starts
	var land_y := 0.0         # +0x24
	var speed := 0.0          # +0x48
	var scale := 1.0          # +0x4c
	var rot := 0.0            # +0x50 (y-up sense)
	var spin := 0.0           # +0x54
	var creep := 0.25         # +0x58 = rand(0.2, 0.3) px per frame
	var bob_step := 0.5       # +0x5c = rand(0, 1)
	var bob := 0.0            # +0x60
	var dir := 0              # +0x64
	var anim_start := 0.0     # part time +0x6c = rand(0, length of anim 3), ticks (0x823b72c0, fix 14)

	# One step (dt = the frame time; the "per frame" terms of the exe run once per call). a_level / b_level = the pool levels (0..1).
	func step(dt: float, a_level: float, b_level: float) -> void:
		var a_surf := GimmickSluiceWater.surface(GimmickSluiceWater.POOL_A, a_level)
		var depth := maxf(GimmickSluiceWater.POOL_A.end.y - a_surf, 8.0)   # state 2 minimum 8 (0x821c0328)
		match state:
			1:
				y = a_surf + 4.0 * scale
				if sink:
					speed = 0.0
					state = 2
			2:
				var target := 1360.0
				var side := signf(target - x)
				speed += side * 3000.0 / depth * dt
				var nx := x + speed * dt
				if signf(target - nx) != side or nx == target:
					dir = 1 if nx > x else -1
					x = target
					state = 3
				else:
					x = nx
				y = a_surf + 4.0 * scale
			3:
				var d3 := maxf(GimmickSluiceWater.POOL_A.end.y - a_surf, 32.0)
				var v := (3000.0 - 80.0 * absf(1360.0 - x)) / d3 * dt
				var lo := 1328.0 + 0.6 * 16.0 * scale
				var hi := 1392.0 - 0.6 * 16.0 * scale
				if dir <= 0:
					x -= v
					if x < lo:
						dir = 1
				else:
					x += v
					if x > hi:
						dir = -1
				y = a_surf + 4.0 * scale
				if GimmickSluiceWater.POOL_A.end.y - a_surf < 1.0:
					spin = randf_range(PI / 4.0, PI / 2.0)
					if dir > 0:
						spin = -spin
					state = 4
			4:
				y += 260.0 * dt
				var b_surf := GimmickSluiceWater.surface(GimmickSluiceWater.POOL_B, b_level)
				if y >= b_surf:
					y = b_surf
					land_y = y
					timer = 0.0
					state = 5
				_spin_step(2.0 * spin * dt)
			5:
				timer += dt
				y = land_y + 4.0 * scale * minf(timer * 2.0, 1.0)
				bob += bob_step
				_spin_step(spin * dt)
				if timer * 2.0 >= 1.0:
					state = 6
			6:
				var turning := rot != 0.0
				if turning:
					bob = maxf(bob - 0.15, 0.0)
					var back := 1.5 * absf(spin) * dt
					rot = 0.0 if absf(rot) <= back else rot - signf(rot) * back
				else:
					bob -= 0.3
					if bob <= 0.0:
						bob = 0.0
						state = 7
				x += creep if spin < 0.0 else -creep
			_:
				pass

	func _spin_step(dr: float) -> void:   # rotation += dr, wrapped (fmod 2 pi), held at +-0.8 pi on the spin's side (0x828f8130 = 2.513)
		rot = fmod(rot + dr, TAU)
		var lim := 0.8 * PI
		if spin > 0.0 and rot > lim:
			rot = lim
		elif spin < 0.0 and rot < -lim:
			rot = -lim

func _duck_count(r: float) -> int:   # 0x823b68f8: weights 0.35 / 0.6 / 0.05
	return 1 if r < 0.35 else (2 if r < 0.95 else 3)

func _make_drift() -> void:
	if not FileAccess.file_exists(DRIFT_DIR + "/object.json"):
		return
	var d = JsonCache.read(DRIFT_DIR + "/object.json")
	if d == null:
		return
	var mat := OpdLoader.make_material(DRIFT_DIR)
	for st in d.anims[DRIFT_ANIM].steps:
		var f = d.frames[int(st.frame)]
		_drift_frames.append([load(DRIFT_DIR + "/" + f.png), Vector2(f.ox - f.px, f.oy - f.py)])
		_drift_anim.append([_drift_frames.size() - 1, int(st.dur)])
	var count := _duck_count(randf())
	for i in DRIFT_COUNT:
		var dk := Duck.new()
		dk.visible = i < count
		dk.scale = 2.0 if randf() <= 0.05 else 1.0
		dk.x = POOL_A.position.x + randf_range(0.2, 0.8) * POOL_A.size.x
		dk.y = surface(POOL_A, level) + 4.0 * dk.scale
		dk.creep = randf_range(0.2, 0.3)
		dk.bob_step = randf()
		dk.anim_start = randf() * float(_drift_ticks())
		var holder := Node2D.new()
		holder.z_index = DrawOrder.layer_depth(3, 20262.145 + 0.001 * i)
		holder.z_as_relative = false
		var s := Sprite2D.new()
		s.centered = false
		s.material = mat
		holder.add_child(s)
		add_child(holder)
		drift.append([holder, dk])

func _step_drift(dt: float) -> void:
	for dr in drift:
		var dk: Duck = dr[1]
		if state >= 2:
			dk.sink = true
		dk.step(dt, level, fill)

func _drift_ticks() -> int:   # length of the duck anim
	var total := 0
	for a in _drift_anim: total += a[1]
	return maxi(total - 1, 1)   # 0x823d3330 / 0x823d3460

func _update_drift() -> void:
	if _drift_anim.is_empty():
		return
	var total := _drift_ticks()
	for dr in drift:
		var h: Node2D = dr[0]
		var dk: Duck = dr[1]
		h.visible = dk.visible
		var k := fmod(_clock * 60.0 + dk.anim_start, float(total))   # anim 3 looping from a random time
		var fi := 0
		for a in _drift_anim:
			k -= a[1]
			if k < 0.0:
				fi = a[0]
				break
		var s: Sprite2D = h.get_child(0)
		s.texture = _drift_frames[fi][0]
		s.position = _drift_frames[fi][1]
		h.scale = Vector2(dk.scale, dk.scale)
		h.rotation = -dk.rot   # y-up part rotation -> Godot's y-down sense
		h.position = Vector2(int(dk.x), int(dk.y + dk.bob))

func _exit_tree() -> void:
	SePlayer.stop(loop_h)
	loop_h = null

func _process(dt: float) -> void:
	_clock += dt
	_update_drift()
	if _strip_a != null and not _frames.is_empty():
		_strip_a.texture = _frames[int(_clock * 60.0 / 7.0) % 8]
		_strip_b.texture = _frames[8 + int(_clock * 60.0 / 5.0) % 8]
		_strip_a.position = Vector2(POOL_A.position.x, surface(POOL_A, level))
		_strip_b.position = Vector2(POOL_B.position.x, surface(POOL_B, fill))
		_strip_a.visible = level > 0.0
		_strip_b.visible = fill > 0.0
	if _fall_a != null:
		_draw_fall()
	if body_node != null:
		body_node.queue_redraw()

func _show(s: Sprite2D, a: int, tk: float, pos: Vector2) -> int:
	var f := _frame_at(a, tk)
	s.visible = f >= 0 and _all[f] != null
	if s.visible:
		s.texture = _all[f]
		s.position = pos + _offs[f]
	return f

func _draw_fall() -> void:
	var on := fall_anim >= 0
	var tk := fall_tick if fall_anim == A_LOOP else minf(fall_tick, float(_anim_ticks(fall_anim)) - 0.01)
	for s in [_fall_a, _fall_b]:
		s.visible = false
		s.region_enabled = false
		s.scale = Vector2.ONE
	if on:
		var f := _show(_fall_a, fall_anim, tk, FALL_POS)
		if fall_anim == A_LOOP and f >= 0 and _fall_a.visible:
			var w := float(_fall_a.texture.get_width())
			var fl := fall_length()
			_fall_a.region_enabled = true
			_fall_a.region_rect = Rect2(0, 0, w, fl)
			_show(_fall_b, fall_anim, tk, FALL_POS)
			_fall_b.region_enabled = true
			_fall_b.region_rect = Rect2(w * UV_INSET, 0, w * (1.0 - 2.0 * UV_INSET), fl)
			_fall_b.scale = Vector2(1.0 / (1.0 - 2.0 * UV_INSET), 1.0)
		elif f >= 0:
			_show(_fall_b, fall_anim, tk, FALL_POS)
	var y := surface(POOL_B, fill)
	_splash_spr.visible = false
	_foam_spr.visible = false
	if splash:
		_show(_splash_spr, A_SHIBUKI, _clock * 60.0, Vector2(SPLASH_X, y))
	if fall_anim == A_LOOP:
		_show(_foam_spr, A_AWA, _clock * 60.0, Vector2(SPLASH_X, y))

var body_node: Node2D = null

func _draw_body() -> void:
	for p in [[POOL_A, level], [POOL_B, fill]]:
		var r: Rect2 = p[0]
		var sy := surface(r, p[1])
		if p[1] > 0.0 and r.end.y - sy - 8.0 > 0.0:
			body_node.draw_rect(Rect2(r.position.x, sy + 8.0, r.size.x, r.end.y - sy - 8.0), BODY)
