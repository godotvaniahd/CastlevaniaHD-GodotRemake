## The Bible's flying pages (BI-P1; effect 2: ctor `0x8250ecf8`, feed `0x8250eee8`, update `0x8250f1d8`, draw `0x8250f528`; docs/attacks/subweapon/bible.md "Opus RE pass 2").
## Every Bible update feeds one page: speed s = frand(40, 80), v = s (f cos(h + pi/2), sin(h + pi/2)) (f = -1 facing left), start = P - v x frand(0.1, 0.3) (separate randoms
## for x and y), life frand(0.5, 1.0) s. A live page drifts pos -= v dt and turns angle -= W dt; it draws as a textured quad (`uy00_bp`) with alpha 255 x life. After the Bible's end
## flag the node frees itself when every page is dead. BI-P2 (read 2026-11-17): W = pi rad/s, a page starts at angle a = the Bible heading, and the quad has corners
## (+-3.5, +-4.5) px (x 2 at level 9) rotated by the 3D matrix Basis.from_euler(Vector3(a / 2, a, a)) (x = pitch a / 2, y = yaw a, z = roll a = XNA CreateFromYawPitchRoll, AT-P2-3); the exe works y-up, so the screen point is (x, -y).
class_name BiblePages extends Node2D

const TEXTURE := "res://assets/fx/common/uy00_bp.png"
const SPIN := PI             ## W (BI-P2)
const HALF := Vector2(3.5, 4.5)

var big := false             ## level 9 (+0x43): the quad is doubled

var pages: Array = []        ## {pos, v, angle, life}
var ended := false
var _tex: Texture2D = null

func _ready() -> void:
	top_level = true
	if ResourceLoader.exists(TEXTURE):
		_tex = load(TEXTURE)

## One page per Bible update (`0x8250eee8(heading, position)`): `pos` in world space.
func feed(heading: float, pos: Vector2, facing: int) -> void:
	if ended:
		return
	var f := -1.0 if facing < 0 else 1.0
	var s := randf_range(40.0, 80.0)
	var v := Vector2(f * cos(heading + PI / 2.0), sin(heading + PI / 2.0)) * s
	var start := Vector2(pos.x - v.x * randf_range(0.1, 0.3), pos.y - v.y * randf_range(0.1, 0.3))
	pages.append({"pos": start, "v": v, "angle": heading, "life": randf_range(0.5, 1.0)})

func finish() -> void:
	ended = true

func step(dt: float) -> void:
	for p in pages:
		if p.life > 0.0:
			p.life -= dt
			if p.life > 0.0:
				p.pos -= p.v * dt
				p.angle -= SPIN * dt
	pages = pages.filter(func(p): return p.life > 0.0)
	if ended and pages.is_empty():
		queue_free()
		return
	queue_redraw()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

## The four screen-space corners of a page quad (relative to the page position), unit order TL, TR, BR, BL of the unrotated quad.
func corners(angle: float) -> PackedVector2Array:
	var sc := 2.0 if big else 1.0
	var bs := Basis.from_euler(Vector3(0.5 * angle, angle, angle))
	var out := PackedVector2Array()
	for c in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:   # y-up corners
		var r: Vector3 = bs * Vector3(c.x * HALF.x * sc, c.y * HALF.y * sc, 0.0)
		out.append(Vector2(r.x, -r.y))
	return out

func _draw() -> void:
	if _tex == null:
		return
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for p in pages:
		var pts := corners(p.angle)
		for k in 4:
			pts[k] += p.pos
		var area := 0.0
		for k in 4:
			area += pts[k].x * pts[(k + 1) % 4].y - pts[(k + 1) % 4].x * pts[k].y
		if absf(area) < 0.05:   # edge-on page: nothing to draw (the triangulation fails on a flat quad)
			continue
		var col := Color(1, 1, 1, clampf(p.life, 0.0, 1.0))
		# The projected rectangle already has ordered corners, even nearly edge-on.
		draw_primitive(pts, PackedColorArray([col, col, col, col]), uvs, _tex)
