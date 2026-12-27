## Weapon art row 2, Death Scythe flying scissor blades (docs/attacks/art/weapon-art-02-death-scythe.md, ctor 0x825607e8, update 0x82560eb8, boxes 0x82561430): the two blade halves = static frames 0 / 1 of p_wp67
## (load 0x82560aa0)
## open at +-f pi/4 glide forward (vx 213.3 f, ax = vx x -3.333, stops after 0.3 s) from the cast point + (0, -24); from 0.2 s they close (angular accel 157.08 rad/s^2); at 0.3 s phase 1
## (0.2 s: draw 0x82561820, `Vanish`). Alpha 10 t over 0.1 s. Boxes (phase 0): k = clamp(rot0 f / (pi/4), 0, 1) (1 open), j = 1 - k; A x [x - 26 f, x + (48 j + 40 k) f], y [y - 38 k - 32 j, y];
## B x [x - 26 f, x + (22 k + 32 j) f], y [y, y + 44 k + 32 j]. SE 0x144; trails tinted 0x9999ffff. Does not follow the owner.
class_name DeathScytheArt extends AlucardCastObject

const GLIDE := 0.3
const FADE := 0.2
const SPEED := 32.0 * 6.667
const ANG_ACCEL := (0.0 + PI / 4.0) * 200.0

var vx := 0.0
var ax := 0.0
var rot0 := 0.0   # part 0 rotation (f pi/4 open -> 0)
var angvel := 0.0
var phase := 0
var phase_t := 0.0
var a := WeaponArtPart.new()
var b := WeaponArtPart.new()
var ends: Array[Vanish] = []

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(0.0, -24.0))
	vx = SPEED * dir
	ax = vx * -3.333
	rot0 = dir * PI / 4.0

func _ready() -> void:
	Player.attack_se(self, 0x144, position)
	a.play_frame(self, WeaponArtPart.WP, "wp67", 0, dir)
	b.play_frame(self, WeaponArtPart.WP, "wp67", 1, dir)
	var tint := Color8(0x99, 0x99, 0xff, 0xff)
	a.trail_on(self, 0.2, 1.0, 0.05, tint, true)
	b.trail_on(self, 0.2, 1.0, 0.05, tint, true)
	_apply()

func _apply() -> void:
	if a.pivot == null:
		return
	a.pivot.rotation = rot0
	b.pivot.rotation = -rot0
	var al := minf(age * 10.0, 1.0) if phase == 0 else 1.0
	a.pivot.modulate.a = al
	b.pivot.modulate.a = al
	for v in ends:
		v.k = clampf(phase_t / FADE, 0.0, 1.0)
		v.queue_redraw()

## The end phase of a blade, drawn in place of its sprite.
class Vanish extends Node2D:
	var k := 0.0
	var up := true
	var part: WeaponArtPart
	func _draw() -> void:
		var t := part.sprite.texture
		if t == null:
			return
		var m := DeathScytheArt.vanish_mesh(Rect2(part.sprite.position, t.get_size()), k, up)
		var uv: PackedVector2Array = m[1]
		if part.sprite.flip_h:
			for i in uv.size():
				uv[i].x = 1.0 - uv[i].x
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7]), m[0], m[2], uv,
			PackedInt32Array(), PackedFloat32Array(), t.get_rid())

## 0x82561820: two quads over the picture `r` at k = 0..1 -> [points, UVs, colours]. The picture narrows to its middle line; the part not yet eaten keeps its place and a streak of
## the row at the seam (alpha 1 - k there, 1 at its end) runs k heights past the edge: upwards for blade 0, downwards for blade 1.
static func vanish_mesh(r: Rect2, k: float, upwards: bool) -> Array:
	var x0 := r.position.x + k * r.size.x * 0.5
	var x1 := r.end.x - k * r.size.x * 0.5
	var h := k * r.size.y
	var ys := [r.position.y - h, r.position.y + h, r.end.y] if upwards else [r.position.y, r.end.y - h, r.end.y + h]
	var vs := [k, k, 1.0] if upwards else [0.0, 1.0 - k, 1.0 - k]
	var pts := PackedVector2Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	for q in 2:
		for c: Vector2i in [Vector2i(0, q), Vector2i(1, q), Vector2i(1, q + 1), Vector2i(0, q + 1)]:
			pts.append(Vector2(x1 if c.x == 1 else x0, ys[c.y]))
			uv.append(Vector2(c.x, vs[c.y]))
			col.append(Color(1, 1, 1, 1.0 - k if c.y == 1 else 1.0))
	return [pts, uv, col]

func _update(dt: float) -> void:
	if phase == 0:
		if age >= 0.2:
			angvel += ANG_ACCEL * dt
			var step := angvel * dt
			if dir > 0:
				rot0 = maxf(rot0 - step, 0.0)
			else:
				rot0 = minf(rot0 + step, 0.0)
		position.x += vx * dt
		vx += ax * dt
		if (dir > 0 and vx < 0.0) or (dir < 0 and vx > 0.0):
			vx = 0.0
		if age >= GLIDE:
			vx = 0.0
			rot0 = 0.0
			phase = 1
			phase_t = 0.0
			a.trail_stop()
			b.trail_stop()
			for part: WeaponArtPart in [a, b]:
				if part.sprite == null:
					continue
				var v := Vanish.new()
				v.part = part
				v.up = part == a
				v.material = part.sprite.material
				part.sprite.visible = false
				part.pivot.add_child(v)
				ends.append(v)
	else:
		phase_t += dt
		if phase_t >= FADE:
			finish()
			return
	a.trail_record()
	b.trail_record()
	_apply()

static func _r(p: Vector2, q: Vector2) -> Rect2:
	return Rect2(Vector2(minf(p.x, q.x), minf(p.y, q.y)), Vector2(absf(q.x - p.x), absf(q.y - p.y)))

func hit_rects() -> Array:
	if dead or phase != 0:
		return []
	var k := clampf(rot0 * dir / (PI / 4.0), 0.0, 1.0)
	var j := 1.0 - k
	var f := float(dir)
	var ra := _r(position + Vector2(-26.0 * f, -38.0 * k - 32.0 * j), position + Vector2((48.0 * j + 40.0 * k) * f, 0.0))
	var rb := _r(position + Vector2(-26.0 * f, 0.0), position + Vector2((22.0 * k + 32.0 * j) * f, 44.0 * k + 32.0 * j))
	return [ra, rb]
