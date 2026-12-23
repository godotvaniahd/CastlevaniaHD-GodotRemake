# Mummy bandage ribbon shot (ctor 0x824ec878, vtable 0x821ecc10, spec row 0x2c; docs/enemies/mum.md "Ribbon shot"; read 2026-11-08 with the helpers
# 0x824d3cb8 = vec2 add, 0x82454930 = vec2 normalise, 0x822d2870 = sin; constants from the PE).
# A thrown hand on a 9-point quadratic Bezier ribbon (P0 = the spawn point, control M, end E), anchored at the spawn point (an enemy owner does not
# follow: 0x824ece80 follows only owners with object flag bit 1). Start 0x824ecc50: direction (+-cos a, -sin a) with the angle by the aim mode
# (0: 0.8 rad, 1: 0.25, 2: -0.25), speed v0 = dir x (kx, ky) = (80, 80) (the table 0x821c6268 index 8: enemy owner), M = E = P.
# Out 0x824ed238 (t starts 0.02, + dt): u = 5 t, s = u (2 - u) (clamped <= 1); a = (nx 50, ny 50 + 55) with n = v0 / |v0|;
# E = P + v0 s + 0.5 a s^2, M = P + v0 (0.4 s) + 0.5 a (0.4 s)^2 - (0, 2 s); t > 0.2 -> status 1, return state.
# Return 0x824ed9c8 (t from 0): s = max(1 - u^2, 0), same E / M; t > 0.15 -> status 2, end state LAB_8249c280.
# The ribbon is evaluated one update before the state moves the control points (0x824ece80 evaluates, then calls the state): the hit regions
# (0x824ee058: one box per ribbon point, 9 points, half size 0.4 lane 0 of the 0x821f8938 vector, INFERRED lanes) and the draw (0x824ed0f0:
# 8 segments of half width 4, hand frame 25 sliced in four u bands 0.1..0.9) use the points of that evaluation.
# Enemy ribbons carry blunt damage at the owner's ATK and have no breakable target bit.
class_name MumRibbon extends Node2D

const SPEED := Vector2(80.0, 80.0)          # table 0x821c6268 index 8
const ANGLES := [0.8, 0.25, -0.25]          # 0x821c497c / 0x82103a2c / 0x821dd1cc
const OUT_TIME := 0.2                       # 0x82103d38
const BACK_TIME := 0.15                     # 0x821c448c
const T_START := 0.02                       # 0x821c2cb4
const SE_START := 0x90                      # Function_82250AD8(0x90, x, y) in the start block (INFERRED: a sound id)
const HALF_WIDTH := 4.0
const BOX := 0.4
const FLAGS: int = 0x40000042

var atk := 0.0
var flags := FLAGS
var harmful := true
var dead := false
var status := 0                             # +0x194: 0 out, 1 out done, 2 return done
var p0 := Vector2.ZERO                      # +0x16c
var m := Vector2.ZERO                       # +0x174
var e := Vector2.ZERO                       # +0x17c
var v0 := Vector2.ZERO                      # +0x1a0 / +0x1a4
var phase := 0                              # 0 out, 1 return, 2 end
var t := 0.0
var started := true                         # +0x184
var armed := false                          # +0x208 (the hit regions exist from the first update)
var mode := 1
var left := false
var pts: Array = []                         # +0x1ac: 9 points
var tex: Texture2D = null
var mat: Material = null
var on_se: Callable = Callable()
# Player owner (Soma's Mummy soul, SO-E3, docs/attacks/soul/mummy.md): spawn = cast point + (3 s, -13), P0 follows the body centre + that offset (0x824ece80), aim mode 1
# (0.25 rad), v0 = dir x (40 + 5 type, 72 + type) (table 0x821c6268 at index type), power = soul damage, flags 0x80000042.
const SOUL_DIR := "res://assets/enemies/mum"
const SOUL_FRAME := 25
var power := 0.0                            # the soul host's hit power
var follow := Callable()                    # owner body centre
var follow_offset := Vector2.ZERO           # +0x1f8

static func make_soul(facing: int, type: int, dmg: float, cast_point: Vector2) -> MumRibbon:
	var d := -1.0 if facing < 0 else 1.0
	var off := Vector2(3.0 * d, -13.0)
	var ptex: Texture2D = null
	var mt: Material = null
	var data = JSON.parse_string(FileAccess.get_file_as_string(SOUL_DIR + "/object.json"))
	if data != null:
		ptex = load(SOUL_DIR + "/" + data.frames[SOUL_FRAME].png) as Texture2D
		mt = OpdLoader.make_material(SOUL_DIR)
	var r := make(cast_point + off, 1, facing < 0, dmg, ptex, mt)
	r.power = dmg
	r.flags = 0x80000042
	r.follow_offset = off
	r.v0 = Vector2(r.v0.normalized().x * (40.0 + 5.0 * type), r.v0.normalized().y * (72.0 + float(type)))
	r.on_se = Callable(r, "play_se")
	return r

