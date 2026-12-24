## Heaven's Sword finisher (docs/attacks/art/weapon-art-alucard.md "Row 19" Finisher; class 0x82565cc0, load 0x82565e28, draw 0x825668f0, start 0x82566088, update 0x82566518, box 0x82566810;
## WA-AL19b). An untextured star mesh: 20 spokes at the angles ANG with radius RAD[i % 10], three rings s = 0.6 / 0.8 / 1.1 with vertex colours white / 0x8888FFFF / 0x0000FF00 (RGBA)
## around a white centre; per spoke pair (i, i + 1) one 7-vertex triangle strip (centre + the six ring points). Additive (packet 0x82931b60), layer 5, no rotation. SE 7 at birth.
## Over 0.4 s: k = clamp(2.5 t, 0, 1), x scale 1 + 0.2 k, y scale 1 - k; removed at 0.4 s. Box: (x - min(h, back), y - 4)..(x + min(h, fwd), y + 4), h = 128 (1 - k), the extents cut at
## the room edges by the start scan (16 px steps). Art power / flags / re-hit of the art. Frees itself when its owner is removed.
class_name HeavensSwordFlare extends AlucardCastObject

const ANG := [0, 5, 15, 30, 50, 90, 130, 150, 165, 175, 180, 185, 195, 210, 230, 270, 310, 330, 345, 355]
const RAD := [128.0, 16.0, 12.0, 9.0, 7.0, 5.5, 7.0, 9.0, 12.0, 16.0]
const RING := [0.6, 0.8, 1.1]
const COL := [Color(1, 1, 1, 1), Color8(0x88, 0x88, 0xff, 0xff), Color8(0, 0, 0xff, 0)]
const LIFE := 0.4
const H := 128.0

var terrain: StageHit = null
var fwd := H
var back := H
var k := 0.0

func setup_flare(facing: int, point: Callable, at: Vector2, p_terrain: StageHit) -> void:
	setup_cast(facing, point, at)
	free_with_owner = point.is_valid()
	terrain = p_terrain
	z_index = DrawOrder.WEAPON + 1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_scan()

## Start 0x82566088: the room at (x + 128, y) differs from its own -> x' steps back toward x by 16; from the first x' whose right-edge probe is < 0 it keeps stepping until the room is its own:
## fwd = x' - x (0 if none). The back side the same toward x - 128 with the left-edge probe > 0: back = x - x' + 16.
func _scan() -> void:
	if terrain == null:
		return
	var x := position.x
	var y := int(position.y)
	var own := terrain.room_px(position)
	if terrain.room_px(Vector2(x + H, y)) != own:
		fwd = 0.0
		var xp := x + H
		var walled := false
		while xp > x:
			if not walled and terrain.edge_r(int(xp), y, true) < 0:
				walled = true
			if walled and terrain.room_px(Vector2(xp, y)) == own:
				fwd = xp - x
				break
			xp -= 16.0
	if terrain.room_px(Vector2(x - H, y)) != own:
		back = 0.0
		var xp := x - H
		var walled := false
		while xp < x:
			if not walled and terrain.edge_l(int(xp), y, true) > 0:
				walled = true
			if walled and terrain.room_px(Vector2(xp, y)) == own:
				back = x - xp + 16.0
				break
			xp += 16.0

func _ready() -> void:
	Player.attack_se(self, 7, position)

func _update(_dt: float) -> void:
	k = clampf(2.5 * age, 0.0, 1.0)
	if age >= LIFE:
		finish()
		return
	queue_redraw()

func _pt(i: int, r: int) -> Vector2:
	var a := deg_to_rad(float(ANG[i % 20]))
	var rr: float = RAD[i % 10] * RING[r]
	return Vector2(cos(a) * rr * (1.0 + 0.2 * k), sin(a) * rr * (1.0 - k))

func _draw() -> void:
	var c0: Color = COL[0]
	for i in 20:
		var j := i + 1
		var strip := [Vector2.ZERO, _pt(i, 0), _pt(j, 0), _pt(i, 1), _pt(j, 1), _pt(i, 2), _pt(j, 2)]
		var cols := [c0, COL[0], COL[0], COL[1], COL[1], COL[2], COL[2]]
		for n in 5:
			var e1: Vector2 = strip[n + 1] - strip[n]
			var e2: Vector2 = strip[n + 2] - strip[n]
			if absf(e1.cross(e2)) < 0.001:
				continue   # flattened to a line (k = 1)
			draw_polygon(PackedVector2Array([strip[n], strip[n + 1], strip[n + 2]]), PackedColorArray([cols[n], cols[n + 1], cols[n + 2]]))

func hit_rects() -> Array:
	if dead:
		return []
	var h := H * (1.0 - k)
	var x0 := position.x - minf(h, back)
	var x1 := position.x + minf(h, fwd)
	if x1 <= x0:
		return []
	return [Rect2(x0, position.y - 4.0, x1 - x0, 8.0)]
