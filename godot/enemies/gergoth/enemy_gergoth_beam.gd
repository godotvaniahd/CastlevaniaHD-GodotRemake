# Gergoth's laser = the beam object (ctor 0x824e0398, vtable 0x821ec8e0; docs/enemies/gergoth.md "Beam object", "Beam draw", "Beam charge effect").
# Also borrowed by Dracula form 2 (x1dr01 S5). Same shot interface as the other enemy shots (harmful, dead, atk, flags, hit_rects()).
# CONFIRMED (RE 2026-11-14, decompile + vmx listings, read with a symbolic run of each draw path):
#  states (+0x1068, update 0x824e0b88 -> 0x824e18c8): 1 charge (start 0x824e1558), 2 fire (0x824e1620; one update: timer 3, SE_BS_GEGOS_DEATHBEAM),
#  3 grow (timer 3 -> 2 at 2/s), 4 hold (clock +0x168; ends itself after 5.0 s), 5 fade (0x824e16e0; timer -> 0 at 2/s), 6 after-glow (2.0 s), 7 off.
#  The strip (0x824e3d20) is rebuilt every update of states 2..5 from C = start + 32 d and VERTICAL offsets (0, +-hw): hw = 71 (state 2),
#  24 x timer - 1 (states 3 / 5), 48 (state 4); collision quad (C - (0, hw), C + (0, hw), + 4096 d), registered (vt+0x78 0x824e1250) only while
#  +0x1c4 is set = from the end of the grow (state 4) and in the fade: the 0.5 s grow does not hurt. No wall clipping: the length is always 4096
#  (the wall trace 0x824e4310 runs only for a zero-width strip); the whole strip is skipped for an update when both of its ends are inside terrain.
#  Draw (vt+0x24 0x824e10c0, all quads additive 0x82931b60, dchd_default, white): visual scale s = (hw + 1) / 24 (= the timer in states 3 / 5).
#  - main pass 0x824e2788 (alpha 1, layer 5): cap es10_00 (32 x 64) from C - 32 d, 32 s long, 64 s high; body es10_01 (16 x 48) from
#    M = C + 32 (s - 1) d, (n - 1) x 16 long (n = (4096 + 32 (s - 1) d.x) / 16), 48 s high; rims es10_02 (16 x 8) at M +- 24 s along the normal,
#    4080 long, 8 s outward (texture row 7 inside, row 0 outside).
#  - pass 0x824e7d60 (alpha 0xc0): the same cap (layer 3) and body (layer 5); pass 0x824e6f18 (alpha 0x20, layer 3): cap 88 s and body 72 s high.
#  - streaks 0x824e4538: es10_03 (64 x 64, wraps) strip from M, 65 x 64 px, +-hw high, u scrolled by the phase +0x1060 (+= 5 dt, wrapped to [0, 1));
#    muzzle patch from M back 24 s, +-hw high, es10_03 masked by es10_mask (dchd_mask: rounded toward the mouth).
#  - charge (state 1): the p_es10 anim 0 sprite at the charge point Q, scale c (+0x1c0: += dt, max 2; normal blend, layer 3); every update an
#    additive p_es10 anim 0 effect at Q (rotation frand(-pi/4, pi/4), scale c, fades over frand(0.125, 0.3) s, layer 5, 0x824e8b90); 32 particles
#    (0x824e5760) = p_es10 frame 6, each spawned once at frand(0, 1) s at Q + (+-frand(100, 300), +-frand(100, 300)), orbiting in 3D (three angles
#    frand(-pi, pi), each += pi/2 per s) while the offset shrinks by (1 - k)^2, k = frand(1, 2) x age / 2; arrival (distance < 32 c) bumps c.
#    Gergoth's laser also sets +0x189: a thin harmless strip during the charge (C = start + 32 (1 - c / 2) d, hw = 0.5 + 2 x charge time).
#  - after-glow (state 6, 0x824e6068 / draw 0x824e66f0): 3 x 64 es10_04 sparkle quads along the beam that fly on along d and fade.
# INFERRED (named in the doc): the start sprite's anim loop, the k < 0 lane order of the streak UVs (both
# facings drawn alike here), the after-glow update's two unused randoms.
class_name EnemyGergothBeam extends EnemyProjectile

