# Headless test: godot --headless --path godot --script res://tests/stage/balance_test.gd   (docs/roadmap/M1/46)
extends SceneTree
var th := TestHarness.new(self)

func _wait(s: float) -> void:
	await create_timer(s, true, true).timeout

# fixes 7-9: direction code + delay, probe on the return, tile-hit probe point. Weights are fed as an online host with no local player
# would see them: here by stubbing weigh() through a subclass.
class Weighted extends GimmickBalance:
	var w := 0
	func weigh(_players: Array) -> int:
		return w

# Steps until the pans move; returns the number of ticks that passed without motion.
func _idle_ticks(b: GimmickBalance) -> int:
	var from := b.offset
	var n := 0
	while b.offset == from and n < 120:
		b.step(1.0 / 60.0, [])
		n += 1
	return n - 1

func _direction_and_probe() -> void:
	var b := Weighted.new()
	b.setup(Vector2(200, 20), 96.0, 136.0)
	b.w = 1
	var first := _idle_ticks(b)
	th.check("left player at rest: 0.4 s wait, then sinks (code 1)", first >= 23 and first <= 25 and b.offset > 0.0 and b.code == 1, str(first))
	for i in 60: b.step(1.0 / 60.0, [])
	b.w = 0
	var back := _idle_ticks(b)
	th.check("step off: 0.4 s wait before the return (code 2)", back >= 23 and back <= 25 and b.code == 2, str(back))
	for i in 120: b.step(1.0 / 60.0, [])
	th.check("level, code kept", b.offset == 0.0 and b.code == 2)
	b.w = -1
	th.check("right player after that return: no wait (same code)", _idle_ticks(b) == 0 and b.offset < 0.0)
	for i in 60: b.step(1.0 / 60.0, [])
	b.w = 0
	for i in 180: b.step(1.0 / 60.0, [])
	b.w = 1
	th.check("left player after a rising return (code 1): no wait", b.offset == 0.0 and b.code == 1 and _idle_ticks(b) == 0)
	# fix 8: a floor under the right pan's level position stops it on the way back down
	var h := StageHit.new()
	h.w = 40
	h.h = 40
	h.data.resize(40 * 40 * 2)
	for tx in range(15, 19):
		h.set_grid_type(tx, 16, 3)   # y 256..271, above the level top 277
	b.hit = h
	b.w = 0
	b.code = 1
	b.wait = 0.0
	b.offset = 40.0
	b.right.position = b.pan_pos(false)
	for i in 180:
		b.step(1.0 / 60.0, [])
		b.left.position = b.pan_pos(true)
		b.right.position = b.pan_pos(false)
	th.check("return: the right pan stops at the floor", b.code == 2 and b.offset >= 21.0 and b.offset <= 23.0, str(b.offset))
	# fix 9: the left pan's left end hangs over a gap: the floor probe runs at the tile cell the line hit
	var g := StageHit.new()
	g.w = 40
	g.h = 40
	g.data.resize(40 * 40 * 2)
	for tx in range(9, 11):
		g.set_grid_type(tx, 21, 3)
	b.hit = g
	b.code = 1
	b.offset = 60.0
	b.left.position = b.pan_pos(true)
	th.check("probe at the walk point (x 148), not at the line's left end", b._probe(60.0, 62.0) == 58.0, str(b._probe(60.0, 62.0)))
	for n in [b.left, b.right, b]:
		n.free()

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var o: Dictionary = {}
	for x in so.data.get("objects", []):
		if x.name == "balance": o = x
	th.check("balance in set.dat", not o.is_empty(), str(o.get("params")))
	var b: GimmickBalance = so.get_children().filter(func(c): return c is GimmickBalance)[0]   # the stage built it (a second one would be probed as a platform)
	var lr: Rect2 = b.left.rect(); var rr: Rect2 = b.right.rect()
	th.check("left pan 3232..3280, right 3376..3424, top 2273, 48x8 one-way (kind 0x20000001)", lr == Rect2(3232, 2273, 48, 8) and rr == Rect2(3376, 2273, 48, 8) and not b.left.solid and not b.right.solid, "%s %s" % [lr, rr])
	th.check("max travel p1-32 = 104", b.max_travel == 104.0)
	await th.setup()
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	so.players = [p]
	var y0 := b.left.position.y
	p.fx = b.left.position.x; p.fy = y0; p.position = Vector2(p.fx, p.fy); p.on_ground = true
	await _wait(0.3)
	th.check("0.4 s delay before moving", b.left.position.y == y0, str(b.left.position.y - y0))
	await _wait(0.6)   # ~0.5 s of motion -> ~20 px
	var dy := b.left.position.y - y0
	th.check("left pan sinks at 40 px/s, right rises", dy > 14 and dy < 26 and is_equal_approx(b.right.position.y - y0, -dy), "dy=%.1f" % dy)
	th.check("rider carried", absf(p.fy - b.left.position.y) < 1.5, "p=%.1f pan=%.1f" % [p.fy, b.left.position.y])
	th.check("SE 0xf1 started", b.se_count >= 1, str(b.se_count))
	await _wait(3.0)
	th.check("the floor probe stops the left pan when its top reaches the floor tiles (y 2336): offset 62, not the +104 limit", b.left.position.y - y0 == 62.0, str(b.left.position.y - y0))
	th.check("SE every 1 s while moving (1.55 s of travel: 2)", b.se_count == 2 and SePlayer.played.has(SePlayer.cue(0xf1)), str(b.se_count))
	p.position.x = -1000; p.fx = -1000.0   # leave
	await _wait(1.4)   # 0.4 s wait (the direction code changes), then 1 s of travel
	var back := b.left.position.y - y0
	th.check("empty -> returns to level at 40 px/s", back < 62 - 30 and back > 62 - 50, "%.1f" % back)
	await _wait(2.5)
	th.check("level again", b.left.position.y == y0 and b.offset == 0.0 and not b.moving)
	# floor probe under the sinking pan (0x8237dae0: bottom line 0x201, floor probe 0x823c2d80, keep): synthetic grid with a floor row at y 336..351
	var h2 := StageHit.new()
	h2.w = 40
	h2.h = 40
	h2.data.resize(40 * 40 * 2)
	for tx in 40:
		h2.data[(21 * 40 + tx) * 2 + 1] = 3
	var b2 := GimmickBalance.new()
	b2.setup(Vector2(200, 20), 96.0, 136.0)   # left pan top 277 at level, box x 128..176
	b2.hit = h2
	b2.code = 1
	b2.offset = 10.0
	b2.left.position = b2.pan_pos(true)
	th.check("probe: free below, the full step", b2._probe(10.0, 12.0) == 12.0)
	b2.offset = 60.0
	b2.left.position = b2.pan_pos(true)
	th.check("probe: the top line (y 337 + 2 = 339) enters the floor row: depth 4, step 2 - 4 = -2 (the pan stops at the floor)", b2._probe(60.0, 62.0) == 58.0, str(b2._probe(60.0, 62.0)))
	b2.code = 2
	b2.offset = -60.0
	b2.right.position = b2.pan_pos(false)
	th.check("the right pan (code 2) probes its own box and sinks to -offset", b2._probe(-60.0, -62.0) == -58.0, str(b2._probe(-60.0, -62.0)))
	b2.free()
	_direction_and_probe()
	SePlayer.played.clear()
	b.se.emit(0xf1)
	# fix 4: draw (docs/gimmicks/balance.md "Draw read"): chapter 1 p0 96, p1 136
	var cb := GimmickBalance.new()
	cb.setup(Vector2(1000, 500), 96.0, 136.0)
	var dn := GimmickBalance.BalanceDraw.make(cb)
	root.add_child(dn)
	th.check("draw: chain texture + frames loaded", dn.chain_tex != null and dn.frames.size() == 17)
	var q0: Array = dn.chain_quads()
	var top := q0.filter(func(q): return q[1].x == 0)
	th.check("off 0: top run ceil(96 / 8) = 12 links from x0 = -5 - 0 - 48, y Y + 16, TL even / BL odd", top.size() == 12 and top[0][0].position == Vector2(1000 - 53, 516) and top[1][0].position.x == 1000 - 45 and top[0][1] == Vector2i(0, 0) and top[1][1] == Vector2i(0, 1), str(top[0][0]))
	var vert := q0.filter(func(q): return q[1].x == 1)
	th.check("off 0: two vertical runs of ceil((136 + 7) / 8) = 18 links", vert.size() == 36)
	var left_first = vert.filter(func(q): return q[0].position.x == 1000 - 48 - 32)
	var right_first = vert.filter(func(q): return q[0].position.x == 1000 + 48 + 16)
	th.check("left chain x = X - half - 32, right X + half + 16 (16 px links centred on the pans)", left_first.size() == 18 and right_first.size() == 18)
	var lo = left_first.filter(func(q): return q[1].y == 0).size()
	th.check("odd links TR (9), even links BR (9)", lo == 9)
	var lowest = left_first.map(func(q): return q[0].position.y).max()
	th.check("link i = 0 anchors at Y + L + 35 = 671 (quad top)", absf(lowest - 671.0) < 1e-4, str(lowest))
	cb.offset = 40.0
	var q1: Array = dn.chain_quads()
	var top1 := q1.filter(func(q): return q[1].x == 0)
	th.check("off 40: top run slides: x0 = -5 - (40 rem 16 = 8) - 48 = -61", top1[0][0].position.x == 1000 - 61, str(top1[0][0].position.x))
	var vl := q1.filter(func(q): return q[1].x == 1 and q[0].position.x == 1000 - 48 - 32)
	var vr := q1.filter(func(q): return q[1].x == 1 and q[0].position.x == 1000 + 48 + 16)
	th.check("off 40: left L = 176 (ceil(183 / 8) = 23 links), right L = 96 (ceil(103 / 8) = 13)", vl.size() == 23 and vr.size() == 13, "%d %d" % [vl.size(), vr.size()])
	th.check("depth: chain layer 3 / 5065.536, instances layer 3 / 5000 band", dn.chain_node.z_index == DrawOrder.layer_depth(3, 5065.536) and dn.z_index == DrawOrder.layer_depth(3, 5000.0))
	var in_order: bool = dn.chain_node.get_index() < dn.beam_node.get_index() and dn.beam_node.get_index() < dn.hook_node.get_index()   # the pans are the parent's own draw, first
	th.check("z order pan < chain < beam < hooks (same band, tree order) < player < pan rim (layer 5)", in_order and dn.beam_node.z_index == DrawOrder.layer_depth(3, 5131.072) and dn.hook_node.z_index == DrawOrder.layer_depth(3, 5196.608) and dn.hook_node.z_index < DrawOrder.PLAYER and dn.rim_node.z_index == DrawOrder.layer_depth(5, 20000.0) and dn.rim_node.z_index > DrawOrder.PLAYER and dn.rim_node.z_index == DrawOrder.FRONT)
	th.check("hook anim: static frame 9 / 13 idle, animated while moving", dn.anim_frame(1) == 9 and dn.anim_frame(2) == 13 and dn.anim_frame(9) in [9, 10, 11] and dn.anim_frame(10) in [13, 14, 15])
	# 0x8237e0ec: when the pans stop, the handle of the creak 0xf1 (1.8 s long, one every second) is stopped (0x82591ab8)
	SePlayer.enabled = true
	SePlayer.play_loop(0xf1)   # makes the host
	for k in 3: await process_frame
	var bs := GimmickBalance.new()
	root.add_child(bs)
	bs.setup(Vector2(400, 100), 96.0, 64.0)
	bs._set_moving(true, 0.016)
	var h: Variant = bs.get("snd")
	th.check("creak plays while the pans move", h != null and h.playing)
	bs._set_moving(false, 0.016)
	th.check("  and stops with them", bs.get("snd") == null and (h == null or not is_instance_valid(h) or h.is_queued_for_deletion()) and h != null)
	# a cue without a loop point gives its voice back when it ends (one creak a second would fill the 16 voices)
	var one := SePlayer.play_loop(0xf1)
	one.finished.emit()
	th.check("  a finished creak frees its voice", one.is_queued_for_deletion())
	SePlayer.stop_loops()
	SePlayer.enabled = false
	bs.free()
	th.finish()
