# Headless test: godot --headless --path godot --script res://tests/enemies/treant_test.gd   (docs/enemies/ent.md, roadmap M4/01)
# Geometry (checklist 2026-11-02): the exe object point is the skeleton ROOT joint (about 56 px above the floor line); every rect and probe
# offset is relative to it (EnemyTreant.ep()), the Godot position is the floor line.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 320.0   # first solid row in these scenes (a tile row: the base collision reads the StageHit map)

# A StageHit map: solid from the floor row down, solid columns left of `left` and from `right` on (the path probe needs a wall within 4096 px).
func _world(left: float, right: float) -> StageHit:
	var h := StageHit.new()
	h.w = 900
	h.h = (int(FLOOR) >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in h.h:
			if ty >= (int(FLOOR) >> 4) or tx < (int(left) >> 4) or tx >= (int(right) >> 4):
				h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

# RQ-ent-1: each death piece falls straight down and stops with the tile 20 px below it, one-way floors included; a joint already that near does not move.
func _check_pieces() -> void:
	var w := _world(-2000.0, 6000.0)
	var row := int(FLOOR) >> 4
	for tx in w.w:
		for ty in range(row, w.h):
			w.set_type(tx, ty, 1 if ty == row else 0)
	var tgt := Node2D.new()
	tgt.position = Vector2(2500, FLOOR)
	root.add_child(tgt)
	var q := _mk(2000.0, 1, tgt, w)
	for i in 5: await physics_frame
	q.set_physics_process(false)
	q._start_pieces()
	var start: Array = q._pieces.map(func(p) -> Vector2: return q.position + p.n.position)
	for i in 240:
		if q._pieces.all(func(p) -> bool: return p.hit):
			break
		q._pieces_think(1.0 / 60.0)
	var stopped := not start.is_empty()
	var straight := true
	var near_still := true
	var near := 0
	for i in q._pieces.size():
		var at: Vector2 = q.position + q._pieces[i].n.position
		stopped = stopped and q._pieces[i].hit and floori(at.y + 20.0) >> 4 == row
		straight = straight and at.x == start[i].x
		if floori(start[i].y + 20.0) >> 4 == row:
			near += 1
			near_still = near_still and at == start[i]
	th.check("death pieces stop with the one-way floor 20 px below them", stopped, str(q._pieces.size()))
	th.check("they fall straight down", straight)
	th.check("a joint within 20 px of the floor stays", near_still, "%d near" % near)
	q.queue_free()
	tgt.queue_free()
	for i in 200: await physics_frame

func _solid_for(cx: float) -> StageHit:   # walls 2000 px either side of cx
	return _world(cx - 2000.0, cx + 2000.0)

func _mk(x: float, facing: int, target: Node2D, world: StageHit) -> EnemyTreant:
	var e := EnemyTreant.new()
	e.position = Vector2(x, FLOOR - 25.0)   # set.dat y is 24..25 px above the floor in the real stages
	e.facing = facing
	e.hit = world
	e.is_solid = world.point
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup("res://assets/enemies/ent00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ent00/enemy.json")), target)
	return e

func _fx_left() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is FxBurst:
			n += 1
	return n

