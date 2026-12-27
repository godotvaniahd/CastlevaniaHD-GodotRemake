# Headless: godot --headless --path godot --script res://tests/enemies/shot_tile_offset_test.gd
# The point the shot shell asks for a tile (0x824823a0: position + tile offset +0x34 / +0x38 = DLL +0x6c / +0x70, setter vt+0xb4). Written by the shot DLLs: the Famicom axe and bone,
# Soma's bone, the retro axe and boomerang = velocity x dt of every update (one step ahead); Kyokotsu's katana = 14 px ahead while it slashes; the retro dagger and fire bomb never.
extends SceneTree
const DT := 1.0 / 60.0
const WALL := 400.0
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(40.0).timeout.connect(func() -> void: quit(1))
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var solid := func(p: Vector2) -> bool: return p.x >= WALL
	var ow := Node2D.new()
	ow.position = Vector2(100, 640)
	root.add_child(ow)
	for start in [370.0, 370.7, 371.3, 372.9]:
		var ax := DllShotAxe.make(Vector2(start, 600), false, 10.0, ow, func() -> bool: return false, rng)
		ax.is_solid = solid
		ax.state = 0
		_run("Famicom axe from %.1f" % start, ax, func(s) -> bool: return s.vel == Vector2.ZERO and not s.harmful, func(s) -> Vector2: return s.vel * DT)
		var bo := DllShotBone.make(Vector2(start, 100), Vector2(150, -200), false, 10.0, rng)

		bo.is_solid = solid
		_run("Famicom bone from %.1f" % start, bo, func(s) -> bool: return s.vel == Vector2.ZERO, func(s) -> Vector2: return s.vel * DT)
		for c in [[BelmontRetroAxe, "retro axe", 1.0], [BelmontRetroBoomerang, "retro boomerang", 1.0], [BelmontRetroDagger, "retro dagger", 0.0], [BelmontRetroFireBomb, "retro fire bomb", 0.0]]:
			var sh: BelmontShot = c[0].new()
			sh.is_solid = solid
			sh.tile_type = func(p: Vector2) -> int: return 3 if p.x >= WALL else 0
			sh.dir = 1
			sh.position = Vector2(start, 100)
			_run("%s from %.1f" % [c[1], start], sh, func(s) -> bool: return s.ended or s.get("lit") == true, func(s) -> Vector2: return s.vel * DT * float(c[2]))
	th.finish()

## Steps the shot until it stops. The expected contact: the first update after which position + offset lies in the wall.
func _run(label: String, s: Node2D, stopped: Callable, offset: Callable) -> void:
	root.add_child(s)
	s.set_physics_process(false)
	var near := -INF
	for i in 400:
		if s.has_method("step"):
			s.step(DT)
		else:
			s._physics_process(DT)
		if stopped.call(s):
			th.check(label + ": stops in the first update whose test point lies in the wall", near > -INF and near < WALL and _next >= WALL, "point before %.2f, at the stop %.2f" % [near, _next])
			s.queue_free()
			return
		var o: Vector2 = offset.call(s)
		near = s.position.x + o.x
		_next = s.position.x + s.vel.x * DT + (s.vel.x * DT if o.x != 0.0 else 0.0)   # the same point one update later (vx kept)
	th.check(label + ": stops at the wall", false)
	s.queue_free()

var _next := 0.0
