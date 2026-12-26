# The Frozen Shade's breath at walls (0x824dc668): the point 10 px ahead is tested with the right-edge probe 0x823c2720 and the floor probe 0x823c2d80 whichever way the particle flies;
# flying left or up the same (negative) result is negated. Push x 8 goes into the velocity.
extends SceneTree
var th := TestHarness.new(self)

func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 40
	h.h = 40
	h.data.resize(h.w * h.h * 2)
	return h

func _init() -> void:
	SePlayer.enabled = false
	create_timer(20.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var cases := [
		["left", Vector2.LEFT, Vector2i(9, 20), Vector2(166.0, 328.0)],     # ahead x 156 = 12 px into the cell 144..159
		["right", Vector2.RIGHT, Vector2i(9, 20), Vector2(138.0, 328.0)],   # ahead x 148 = 4 px into it
		["up", Vector2.UP, Vector2i(20, 9), Vector2(328.0, 166.0)],
		["down", Vector2.DOWN, Vector2i(20, 9), Vector2(328.0, 138.0)],
	]
	for c: Array in cases:
		var h := _grid()
		for v in 2:
			h.data[(c[2].y * h.w + c[2].x) * 2 + v] = 3   # solid cell
		var p := FrozenBreathParticle.new()
		p.hit = h
		p.position = c[3]
		root.add_child(p)
		p.set_physics_process(false)
		p._physics_process(0.0)
		var u: Vector2 = c[1]
		p.vel = u * 120.0
		var q: Vector2 = p.position + u * 10.0
		var r := h.edge_r(int(q.x), int(p.position.y), true) if u.x != 0.0 else h.floor_ofs(int(p.position.x), int(q.y), false, true)
		th.check("%s: the probe point lies in the wall" % c[0], r < 0, str(r))
		p._physics_process(1.0 / 60.0)
		var want := u * 120.0 - u * absf(float(r)) * 8.0
		th.check("%s: pushed back by 8 x the same probe (%d)" % [c[0], r], p.vel.is_equal_approx(want), "%s, not %s" % [p.vel, want])
		th.check("%s: starts to fade next update" % c[0], p.wall)
		p.free()
	th.finish()