const LEN := 4096.0        # 0x821c661c / 0x821f91c0
const GROW_T := 0.5
const HOLD_T := 70.0 / 60.0   # Gergoth's stop call: anim 0x25 / 0x30 reaches step 2 (10 + 60 ticks) after the shot
const FADE_T := 1.0
const LIFE := HOLD_T + FADE_T
const HW_START := 71.0
const HW_FULL := 48.0
const OWN_HOLD := 5.0      # 0x821d8700: the beam's own end of state 4
const AFTER_T := 2.0
const CELL := 24.0         # hit sample box size / spacing
const TEX := "res://assets/fx/es10/"
const SPR := "res://assets/fx/skill/es/es10"
const SE_FIRE := "SE_BS_GEGOS_DEATHBEAM"   # 0x821ec8c0, played in state 2, stopped at the end of the fade
const MASK_SHADER := preload("res://enemies/gergoth/gergoth_beam_mask.gdshader")
enum { S_CHARGE = 1, S_FIRE, S_GROW, S_HOLD, S_FADE, S_AFTER, S_OFF }

var dir := Vector2.RIGHT   # +0x19c
var k := 1                 # +0x164 != 0 -> +1 (2 = facing +x for Gergoth and Dracula), 0 -> -1
var flags := 0x40000001
var player_rehit := 2.0    # 0x824e1338
# harmful: +0x1c4 (collision registered)
var hold_t := HOLD_T       # owner's stop this long after the shot (Gergoth 70 ticks); < 0: none (Dracula calls stop() itself)
var trace_charge := false  # +0x189
# is_solid: terrain test for the both-ends-inside skip (0x823c31d8); optional
var charge_pt := Vector2.ZERO          # Q = +0x1a8

var state := S_FIRE        # a beam added without start_charge() fires on its first update
var age := 0.0             # time since the shot (state 2)
var stop_age := -1.0       # age at stop() (tests / owners)
var v := 0.0               # timer +0x184
var clock := 0.0           # +0x168
var c := 0.0               # +0x1c0 (charge scale)
var u := 0.0               # +0x1bc (charge time)
var ph := 0.0              # +0x1060
var grew := false          # +0x1cd
var charging := false      # +0x1cc
# strip record of this update (+0x1e0 / +0x5e0 / +0x604 / +0x1d4)
var rec_on := false
var rec_c := Vector2.ZERO
var rec_hw := 0.0          # signed vertical offset of the strip ends
var s := 0.0               # visual scale +0x1f0 / +0x5f0
var parts: Array = []      # charge particles
var after: Array = []      # after-glow sparkles
var after_dy := [0.0, 0.0, 0.0]   # +0x1024 / +0x1028 (pass 0 none)
var rng := RandomNumberGenerator.new()

var _tex := {}
var _front: Node2D
var _back: Node2D
var _muzzle: Node2D
var _plow: Node2D
var _pfront: Node2D
var _start_spr: AnimatedSprite2D
var _sf_glow: SpriteFrames
var _mat_add: Material
var _mat_norm: Material
var _p_tex: Texture2D
var _p_off := Vector2.ZERO
var _snd = null

