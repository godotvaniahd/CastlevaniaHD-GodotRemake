# Headless test: godot --headless --path godot --script res://tests/gimmicks/push_box_test.gd   (docs/gimmicks/PushBox.md fix list 1-6)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0


class FakePlayer extends Node2D:
	var fx := 0.0
	var fy := 0.0
	var facing := 1
	var walk_dir := 1
	var on_ground := true
	var dead := false
	func body_rect() -> Rect2:
		return Rect2(fx - 4.0, fy - 39.0, 8.0, 39.0)

func _grid(gap_from := -1, gap_to := -1, wall_x := -1) -> StageHit:   # 100 x 80 tiles: ground row 15 (type 3), optional gap columns and a wall column
	var h := StageHit.new()
	h.w = 100
	h.h = 80
	h.data = PackedByteArray()
	h.data.resize(100 * 80 * 2)
	for tx in 100:
		if not (tx >= gap_from and tx <= gap_to):
			h.data[(15 * 100 + tx) * 2 + 1] = 3
	if wall_x >= 0:
		for ty in 15:
			h.data[(ty * 100 + wall_x) * 2 + 1] = 3
	return h

func _so(h: StageHit) -> StageObjects:
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.hit = h
	return so

func _player_at(b: GimmickPushBox, dir: int) -> FakePlayer:
	var p := FakePlayer.new()
	root.add_child(p)
	p.facing = dir
	var r := b.rect()
	p.fx = r.position.x - 5.0 if dir > 0 else r.end.x + 5.0   # the front edge + 3 px lies inside the crate
	p.fy = b.position.y
	return p

func _run(b: GimmickPushBox, ps: Array, secs: float) -> void:
	for i in int(secs / DT + 0.5):
		b.update(DT, ps)

