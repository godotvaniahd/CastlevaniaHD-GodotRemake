# Headless: godot --headless --path godot --script res://tests/gimmicks/snow_test.gd
# snow (docs/gimmicks/snow.md): mode / count / area from the params, placement ranges, re-placement when a flake leaves the area, layers.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var so := Node2D.new()
	root.add_child(so)
	var a := GimmickSnow.add_to(so, {"x": 0, "y": 0, "params": [0, 25, 0, 0]})
	var b := GimmickSnow.add_to(so, {"x": 1800, "y": 0, "params": [1, 70, 1200, 220]})
	var c := GimmickSnow.add_to(so, {"x": 0, "y": 0, "params": [5, 3, 0, 0]})
	th.check("mode 0 screen snow: 25 flakes, behind the room (BG2)", a.mode == 0 and a.flakes.size() == 25 and a.z_index == DrawOrder.BG2)
	th.check("mode 1 area snow: 70 flakes, rect from the object point, in front (FRONT)", b.mode == 1 and b.flakes.size() == 70 and b.area == Rect2(1800, 0, 1200, 220) and b.z_index == DrawOrder.FRONT)
	th.check("mode >= 2 -> 0", c.mode == 0)
	var ok := true
	for f in b.flakes:
		ok = ok and f.p.x >= 0.0 and f.p.x <= 1200.0 and f.p.y <= -10.0 and f.p.y >= -20.0 and f.v.x >= -0.3 and f.v.x <= 0.3 and f.v.y <= -0.3 and f.v.y >= -1.2 and absf(f.spin) <= 0.3 and f.k == 2
	th.check("placement x 0..w, 10..20 above the top, velocity (+-0.3, -1.2..-0.3), spin +-0.3, mode 1 drift class 2", ok)
	var kk := {}
	for f in a.flakes:
		kk[f.k] = true
	th.check("mode 0 drift classes 0 and 1", kk.has(0) and kk.has(1) and not kk.has(2), str(kk.keys()))
	# one flake: per-frame velocity, alpha ramp 0 -> 0.7 at 2 / s (0.35 s), spin x dt
	var d := GimmickSnow.add_to(so, {"x": 0, "y": 0, "params": [1, 1, 400, 200]})
	var f0: Dictionary = d.flakes[0]
	f0.v = Vector2(0.2, -0.6)
	f0.spin = 0.3
	var p0: Vector2 = f0.p
	await physics_frame
	await physics_frame
	await physics_frame
	var dt := 1.0 / 60.0
	var nf: float = roundf((f0.p.y - p0.y) / 0.6)   # frames stepped
	th.check("velocity per frame: n frames = n x (0.2, 0.6) px (y down)", nf >= 2.0 and f0.p.distance_to(p0 + Vector2(0.2, 0.6) * nf) < 0.05, str([nf, f0.p - p0]))
	th.check("alpha fades in at 2 / s", absf(f0.alpha - 2.0 * nf * dt) < 0.01, str(f0.alpha))
	th.check("rotation += c dt", absf(f0.rot - 0.3 * nf * dt) < 0.01, str(f0.rot))
	for i in 25:
		await physics_frame
	th.check("alpha stops at 0.7 (state 1)", f0.alpha == 0.7 and f0.st == 1)
	f0.p = Vector2(100, 201)   # below the area bottom (y <= y0 - h): fade out at 5 / s, re-placed at 0
	await physics_frame
	th.check("leaving the area starts the fade-out", f0.st == 2)
	var n0: int = d.stats.placed
	for i in 12:
		await physics_frame
	th.check("0.14 s later: re-placed with a fresh flake (alpha 0, state 0, above the top)", d.stats.placed == n0 + 1 and f0.st == 0 and f0.p.y < 0.0, str([d.stats.placed, n0, f0.st, f0.p]))
	var n: int = b.stats.placed
	for i in 1200:
		await physics_frame
	th.check("flakes that leave the area are re-placed (still 70, more placements)", b.flakes.size() == 70 and b.stats.placed > n, str(b.stats.placed))
	var inside := true
	for f in b.flakes:
		inside = inside and f.p.y <= 220.0 + 80.0
	th.check("flakes stay near the area", inside)
	# mode 0 drift: the camera moving right by 10 px moves a class-0 flake 10 px left and a class-1 flake 9 px left (zoom 1)
	a._physics_process(1.0 / 60.0)
	var k := PlayerCamera.canvas_k(root)   # canvas px per px of the original picture: the view at zoom 1
	root.canvas_transform = Transform2D(0.0, Vector2(k, k), 0.0, Vector2(-10, -10) * k)   # its top-left moves (+10, +10) in the world
	var fa: Dictionary = a.flakes[0]
	fa.k = 0
	fa.v = Vector2.ZERO
	var fb: Dictionary = a.flakes[1]
	fb.k = 1
	fb.v = Vector2.ZERO
	var xa: float = fa.p.x
	var xb: float = fb.p.x
	var ya: float = fa.p.y
	var yb: float = fb.p.y
	a._physics_process(1.0 / 60.0)
	root.canvas_transform = Transform2D.IDENTITY
	th.check("drift against the scroll: class 0 -10 px, class 1 -9 px", absf(fa.p.x - (xa - 10.0)) < 0.01 and absf(fb.p.x - (xb - 9.0)) < 0.01, str([fa.p.x - xa, fb.p.x - xb]))
	th.check("drift y with the camera, no class factor: a (+10, +10) camera step moves class 0 by (-10, +10), class 1 by (-9, +10)", absf(fa.p.y - (ya + 10.0)) < 0.01 and absf(fb.p.y - (yb + 10.0)) < 0.01, str([fa.p.y - ya, fb.p.y - yb]))
	so.queue_free()
	await physics_frame
	th.finish()