func _init() -> void:   # (not _ready: tests and owners call start_charge() before the node enters the tree)
	harmful = false
	z_index = 0
	z_as_relative = false
	for n in ["es10_00", "es10_01", "es10_02", "es10_03", "es10_04", "es10_mask"]:
		_tex[n] = OpdLoader.held(TEX + n + ".png") if ResourceLoader.exists(TEX + n + ".png") else null
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_front = _layer(DrawOrder.FRONT, add, _draw_front)
	_back = _layer(DrawOrder.ENEMY_BACK, add, _draw_back)   # layer 3, depth slot x 0.001: behind every sprite of layer 3
	var mm := ShaderMaterial.new()
	mm.shader = MASK_SHADER
	mm.set_shader_parameter("streaks", _tex["es10_03"])
	_muzzle = _layer(DrawOrder.FRONT, mm, _draw_muzzle)
	if FileAccess.file_exists(SPR + "/object.json"):
		_mat_norm = OpdLoader.make_material(SPR)
		_mat_add = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		_sf_glow = OpdLoader.load_object(SPR)
		var sf := OpdLoader.load_object(SPR)
		_p_tex = sf.get_frame_texture("a000", 2)   # frame 6 (anim 0 = frames 4, 5, 6)
		_p_off = sf.get_meta("offsets")["a000"][2]
		_start_spr = StepSprite.new()
		_start_spr.sprite_frames = sf
		_start_spr.material = _mat_norm
		_start_spr.centered = false
		_start_spr.z_as_relative = false
		_start_spr.z_index = DrawOrder.ENEMY_LOW   # layer 3, depth slot x 0.001 + 65.536 + 5000
		_start_spr.visible = false
		_start_spr.frame_changed.connect(func(): _start_spr.offset = sf.get_meta("offsets")["a000"][_start_spr.frame])
		add_child(_start_spr)
		_start_spr.play("a000")
		_start_spr.offset = sf.get_meta("offsets")["a000"][0]
	_plow = _layer(DrawOrder.ENEMY_LOW, _mat_norm, _draw_parts.bind(false))
	_pfront = _layer(DrawOrder.FRONT, _mat_norm, _draw_parts.bind(true))
	for i in 32:
		parts.append({"on": false, "done": false, "hit": false, "wait": 0.0, "age": 0.0, "f": 1.0, "o": Vector2.ZERO,
			"ang": Vector3.ZERO, "pos": Vector2.ZERO, "a": 0.0, "sc": 0.4, "front": true})

func _layer(z: int, mat: Material, cb: Callable) -> Node2D:
	var n := Node2D.new()
	n.z_as_relative = false
	n.z_index = z
	n.material = mat
	n.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	n.draw.connect(cb)
	add_child(n)
	return n

# ---- owner calls (0x824e1558 start, 0x824e1620 fire, 0x824e16e0 stop)
func start_charge() -> void:
	state = S_CHARGE
	charging = true
	c = 0.0
	u = 0.0
	v = 0.0
	clock = 0.0
	age = 0.0
	harmful = false
	charge_pt = position
	after.clear()
	for p in parts:   # 0x824e5680: every particle off, its own start delay frand(0, 1)
		p.on = false
		p.done = false
		p.wait = rng.randf_range(0.0, 1.0)

func fire() -> void:
	if state != S_CHARGE:
		return
	state = S_FIRE
	v = 0.0
	u = 0.0
	c = 0.0
	charging = false
	for p in parts:
		p.on = false

# 0x824e16e0: the fade (state 5) starts now from the current timer; a charging beam (timer 0) ends at once without hurting.
func stop() -> void:
	if dead or state >= S_FADE:
		return
	state = S_FADE
	charging = false
	clock = 0.0
	stop_age = age

func cancel() -> void:   # removed with its owner (the destructor frees +0xf420; Gergoth's body is never removed, so only tests / stage exit)
	_end()

func _end() -> void:
	harmful = false
	dead = true
	visible = false
	if _snd != null:
		SePlayer.stop(_snd)
		_snd = null
	queue_free()

