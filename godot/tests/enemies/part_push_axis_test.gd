# Which way a scattered body part is pushed out of the ground (0x822486b0, called by the part integrator 0x82247fd0): the cell 16 px back in x solid -> it came from above / below:
# pushed and reflected in y; the cell 16 px back in y solid -> in x; both free -> the smaller push, x on a tie; both solid -> pushed on both axes, reflected in y.
extends SceneTree
var th := TestHarness.new(self)
var h := StageHit.new()

func _init() -> void:
	SePlayer.enabled = false
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in range(20, h.h): _solid_at(tx, ty)      # flat ground from y 320
	for ty in range(10, 20): _solid_at(40, ty)           # a wall, x 640..655, standing on it
	_solid_at(10, 10)                                    # one lone block, x 160..175, y 160..175
	# flat floor: every column, seams too, throws the part up again and keeps its way along x
	var bad := []
	for x in range(300, 332):
		for vx: float in [60.0, -60.0]:
			var r := EnemyParts.step(h, Vector2(x + 0.5, 322.5), Vector2(vx, 100.0), 1.0, 0.5, 400.0, 0.0)
			if r.vel != Vector2(vx * 0.5, -50.0) or int(r.pos.y) != 319: bad.append([x, vx, r.vel, r.pos])
	th.check("flat floor: bounces up at every column, also at tile seams", bad.is_empty(), "%d of 64 wrong, e.g. %s" % [bad.size(), bad.slice(0, 2)])
	var w := EnemyParts.step(h, Vector2(645.5, 250.5), Vector2(80.0, 90.0), 1.0, 0.5, 400.0, 0.0)
	th.check("wall: thrown back in x", w.vel == Vector2(-40.0, 45.0) and int(w.pos.x) == 639, str(w))
	var c := EnemyParts.step(h, Vector2(161.5, 163.5), Vector2(50.0, 50.0), 1.0, 0.5, 400.0, 0.0)   # corner: x push 2, y push 4
	th.check("corner of a lone block: the smaller push (x)", c.vel == Vector2(-25.0, 25.0), str(c))
	c = EnemyParts.step(h, Vector2(163.5, 161.5), Vector2(50.0, 50.0), 1.0, 0.5, 400.0, 0.0)
	th.check("corner of a lone block: the smaller push (y)", c.vel == Vector2(25.0, -25.0), str(c))
	c = EnemyParts.step(h, Vector2(162.5, 162.5), Vector2(50.0, 50.0), 1.0, 0.5, 400.0, 0.0)
	th.check("equal pushes: x", c.vel == Vector2(-25.0, 25.0), str(c))
	th.finish()

func _solid_at(tx: int, ty: int) -> void:
	h.data[(ty * h.w + tx) * 2 + 1] = 3
