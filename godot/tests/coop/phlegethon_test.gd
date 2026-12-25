# Headless test: godot --headless --path godot --script res://tests/coop/phlegethon_test.gd
# Phlegethon's flame field as the exe lays it (0x8252e370 / 0x8252e750 / 0x82530c10 / 0x8252f328, docs/attacks/union/phlegethon.md): 30 flames a side, 15 px apart, along the
# real ground, burning out from the middle after 5 s; the prominences are chains of links of their own. Synthetic 16 px tile grids.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const FLOOR := 320.0

class Walker extends Node2D:
	var hit: StageHit = null

func _grid(edit := Callable()) -> StageHit:   # floor from row 20 on
	var sh := StageHit.new()
	sh.w = 120
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = 1
			if y >= 20:
				sh.data[(y * sh.w + x) * 2 + 1] = 3
	if edit.is_valid():
		edit.call(sh)
	return sh

func _make(sh: StageHit, x := 960.0, param := 0) -> UnionObject:
	var o := Player.new()
	o.hit = sh
	root.add_child(o)
	o.set_physics_process(false)
	o.position = Vector2(x, FLOOR)
	var u := UnionObject.make(UnionTable.PHLEGETHON)
	u.setup(o, null, UnionTable.PHLEGETHON, param)
	u.set_meta("o", o)
	root.add_child(u)
	u.set_physics_process(false)
	return u

func _run(u: UnionObject, s: float) -> void:
	for i in int(round(s / DT)):
		if not u.dead:
			u.step(DT)

func _covers(u: UnionObject, p: Vector2) -> bool:
	for r in u.regions():
		if (r as Rect2).has_point(p):
			return true
	return false

func _done(u: UnionObject) -> void:
	(u.get_meta("o") as Node).queue_free()
	if not u.is_queued_for_deletion():
		u.queue_free()

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	seed(5)
	var u := _make(_grid())
	_run(u, 0.7)
	th.check("flat floor: the band reaches 435 px each way", _covers(u, Vector2(960 + 432, FLOOR - 5)) and _covers(u, Vector2(960 - 432, FLOOR - 5)))
	th.check("and not further", not _covers(u, Vector2(960 + 437, FLOOR - 5)) and not _covers(u, Vector2(960 - 437, FLOOR - 5)))
	th.check("15 px above the floor, not 40", _covers(u, Vector2(1100, FLOOR - 14)) and not _covers(u, Vector2(1100, FLOOR - 18)))
	if not "lists" in u:
		_done(u)
		th.finish()
		return
	th.check("30 flames a side", u.lists[0].size() == 30 and u.lists[1].size() == 30, "%d %d" % [u.lists[0].size(), u.lists[1].size()])
	th.check("side 0 starts 15 px behind the point and runs forward", u.lists[0][0].pos.distance_to(Vector2(945, FLOOR - 1)) < 1.0 and u.lists[0][29].pos.distance_to(Vector2(945 + 29 * 15, FLOOR - 1)) < 1.0, str(u.lists[0][29].pos))
	th.check("no prominence before 0.6 s of the full field", u.links.is_empty())
	_run(u, 0.9)
	th.check("prominences rise from the field", not u.links.is_empty())
	var chain := 0
	var high := 0.0
	for i in 150:
		u.step(DT)
		for l in u.links:
			chain = maxi(chain, l.idx)
			high = maxf(high, FLOOR - l.pos.y)
	th.check("a chain grows many links and leaves the ground", chain >= 12 and high > 50.0, "%d %.0f" % [chain, high])
	_run(u, 5.55 - u.life)
	th.check("still whole at 5.55 s", u.state == 2 and _covers(u, Vector2(960, FLOOR - 5)) and _covers(u, Vector2(1380, FLOOR - 5)))
	_run(u, 0.45)
	th.check("burning out from the middle", not _covers(u, Vector2(960, FLOOR - 5)) and _covers(u, Vector2(1380, FLOOR - 5)))
	_run(u, 1.2)
	th.check("over about 6.5 s after the start", u.dead or u.lists[0].is_empty(), "%.2f" % u.life)
	_done(u)

	u = _make(_grid(func(s): for y in 20: s.set_grid_type(66, y, 3)))   # wall from x 1056
	_run(u, 0.7)
	th.check("wall: the flames climb it", _covers(u, Vector2(1050, FLOOR - 100)) and u.lists[0][-1].n == Vector2(-1, 0), str(u.lists[0][-1].n))
	th.check("wall: nothing behind it", not _covers(u, Vector2(1150, FLOOR - 5)))
	th.check("wall: the other side runs on", _covers(u, Vector2(960 - 432, FLOOR - 5)))
	_done(u)

	u = _make(_grid(func(s): for y in range(20, 40): for x in range(66, 120): s.set_grid_type(x, y, 0)))   # floor ends at x 1056
	_run(u, 0.7)
	th.check("ledge: round the corner and down its side", u.lists[0].size() == 30 and u.lists[0][-1].n == Vector2(1, 0) and _covers(u, Vector2(1060, FLOOR + 120)), str(u.lists[0][-1].pos))
	th.check("ledge: not through the air", not _covers(u, Vector2(1200, FLOOR - 5)))
	_done(u)

	u = _make(_grid(func(s): for x in 120: for y in range(20, 40): s.set_grid_type(x, y, 0)))   # no floor at all
	_run(u, 0.3)
	th.check("no ground: one flame a side", u.lists[0].size() == 1 and u.lists[1].size() == 1)
	_run(u, 1.0)
	th.check("no ground: gone early", u.dead, "%.2f" % u.life)
	_done(u)

	u = _make(_grid(func(s): for x in range(66, 120): for y in range(20, 40): s.set_grid_type(x, y, 0 if y - 20 < x - 66 else (0x41 if y - 20 == x - 66 else 3))))   # a 45 degree slope down
	_run(u, 0.7)
	var n := Vector2.ZERO
	var off := 0.0
	for f in u.lists[0]:
		if f.pos.x > 1060.0:
			off = maxf(off, absf(f.pos.y - FLOOR - (f.pos.x - 1056.0)))
	th.check("slope down: the flames follow it", u.lists[0].size() == 30 and off < 16.0 and u.lists[0][-1].pos.y > FLOOR + 150.0, "%.1f %s" % [off, u.lists[0][-1].pos])
	_done(u)

	u = _make(_grid(func(s): for x in range(66, 86): for y in range(0, 20): s.set_grid_type(x, y, 0 if 19 - y > x - 66 else (0x45 if 19 - y == x - 66 else 3))))   # and one up
	_run(u, 0.7)
	n = u.lists[0][-1].n
	th.check("slope up: the flames climb it", u.lists[0].size() == 30 and n.distance_to(Vector2(-1, -1).normalized()) < 0.01 and u.lists[0][-1].pos.y < FLOOR - 150.0, "%s %s" % [n, u.lists[0][-1].pos])
	_done(u)

	u = _make(_grid())
	_run(u, 1.0)
	u.request_release()
	_run(u, 1.1)
	th.check("the host's release burns the field out", u.lists[0].is_empty() and u.lists[1].is_empty())
	_done(u)
	th.finish()