# collision half width now (|vertical offset| of the strip ends)
func half_width() -> float:
	match state:
		S_FIRE:
			return HW_START
		S_GROW, S_FADE:
			return absf(24.0 * v - 1.0)
		S_HOLD:
			return HW_FULL
	return 0.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	ph = fposmod(ph + 5.0 * dt, 1.0)   # 0x824e0b88: +0x1060 += 5 dt, wrapped
	if state <= S_FADE:
		rec_on = false
	if state >= S_FIRE and state <= S_FADE:
		age += dt
	match state:
		S_CHARGE:
			c = minf(c + dt, 2.0)
			u += dt
			_charge_step(dt)
			if trace_charge:
				_trace(position + dir * (32.0 * (1.0 - 0.5 * c)), 0.5 + 2.0 * u)
		S_FIRE:
			v = 3.0
			_trace(position + dir * 32.0, HW_START)
			state = S_GROW
			_snd = SePlayer.enemy_loop_cue(self, SE_FIRE, position, true)   # 0x82599468: no point, full level everywhere
		S_GROW:
			v = maxf(v - 2.0 * dt, 2.0)
			_trace(position + dir * 32.0, 24.0 * v - 1.0)
			grew = true
			if v <= 2.0:
				clock = 0.0
				harmful = true
				state = S_HOLD
		S_HOLD:
			clock += dt
			_trace(position + dir * 32.0, HW_FULL)
			if clock > OWN_HOLD or (hold_t >= 0.0 and age >= hold_t):
				state = S_FADE
				clock = 0.0
		S_FADE:
			harmful = true
			v -= 2.0 * dt
			if v < 1e-5:
				v = 0.0
				clock = 0.0
				state = S_AFTER
				harmful = false
				after.clear()
				if _snd != null:
					SePlayer.stop(_snd)
					_snd = null
			else:
				_trace(position + dir * 32.0, 24.0 * v - 1.0)
		S_AFTER:
			clock += dt
			if clock > AFTER_T:
				state = S_OFF
				_end()
				return
			if grew:
				_after_step(dt)
	if _start_spr != null:
		_start_spr.visible = state == S_CHARGE
		if state == S_CHARGE:
			_start_spr.position = charge_pt - position
			_start_spr.scale = Vector2.ONE * c
	if state == S_CHARGE and _sf_glow != null and get_parent() != null:   # 0x824e8b90 every update of the charge (+0x1064 resets to 0.01 < one update)
		var g := FxSprite.spawn_from(get_parent(), _sf_glow, _mat_add, 0, charge_pt, true)
		if g != null:
			g.rotation = rng.randf_range(-PI / 4.0, PI / 4.0)
			g.scale = Vector2.ONE * c
			g.life = rng.randf_range(0.125, 0.3)
			g.fade_out = true
			g.z_as_relative = false
			g.z_index = DrawOrder.FRONT
	for n in [_front, _back, _muzzle, _plow, _pfront]:
		if n != null:
			n.queue_redraw()

# 0x824e3d20: strip ends A = C - (0, hw), B = C + (0, hw) (vertical), skipped when both are in terrain
func _trace(cc: Vector2, hw: float) -> void:
	if is_solid.is_valid() and is_solid.call(cc - Vector2(0, hw)) and is_solid.call(cc + Vector2(0, hw)):
		return
	rec_on = true
	rec_c = cc
	rec_hw = hw
	s = (absf(hw) + 1.0) / 24.0   # (|B.y - A.y| x 0.5 + 1) x 0.0416667

func _rand_sign() -> float:
	return -1.0 if rng.randi_range(0, 9) < 5 else 1.0

