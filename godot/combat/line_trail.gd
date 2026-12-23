# Line trail effect (class 0x82235320, vtable 0x821e0ec4; Knife, Ricochet Rock, Death's eyes; docs/attacks/subweapon/knife.md "Opus RE pass"):
# a list of time-stamped world points; points older than `keep` are dropped; drawn with >= 2 points as a 1 px line strip, vertex colour =
# lerp(old, new, k), k = (t_point - (now - keep)) / (keep - full) clamped 0..1. Added next to its owner (top level), it frees itself once the
# owner is gone and fewer than 2 points are left.
class_name LineTrail extends Node2D

var keep := 0.5
var full := 0.2
var col_new := Color8(0x80, 0, 0, 0xB0)
var col_old := Color8(0x80, 0, 0, 0)
var owner_ref: WeakRef = null
var clock := 0.0
var pts: Array = []   # {pos, t}

const NET_SKIP := ["pts", "clock", "owner_ref"]   # NetVisuals sends net_points for these: x, y, age of every point
var net_points: PackedFloat32Array:
	get:
		var out := PackedFloat32Array()
		for p in pts:
			out.append_array([p.pos.x, p.pos.y, clock - p.t])
		return out
	set(v):
		pts.clear()
		for i in v.size() / 3:
			pts.append({"pos": Vector2(v[i * 3], v[i * 3 + 1]), "t": clock - v[i * 3 + 2]})

func setup(p_keep: float, p_full: float, c_new: Color, c_old: Color, z: int) -> void:
	keep = p_keep
	full = p_full
	col_new = c_new
	col_old = c_old
	z_index = z

func _ready() -> void:
	top_level = true

func feed(p: Vector2) -> void:
	pts.append({"pos": p, "t": clock})

func colour_at(t: float) -> Color:
	var k := clampf((t - (clock - keep)) / (keep - full), 0.0, 1.0)
	return col_old.lerp(col_new, k)

func _physics_process(dt: float) -> void:
	clock += minf(dt, Player.DT_MAX)
	while not pts.is_empty() and pts[0].t < clock - keep:
		pts.pop_front()
	if pts.size() < 2 and owner_ref != null and owner_ref.get_ref() == null:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if pts.size() < 2:
		return
	var pp := PackedVector2Array()
	var cc := PackedColorArray()
	for e in pts:
		pp.append(e.pos)
		cc.append(colour_at(e.t))
	draw_polyline_colors(pp, cc, 1.0)
