# Yorick's five death parts (docs/enemies/succ.md "Death parts"). Load 0x82355a00: 0x82242c88(this, 0x14) makes the part list +0xf8[0] = the enemy's OPD
# frame 20 (SUCC_14, pivot (67, 80), 5 parts: skull-less bones), hidden until OnDeath 0x82358428. Per part i the record is: +0xf448 + 8i P position,
# +0xf470 + 8i V velocity, +0xf498 + 8i C part centre (part vt+0x9c, relative to the frame pivot, x negated when the body is mirrored),
# +0xf4c0 + 4i angle, +0xf4d4 + 4i fall time, alpha +0xf4e8 (255, colour (ff, ff, ff, alpha)).
# OnDeath: every P = the enemy position, V = hit direction n rotated by frand(0.26, 0.52) k (frand(-0.52, -0.26) k when n.x > 0; k = 0.5 when n.y > 0,
# else 1), normalized, x (hit power +0x1cc + frand(-25, 25)); with power 0: V = (frand(30, 120) n.x, frand(-180, -60)).
# Think death branch (listing 0x82357d54..0x82358064), per part and update: P += V dt; tile = 0x823c31d8(int(P.x + C.x), int(P.y + C.y)); tile == 0:
# angle += 0.5 (0x82103838), fall time += dt, V.y += fall time x 9.8 (0x821c9b20; per update, no dt); tile != 0: bounce 0x82358c48. Then alpha -= 2 per
# update; at <= 0 the enemy is removed (+0x15 = 0, vt+0x44(0)).
# Bounce 0x82358c48 / axis pick 0x82358f10 / vertical push 0x82359310: dx = |wall push| (0x823c2720 when V.x > 0, else 0x823c2468; 0 when |V.x| <= 1e-5),
# dy = |floor (V.y > 0, 0x823c2d80) or ceiling (0x823c29c8) push|; when dx > 1e-5 the tiles 16 px left and right of the part centre are read and if
# both are solid and neither type is 8 the wall is no wall (dx = 0, X off). X (x-axis hit) = that flag and dx <= dy. V = (V.x x (X ? -0.3 : 0.3), V.y x -0.3);
# the fall time resets when the new V.y is < 0; P.y += the vertical push (floor / ceiling probe by the sign of V.y dt; dropped when |push| >= 16).
# Draw 0x82358aa8: part i at P + C, rotated by its angle about its own centre (Godot rotation = -angle, y-up), alpha from +0xf4e8.
# INFERRED: the pivot the part centres are taken from is the frame pivot (67, 80); the anchor x of the live body (2 px off, succ.md) is not applied.
class_name YorickDeath extends Node2D

const N := 5
const G := 9.8
const SPIN := 0.5
const REST := 0.3
const FADE := 2.0
const EPS := 0.00001
const PIVOT := Vector2(67, 80)
# frame 20 parts (OPD order): [ox, oy, w, h] in canvas coordinates; the per-part pngs are baked by opd2godot --part-pngs 20
const PARTS := [[59, 63, 16, 16], [65, 64, 16, 16], [53, 64, 16, 16], [65, 78, 8, 24], [63, 77, 8, 24]]

var rng: RandomNumberGenerator = null
var hit: StageHit = null
var is_solid: Callable = Callable()
var origin := Vector2.ZERO      # world position of the enemy object point (the parts' P = 0)
var pieces: Array = []
var p := PackedVector2Array()   # +0xf448
var v := PackedVector2Array()   # +0xf470
var c := PackedVector2Array()   # +0xf498
var ang := PackedFloat32Array() # +0xf4c0
var fall_t := PackedFloat32Array()   # +0xf4d4
var alpha := 255.0              # +0xf4e8