class _Ways extends EnemyTreant:   # the two path probes answered by the test
	var ways := {}
	func _path_ok(side: int) -> bool:
		return ways[side]
	func _enter(s: int) -> void:
		state = s

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(2000, 300)
	root.add_child(target)
	var e := _mk(1000.0, 1, target, _solid_for(1000.0))
	# Init 0x8230a950: no first-frame drop; the root point is set.dat y - 30, the floor probes then put the feet on the floor
	e._ensure_init()
	th.check("Init: root point = set.dat y - 30", absf(e.ep().y - (e.spawn_pos.y - 30.0)) < 0.01, str(e.ep().y - e.spawn_pos.y))
	await physics_frame
	for i in 3: await physics_frame
	th.check("feet on the floor after the probes (position = floor line, the base landing sinks 1..2 px into the row)", e.position.y - FLOOR > -0.5 and e.position.y - FLOOR < 2.5, str(e.position.y))
	th.check("root point 50..57 px above the floor line (idle pose)", e.position.y - e.ep().y > 50.0 and e.position.y - e.ep().y < 57.0, str(e.position.y - e.ep().y))
	th.check("HP from the row (35 x 1.25 scale at least 35)", e.max_hp >= 35.0, str(e.max_hp))
	# 0x8230cb90: far player -> one hurt-only rect x +-40, y -80..+55 about the ROOT point, no contact boxes
	var hb: Array = e.hurt_boxes()
	th.check("far: one hurt-only body rect", hb.size() == 1 and e.contact_boxes().is_empty() and not e.near, str(hb))
	th.check("far: body rect x +-40, y -80..+55 of the root point", hb.size() == 1 and hb[0].is_equal_approx(Rect2(e.ep() + Vector2(-40, -80), Vector2(80, 135))), str(hb))
	th.check("far: the rect bottom is the floor line (root + 55)", absf(hb[0].end.y - FLOOR) < 3.0, str(hb[0].end.y))
	# a player inside the sensor rect (x +-90, y -100..+55) -> the pts8 records, half per frame (even / odd alternate), hurt and contact
	target.position = e.ep() + Vector2(-85, -10)
	await physics_frame
	var h1: Array = e.contact_boxes()
	await physics_frame
	var h2: Array = e.contact_boxes()
	th.check("near: sensor latches the pts8 boxes", e.near and h1.size() == 4 and h2.size() == 4 and e.hurt_boxes().size() == 4, "%d %d" % [h1.size(), h2.size()])
	th.check("near: the halves alternate per frame", h1 != h2)
	target.position = e.ep() + Vector2(-100, -10)   # his body box outside the sensor -> back to the body rect
	for i in 2: await physics_frame
	th.check("left the sensor: body rect again", not e.near and e.contact_boxes().is_empty(), str(e.hurt_boxes()))
	target.position = Vector2(2000, 300)
	for i in 150: await physics_frame
	th.check("far player: stays idle, never latched", e.state == EnemyTreant.S_IDLE and not e.latched)
	# the idle aggro box is about the root point: 300 px sideways, 150 up / down (inclusive), same room
	target.position = e.ep() + Vector2(299.5, 149.5)
	th.check("aggro box: the corner (300, 150) of the root point is inside", e._in_aggro_box())
	target.position = e.ep() + Vector2(299.5, 150.5)
	th.check("aggro box: past the y edge (150) is outside", not e._in_aggro_box())
	var x0 := e.position.x
	# player inside the 600 x 300 box but beyond reach A / B: walks forward (root motion toward the facing)
	target.position = e.ep() + Vector2(250, 0)
	var walked := false
	var t_fwd := 0
	for i in 900:
		await physics_frame
		if e.state == EnemyTreant.S_FWD: walked = true
		target.position = e.ep() + Vector2(250, 0)
		if walked and e.puffs > 0 and e.position.x > x0 + 20.0:   # every checked fact holds: no need to run the full 15 s
			break
	th.check("awake player ahead: latched and walks forward", e.latched and walked)
	th.check("walked toward the player", e.position.x > x0 + 20.0, str(e.position.x - x0))
	th.check("feet stay on the floor (y)", absf(e.position.y - FLOOR) < 2.0, str(e.position.y))
	th.check("walk dust spawned (0x8230d0b8 windows 0.9..1.0 s / 2.1..2.2 s)", e.puffs > 0, str(e.puffs))
	# close ahead: swings
	target.position = e.ep() + Vector2(80, 0)
	var swung := {}
	for i in 9000:
		await physics_frame
		target.position = e.ep() + Vector2(80, 0)
		if e.state == EnemyTreant.S_ATK_A or e.state == EnemyTreant.S_ATK_B: swung[e.state] = true
		if swung.size() == 2: break
	for i in 400:
		await physics_frame
		if e.sounds.has(0x82) and e.sounds.has(0x12d) and e.sounds.has(0x7e): break
	th.check("close player: both club swings", swung.size() == 2, str(swung.keys()))
	th.check("swing sounds 0x82 / 0x12d played", e.sounds.has(0x82) and e.sounds.has(0x12d), str(e.sounds.slice(0, 30)))
	th.check("foot sound 0x7e played", e.sounds.has(0x7e))
	# state entries are one update late: the transition writes the state, the play request comes from sub 0 on the next update
	var n := _mk(500.0, 1, target, _solid_for(500.0))
	for i in 20: await physics_frame
	n.latched = true
	n._enter(EnemyTreant.S_ATK_A)
	var before_anim: int = n.jp.anim
	n._think(1.0 / 60.0)
	th.check("entry: the state's first update only makes the play request (sub 0 -> 1)", n.sub == 1 and n.jp.anim == EnemyTreant.A_ATK_A and before_anim != EnemyTreant.A_ATK_A)
	n.queue_free()
	# facing left mirrors the walk
	var l := _mk(3000.0, -1, target, _solid_for(3000.0))
	await physics_frame
	var lx := l.position.x
	for i in 600:
		await physics_frame
		target.position = l.ep() + Vector2(-250, 0)
		if l.position.x < lx - 10.0: break
	th.check("facing left walks left", l.position.x < lx - 10.0, str(l.position.x - lx))
	# wall: the forward probe needs a wall at least 120 px away (0x8224e890), the 8 wall probes then stop the walk in front of it
	var w := EnemyTreant.new()
	w.position = Vector2(5000, FLOOR - 25.0)
	w.facing = 1
	w.hit = _world(3000.0, 5300.0)
	w.is_solid = w.hit.point
	w.on_se = e.on_se
	root.add_child(w)
	w.setup("res://assets/enemies/ent00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ent00/enemy.json")), target)
	var wx_prev := 0.0
	var wx_still := 0
	for i in 1500:
		await physics_frame
		target.position = w.ep() + Vector2(200, 0)
		if w.position.x > 5000.0: wx_still = wx_still + 1 if is_equal_approx(w.position.x, wx_prev) else 0   # stopped in front of the wall for 2 s
		wx_prev = w.position.x
		if wx_still > 120: break
	th.check("a wall ahead stops the walk before the probes touch it", w.position.x > 5000.0 and w.position.x < 5300.0 - 40.0, str(w.position.x))
	var wc := EnemyTreant.new()
	wc.position = Vector2(8000, FLOOR - 25.0)
	wc.facing = 1
	wc.hit = _world(6000.0, 8100.0)
	wc.is_solid = wc.hit.point
	wc.on_se = e.on_se
	root.add_child(wc)
	wc.setup("res://assets/enemies/ent00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ent00/enemy.json")), target)
	for i in 3: await physics_frame
	th.check("forward probe: a wall only 100 px ahead (< 120) fails it", not wc._path_ok(1))
	th.check("back probe: the wall 2000 px behind passes (>= 70), the floor 40 px behind exists", wc._path_ok(-1))
	# idle cycle end (0x8230aefc / 0x8230afbc): forward when the player is in front and the way ahead is clear, back when he is behind and the way back is
	var way := {1: true, -1: true}
	var tw := _Ways.new()
	var tp2 := Node2D.new()
	tw.target = tp2
	tw.ways = way
	var picks := []
	for c in [[200, true, true], [-200, true, true], [-200, false, true], [200, false, true], [-200, true, false]]:   # player x ahead of him, way ahead, way back
		way[1] = c[1]; way[-1] = c[2]
		tw.facing = 1
		tw.state = EnemyTreant.S_IDLE
		tp2.position = tw.ep() + Vector2(c[0], 0)
		tw._decide_idle()
		picks.append(tw.state)
	th.check_eq("idle: front -> forward, behind -> back, else stay", picks, [EnemyTreant.S_FWD, EnemyTreant.S_BACK, EnemyTreant.S_BACK, EnemyTreant.S_IDLE, EnemyTreant.S_IDLE])
	tw.free()
	tp2.free()
	var nw := EnemyTreant.new()
	nw.position = Vector2(9000, FLOOR - 25.0)
	nw.facing = 1
	nw.hit = _world(0.0, 20000.0)
	nw.is_solid = nw.hit.point
	nw.on_se = e.on_se
	root.add_child(nw)
	nw.setup("res://assets/enemies/ent00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ent00/enemy.json")), target)
	for i in 3: await physics_frame
	th.check("forward probe: no wall within 4096 px gives distance 0 and fails", not nw._path_ok(1))
	for k in [w, wc, nw]:
		k.queue_free()
	# side tests of 0x8230aa28 (lanes audit row 6): it never turns, it backs toward a player behind it
	var rolls := {}
	for i in 200: rolls[e._roll()] = true
	th.check("rand(0, 2) gives 0 or 1 only", rolls.keys().size() == 2 and not rolls.has(2), str(rolls.keys()))
	var b := _mk(7000.0, 1, target, _solid_for(7000.0))
	await physics_frame
	for i in 3: await physics_frame
	b.latched = true
	target.position = b.ep() + Vector2(-200, 0)
	var bx := b.position.x
	var left_idle := false
	for i in 600:
		await physics_frame
		target.position = b.ep() + Vector2(-200, 0)
		if b.state != EnemyTreant.S_IDLE: left_idle = true
	th.check("idle, player behind: walks back toward him, no turn (0x8230af5c)", left_idle and b.position.x < bx - 5.0 and b.facing == 1, "%s %s" % [b.state, b.position.x - bx])
	bx = b.position.x
	b._enter(EnemyTreant.S_FWD)
	var backed := false
	var back_x0 := 0.0
	var back_ok := false
	for i in 600:
		await physics_frame
		target.position = Vector2(bx - 200.0, b.ep().y)
		if b.state == EnemyTreant.S_BACK and not backed:
			backed = true
			back_x0 = b.position.x
		if backed and b.position.x < back_x0 - 5.0:
			back_ok = true
			break
	th.check("forward walk, player behind within 300: walks back toward it", back_ok, str(b.position.x - back_x0))
	target.position = b.ep() + Vector2(400, 0)
	var fwd := false
	for i in 600:
		await physics_frame
		target.position = b.ep() + Vector2(400, 0)
		if b.state == EnemyTreant.S_FWD: fwd = true
		if fwd: break
	th.check("walking back, player in front (any distance): walks forward", fwd)
	b.queue_free()
	for o in root.get_children():   # the others would go on walking and raising dust
		if o is EnemyTreant and o != e: o.queue_free()
	# death
	var smoke0 := e.puffs
	e.receive_hit(99999.0)
	th.check("death state 7", e.state == EnemyTreant.S_DEATH and e.boxes().is_empty())
	for i in 100: await physics_frame
	th.check("death SE 0xab", e.sounds.has(0xab))
	th.check("death smoke bursts at the joints", e.puffs > smoke0, str(e.puffs - smoke0))
	for i in 400:
		await physics_frame
		if e.removed: break
	th.check("pieces fall then it is removed", e.removed and e.state == EnemyTreant.S_GONE)
	# effects free themselves: the dust, smoke bursts, blobs and sparks were children of the stage; 5 s after the end nothing of theirs is left
	for i in 300: await physics_frame
	await _check_pieces()
	th.check("effects free themselves (dust, smoke bursts, blobs, sparks, pieces)", _fx_left() == 0 and e._pieces.is_empty(), str(_fx_left()))
	th.finish()
