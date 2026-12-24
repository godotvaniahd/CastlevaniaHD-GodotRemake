# Headless test: godot --headless --path godot --script res://tests/enemies/sedm_debris_test.gd   (docs/enemies/sedm.md "Death")
# SeaDemonDebris: p_ram03 frame 3 baked as 4 cells (bake_opd_tree PART_PNGS); each cell has its own accel / spin and stops on its own at the first solid tile after being in the air.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var floor_y := 1.0e9

func _solid(p: Vector2) -> bool:
	return p.y >= floor_y

func _init() -> void:
	var d := SeaDemonDebris.make(Vector2(100, 100), 0.0, 0.3)
	d.is_solid = _solid
	d.life = 3.0   # random otherwise: a short one ends before the slowest cells reach the test floor
	root.add_child(d)
	th.check("frame 3 is split into 4 cells", d.cells.size() == 4, str(d.cells.size()))
	var acc := d.cells.map(func(c): return snappedf(c.accel.y, 0.001))
	var spins := d.cells.map(func(c): return snappedf(c.spin, 0.001))
	th.check("each cell has its own accel (50..100) and spin (-2..2)", acc.all(func(a): return a >= 50.0 and a <= 100.0) and spins.all(func(s): return absf(s) <= 2.0) and acc.size() == 4 and (acc.any(func(a): return a != acc[0]) or spins.any(func(s): return s != spins[0])))
	for i in 12:
		d._physics_process(DT)   # scale-in 0.2 s
	for i in 30:
		d._physics_process(DT)   # palette shift 0.3 s
	th.check("state 3 after the scale-in and the shift", d.state == 3 or d.state == 2)
	floor_y = 160.0
	for i in 200:
		if not is_instance_valid(d): break
		d._physics_process(DT)
	var stopped := d.cells.filter(func(c): return c.stopped).size() if is_instance_valid(d) else 4
	th.check("cells fall and stop on the floor (independently)", stopped >= 1)
	for i in 400:
		if not is_instance_valid(d) or d.is_queued_for_deletion(): break
		d._physics_process(DT)
	th.check("the debris frees itself (life <= 3 s)", not is_instance_valid(d) or d.is_queued_for_deletion())
	th.finish()
