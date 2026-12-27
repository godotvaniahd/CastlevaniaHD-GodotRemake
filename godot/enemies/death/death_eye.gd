# Death's red eye trails (glow marker 0x822bd550 / 0x822c2b98, effect class 0x82235320, vtable 0x821e0ec4; RE pass 3, docs/enemies/death.md): each Think (all states but 10) the body
# frame's boxes 2 and 3 (1 x 1 markers at the eyes) give a point (P + marker, mirrored with the facing) to one trail each; a missing box removes the trail at once. A trail is a list of
# time-stamped points, those older than 0.6 s dropped, drawn when >= 2 points as a line strip (prim 3, layer 5, depth stage base + 10) with the colour lerped old 0x88000000 -> new
# 0x880000ff by (t_point - (now - 0.6)) / 0.3 clamped (younger than 0.3 s: the full new colour). Points are world positions (the node is top level).
class_name DeathEyeTrail extends Node2D

const KEEP := 0.6
const FULL := 0.3

var clock := 0.0
var trails := [[], []]   # per marker: [{pos, t}]

func _ready() -> void:
	top_level = true
	z_index = DrawOrder.FRONT + 5   # depth 25010
	z_as_relative = false   # an absolute layer (the host's own z is not added)

func feed(slot: int, p: Variant) -> void:   # p: Vector2 or null (marker box missing)
	if p == null:
		trails[slot].clear()
	else:
		trails[slot].append({"pos": p, "t": clock})
	queue_redraw()

func _physics_process(dt: float) -> void:
	clock += minf(dt, Player.DT_MAX)
	for tr in trails:
		while not tr.is_empty() and tr[0].t < clock - KEEP:
			tr.pop_front()
	queue_redraw()

func _draw() -> void:
	for tr in trails:
		if tr.size() < 2:
			continue
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for e in tr:
			pts.append(e.pos)
			var k := clampf((e.t - (clock - KEEP)) / FULL, 0.0, 1.0)
			cols.append(Color8(0x88, 0, 0, int(255.0 * k)))
		draw_polyline_colors(pts, cols, 1.0)