# `dir` / `power` = +0x1b4 / +0x1cc stand-ins. `at` = the object point in the enemy's local space (parts are children of the enemy).
static func make(enemy: EnemyBase, mirrored: bool, at: Vector2, dir: Vector2, power: float) -> YorickDeath:
	var d := YorickDeath.new()
	d.rng = enemy.rng
	d.hit = enemy.hit
	d.is_solid = enemy.is_solid
	d.position = at
	for i in N:
		var tex := load("%s/frames/020_p%d.png" % [enemy.asset_dir, i]) as Texture2D
		var s := Sprite2D.new()
		s.texture = tex
		s.material = enemy.spr.material
		s.centered = true
		s.flip_h = mirrored
		var pr: Array = PARTS[i]
		var cx: float = pr[0] + pr[2] * 0.5 - PIVOT.x
		d.c.append(Vector2(-cx if mirrored else cx, pr[1] + pr[3] * 0.5 - PIVOT.y))
		d.p.append(Vector2.ZERO)
		d.ang.append(0.0)
		d.fall_t.append(0.0)
		d.v.append(d._launch(dir, power))
		s.position = d.c[i]
		d.add_child(s)
		d.pieces.append(s)
	enemy.add_child(d)
	return d

func _launch(dir: Vector2, power: float) -> Vector2:   # OnDeath 0x82358428, per part
	if power == 0.0:
		return Vector2(rng.randf_range(30.0, 120.0) * dir.x, rng.randf_range(-180.0, -60.0))
	var k := 0.5 if dir.y > 0.0 else 1.0
	var turn := rng.randf_range(-0.52 * k, -0.26 * k) if dir.x > 0.0 else rng.randf_range(0.26 * k, 0.52 * k)
	var mag := rng.randf_range(-25.0, 25.0) + power
	return dir.rotated(turn).normalized() * mag

func _tile(x: int, y: int) -> bool:   # 0x823c31d8 != 0
	if hit != null:
		return hit.type_at(x >> 4, y >> 4) != 0
	return is_solid.is_valid() and is_solid.call(Vector2(x, y))

func _type(x: int, y: int) -> int:
	return hit.type_at(x >> 4, y >> 4) if hit != null else (3 if _tile(x, y) else 0)

# One update (dt seconds). Returns false once the parts have faded out.
func step(dt: float) -> bool:
	var k := dt * 60.0
	for i in N:
		p[i] += v[i] * dt
		var w := (get_parent() as Node2D).position + position + p[i] + c[i]   # stage-space point of the part centre (the enemy position is in the stage parent space)
		if not _tile(int(w.x), int(w.y)):
			ang[i] += SPIN * k
			fall_t[i] += dt
			v[i].y += fall_t[i] * G * k
		else:
			_bounce(i, int(w.x), int(w.y), dt)
		var s: Sprite2D = pieces[i]
		s.position = p[i] + c[i]
		s.rotation = -ang[i]
	alpha -= FADE * k
	modulate.a = clampf(alpha, 0.0, 255.0) / 255.0
	return alpha > 0.0

func _bounce(i: int, cx: int, cy: int, dt: float) -> void:   # 0x82358c48
	var vel := v[i]
	var dx := 0.0
	var dy := 0.0
	var x_ok := true
	if hit != null:
		if absf(vel.x) > EPS:
			dx = absf(float(hit.edge_r(cx, cy, true) if vel.x > 0.0 else hit.edge_l(cx, cy, true)))
		if absf(vel.y) > EPS:
			dy = absf(float(hit.floor_ofs(cx, cy, false, true) if vel.y > 0.0 else hit.ceil_ofs(cx, cy, true)))
		if dx > EPS:
			var tl := _type(cx - 16, cy)
			var tr := _type(cx + 16, cy)
			if tl != 0 and tr != 0 and tl != 8 and tr != 8:
				x_ok = false
				dx = 0.0
	var x_axis := x_ok and dx <= dy
	# 0x82359310: vertical push-out of the centre by the probe in the direction of vy dt (dropped when it reaches 16 px)
	var push := 0.0
	if hit != null and absf(vel.y * dt) > EPS:
		push = float(hit.floor_ofs(cx, cy, false, true) if vel.y * dt > 0.0 else hit.ceil_ofs(cx, cy, true))
		if absf(push) >= 16.0:
			push = 0.0
	var nv := Vector2(vel.x * (-REST if x_axis else REST), vel.y * -REST)
	if nv.y < 0.0:
		fall_t[i] = 0.0
	v[i] = nv
	p[i].y += push
