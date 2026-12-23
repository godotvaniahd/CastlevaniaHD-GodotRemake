# Final Guard shot: the flame pillar class (ctor 0x824c99b0, vtable 0x821ebcf0, 0x188 bytes, on the object base 0x82481d60; docs/enemies/final.md
# "Shots"). Read 2026-11-09 from the decompile (ctor, load 0x824c9ab0, init vt+0x60 0x824c9b18, aux vt+0x64 0x824c9d40, start state 0x824c9e70, region
# vt+0x78 0x824ca218) and the listings of the grow state 0x824c9f08 and the go-on test 0x824ca438 (no .pdata entries).
# - Two parts of p_com00 drawn by FRAME number (part vtable 0x821e1330, draw 0x823d2648): part 0 = frame 217 "fire" (palette shift 3, draw offset (0, 1),
#   additive, colour 0xffffffff), part 1 = frames 188..191 (additive, alpha 0x50, hidden at first); both on layer 3 at depth 25000 + index x 0.001
#   (0x8292aa64, static init chain 5000 + 4 x 5000) and drawn with the flip flags = the type (+0x16c via part vt+0x70): type 2 is x-flipped.
# - Start: t = 0, SE 0x36 (SE_UNI_BOMB_M) at the point (0x82250ad8). Grow, t += dt: t < 0.3 (0x828ff8b4): sx = t x 2.5 x 1.6667 (0x828ff8b8 / 0x821df980),
#   sy = 3.5 t / 0.3 (0x828ff8bc); t < 0.6 (0x821c5144): sx the same, k = (t - 0.3) / 0.3, sy = 3.5 (1 - k), part 0 alpha 255 (1 - k); else removed
#   (state 0x8249c280 sets +0x17). Part 1 shown while 0.18 < t < 0.42 (static init 0x828367a8 / 0x828367c8: 0.3 x 0.6 / 0.3 x 1.4): u = (t - 0.18) /
#   0.24, point (0, -(50 u + 53.6)) (0x821c4524; 0x8292aa8c = 0.18 x 3.5 x 53.333 + 20), scale (sx, 2u), frame 188 + c, c = 0..3 stepped every update.
# - Chain: once, after t > 0.12 (0x828ff8c0), if the go-on test passes, the aux slot makes the next pillar of the same class at (x + 16, y) for type 2
#   and (x - 16, y) for type 0 (0x821f89f0), same type, damage +0x110 and re-hit +0x114 copied. Go-on 0x824ca438: d = (+1, 0) type 2 / (-1, 0) type 0;
#   no solid on the 16 px ray from (x, y - 10) along d (0x8224eaf8, 0x828ff8c4) and a floor within 11 px below (x + 16 d, y - 10) (0x8224e7c0 mode 0,
#   0x828ff8c8).
# - Region vt+0x78: x [x - 7.5 sx, x + 7.5 sx] (0x821c7f00), y [y - 30 sy, y] (0x821bfa84), flags +0xb0 = 0x40000002 (base, enemy owner) | 0x20100
#   (ctor) = fire (0x100) + 0x20000, power int(+0x110) = ATK x 1.25, re-hit +0x114 = 1.0 s (base, enemy owner).
# Rule 9: NOT breakable: the region has no bit 3 (8), vt+0x5c (hit response) is the empty stub 0x825f4170, no HP.
class_name FinalGuardShot extends Node2D

const DIR := "res://assets/fx/common/com00"
const FRAME_FIRE := 217           # 0xd9
const FRAME_TIP := 188            # 0xbc .. 0xbf
const GROW := 0.3                 # 0x828ff8b4
const END := 0.6                  # 0x821c5144
const SX_RATE := 2.5 * (5.0 / 3.0)   # 0x828ff8b8 x 0x821df980
const SY_MAX := 3.5               # 0x828ff8bc
const TIP_FROM := 0.18            # 0x8292aa84 = 0.3 x 0.6
const TIP_TO := 0.42              # 0x8292aa88 = 0.3 x 1.4
const TIP_RISE := 50.0            # 0x821c4524
const TIP_BASE := 0.18 * 3.5 * (160.0 / 3.0) + 20.0   # 0x8292aa8c (static init 0x828367d0: 0x8292aa84 x 0x828ff8bc x 0x821e03e4 + 0x820f8cdc)
const TIP_ALPHA := 0x50
const NEXT_AFTER := 0.12          # 0x828ff8c0
const STEP := 16.0                # 0x821f89f0
const RAY := 16                   # 0x828ff8c4
const RAY_UP := 10.0              # 0x821f8a60
const FLOOR_RAY := 11             # 0x828ff8c8
const HALF_W := 7.5               # 0x821c7f00
const HEIGHT := 30.0              # 0x821bfa84
const PALETTE := 3                # part 0 vt+0x6c
const REHIT := 1.0                # +0x114 (base ctor, enemy owner)
const SE_START := 0x36            # SE_UNI_BOMB_M

var type := 0                     # +0x16c: 0 = runs left, 2 = runs right (and drawn x-flipped)
var atk := 0.0                    # +0x110
var flags := 0x40020102           # +0xb0
var harmful := true
var dead := false
var t := 0.0                      # +0x168
var sx := 0.0                     # +0x17c
var sy := 0.0                     # +0x180
var made_next := false            # +0x184
var tip_n := 0                    # +0x185
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var spr: Sprite2D = null          # part 0
var tip: Sprite2D = null          # part 1
var nexts := 0
var _started := false

