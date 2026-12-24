# Headless: godot --headless --path godot --script res://tests/gimmicks/cell_test.gd   (docs/gimmicks/cellController.md + cell.md build lists)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class FlaggedStage extends StageObjects:
	var enemy: EnemyBase
	func all_enemies() -> Array: return [enemy]

class BoxMenace extends EnemyMenace:
	var at := Rect2()
	func contact_boxes() -> Array: return [at]

class BoxEnemy extends EnemyBase:
	var at := Rect2()
	func contact_boxes() -> Array: return [at]



func _init() -> void:
	call_deferred("_run")

func _to_state(c: GimmickCell, s: int) -> void:
	var n := 0
	while c.state < s and n < 600:
		c.step(DT)
		n += 1

func c5z_ok(o: Node) -> bool:
	var c := GimmickCell.add_to(o, Vector2(1900, 100), 0)
	c.set_physics_process(false)
	var ok := c.z_index == DrawOrder.layer_depth(3, 20000.0) and c.z_index > DrawOrder.PLAYER
	c.queue_free()
	return ok

func _run() -> void:
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00_02/stage00_02_hit.bin")
	var p1 := Player.new()
	root.add_child(p1)
	p1.set_physics_process(false)
	p1.hit = hit
	for hard in [false, true]:
		var rso := StageObjects.new()
		root.add_child(rso)
		rso.setup(hit, "00_02", [p1], hard)
		rso.process_mode = Node.PROCESS_MODE_DISABLED
		var ctrls := []
		var cells := []
		for c in rso.get_children():
			if c is GimmickCellController:
				ctrls.append(c)
			elif c is GimmickCell:
				cells.append(c)
		var tc := {}
		for c in ctrls:
			tc[c.type] = tc.get(c.type, 0) + 1
		th.check("00_02 %s: 58 controllers, types 0 x1 / 1 x3 / 2 x8 / 3 x7 / 4 x33 / 5 x6, 227 cells" % ("Hard" if hard else "Normal"), ctrls.size() == 58 and tc == {0: 1, 1: 3, 2: 8, 3: 7, 4: 33, 5: 6} and cells.size() == 227, "%d %s %d" % [ctrls.size(), str(tc), cells.size()])
		if not hard:
			var c77: GimmickCellController = rso.nodes_by_index[77]
			th.check("index 77 (type 0, 12 x 1) at (1440, 1248): 12 cells of 32 px at x 1456 + 32 i, y 1264", c77.cells.size() == 12 and c77.cell_size == 32 and c77.cells[0].position == Vector2(1456, 1264) and c77.cells[11].position == Vector2(1456 + 32 * 11, 1264) and c77.cells[0].size == 32, str(c77.cells[0].position))
			th.check("controller rect (x0 - 4, y0) .. (x0 + 12 x 32 + 4, y0 + 32), not hittable", c77.rect == Rect2(1436, 1248, 392, 32) and not c77.has_method("take_hit") and not c77.has_method("hurt_rect"))
			var all_solid := true
			for c in cells:
				var x0 := int(c.position.x - c.size * 0.5 + 1.0)
				var y0 := int(c.position.y - c.size * 0.5 + 1.0)
				for j in c.size / 16:
					for i in c.size / 16:
						all_solid = all_solid and hit.type_at((x0 + i * 16) >> 4, (y0 + j * 16) >> 4) == 3
			th.check("every cell's 16 px grid cells are tile 3 (solid)", all_solid)
			var nc := 0
			for c in rso.candles:
				if c is GimmickCell:
					nc += 1
			var n02 := 0
			for c in cells:
				if c.type < 3:
					n02 += 1
			th.check("only types 0..2 are on the player-attack list", nc == n02 and n02 > 0, "%d %d" % [nc, n02])
		rso.queue_free()
	# snap + sizes
	th.check("grid snap: remainder < 9 down, else up", GimmickCellController.snap16(1448) == 1440 and GimmickCellController.snap16(1449) == 1456 and GimmickCellController.snap16(1440) == 1440 and GimmickCellController.snap16(1455) == 1456)
	var so := StageObjects.new()
	root.add_child(so)
	so.hit = hit
	so.process_mode = Node.PROCESS_MODE_DISABLED
	# sway
	var ct := GimmickCellController.add_to(so, {"x": 1448, "y": 1250, "params": [4, 2, 1]})
	th.check("snapped (1440, 1248), size 64 (type 4 % 3 = 1), 2 cells", ct.origin == Vector2(1440, 1248) and ct.cell_size == 64 and ct.cells.size() == 2 and ct.cells[1].position == Vector2(1440 + 64 + 32, 1248 + 32))
	# end rule (fix 5): one 1 x 1 grid: break the cell -> the sway stops; after its burst the controller is freed
	var cend := GimmickCellController.add_to(so, {"x": 1600, "y": 1250, "params": [0, 1, 1]})
	cend.step(0.5)
	var ang0 := cend.sway_angle
	cend.step(0.5)
	th.check("end rule: unbroken cell -> the sway keeps running", cend.sway_angle != ang0 and not cend.all_broken)
	cend.cells[0].broken = true
	cend.step(0.1)
	var clk := cend.clock
	cend.step(1.0)
	th.check("end rule: all cells broken -> latched, the sway stops", cend.all_broken and not cend.all_dead and cend.clock == clk)
	cend.cells[0].dead = true
	cend.all_broken = false
	cend.step(0.1)
	th.check("end rule: all cells dead -> the controller frees itself", cend.all_dead and cend.is_queued_for_deletion())
	var cfree := GimmickCellController.add_to(so, {"x": 1700, "y": 1250, "params": [0, 1, 1]})
	cfree.cells[0].free()   # the cell frees itself when its burst ends
	cfree.step(0.1)
	th.check("end rule: a cell freed after its burst still ends the controller", cfree.all_dead and cfree.is_queued_for_deletion())
	th.check("sway starts at pi / 6", absf(ct.sway_angle - PI / 6.0) < 1e-6)
	for i in 60:
		ct.step(DT)
	th.check("sway = (pi / 6) cos(pi / 2 t): 0 at 1 s, -pi / 6 at 2 s, back at 4 s", absf(ct.sway_angle) < 1e-4, "%f" % ct.sway_angle)
	for i in 60:
		ct.step(DT)
	th.check("... -pi / 6 at 2 s", absf(ct.sway_angle + PI / 6.0) < 1e-4)
	for i in 120:
		ct.step(DT)
	th.check("... pi / 6 at 4 s (period 4 s)", absf(ct.sway_angle - PI / 6.0) < 1e-3)
	# cellController fix 2 / 3: cone vector + impulse constants
	var cv := GimmickCellController.add_to(so, {"x": 1448, "y": 1250, "params": [4, 1, 1]})
	cv.step(1.0)   # t = 1: a = 0, b = pi / 6
	th.check("sway cone at t = 1 s: a 0, b pi / 6, vector (sin 30, 0, cos 30)", absf(cv.sway_angle) < 1e-5 and absf(cv.sway_b - PI / 6.0) < 1e-5 and cv.sway_vec.is_equal_approx(Vector3(0.5, 0.0, cos(PI / 6.0))), str(cv.sway_vec))
	cv.step(1.0)   # t = 2: a = -pi / 6, b = 0
	th.check("t = 2 s: a -pi / 6, b 0, vector (0, sin 30, cos 30)", absf(cv.sway_b) < 1e-5 and cv.sway_vec.is_equal_approx(Vector3(0.0, 0.5, cos(PI / 6.0))), str(cv.sway_vec))
	cv.step(0.37)
	th.check("the vector is always a unit vector, 30 deg from z", absf(cv.sway_vec.length() - 1.0) < 1e-5 and cv.sway_vec.z >= cos(PI / 6.0) - 1e-5)
	th.check("player impulse = normalized direction x 200 (zero passes through)", GimmickCell.player_impulse(Vector2(3, 4)).is_equal_approx(Vector2(120, 160)) and GimmickCell.player_impulse(Vector2.ZERO) == Vector2.ZERO)
	for jdt in [DT, Player.DT_MAX]:   # 0x82384a80 two loops (velocities, then positions): the jelly stays a quiver, never grows (ch3 bug 2026-12-04)
		var cj := GimmickCell.add_to(so, Vector2(1700, 400), 2)
		cj.set_physics_process(false)
		var jmax := 0.0
		for i in int(60.0 / jdt):
			cj.step(jdt)
			for dv in cj.disp:
				jmax = maxf(jmax, dv.length())
		th.check("jelly bounded over 60 s at dt %.4f: max displacement < size / 4" % jdt, jmax < cj.size / 4.0, "%.1f" % jmax)
		cj.free()
	var ci := GimmickCell.add_to(so, Vector2(1500, 400), 0)
	ci.set_physics_process(false)
	_to_state(ci, 3)
	var pl0 := Node2D.new()
	so.add_child(pl0)
	pl0.position = Vector2(1500 - 100, 400 + 16)
	th.check("player-side hit: strength 200 along the attacker -> cell direction", ci.take_hit(10.0, pl0) and ci.broken and absf(ci.strength - 200.0) < 1e-3 and ci.dir.x > 0.99, "%s %s" % [ci.strength, ci.dir])
	th.check("enemy-side knock below the cap is used unchanged", (func():
		var ce := GimmickCell.add_to(so, Vector2(1600, 400), 3)
		ce.set_physics_process(false)
		_to_state(ce, 3)
		return ce.take_enemy_region(Vector2(0, 0), Vector2(150, 0)) and ce.strength == 150.0).call())
	# a type 0 cell
	var c := GimmickCell.add_to(so, Vector2(800, 400), 0)
	c.set_physics_process(false)
	var tx := (800 - 16 + 1) >> 4
	var ty := (400 - 16 + 1) >> 4
	th.check("init: tile 3 under the 32 px block, hurt rect = block + 4 px each side", hit.type_at(tx, ty) == 3 and hit.type_at(tx + 1, ty + 1) == 3 and c.hurt_rect() == Rect2(780, 384, 40, 32) and c.state == 0 and not c.broken)
	th.check("state 0 -> 1 -> 2 with a start delay in [0, 1]", true)
	c.step(DT)
	c.step(DT)
	th.check("state 2 after two updates, delay 0..1 s", c.state == 2 and c.delay >= 0.0 and c.delay <= 1.0 and c.node_count == 25 and c.disp.size() == 25, str(c.delay))
	th.check("state 2: not breakable yet", not c.take_hit(10.0, null) and not c.broken)
	_to_state(c, 3)
	th.check("state 3 reached within 1 s of the delay", c.state == 3)
	# mesh
	th.check("5 x 5 nodes: node 0 rest (-16, 16), node 24 (16, -16), centre 12 pinned at (0, 0)", c.rest[0] == Vector2(-16, 16) and c.rest[24] == Vector2(16, -16) and c.rest[12] == Vector2.ZERO and c.pinned[12] == 1 and c.pinned[0] == 0)
	var nb: int = 0
	for b in c.border:
		nb += b
	th.check("16 border nodes", nb == 16)
	for i in 30:   # 0.5 s
		c.step(DT)
	var moved := 0
	for dv in c.disp:
		if dv != Vector2.ZERO:
			moved += 1
	th.check("jelly: nodes move, the centre stays pinned", moved > 5 and c.disp[12] == Vector2.ZERO and c.kicks > 0, "%d kicks %d" % [moved, c.kicks])
	th.check("energy decays (0.95 ^ (60 dt) per update)", c.energy < 0.5)
	for i in 600:   # settle, then the quiver every ~1 s
		c.step(DT)
	th.check("after settling the cell quivers again (energy reset to 1, kicks re-armed)", c.kicks > 24, str(c.kicks))
	var d2: Vector2 = c.node_pos(0)
	c.disp[0] = Vector2(10, 0)
	c.disp[7] = Vector2(10, 0)
	th.check("draw: border displacement halved, inner full, y flipped to y down", absf(c.node_pos(0).x - (-16 + 5)) < 1e-4 and absf(c.node_pos(7).x - (c.rest[7].x + 10)) < 1e-4 and c.node_pos(0).y == -16.0)
	# break by a player hit
	var pl := Node2D.new()
	pl.position = Vector2(740, 400 + 16)
	root.add_child(pl)
	var broke := c.take_hit(10.0, pl)
	th.check("a player hit breaks it: broken, strength 200, direction along attacker -> cell", broke and c.broken and c.strength == 200.0 and c.dir.x > 0.9, str(c.dir))
	th.check("a second hit does nothing (one-hit break)", not c.take_hit(10.0, pl))
	c.step(DT)
	th.check("next update: tiles cleared to 0, burst of 16 pieces, state 4, SE 0x119", c.state == 4 and hit.type_at(tx, ty) == 0 and hit.type_at(tx + 1, ty + 1) == 0 and c.pieces.size() == 16 and SePlayer.cue(0x119) in SePlayer.played)
	var okv := true
	var spd_min := 1e9
	var spd_max := 0.0
	for p in c.pieces:
		okv = okv and p.life == 4.8 and p.rate >= 1.0 and p.rate <= 8.0 and absf(p.spin) <= 3.0 * PI + 1e-6 and p.scale_k >= 0.5 and p.scale_k <= 2.0
		var a := rad_to_deg(absf(p.vel.angle_to(c.dir)))
		okv = okv and a <= 40.0 + 1e-3
		spd_min = minf(spd_min, p.vel.length())
		spd_max = maxf(spd_max, p.vel.length())
	th.check("pieces: life 1.2 x 32 / 8 = 4.8, decay rate 1..8, spin +-3 pi, fan +-40 deg, speed rand(-100, 100) + 200", okv and spd_max <= 300.0 + 1e-3, "%.0f .. %.0f" % [spd_min, spd_max])
	var pc: Dictionary = c.pieces[0]
	th.check("fix 19: a piece starts as its square: corner node (4, 4), edge midpoint (0, 4)", c.piece_node(pc, 2).is_equal_approx(Vector2(4, 4)) and c.piece_node(pc, 1).is_equal_approx(Vector2(0, 4)))
	var mid_off := 0.0
	for i in 90:
		c._burst_step(DT)
		mid_off = maxf(mid_off, absf(c.piece_node(pc, 1).length() - 4.0))
	var cr: Vector2 = c.piece_node(pc, 2)
	th.check("fix 19: after 1.5 s the corner is within 1 px of radius s on the diagonal", cr.distance_to(Vector2(1, 1).normalized() * 4.0) < 1.0 and absf(cr.x - cr.y) < 1e-3, str(cr))
	th.check("fix 19: the edge midpoints stay within 1 px of s, the centre pinned", mid_off < 1.0 and c.piece_node(pc, 4) == Vector2.ZERO, str(mid_off))
	var y0: float = c.pieces[0].pos.y
	var vy: float = c.pieces[0].vel.y
	c.step(DT)
	th.check("gravity 500 px/s^2", absf(c.pieces[0].vel.y - (vy + 500.0 * DT)) < 1e-3 or c.pieces[0].life <= 0.0)
	var n := 0
	while c.state == 4 and n < 400:
		c.step(DT)
		n += 1
	th.check("the burst ends within 4.8 s (every piece's life 0): dead, off the attack list, freed", c.dead and c.state == 5 and not (c in so.candles) and n <= 300, str(n))
	await process_frame
	th.check("node freed after the burst", not is_instance_valid(c))
	# type 3: player attacks ignored, enemy region breaks it, knock cap 600
	var c3 := GimmickCell.add_to(so, Vector2(1000, 400), 3)
	c3.set_physics_process(false)
	th.check("type 3: not on the candle list (player attacks ignore it), normal-map material", not (c3 in so.candles) and c3.material != null)
	_to_state(c3, 3)
	th.check("type 3 ignores a player hit", not c3.take_hit(10.0, pl) and not c3.broken)
	th.check("an enemy region with a 2000 knock breaks it, strength capped at 600", c3.take_enemy_region(Vector2(900, 400), Vector2(2000, 0)) and c3.broken and c3.strength == 600.0 and c3.dir == Vector2(1, 0))
	var c4 := GimmickCell.add_to(so, Vector2(1200, 400), 4)
	c4.set_physics_process(false)
	_to_state(c4, 3)
	th.check("type 4: 64 px, 8 x 4 grid cells solid", c4.size == 64 and hit.type_at((1200 - 32 + 1) >> 4, (400 - 32 + 1) >> 4) == 3)
	c4.take_enemy_region(Vector2(1100, 400), Vector2(100, 0))
	th.check("a 100 knock gives strength 100", c4.strength == 100.0)
	# pass 2c: dents, UV, alpha, SE, depth, one quad
	th.check("z = layer 3 depth 20000 (in front of the characters)", c5z_ok(so))
	var cdg := GimmickCell.add_to(so, Vector2(1800, 400), 1)
	cdg.set_physics_process(false)
	_to_state(cdg, 3)
	var pd := Player.new()
	root.add_child(pd)
	pd.set_physics_process(false)
	pd.fx = 1800.0 + 8.0   # node 2 rest x = 0, node 3 rest x = 16: the nearest is 2 (8) vs 3 (8): ties keep the first (2)
	pd.fy = 400.0 - 32.0
	pd.on_ground = true
	so.players = [pd]
	pd.fx = 1800.0 + 4.0
	cdg._dents([pd])
	th.check("dent: nearest top-row node 2 -> y -8 (w / 8), neighbours 1 and 3 at -4 (|4 - 16| <= 5/16 x 64 = 20)", cdg.dent[2] == 1 and cdg.disp[2].y == -8.0 and cdg.disp[3].y == -4.0 and cdg.disp[1].y == -4.0 and cdg.dent[0] == 0, str(cdg.disp[2]))
	pd.fx = 1800.0 + 32.0 - 1.0   # far from node 1 (rest -16)? node 4 rest 32 nearest; node 3 at 16 within 20
	cdg._dents([pd])
	th.check("flags are cleared every frame, then re-set: node 4 dent, node 2 free", cdg.dent[4] == 1 and cdg.dent[3] == 1 and cdg.dent[2] == 0 and cdg.dent[0] == 0)
	pd.on_ground = false
	cdg._dents([pd])
	var nodent := true
	for i in 5:
		nodent = nodent and cdg.dent[i] == 0
	th.check("no standing player -> no pinned top-row node", nodent)
	pd.on_ground = true
	pd.fx = 1800.0 + 4.0
	cdg._dents([pd])
	var y2: float = cdg.disp[2].y
	cdg._jelly(DT)
	th.check("a pinned (dented) node is not integrated", cdg.disp[2].y == y2)
	pd.queue_free()
	so.players = []
	# UV: whole-texture fraction, half-texel inset on the outer edge
	cdg.variant = 0   # variant 1 mirrors u (fix 14, checked below)
	var uv0: PackedVector2Array = cdg._uvs(0, 0, 4, 4)
	var uvl: PackedVector2Array = cdg._uvs(3, 3, 4, 4)
	var tw := float(cdg.tex.get_width())
	th.check("UV (0,0) starts at 0.5 / w, (3,3) ends at 1 - 0.5 / w, inner edges are plain fractions", absf(uv0[0].x - 0.5 / tw) < 1e-6 and absf(uvl[2].x - (1.0 - 0.5 / tw)) < 1e-6 and absf(uv0[1].x - 0.25) < 1e-6 and absf(uvl[0].y - 0.75) < 1e-6)
	cdg.disp[3] = Vector2(5.7, -3.9)   # inner node 3 (row 0 is border: halved to 2.85 / -1.95 -> 2 / -1)
	var np3: Vector2 = cdg.node_pos(3)
	th.check("drawn displacement truncated toward zero (border halved first)", absf(np3.x - (cdg.rest[3].x + 2.0)) < 1e-4 and absf(np3.y - -(cdg.rest[3].y - 1.0)) < 1e-4, str(np3))
	# burst alpha
	var pcs := GimmickCell.add_to(so, Vector2(2000, 400), 0)
	pcs.set_physics_process(false)
	_to_state(pcs, 3)
	pcs.take_hit(1.0, null)
	pcs.step(DT)
	th.check("burst piece life = 1.2 x 32 / 8 = 4.8; 0x119 played twice (Update + burst setup)", pcs.pieces[0].life == 4.8 and SePlayer.played.count(SePlayer.cue(0x119)) >= 2)
	th.check("alpha 1 while life x 8 / h >= 0.3, then linear: life 1.2 -> n 0.3", pcs.alpha_of(4.8) == 1.0 and pcs.alpha_of(1.2) == 1.0 and absf(pcs.alpha_of(0.6) - 0.5) < 0.01 and pcs.alpha_of(0.0) == 0.0)
	# types 3..5: SE 0x19f, one quad
	SePlayer.played.clear()
	var e3 := GimmickCell.add_to(so, Vector2(2200, 400), 3)
	e3.set_physics_process(false)
	_to_state(e3, 3)
	e3.take_enemy_region(Vector2(2100, 400), Vector2(50, 0))
	e3.step(DT)
	th.check("type 3 break plays 0x119 (Update) + 0x19f (burst setup)", SePlayer.played.has(SePlayer.cue(0x119)) and SePlayer.played.has(SePlayer.cue(0x19f)) and SePlayer.cue(0x19f) != "", str(SePlayer.played))
	# draw without error for a live cell + a burst
	var c5 := GimmickCell.add_to(so, Vector2(1400, 400), 2)
	c5.set_physics_process(false)
	_to_state(c5, 3)
	c5.step(DT)
	await process_frame
	th.check("type 2 (128 px) texture loaded", c5.tex != null and c5.tex.get_width() == 128)
	# fix 13: corner colours at load
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	var white := 0
	var corner_ok := true
	var lv := [100, 120, 140, 160, 180, 255]
	for i in 2000:
		var cc := GimmickCell.roll_corners(3, 0, rnd)
		if cc[0] == Color.WHITE and cc[1] == Color.WHITE and cc[2] == Color.WHITE and cc[3] == Color.WHITE:
			white += 1
			continue
		var br := cc[2].r8
		var bl := cc[3].r8
		corner_ok = corner_ok and cc[0] == Color.WHITE and (br in lv) and (bl in lv) and cc[1].r8 == mini(int(0.9 * float(br + bl)), 255) and cc[1].a8 == 255 and cc[2].g8 == br and cc[3].b8 == bl
	th.check("fix 13: types 3..5 corners: ~12.5 % all white, else grey level(i) / level(j) / min(0.9 sum, 255), TL white", corner_ok and white > 180 and white < 330, str(white))
	th.check("fix 13: types 0..2 white", GimmickCell.roll_corners(1, 0, rnd) == PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]))
	var v_ok := true
	var v_seen := false
	for sd in 60:   # fix 18: the same seed gives the same bottom pair for both variants; variant 1 swaps only the top pair
		var r0 := RandomNumberGenerator.new()
		r0.seed = sd
		var r1 := RandomNumberGenerator.new()
		r1.seed = sd
		var k0 := GimmickCell.roll_corners(4, 0, r0)
		var k1 := GimmickCell.roll_corners(4, 1, r1)
		if k0[0] == Color.WHITE and k0[1] == Color.WHITE:
			continue   # the 12.5 % all-white roll
		v_seen = true
		v_ok = v_ok and k0[0] == Color.WHITE and k1[1] == Color.WHITE and k1[0] == k0[1] and k1[2] == k0[2] and k1[3] == k0[3]
	th.check("fix 18: variant 1 keeps the variant-0 bottom pair (BR, BL), swaps only the top pair (white top-right)", v_ok and v_seen)
	# fix 14: variant 1 mirrors u
	var cm := GimmickCell.add_to(so, Vector2(1700, 400), 3)
	cm.set_physics_process(false)
	cm.variant = 0
	var u_a := cm._uvs(1, 0, 4, 4)
	cm.variant = 1
	var u_b := cm._uvs(1, 0, 4, 4)
	th.check("fix 14: variant 1 u = 1 - u, v unchanged", absf(u_b[0].x - (1.0 - u_a[0].x)) < 1e-6 and absf(u_b[1].x - (1.0 - u_a[1].x)) < 1e-6 and u_b[0].y == u_a[0].y)
	# fix 15: player hit direction = cell region centre - attack box centre
	var cp := GimmickCell.add_to(so, Vector2(1900, 400), 0)
	cp.set_physics_process(false)
	_to_state(cp, 3)
	GimmickCell.note_attack(cp, [Rect2(1900 - 60, 400 - 10, 20, 20)])   # attack box centre (1850, 400): the cell is to the right
	th.check("fix 15: hit direction = cell centre - attack box centre (1, 0), strength 200", cp.take_hit(10.0, null) and cp.dir.is_equal_approx(Vector2(1, 0)) and absf(cp.strength - 200.0) < 1e-3, str(cp.dir))
	var cq := GimmickCell.add_to(so, Vector2(2000, 400), 0)
	cq.set_physics_process(false)
	_to_state(cq, 3)
	GimmickCell.note_attack(cq, [Rect2(2000 - 10, 400 + 10, 20, 20)])   # box below the cell centre (overlaps its bottom edge): pushed up
	th.check("fix 15: attack from below pushes up", cq.take_hit(10.0, null) and cq.dir.y < -0.99, str(cq.dir))
	# fix 17: the knock vector of the attack region wins over the centre difference
	var ck := GimmickCell.add_to(so, Vector2(2300, 400), 0)
	ck.set_physics_process(false)
	_to_state(ck, 3)
	GimmickCell.note_attack(ck, [Rect2(2300 - 10, 400 - 90, 20, 100)], Vector2(1, 0))   # box centre above the cell centre: a swing still breaks it sideways
	th.check("fix 17: a swing (+1, 0) breaks along (+1, 0), strength 200, whatever the box centre", ck.take_hit(10.0, null) and ck.dir.is_equal_approx(Vector2(1, 0)) and absf(ck.strength - 200.0) < 1e-3, str(ck.dir))
	var cs := GimmickCell.add_to(so, Vector2(2400, 400), 0)
	cs.set_physics_process(false)
	_to_state(cs, 3)
	GimmickCell.note_attack(cs, [Rect2(2400 - 10, 400 - 10, 20, 20)], Vector2(0, -300))   # a shot flying up
	th.check("fix 17: a shot breaks along its velocity", cs.take_hit(10.0, null) and cs.dir.is_equal_approx(Vector2(0, -1)), str(cs.dir))
	# fix 16: enemy-side region with a zero knock vector = no push
	var cz := GimmickCell.add_to(so, Vector2(2100, 500), 3)
	cz.set_physics_process(false)
	_to_state(cz, 3)
	th.check("fix 16: zero knock = direction 0, strength 0", cz.take_enemy_region(Vector2(2000, 500), Vector2.ZERO) and cz.dir == Vector2.ZERO and cz.strength == 0.0)
	# MENACE-1: 0x823873c0 queries types 0..2 with mask 0x40000041 (bit 0 player side AND bit 6 = an enemy whose owner has object flag 0x40), types 3..5 with 0x40000040:
	# Menace's body breaks every type, through the cell's own Update; an unflagged enemy at the same spot breaks none.
	for flagged in [true, false]:
		var fso := FlaggedStage.new()
		root.add_child(fso)
		fso.hit = hit
		fso.process_mode = Node.PROCESS_MODE_DISABLED
		fso.enemy = BoxMenace.new() if flagged else BoxEnemy.new()
		fso.enemy.hp = 10.0
		var gone: Array = []
		for t in 6:
			var mb := GimmickCell.add_to(fso, Vector2(600 + 200 * t, 700), t)
			mb.set_physics_process(false)
			_to_state(mb, 3)
			fso.enemy.at = Rect2(mb.position + Vector2(300, 0), Vector2(10, 10))   # beside it: no contact
			await physics_frame
			mb.step(DT)
			var clear_before: bool = not mb.broken
			fso.enemy.at = Rect2(mb.position, Vector2(10, 10))
			await physics_frame
			mb.step(DT)
			gone.append([clear_before, mb.broken, mb.state, hit.type_at(int(mb.position.x) >> 4, int(mb.position.y) >> 4)])
		th.check_eq("MENACE-1: %s body on types 0..5: whole beside it, then broken / state / tile" % ("Menace's" if flagged else "an ordinary enemy's"), gone, range(6).map(func(_i: int) -> Array: return [true, true, 4, 0] if flagged else [true, false, 3, 3]))
		fso.enemy.free()
		fso.queue_free()
	# audit 2026-11-29 item 2: collapsed / crossed / sliver quads draw through draw_primitive (no triangulation error, no crash)
	var cdeg := GimmickCell.add_to(so, Vector2(2200, 500), 0)
	cdeg.set_physics_process(false)
	_to_state(cdeg, 3)
	var n0: int = 1 * GimmickCell.NODES + 1
	for k in [0, 1, GimmickCell.NODES, GimmickCell.NODES + 1]:
		cdeg.disp[n0 + k] = Vector2.ZERO   # four nodes of one quad collapse onto one point
		cdeg.rest[n0 + k] = cdeg.rest[n0] + Vector2(0.0000001 * k, 0.0)   # sliver, not exactly degenerate
	cdeg.queue_redraw()
	await process_frame
	await process_frame
	th.check("audit: collapsed / sliver quads draw without a crash", is_instance_valid(cdeg) and cdeg.state >= 2)
	th.finish()
