# Headless test: godot --headless --path godot/godot --script res://tests/gimmicks/pendulum_ride_test.gd   (docs/gimmicks/furiko.md "Riding" / "Side contact")
# V bug 2026-12-08: the player fell through the furiko bob and got stuck in it when jumping in from the side.
# Riders: message 0x204 -> displacement 0x205 each move (0x823a0640 = PS3 PendulumClock::notifyVelocity); bob box (x +- h, y +- h) floats (0x823a0480 = setHitRect).
# Side: the player's horizontal resolver 0x82456EF8 pushes the body out of a solid room box every frame (right edge first, <= 16 px).
extends SceneTree
var th := TestHarness.new(self)

func _f32(v: float) -> int:
	var bb := PackedByteArray(); bb.resize(4); bb.encode_float(0, v)
	return bb.decode_u32(0)

func _inside(p: Player, g: GimmickPendulum) -> int:   # how many body pixel columns (rows above the feet, the pixels the player probes) are inside the bob box
	var b := p.col_box()
	var x := int(floor(p.fx)); var y := int(floor(p.fy))
	var r := g.rect()
	var n := 0
	for cx in range(x + int(b.position.x), x + int(b.end.x) + 1):
		for cy in range(y + int(b.position.y), y):
			if r.has_point(Vector2(cx, cy)):
				n += 1
				break
	return n

func _empty_hit() -> StageHit:   # 1024 x 512 px of empty cells: only the bob is solid
	var h := StageHit.new()
	h.w = 64; h.h = 32
	h.data = PackedByteArray(); h.data.resize(64 * 32 * 2)
	return h

func _player(hit: StageHit, so: StageObjects) -> Player:
	var p := Player.new()
	p.hit = hit
	p.use_script = true
	root.add_child(p)
	so.players = [p]
	return p

func _init() -> void:
	GameInput.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var g: GimmickPendulum = so.nodes_by_index[2]   # (1968,2200) type 0, amp 35, period 3.5: bob 24 x 24
	var p := _player(hit, so)
	# 1. riding: stand on the bob top, a whole period (3.5 s) without losing the ground, carried along the arc
	p.fx = g.position.x; p.fy = g.rect().position.y; p.position = Vector2(int(p.fx), int(p.fy)); p.on_ground = true
	var lost := -1
	var off := 0.0
	var minx := INF; var maxx := -INF
	for i in 210:
		await physics_frame
		if not p.on_ground and lost < 0:
			lost = i
		off = maxf(off, absf(p.fx - g.position.x))
		minx = minf(minx, p.fx); maxx = maxf(maxx, p.fx)
	th.check("rides the bob a whole period without falling", lost < 0, "lost at frame %d" % lost)
	th.check("carried with the swing (stays over the bob, both turning points)", off < 2.0 and maxx - minx > 100.0, "off %.2f span %.1f" % [off, maxx - minx])
	th.check("feet on the bob's first solid row", int(p.fy) == int(ceilf(g.rect().position.y)) and not _inside(p, g), "fy %.2f top %.2f" % [p.fy, g.rect().position.y])
	# 2. landing: drop from 30 px above the bob near the bottom of the swing
	var so2 := StageObjects.new()
	so2.begin_stage()
	root.add_child(so2)
	var h2 := _empty_hit()
	so2.hit = h2
	var slow := GimmickPendulum.add_to(so2, {"x": 500, "y": 100, "params": [0, 0, _f32(10.0), _f32(6.0), _f32(0.0)]})
	var q := _player(h2, so2)
	q.fx = slow.position.x; q.fy = slow.rect().position.y - 30.0; q.position = Vector2(int(q.fx), int(q.fy)); q.on_ground = false
	var landed := -1
	for i in 60:
		await physics_frame
		if q.on_ground and landed < 0:
			landed = i
	th.check("a drop onto the bob lands on it", landed >= 0 and absf(q.fy - ceilf(slow.rect().position.y)) < 1.0, "landed %d fy %.2f top %.2f" % [landed, q.fy, slow.rect().position.y])
	# 3. the bob swinging into a body standing in its path pushes it out, never inside
	so2.players = []
	q.queue_free()
	var so3 := StageObjects.new()
	so3.begin_stage()
	root.add_child(so3)
	var h3 := _empty_hit()
	so3.hit = h3
	var sw := GimmickPendulum.add_to(so3, {"x": 500, "y": 100, "params": [0, 0, _f32(35.0), _f32(3.5), _f32(0.0)]})   # bob at (500, 196), swings right first
	var r := _player(h3, so3)
	r.fx = 530.0; r.fy = 220.0; r.position = Vector2(r.fx, r.fy); r.on_ground = false; r.gravity = 0.0   # hanging in the bob's path, beside it
	var was_in := false
	var pushed := false
	for i in 40:
		await physics_frame
		r.vel.y = 0.0
		was_in = was_in or _inside(r, sw)
		pushed = pushed or r.fx > 531.0
	th.check("swinging bob pushes the body ahead of it", pushed, "fx %.2f bob %s" % [r.fx, sw.position])
	th.check("... and the body is never left inside the bob", not was_in)
	# 4. jump into the bob from the side: never stuck inside, free to move away afterwards
	so3.players = []
	r.queue_free()
	var so4 := StageObjects.new()
	so4.begin_stage()
	root.add_child(so4)
	var h4 := _empty_hit()
	so4.hit = h4
	var sj := GimmickPendulum.add_to(so4, {"x": 500, "y": 100, "params": [0, 0, _f32(35.0), _f32(3.5), _f32(PI)]})   # starts at the bottom swinging left (toward the jumper)
	var j := _player(h4, so4)
	j.fx = 430.0; j.fy = 220.0; j.position = Vector2(j.fx, j.fy); j.on_ground = false; j.gravity = 0.0
	var stuck := 0
	var touched := false
	var any_in := false
	for i in 90:
		j.script_in = Vector3(1.0, 0.0, 0.0)   # hold right into the bob
		await physics_frame
		j.vel.y = 0.0
		var n_in := _inside(j, sj)
		touched = touched or int(floor(j.fx)) + 4 >= int(ceilf(sj.rect().position.x)) - 1
		if n_in > 0:
			any_in = true
			stuck += 1
			print("frame %d: %d cols inside, fx %.2f bob %s gnd %s" % [i, n_in, j.fx, sj.rect(), j.on_ground])
	th.check("side jump into the swinging bob: touches it, the body never stays inside it", touched and not any_in, "frames inside %d" % stuck)
	var x0 := j.fx
	sj.rate = 0.0   # freeze the bob, walk away to the left
	for i in 20:
		j.script_in = Vector3(-1.0, 0.0, 0.0)
		await physics_frame
		j.vel.y = 0.0
	th.check("... and can move away from it afterwards", j.fx < x0 - 10.0, "%.1f -> %.1f" % [x0, j.fx])
	th.finish()
