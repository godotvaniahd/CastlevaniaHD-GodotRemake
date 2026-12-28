# Dracula form 3 death grid (docs/enemies/DRA3.md "RE pass 3" death subs 3..6; draw 0x82289868, records made at sub 4): the p_x1dr00 frame 11 pose cut into 64 x 64 cells,
# 4096 records, row-major. Per cell: delay = (r + rand(0, 16)) x 0.1 + frand(0.05, 0.1) s (r = row 1..64, row 1 = top, INFERRED: the grid builder is the y-up sister of snip0's),
# fade speed frand(32, 64) alpha/s, velocity (rand(-8, 8), frand(16, 32)) px/s up. After its delay a cell loses alpha and rises; hidden at alpha 0 or offset > 1024.
class_name DraculaCellGrid extends Node2D

const N := 64
var tex: Texture2D = null
var org := Vector2.ZERO          # frame art offset (ox, oy) from the pivot
var mirror := false
var rgb := 1.0
var delay := PackedFloat32Array()
var speed := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var alpha := PackedFloat32Array()   # 0..255
var rise := PackedFloat32Array()
var drift := PackedFloat32Array()

func setup(frames: SpriteFrames, fid: int, p_mirror: bool, rng: RandomNumberGenerator) -> void:
	var f = frames.get_meta("frames")[fid]
	tex = OpdLoader.held(frames.get_meta("asset_dir") + "/" + f.png) as Texture2D
	org = Vector2(f.ox, f.oy)
	mirror = p_mirror
	scale.x = -1.0 if p_mirror else 1.0   # mirrored about the frame origin
	var n := N * N
	for a in [delay, speed, vx, vy, alpha, rise, drift]:
		a.resize(n)
	for r in N:
		for c in N:
			var i := r * N + c
			delay[i] = float((r + 1) + rng.randi() % 16) * 0.1 + rng.randf_range(0.05, 0.1)
			speed[i] = rng.randf_range(32.0, 64.0)
			vx[i] = float(int(rng.randi() % 16) - 8)
			vy[i] = rng.randf_range(16.0, 32.0)
			alpha[i] = 255.0
			rise[i] = 0.0
			drift[i] = 0.0
	queue_redraw()

func step(dt: float) -> void:
	for i in N * N:
		if alpha[i] <= 0.0:
			continue
		delay[i] -= dt
		if delay[i] > 0.0:
			continue
		alpha[i] -= speed[i] * dt
		rise[i] += vy[i] * dt
		drift[i] += vx[i] * dt
		if alpha[i] <= 0.0 or rise[i] > 1024.0:
			alpha[i] = 0.0
	queue_redraw()

func visible_cells() -> int:
	var n := 0
	for i in N * N:
		if alpha[i] > 0.0:
			n += 1
	return n

func _draw() -> void:
	if tex == null:
		return
	var w := tex.get_width()
	var h := tex.get_height()
	for r in N:
		var y0 := (r * h) / N
		var y1 := ((r + 1) * h) / N
		for c in N:
			var i := r * N + c
			if alpha[i] <= 0.0:
				continue
			var x0 := (c * w) / N
			var x1 := ((c + 1) * w) / N
			if x1 <= x0 or y1 <= y0:
				continue
			var dest := Rect2(Vector2(org.x + float(x0) + drift[i], org.y + float(y0) - rise[i]), Vector2(x1 - x0, y1 - y0))
			draw_texture_rect_region(tex, dest, Rect2(x0, y0, x1 - x0, y1 - y0), Color(rgb, rgb, rgb, alpha[i] / 255.0))