# 0x824e5760: charge particles
func _charge_step(dt: float) -> void:
	for p in parts:
		if not p.on:
			if charging:
				p.wait -= dt
				if p.wait < 0.0:
					p.age = 0.0
					p.on = true
					p.o = Vector2(_rand_sign() * rng.randf_range(100.0, 300.0), _rand_sign() * rng.randf_range(100.0, 300.0))
					p.pos = charge_pt + p.o
					p.sc = 0.5
					p.ang = Vector3(rng.randf_range(-PI, PI), rng.randf_range(-PI, PI), rng.randf_range(-PI, PI))
					p.a = 0.0
					p.f = rng.randf_range(1.0, 2.0)
					p.hit = false
			continue
		if p.done:
			continue
		p.age += dt
		var a: float = 255.0 if p.age >= 0.5 else minf(p.age * 510.0, 255.0)
		var pr: float = p.f * p.age * 0.5
		var dist: float = (p.pos - charge_pt).length()
		if p.hit or c * 32.0 <= dist:
			if pr > 1.0:
				p.done = true
				a = 0.0
				pr = 1.0
			elif p.hit:
				a = (1.0 - pr) * 255.0
		else:
			p.hit = true
			if c == 0.0:
				c = 0.1
			c += 0.03125
			if c > 1.0:
				c = 1.0
		# Radius uses the new age, but the angle increment belongs to the next tick.
		var w: float = (1.0 - pr) * (1.0 - pr)
		var q: Vector3 = _rot(p.ang, Vector3(p.o.x * w, p.o.y * w, 0.0))
		var st: float = dt * PI * 0.5
		p.ang = Vector3(wrapf(p.ang.x + st, -PI, PI), wrapf(p.ang.y + st, -PI, PI), wrapf(p.ang.z + st, -PI, PI))
		p.pos = charge_pt + Vector2(q.x, q.y)
		var zf := q.z / 150.0
		if zf < -0.25:
			zf = -0.25
			p.front = false
		if zf > 1.0:
			zf = 1.0
			p.front = true
		p.sc = (1.0 - 0.5 * pr) * (zf + 0.5)
		p.a = a

## Apply Y, then Z, then X to obtain the orbit position and depth for drawing.
func _rot(an: Vector3, o: Vector3) -> Vector3:
	var cy := cos(an.y)
	var sy := sin(an.y)
	var p := Vector3(cy * o.x + sy * o.z, o.y, -sy * o.x + cy * o.z)
	var cz := cos(an.z)
	var sz := sin(an.z)
	p = Vector3(cz * p.x - sz * p.y, sz * p.x + cz * p.y, p.z)
	var cx := cos(an.x)
	var sx := sin(an.x)
	return Vector3(p.x, cx * p.y - sx * p.z, sx * p.y + cx * p.z)

# 0x824e6068: after-glow (state 6): first update spawns 3 passes x (4096 / 64) sparkles, then moves and fades them
func _after_step(dt: float) -> void:
	if after.is_empty():
		var n := int(LEN / 64.0)
		var d := dir.normalized()
		for pass_i in 3:
			for i in n:
				rng.randf_range(-32.0, 32.0)   # drawn and unused (0x824e64e0)
				var sp := rng.randf_range(0.25, 0.3) * 720.0
				var fi := float(i) / float(n)
				var e := {"pass": pass_i, "pos": rec_c + d * (64.0 * i), "vel": d * sp, "age": 0.0, "fr": 0.5 + 2.0 * fi}
				e["life"] = 0.25 * fi + rng.randf_range(0.5, 1.0)   # +0x18
				e["acc"] = rng.randf_range(-60.0, -30.0)            # +0x10
				e["j24"] = rng.randf_range(0.0, 16.0)               # +0x24
				e["j28"] = rng.randf_range(0.0, 16.0)               # +0x28
				e["jerk"] = rng.randf_range(0.25, 1.0)              # +0x2c
				after.append(e)
		after_dy = [0.0, rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0)]
		return
	for e in after:
		if e.age > e.life:
			continue
		var sp: float = maxf(e.vel.length() + e.acc * dt, 0.0)
		e.acc -= e.jerk * dt * 720.0
		rng.randf_range(0.1, 1.0)
		rng.randf_range(0.1, 1.0)
		e.vel = e.vel.normalized() * sp if e.vel.length() > 0.0 else Vector2.ZERO
		e.pos += e.vel * dt
		e.age += dt
		e.fr = maxf((e.life - e.age) / e.life, 0.0)

