# snow (00_01, four objects; create 0x823a6060, vtable 0x821e7550, Init 0x823a62a0, Update 0x823a64a0, Draw 0x823a69e0, flake placement 0x823a65d0;
# docs/gimmicks/snow.md "RE"). Weather decoration: no collision, no hit, no sound, no save.
# - Init: mode = p0 (>= 2 -> 0), count = p1; mode 0 (screen): area = the screen width x 220 from the screen top; mode 1: area = (x, y, p2, p3) in the world.
# - State 0 spawns `count` flakes; each is placed by 0x823a65d0: x = rand(0, width), y = rand(10, 20) from the area top, launch terms
#   (rand(-0.3, 0.3), rand(-1.2, -0.3), rand(-0.3, 0.3)); a flake that leaves the area is re-placed. Mode 0: layer 1 (BG2, behind the room, screen-fixed),
#   mode 1: layer 5 (FRONT, in front of everything). Draw: untextured quads, vertex alpha = flake alpha.
# Flake init 0x823a70f0 / step 0x823a6df8 / corners 0x823a7228 (read 2026-11-14, docs "RE pass 2"): a 1 x 1 square (mode 0: zoom px), velocity (a, b) added every FRAME
# (a = frand(-0.3, 0.3), b = frand(-1.2, -0.3), y up), rotation += c dt (c = frand(-0.3, 0.3)), alpha fades in at 2 / s to 0.7, the flake leaves the area when y <= y0 - h or
# x <= x0 / x >= x0 + w and fades out at 5 / s, then is re-placed; mode 0 flakes (drift class k = rand(0, 2)) also move with the camera: x by (1 - 0.1 k) x zoom against the scroll, y by zoom with the camera (no class factor).
# Placement y = frand(10, 20) above the area top (y up). Draw depth 100 on the layer (BG2 for mode 0, FRONT for mode 1), colour white (shader name dchd_constant_color, INFERRED).
class_name GimmickSnow extends Node2D

const PLACE_Y_MIN := 10.0
const PLACE_Y_MAX := 20.0
const SCREEN_H := 220.0          # 0x821d5958
const FPS := 60.0                # the velocity terms are px per frame (not scaled by dt)
const ALPHA_MAX := 0.7           # 0x82103bc8
const FADE_IN := 2.0             # 0x821d8f38
const FADE_OUT := 5.0            # 0x821d8700
const DRIFT_STEP := 0.1          # 0x821037d8: class k moves (1 - 0.1 k) of the camera

var mode := 0                    # +0xec
var count := 0                   # +0xf0
var area := Rect2(0, 0, 1920, 220)
var flakes: Array = []           # {p (px from the area top-left, y down), v (a, b: y up per frame), spin, rot, alpha, st (0 in, 1 inside, 2 out), k (drift class)}
var zoom := 1.0                  # the original's camera zoom (mode 0: flake size and drift, in px of its 1920 x 1080 picture)
var _last_tl := Vector2.INF
var stats := {"placed": 0}      # tests: placements (spawns + re-placements); a Dictionary so the host gimmick digest (int vars only) ignores this random-driven counter

static func add_to(so: Node, o: Dictionary) -> GimmickSnow:
	var g := GimmickSnow.new()
	var p: Array = o.params
	g.mode = int(p[0]) if p.size() > 0 else 0
	if g.mode >= 2:
		g.mode = 0
	g.count = int(p[1]) if p.size() > 1 else 0
	if g.mode == 1:
		g.area = Rect2(float(o.x), float(o.y), float(p[2]), float(p[3]))
		g.z_index = DrawOrder.FRONT
	else:
		g.area = Rect2(0, 0, PlayerCamera.REF.x, SCREEN_H)
		g.z_index = DrawOrder.BG2
	so.add_child(g)
	g.build()
	return g

func build() -> void:
	for i in count:
		var f := {"p": Vector2.ZERO, "v": Vector2.ZERO, "spin": 0.0, "rot": 0.0, "alpha": 0.0, "st": 0, "k": 2}
		_place(f)
		flakes.append(f)

func _place(f: Dictionary) -> void:   # 0x823a65d0 + init 0x823a70f0
	stats.placed += 1
	f.p = Vector2(randf_range(0.0, area.size.x), -randf_range(PLACE_Y_MIN, PLACE_Y_MAX))   # y up 10..20 above the area top
	f.v = Vector2(randf_range(-0.3, 0.3), randf_range(-1.2, -0.3))
	f.spin = randf_range(-0.3, 0.3)
	f.rot = 0.0
	f.alpha = 0.0
	f.st = 0
	f.k = randi() % 2 if mode == 0 else 2

func _view() -> void:   # mode 0 is screen space: the node sits on the view's top-left corner and counts px of the 1920 x 1080 picture
	var vp := get_viewport()
	if vp == null:
		return
	var ct := vp.get_canvas_transform()
	zoom = PlayerCamera.view_zoom(vp)
	position = ct.affine_inverse() * Vector2.ZERO
	scale = Vector2.ONE / zoom

func _process(_dt: float) -> void:
	if mode == 0:
		_view()
	else:
		position = area.position
	queue_redraw()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	var h := area.size.y * (zoom if mode == 0 else 1.0)
	var cam := Vector2.ZERO   # camera movement in screen px since the last frame
	if mode == 0:
		_view()
		if _last_tl != Vector2.INF:
			cam = (position - _last_tl) * zoom
		_last_tl = position
	for f in flakes:
		f.p += Vector2(f.v.x, -f.v.y) * FPS * dt   # y up -> y down
		f.rot = wrapf(f.rot + f.spin * dt, -PI, PI)
		if f.k != 2:   # the screen snow follows the world: against the scroll, class k moves (1 - 0.1 k) of it
			f.p.x -= cam.x * (1.0 - DRIFT_STEP * f.k)   # exe 0x823a6850: dx = -(cx - prev), dy = cy - prev with cy y-up: x against the scroll, y with the camera (no class factor)
			f.p.y += cam.y
		match int(f.st):
			0:
				f.alpha += FADE_IN * dt
				if f.alpha >= ALPHA_MAX:
					f.alpha = ALPHA_MAX
					f.st = 1
			1:   # leaves the area: y <= y0 - h (below), x <= x0 or x >= x0 + w
				if f.p.y >= h or f.p.x <= 0.0 or f.p.x >= area.size.x:
					f.st = 2
			2:
				f.alpha -= FADE_OUT * dt
				if f.alpha <= 0.0:
					_place(f)

func _draw() -> void:
	var sz := zoom if mode == 0 else 1.0
	for f in flakes:
		if f.alpha <= 0.0:
			continue
		draw_set_transform(f.p, f.rot, Vector2.ONE)
		draw_rect(Rect2(-sz * 0.5, -sz * 0.5, sz, sz), Color(1, 1, 1, f.alpha))
