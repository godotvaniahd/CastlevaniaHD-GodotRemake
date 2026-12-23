# Edge ribbon: the exe's shared trail class 0x82234d08 (vtable 0x821e0e88, 100 bytes; docs/enemies/succ.md "Skull trail", read 2026-11-15).
# - ctor 0x82234d08(depth): depth +0x04, layer +0x30 = 3, segment list +0x58; the owner sets the four colours +0x3c / +0x40 / +0x44 / +0x48 (RGBA bytes:
#   c0 = edge a new, c1 = edge a old, c2 = edge b new, c3 = edge b old) and the times +0x50 (hold) / +0x54 (fade).
# - add 0x82234f48(a, b): a segment {a, b, t = clock - first clock}.
# - update 0x82234fe8: drops segments older than clock - (hold + fade) (0x82238278); with none left the object ends.
# - draw 0x82234af8 (only with 2+ segments): one triangle strip (prim 6) of 2 vertices per segment (a, b) through the packet builder 0x8223c9e0 (normal
#   alpha, layer +0x30, depth +0x04); each segment's colours (0x82235168) = old + (new - old) x f, f = (t - T0) / (T1 - T0) clamped to 0..1 (0.5 when
#   T1 = T0), T1 = clock - hold, T0 = T1 - fade: a segment keeps the new colours for `hold` seconds, then fades to the old ones over `fade`.
# Users: Yorick's skull while kicked (modes 1 / 2), the Boomerang (player attack, not wired here).
class_name EdgeRibbon extends Node2D

var c0 := Color(1, 1, 1, 1)
var c1 := Color(1, 1, 1, 0)
var c2 := Color(1, 1, 1, 1)
var c3 := Color(1, 1, 1, 0)
var hold := 0.1                 # +0x50
var fade := 0.1                 # +0x54
var clock := 0.0                # +0x0c
var start := -1.0               # +0x4c
var segs: Array = []            # [a, b, t]

const NET_SKIP := ["segs", "clock", "start"]   # NetVisuals sends net_segs for these: a, b, age of every segment
var net_segs: PackedFloat32Array:
	get:
		var out := PackedFloat32Array()
		for s in segs:
			out.append_array([s[0].x, s[0].y, s[1].x, s[1].y, clock - start - float(s[2])])
		return out
	set(v):
		start = 0.0
		segs.clear()
		for i in v.size() / 5:
			segs.append([Vector2(v[i * 5], v[i * 5 + 1]), Vector2(v[i * 5 + 2], v[i * 5 + 3]), clock - v[i * 5 + 4]])

static func rgba(w: int) -> Color:   # RGBA bytes, 0x8223507x / 255
	return Color8((w >> 24) & 0xff, (w >> 16) & 0xff, (w >> 8) & 0xff, w & 0xff)

static func make(parent: Node, depth: float, cols: Array, hold_s: float, fade_s: float) -> EdgeRibbon:
	var r := EdgeRibbon.new()
	r.c0 = rgba(cols[0])
	r.c1 = rgba(cols[1])
	r.c2 = rgba(cols[2])
	r.c3 = rgba(cols[3])
	r.hold = hold_s
	r.fade = fade_s
	r.top_level = true
	r.z_as_relative = false
	r.z_index = DrawOrder.layer_depth(3, depth)
	if parent != null:
		parent.add_child(r)
	return r

func add(a: Vector2, b: Vector2) -> void:   # 0x82234f48
	if start < 0.0:
		start = clock
	segs.append([a, b, clock - start])
	queue_redraw()

func _physics_process(dt: float) -> void:   # 0x82234fe8
	dt = minf(dt, Player.DT_MAX)
	clock += dt
	var limit := (clock - start) - (fade + hold)
	while not segs.is_empty() and float(segs[0][2]) < limit:
		segs.pop_front()
	if segs.is_empty():
		queue_free()
	queue_redraw()

func _seg_cols(t: float) -> Array:
	var t1 := (clock - start) - hold
	var t0 := t1 - fade
	var f := 0.5
	if absf(t1 - t0) >= 1e-5:
		f = clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	return [c1.lerp(c0, f), c3.lerp(c2, f)]

func _draw() -> void:   # 0x82234af8: triangle strip a0 b0 a1 b1 ...
	if segs.size() < 2:
		return
	var prev: Array = []
	for s in segs:
		var cs := _seg_cols(float(s[2]))
		var cur := [to_local(s[0]), to_local(s[1]), cs[0], cs[1]]
		if not prev.is_empty():
			draw_primitive(PackedVector2Array([prev[0], prev[1], cur[0]]), PackedColorArray([prev[2], prev[3], cur[2]]), PackedVector2Array())
			draw_primitive(PackedVector2Array([prev[1], cur[0], cur[1]]), PackedColorArray([prev[3], cur[2], cur[3]]), PackedVector2Array())
		prev = cur