# ---- drawing (local beam frame: x along d from the origin, y = the upper normal, y up)
# local frame: +x along d, +y = the upper normal (k = +1: (d.y, -d.x); k = -1: (-d.y, d.x)), the exe's roll matrix of +0x16c
# (a = acos(d.x k), negated when d.y k > 0) with its x axis mirrored for k = -1
func _begin(ci: CanvasItem, origin_world: Vector2) -> void:
	var d := dir.normalized()
	ci.draw_set_transform(origin_world - position, atan2(d.y, d.x), Vector2(1.0, -1.0 if k > 0 else 1.0))

func _quad(ci: CanvasItem, tex: Texture2D, x0: float, x1: float, y0: float, y1: float, u0: float, u1: float, v_top: float, v_bot: float, col: Color) -> void:
	if tex == null:
		return
	var pts := PackedVector2Array([Vector2(x0, y1), Vector2(x1, y1), Vector2(x1, y0), Vector2(x0, y0)])
	var uvs := PackedVector2Array([Vector2(u0, v_top), Vector2(u1, v_top), Vector2(u1, v_bot), Vector2(u0, v_bot)])
	ci.draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs, tex)

func _strip_vis() -> bool:
	return rec_on   # cleared at the head of every update of states 1..5; the update that enters state 6 cleared it and drew no new one

func _body_len() -> float:
	var n := (LEN + 32.0 * (s - 1.0) * dir.normalized().x) / 16.0
	return maxf(n - 1.0, 0.0) * 16.0

func _draw_front() -> void:
	if not _strip_vis() or state == S_OFF:
		_draw_after(_front)
		return
	var d := dir.normalized()
	var m := rec_c + d * (32.0 * (s - 1.0))
	var lb := _body_len()
	var nb := lb / 16.0 + 1.0
	# main pass: cap, body, rims
	_begin(_front, rec_c - d * 32.0)
	_quad(_front, _tex["es10_00"], 0.0, 32.0 * s, -32.0 * s, 32.0 * s, 0.0, 1.0, 0.0, 1.0, Color.WHITE)
	_begin(_front, m)
	_quad(_front, _tex["es10_01"], 0.0, lb, -24.0 * s, 24.0 * s, nb, 1.0, 0.0, 1.0, Color.WHITE)
	_quad(_front, _tex["es10_01"], 0.0, lb, -24.0 * s, 24.0 * s, nb, 1.0, 0.0, 1.0, Color(1, 1, 1, 192.0 / 255.0))   # 0x824e7d60 body (layer 5)
	if rec_on:   # the rim list +0x604 is rebuilt each update and emptied by vt+0x78
		var hh := absf(rec_hw) + 1.0
		var le := 16.0 * (LEN / 16.0 - 1.0)
		_quad(_front, _tex["es10_02"], 0.0, le, hh, hh + 8.0 * s, 0.0, LEN / 16.0, 0.0, 1.0, Color.WHITE)
		_quad(_front, _tex["es10_02"], 0.0, le, -hh - 8.0 * s, -hh, 0.0, LEN / 16.0, 1.0, 0.0, Color.WHITE)
		# streak strip 0x824e4538 part 2 (only with strip quads: states 1 (Gergoth) .. 5)
		var hw := absf(rec_hw)
		var col := Color.WHITE
		if state == S_CHARGE:
			col.a = minf(floorf(u * 5.0), 255.0) / 255.0
		var mz := position + d * (32.0 * s)
		_begin(_front, mz)
		var vt := 0.5 - hw / 64.0
		var vb := 0.5 + hw / 64.0
		for i in int(LEN / 64.0 + 1.0):
			_quad(_front, _tex["es10_03"], 64.0 * i, 64.0 * (i + 1), -hw, hw, -ph, 1.0 - ph, vt, vb, col)
	_draw_after(_front)