static var _offs := {}
static var _mats := {}

static func make(at: Vector2, p_type: int, p_atk: float) -> FinalGuardShot:
	var s := FinalGuardShot.new()
	s.position = at
	s.type = p_type
	s.atk = p_atk
	s.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000
	s.spr = _part(s, FRAME_FIRE, PALETTE)
	s.tip = _part(s, FRAME_TIP, 0)
	if s.spr != null:
		s.spr.offset.y += 1.0   # part 0 vt+0xa0(0, 1): sprite draw offset +0x76 = 1
		s.spr.scale = Vector2.ZERO   # vt+0x50(0)
	if s.tip != null:
		s.tip.visible = false
		s.tip.modulate.a = float(TIP_ALPHA) / 255.0
	return s

static func _frame_off(n: int) -> Vector2:
	if _offs.is_empty() and FileAccess.file_exists(DIR + "/object.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
		for i in [FRAME_FIRE, FRAME_TIP, FRAME_TIP + 1, FRAME_TIP + 2, FRAME_TIP + 3]:
			var fr = data.frames[i]
			_offs[i] = Rect2(float(fr.ox), float(fr.oy), float(fr.w), float(fr.h))
	return _offs.get(n, Rect2()).position

static func _mat(shift: int) -> ShaderMaterial:
	if not _mats.has(shift):
		var m := OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
		if m != null:
			m.set_shader_parameter("palette_offset", shift)
			m.set_shader_parameter("shift_all", true)
		_mats[shift] = m
	return _mats[shift]

static func _part(owner: FinalGuardShot, n: int, shift: int) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.centered = false
	sp.material = _mat(shift)
	owner.add_child(sp)
	owner._set_frame(sp, n)
	return sp

# Draw 0x823d2648 with the flip flags = the type: bit 1 mirrors the frame about its pivot.
func _set_frame(sp: Sprite2D, n: int) -> void:
	var path := "%s/frames/%03d.png" % [DIR, n]
	sp.texture = load(path) if ResourceLoader.exists(path) else null
	var o := _frame_off(n)
	var w: float = _offs.get(n, Rect2()).size.x
	var flip := (type & 2) != 0
	sp.flip_h = flip
	var extra := 1.0 if sp == spr else 0.0
	sp.offset = Vector2(-(o.x + w) if flip else o.x, o.y + extra)

func _exit_tree() -> void:
	dead = true

func free_now() -> void:
	dead = true
	harmful = false
	visible = false
	queue_free()

# Rule 9: not breakable (no bit 3 in the region, vt+0x5c empty). The player's attacks never reach it.
func hit_rects() -> Array:
	if dead or not _started:
		return []
	return [Rect2(position.x - HALF_W * sx, position.y - HEIGHT * sy, 2.0 * HALF_W * sx, HEIGHT * sy)]

# 0x824ca438: may the chain go on from here?
func can_go_on() -> bool:
	if not is_solid.is_valid():
		return true
	var d := 1.0 if type == 2 else -1.0
	var p := position + Vector2(0.0, -RAY_UP)
	for i in range(0, RAY + 1):
		if is_solid.call(p + Vector2(d * i, 0.0)):
			return false
	var e := p + Vector2(d * STEP, 0.0)
	for k in range(0, FLOOR_RAY + 1):
		if is_solid.call(e + Vector2(0.0, k)):
			return true
	return false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	step(dt)

func step(dt: float) -> void:
	if not _started:   # start state 0x824c9e70, then the grow state at once
		_started = true
		t = 0.0
		if on_se.is_valid():
			on_se.call(SE_START, position)
		else:
			SePlayer.enemy_play(self, SE_START, position)
	t += dt
	var gone := false
	if t < GROW:
		sy = SY_MAX * t / GROW
		sx = t * SX_RATE
	elif t < END:
		var k := (t - GROW) / GROW
		sx = t * SX_RATE
		sy = SY_MAX * (1.0 - k)
		if spr != null:
			spr.modulate.a = float(int((1.0 - k) * 255.0)) / 255.0
	else:
		gone = true
	if tip != null:
		if t > TIP_FROM and t < TIP_TO:
			var u := (t - TIP_FROM) / (TIP_TO - TIP_FROM)
			tip.visible = true
			tip.position = Vector2(0.0, -(u * TIP_RISE + TIP_BASE))
			tip.scale = Vector2(sx, u * 2.0)
			_set_frame(tip, FRAME_TIP + tip_n)
			tip_n = (tip_n + 1) % 4
		else:
			tip.visible = false
	if not made_next and t > NEXT_AFTER and can_go_on():
		made_next = true
		_make_next()
	if spr != null:
		spr.scale = Vector2(sx, sy)
	if gone:
		free_now()

# Aux 0x824c9d40: the next pillar 16 px on, same type, damage and re-hit copied.
func _make_next() -> void:
	var n := FinalGuardShot.make(position + Vector2(STEP if type == 2 else -STEP, 0.0), type, atk)
	n.is_solid = is_solid
	n.spawn_shot = spawn_shot
	n.on_se = on_se
	nexts += 1
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)