func play_se(id: int, p: Vector2) -> void:
	SePlayer.enemy_play(self, id, p)

## What a replayed copy rebuilds (net/replay_shots.gd: the material, the sound hook and the nearest filter do not cross the net; the hand texture does).
func build_replay_look() -> void:
	mat = OpdLoader.make_material(SOUL_DIR)
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	on_se = Callable(self, "play_se")

# at = spawn point, aim_mode 0..2 (the mummy's choice), left = facing left, owner_atk = the mummy's ATK, frame = OPD frame dict of 'hand' (png, w, h).
static func make(at: Vector2, aim_mode: int, p_left: bool, owner_atk: float, p_tex: Texture2D, p_mat: Material) -> MumRibbon:
	var r := MumRibbon.new()
	r.position = Vector2.ZERO
	r.p0 = at
	r.m = at
	r.e = at
	r.mode = aim_mode
	r.left = p_left
	r.atk = owner_atk
	r.tex = p_tex
	r.mat = p_mat
	r.material = p_mat
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.z_index = DrawOrder.WEAPON
	var a: float = ANGLES[clampi(aim_mode, 0, 2)]
	var dir := Vector2((-1.0 if p_left else 1.0) * cos(a), -sin(a))
	r.v0 = Vector2(dir.x * SPEED.x, dir.y * SPEED.y)
	for i in 9:
		r.pts.append(at)
	return r

# The mummy's aim mode (0x8233bf50 around its ctor call): 0 when the target is more than 50 px above within 300 px, 1 when it is above (or far),
# 2 when level or below within 300 px. d = target point - the mummy's part 0 point.
static func aim_mode_for(d: Vector2) -> int:
	if d.length() < 300.0:
		if d.y >= -50.0:
			return 1 if d.y < 0.0 else 2
		return 0
	return 1

func hit_rects() -> Array:
	if dead or not armed:
		return []
	var out: Array = []
	for p in pts:
		out.append(Rect2(p.x - BOX, p.y - BOX, BOX * 2.0, BOX * 2.0))
	return out

func free_now() -> void:
	dead = true
	visible = false
	queue_free()

func _bezier(k: float) -> Vector2:
	var u := 1.0 - k
	return p0 * (u * u) + m * (2.0 * u * k) + e * (k * k)

func _control(s: float) -> void:
	var n := v0.normalized()
	var a := Vector2(n.x * 50.0, n.y * 50.0 + 55.0)
	e = p0 + v0 * s + a * (0.5 * s * s)
	var s2 := 0.4 * s
	m = p0 + v0 * s2 + a * (0.5 * s2 * s2) - Vector2(0.0, 2.0 * s)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if follow.is_valid():   # 0x824ece80: a player owner drags P0 along
		p0 = follow.call() + follow_offset
	for i in 9:   # 0x824ece80: the ribbon of the control points as they stand
		pts[i] = _bezier(float(i) * 0.125)
	pts[0] = p0
	pts[8] = e
	match phase:
		0:
			if started:
				t = T_START
				started = false
				armed = true
				if on_se.is_valid():
					on_se.call(SE_START, p0)
			t += dt
			var u := t * 5.0
			_control(minf(u * (2.0 - u), 1.0))
			if t > OUT_TIME:
				status = 1
				phase = 1
				started = true
		1:
			if started:
				t = 0.0
				started = false
			t += dt
			var u := t * 5.0
			_control(maxf(1.0 - u * u, 0.0))
			if t > BACK_TIME:
				status = 2
				phase = 2
		_:
			free_now()   # LAB_8249c280 (the end state; removal INFERRED)
			return
	queue_redraw()

func _draw() -> void:
	if tex == null or dead:
		return
	var w := float(tex.get_width())
	for i in 8:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := b - a
		if d.length() < 0.001:
			continue
		var nrm := Vector2(-d.y, d.x).normalized() * HALF_WIDTH
		var band := i & 3
		var u0 := float(band) * 0.2 + 0.1
		var u1 := float(band + 1) * 0.2 + 0.1
		var v0t := 1.0 if left else 0.0
		var v1t := 1.0 - v0t
		draw_polygon(PackedVector2Array([a - nrm, b - nrm, b + nrm, a + nrm]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
			PackedVector2Array([Vector2(u0, v0t), Vector2(u1, v0t), Vector2(u1, v1t), Vector2(u0, v1t)]).duplicate(), tex)