func _draw_after(ci: CanvasItem) -> void:
	if state != S_AFTER or after.is_empty() or _tex["es10_04"] == null:
		return
	var d := dir.normalized()
	var origin := rec_c + d * (32.0 * (s - 1.0))   # 0x824e66f0: the frame of the last strip
	_begin(ci, origin)
	for e in after:
		if e.age > e.life:
			continue
		var dx: float = e.pos.x - rec_c.x   # exe-local x (k = -1 frames run along -x)
		var j: float = 0.0 if e.pass == 0 else (e.j24 if e.pass == 1 else e.j28)
		var x0: float = (dx + j) * float(k)
		var x1: float = (dx + j + j + 64.0 * float(k)) * float(k)
		var h: float = 16.0 * e.fr * 0.5
		var dy: float = after_dy[e.pass]
		_quad(ci, _tex["es10_04"], x0, x1, dy - h, dy + h, 1.0, 0.0, 0.0, 1.0, Color(1, 1, 1, floorf(e.fr * 255.0) / 255.0))

func _draw_back() -> void:
	if not _strip_vis() or state == S_OFF:
		return
	var d := dir.normalized()
	var m := rec_c + d * (32.0 * (s - 1.0))
	var lb := _body_len()
	var nb := lb / 16.0 + 1.0
	_begin(_back, rec_c - d * 32.0)
	_quad(_back, _tex["es10_00"], 0.0, 32.0 * s, -32.0 * s, 32.0 * s, 0.0, 1.0, 0.0, 1.0, Color(1, 1, 1, 192.0 / 255.0))   # 0x824e7d60 cap (layer 3)
	_quad(_back, _tex["es10_00"], 0.0, 32.0 * s, -44.0 * s, 44.0 * s, 0.0, 1.0, 0.0, 1.0, Color(1, 1, 1, 32.0 / 255.0))   # 0x824e6f18 cap (64 + 24) s
	_begin(_back, m)
	_quad(_back, _tex["es10_01"], 0.0, lb, -36.0 * s, 36.0 * s, nb, 1.0, 0.0, 1.0, Color(1, 1, 1, 32.0 / 255.0))   # 0x824e6f18 body (48 + 24) s

func _draw_muzzle() -> void:   # 0x824e4538 part 1: from M back 24 s, +-hw, es10_03 through es10_mask
	if not rec_on or _tex["es10_mask"] == null:
		return
	var hw := absf(rec_hw)
	var col := Color.WHITE
	if state == S_CHARGE:
		col.a = minf(floorf(u * 5.0), 255.0) / 255.0
	(_muzzle.material as ShaderMaterial).set_shader_parameter("ph", ph)
	(_muzzle.material as ShaderMaterial).set_shader_parameter("hw", hw)
	_begin(_muzzle, position + dir.normalized() * (32.0 * s))
	_quad(_muzzle, _tex["es10_mask"], 0.0, -24.0 * s, -hw, hw, 0.0, 0.5, 1.0, 0.0, col)

func _draw_parts(front: bool) -> void:   # 0x824e10c0: the particles are drawn only in the charge
	var ci: Node2D = _pfront if front else _plow
	if state != S_CHARGE or _p_tex == null or ci == null:
		return
	for p in parts:
		if not p.on or p.front != front:
			continue
		var sc: float = maxf(p.sc, 0.0)
		ci.draw_set_transform(p.pos - position, 0.0, Vector2(sc, sc))
		ci.draw_texture(_p_tex, _p_off, Color(1, 1, 1, p.a / 255.0))

# Collision: the strip quad (A, B, B + 4096 d, A + 4096 d) with A / B straight above / below C, sampled as boxes. World coordinates.
func hit_rects() -> Array:
	if not harmful or dead or not rec_on:
		return []
	var out := []
	var hw := absf(rec_hw)
	var d := dir.normalized()
	var n := int(LEN / CELL)
	var m := int(ceil(hw / CELL))
	for i in range(0, n + 1):
		var cpt := rec_c + d * (i * CELL)
		for j in range(-m, m + 1):
			var off := clampf(j * CELL, -hw, hw)
			var p := cpt + Vector2(0.0, off)
			out.append(Rect2(p - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL)))
	return out

func _exit_tree() -> void:   # a loop voice must not outlive its owner (audit 2026-11-28)
	SePlayer.stop(_snd)