func _init() -> void:
	await th.setup()
	var rp := Player.new()
	root.add_child(rp)
	rp.set_physics_process(false)
	# ---- real 00_01 placement
	var hit1 := StageHit.load_bin("res://assets/stage00_01/stage00_01_hit.bin")
	rp.hit = hit1
	var rp2 := Player.new()
	root.add_child(rp2)
	rp2.set_physics_process(false)
	rp2.hit = hit1
	for hard in [false, true]:
		for coop in [false, true]:
			var so1 := StageObjects.new()
			so1.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
			root.add_child(so1)
			so1.setup(hit1, "00_01", [rp, rp2] if coop else [rp], hard)
			so1.process_mode = Node.PROCESS_MODE_DISABLED
			var bs := []
			for c in so1.get_children():
				if c is GimmickPushBox:
					bs.append(c)
			var tag := "%s %s" % ["Hard" if hard else "Normal", "co-op" if coop else "solo"]
			th.check("00_01 %s: %d PushBoxes (set.dat mode 1 = co-op only: 68 / 70 / 78)" % [tag, 6 if coop else 3], bs.size() == (6 if coop else 3), str(bs.size()))
			for b in bs:
				for i in 30:
					b.update(DT, [])
			th.check("%s: every crate stands on the floor after settling" % tag, bs.all(func(b): return b.on_floor and b.position.y == float(int(b.position.y))), str(bs.map(func(b): return [b.position.x, b.position.y])))
			so1.queue_free()
	# ---- synthetic floor: ground tiles from y = 240 (row 15), crate bottom at y = 239
	var h := _grid()
	var so := _so(h)
	var b := GimmickPushBox.add_to(so, {"x": 800, "y": 239, "index": 1, "params": []})
	th.check("not breakable (rule 9)", not b.has_method("take_player_hit") and not b.has_method("hurt_rect") and not b.harmful)
	th.check("solid kind-3 rect (x - 16, y - 32)..(x + 16, y)", b.solid_kind() and b.rect() == Rect2(784, 207, 32, 32))
	_run(b, [], 0.2)
	th.check("stands on the ground: no fall, y stays 239", b.on_floor and b.position.y == 239.0 and b.vy == 0.0, str(b.position))
	th.check("solid for bodies (StageHit.solid)", h.solid(800, 220) and not h.solid(800, 200))
	var p1 := _player_at(b, 1)
	var x0 := b.position.x
	_run(b, [p1], 1.0)
	th.check("one pusher: 20 px/s (1 s = 20 px), the pusher is carried", absf(b.position.x - x0 - 20.0) < 0.5 and absf(p1.fx - (b.rect().position.x - 5.0)) < 0.6, "dx=%.2f" % (b.position.x - x0))
	var p2 := _player_at(b, 1)
	x0 = b.position.x
	_run(b, [p1, p2], 1.0)
	th.check("two pushers: 28 px/s", absf(b.position.x - x0 - 28.0) < 0.5, "dx=%.2f" % (b.position.x - x0))
	var p3 := _player_at(b, 1)
	x0 = b.position.x
	_run(b, [p1, p2, p3], 1.0)
	th.check("three pushers: 36 px/s", absf(b.position.x - x0 - 36.0) < 0.5, "dx=%.2f" % (b.position.x - x0))
	var q := _player_at(b, -1)
	x0 = b.position.x
	_run(b, [p1, q], 1.0)
	th.check("opposite pushers cancel", b.position.x == x0 and b.vx == 0.0)
	var idle := _player_at(b, 1)
	idle.walk_dir = 0
	x0 = b.position.x
	_run(b, [idle], 0.5)
	th.check("a player that is not walking does not push", b.position.x == x0)
	var left := _player_at(b, -1)
	x0 = b.position.x
	_run(b, [left], 1.0)
	th.check("a left-facing pusher pushes left at 20 px/s", absf(b.position.x - x0 + 20.0) < 0.5, "dx=%.2f" % (b.position.x - x0))
	# rider carried
	var rd := FakePlayer.new()
	root.add_child(rd)
	rd.fx = b.position.x
	rd.fy = b.rect().position.y
	rd.walk_dir = 0
	var pp := _player_at(b, 1)
	x0 = b.position.x
	var rx0 := rd.fx
	_run(b, [pp, rd], 1.0)
	th.check("a rider on top is carried by the push", absf(rd.fx - rx0 - 20.0) < 0.7, "drx=%.2f" % (rd.fx - rx0))
	# ---- wall stop
	var h2 := _grid(-1, -1, 52)   # wall column 52 = x 832..847
	var so2 := _so(h2)
	var w := GimmickPushBox.add_to(so2, {"x": 800, "y": 239, "index": 0, "params": []})
	var pw := _player_at(w, 1)
	_run(w, [pw], 3.0)
	th.check("stops at the wall (right edge < 832), vx 0", w.position.x + 16.0 <= 832.0 and w.position.x > 805.0 and w.vx == 0.0, "x=%.2f" % w.position.x)
	# ---- falls off a ledge: gap columns 51..54 (x 816..879)
	var h3 := _grid(51, 54)
	var so3 := _so(h3)
	var f := GimmickPushBox.add_to(so3, {"x": 800, "y": 239, "index": 0, "params": []})
	var pf := _player_at(f, 1)
	f.update(DT, [])
	var guard := 0
	while f.on_floor and guard < 600:
		f.update(DT, [pf])
		guard += 1
	th.check("pushed over the edge until both probes lose the floor (centre past x 830)", not f.on_floor and f.position.x > 829.0, "x=%.1f" % f.position.x)
	var y0 := f.position.y
	var vmax := 0.0
	for i in 90:
		f.update(DT, [pf])
		vmax = maxf(vmax, f.vy)
		if f.on_floor:
			break
	th.check("fall: vy grows 500 px/s^2, no push in the air, vx 0, capped at 500 px/s", f.vx == 0.0 and vmax <= 500.0 and f.position.y > y0, "vmax=%.1f y=%.1f" % [vmax, f.position.y])
	for i in 10:
		f.update(DT, [])
	th.check("falls through the gap and keeps vy at the 500 px/s cap", f.vy == 500.0 and not f.on_floor)
	# ---- stack: the lower crate cannot be pushed
	var h4 := _grid()
	var so4 := _so(h4)
	var lo := GimmickPushBox.add_to(so4, {"x": 800, "y": 239, "index": 0, "params": []})
	var up := GimmickPushBox.add_to(so4, {"x": 800, "y": 206, "index": 1, "params": []})
	_run(lo, [], 0.1)
	_run(up, [], 0.1)
	th.check("the upper crate stands on the lower one (floor probe sees the crate)", up.on_floor and up.position.y == 206.0, str(up.position))
	var ps := _player_at(lo, 1)
	x0 = lo.position.x
	_run(lo, [ps], 1.0)
	th.check("a crate with a crate on it is not pushed", lo.on_top == 1 and lo.position.x == x0)
	th.finish()
