# Headless test: godot --headless --path godot --script res://tests/enemies/ribbon_spark_test.gd   (docs/EFFECTS.md "Ribbon spark")
# The exe's ribbon strip (class 0x82236468): speed 500 +- 50 in a +-0.349 cone, life 0.1 +- 0.05, head step v x clamp(1.5 - age / life, 0, 1) x dt then v.y += 5000 dt,
# a trail of at most 6 samples (5 segments) at a 1/60 s step, freed at its life; the Buer / Disc Armor wrappers pass their parameter blocks.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var stage := Node2D.new()
	root.add_child(stage)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var dt: float = 1.0 / 60.0
	# initial velocity / life ranges over many strips
	var smin := 1e9
	var smax := 0.0
	var lmin := 1e9
	var lmax := 0.0
	var amax := 0.0
	for i in 200:
		var s := BuerSpark.spawn(stage, Vector2(100, 100), Vector2(0, -1), r)
		smin = minf(smin, s.vel.length())
		smax = maxf(smax, s.vel.length())
		lmin = minf(lmin, s.life)
		lmax = maxf(lmax, s.life)
		amax = maxf(amax, absf(s.vel.angle_to(Vector2(0, -1))))
		s.free()
	th.check("Buer speed in [450, 550]", smin >= 450.0 and smax <= 550.0 and smax - smin > 60.0, str(smin, " ", smax))
	th.check("Buer life in [0.05, 0.15]", lmin >= 0.05 and lmax <= 0.15 and lmax - lmin > 0.05, str(lmin, " ", lmax))
	th.check("Buer cone <= 0.349 rad", amax <= 0.3491 and amax > 0.25, str(amax))
	var d := DiscArmorSpark.spawn(stage, Vector2(100, 100), Vector2(1, -0.5), r)
	th.check("Disc life in [0.06, 0.1], speed [400, 600], 4 strips per emission", d.life >= 0.06 and d.life <= 0.1 and d.vel.length() >= 400.0 and d.vel.length() <= 600.0 and stage.get_children().filter(func(c): return c is DiscArmorSpark).size() == 4, str(d.life, " ", d.vel.length()))
	for c: DiscArmorSpark in stage.get_children():
		var before: Vector2 = c.vel
		c._physics_process(dt)
		th.check("Disc strip keeps its velocity on layer 3", c.vel == before
			and c.z_index == DrawOrder.layer_depth(3, 65535.0))
		c.free()
	# one strip, step by step: deceleration k and gravity
	var s := RibbonSpark.spawn_strip(stage, Vector2.ZERO, Vector2(1, 0), 0.0, 500.0, 0.0, 0.1, 0.0, r)
	s._physics_process(dt)
	var k1 := clampf(1.5 - dt / 0.1, 0.0, 1.0)
	th.check("frame 1: head moved by v x k x dt (k = 1), then v.y += 5000 dt", absf(s.hist[0][0].x - 500.0 * k1 * dt) < 0.01 and absf(s.vel.y - 5000.0 * dt) < 0.01, str(s.hist[0][0], s.vel))
	for i in 3:
		s._physics_process(dt)
	th.check("trail: at most 6 samples", s.samples.size() >= 2 and s.samples.size() <= 6, str(s.samples.size()))
	for i in 5:
		s._physics_process(dt)
	await process_frame
	th.check("freed at its life (0.1 s = 6 updates)", not is_instance_valid(s) or s.is_queued_for_deletion())
	th.finish()
