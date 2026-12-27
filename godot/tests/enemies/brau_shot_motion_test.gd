# Headless: godot --headless --path godot --script res://tests/enemies/brau_shot_motion_test.gd
# Brauner's shots beside the raw routines: the poison gas ends (0x824a5aa0 state 5: speed += 40 dt once per update, never above the 60.0 at 0x821c3000) and
# the ink (0x824a2638: move first, then the update; snap to the surface; the drag of the recall runs in every update).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	SePlayer.enabled = false
	create_timer(50.0).timeout.connect(func() -> void: quit(1))
	await process_frame
	_gas()
	_ink_fall()
	_ink_snap()
	_ink_recall()
	th.finish()

func _gas() -> void:
	var p := BraunerShot.new()
	p.kind = 1
	p.facing_dir = 1
	p.position = Vector2(1000, 300)
	p.set_physics_process(false)
	root.add_child(p)
	for i in 600:
		p._physics_process(DT)
		if p.sub == 5: break
	th.check("gas: reaches state 5", p.sub == 5, str(p.sub))
	var xa: float = p._ends[0].pos.x
	var xb: float = p._ends[1].pos.x
	var v := 0.0
	var d := 0.0
	for i in 180:
		v = 60.0 if v >= 60.0 else v + 40.0 * DT
		d += v * DT
		p._physics_process(DT)
	th.check("gas: ends creep apart, 40 px/s per s up to 60 px/s (3 s)", absf(p._ends[0].pos.x - xa - d) < 0.5 and absf(xb - p._ends[1].pos.x - d) < 0.5,
		"A %.1f B %.1f want %.1f" % [p._ends[0].pos.x - xa, xb - p._ends[1].pos.x, d])
	for i in 60 * 14:
		p._physics_process(DT)
	th.check("gas: stays until both ends have left the room", not p.dead, "t %.1f" % p.t)
	p.free()

func _ink(at: Vector2, v: Vector2, solid := Callable()) -> BraunerInk:
	var b := BraunerInk.new()
	b.position = at
	b.is_solid = solid
	b.set_physics_process(false)
	root.add_child(b)
	b.vel = v
	return b

func _ink_fall() -> void:
	var b := _ink(Vector2(3500, 300), Vector2(100, -50))
	var p := b.position
	var v := b.vel
	for i in 30:
		p += v * DT
		v.y += 500.0 * DT
		b._physics_process(DT)
	th.check("ink: moves by the speed of the update before", b.position.distance_to(p) < 0.01, "%s want %s" % [b.position, p])
	b.free()

func _grid(solid_at: Callable) -> StageHit:
	var sh := StageHit.new()
	sh.w = 300
	sh.h = 60
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			if solid_at.call(x, y):
				sh.data[(y * sh.w + x) * 2 + 1] = 3
	return sh

func _ink_snap() -> void:
	# floor row 39 (y 624), straight down onto column x 3500 (cell 218, 3488..3503): x -1 - (3500 & 15), y to the free row 623
	var f := _grid(func(_x: int, y: int) -> bool: return y >= 39)
	var b := _ink(Vector2(3500, 618), Vector2(0, 120), f.point)
	for i in 10:
		b._physics_process(DT)
		if b.state == 3: break
	th.check("ink: lands on the row above the floor, at the left edge of its cell", b.state == 3 and int(b.position.y) == 623 and int(b.position.x) == 3487, "%s state %d" % [b.position, b.state])
	b.free()
	# wall left of x 3312 (cell 206 and lower solid), moving left at y 400: first free column 3312, and the floor probe lifts it by whole cells (17..32 px)
	var w := _grid(func(x: int, _y: int) -> bool: return x <= 206)
	var c := _ink(Vector2(3320, 400), Vector2(-200, 0), w.point)
	for i in 10:
		c._physics_process(DT)
		if c.state == 3: break
	var py := 400.0
	th.check("ink: a wall on the left holds it at the first free column, a cell or two higher", c.state == 3 and int(c.position.x) == 3312 and c.position.y < py - 12.0 and c.position.y > py - 33.0, "%s state %d" % [c.position, c.state])
	c.free()

func _ink_recall() -> void:
	var b := _ink(Vector2(3000, 300), Vector2.ZERO)
	b.recall(Vector2(3600, 300))
	var top := 0.0
	for i in 240:
		b._physics_process(DT)
		top = maxf(top, absf(b.vel.x))
	# equilibrium of v = v x k + 10 with k in 0.80 .. 0.85: 50 .. 66.7
	th.check("ink: the recall flies at 50 to 67 px/s", top > 50.0 and top < 67.0, "top %.1f" % top)
	b.free()
