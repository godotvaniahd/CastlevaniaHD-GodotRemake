# Headless test: godot --headless --path godot --script res://tests/coop/cocytus_test.gd
# Cocytus as the exe runs it (0x82519db8 / 0x8251a9a8 / 0x8251a148 / 0x82518760, docs/attacks/union/cocytus.md): the ice crystal hits wherever its full frame shows, 150 shards fly
# out ahead and hit by themselves, stop on what they hit and at walls.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const FLOOR := 320.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var hits := 0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -60), Vector2(16, 60))]
	func receive_hit(pw: float, _fl: int) -> float:
		hits += 1
		return pw

func _grid(wall := -1) -> StageHit:
	var sh := StageHit.new()
	sh.w = 120
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = 1
			if y >= 20 or x == wall:
				sh.data[(y * sh.w + x) * 2 + 1] = 3
	return sh

var p: Player
func _make(sh: StageHit, param := 0, foes := []) -> UnionObject:
	p = Player.new()
	p.hit = sh
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(800, FLOOR)
	p.attack = CharacterAttack.new()
	p.attack.player = p
	p.add_child(p.attack)
	p.attack.set_physics_process(false)
	p.attack.enemies = foes
	for f in foes:
		root.add_child(f)
	var u := UnionObject.make(UnionTable.COCYTUS)
	u.setup(p, null, UnionTable.COCYTUS, param)
	root.add_child(u)
	u.set_physics_process(false)
	return u

func _run(u: UnionObject, until: float) -> void:
	while not u.dead and u.life < until:
		u.step(DT)

func _end(u: UnionObject) -> void:
	p.queue_free()
	if not u.is_queued_for_deletion():
		u.queue_free()

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	seed(3)
	var u := _make(_grid())
	th.check("the crystal starts 12 px behind and 48 px up, for a cast to the right", u.position.distance_to(p.target_point() + Vector2(-12, -48)) < 0.01, str(u.position - p.target_point()))
	_run(u, 0.3)
	th.check("no box while it grows", u.regions().is_empty())
	_run(u, 0.5)
	th.check("full size after 0.35 s: it hits", u.regions().size() == 1 and (u.regions()[0] as Rect2).get_center().distance_to(p.target_point() + Vector2(-13, -48)) < 1.0, str(u.regions()))
	_run(u, 2.5)
	th.check("and goes on through the storm", u.regions().size() == 1)
	_run(u, 3.7)
	th.check("until it breaks up at 3.6 s", u.regions().is_empty())
	_end(u)

	if not "shards" in u:
		th.check("150 shards", false)
		th.finish()
		return
	var far := Dummy.new()
	far.position = Vector2(1000, FLOOR)
	var behind := Dummy.new()
	behind.position = Vector2(640, FLOOR)
	u = _make(_grid(), 0, [far, behind])
	_run(u, 1.4)
	th.check("no shard before the storm", u.shards.is_empty() and far.hits == 0)
	var most := 0
	var ahead := true
	while not u.dead and u.life < 4.4:
		u.step(DT)
		most = maxi(most, u.shards.size())
		for s in u.shards:
			ahead = ahead and s.vel.x >= 0.0
	th.check("shards hit an enemy 200 px ahead, about five times a second", far.hits >= 8 and far.hits <= 16, "%d" % far.hits)
	th.check("nobody behind", behind.hits == 0 and ahead)
	_run(u, 4.5)
	th.check("150 shards, about 50 a second", u.launched == 150 and most > 40 and most < 90, "%d %d" % [u.launched, most])
	_run(u, 9.0)
	th.check("over when the last piece is gone", u.dead and u.life < 6.6, "%.2f" % u.life)
	_end(u)
	far.queue_free()
	behind.queue_free()

	u = _make(_grid(56))   # wall from x 896
	_run(u, 3.0)
	var over := 0.0
	for s in u.shards:
		over = maxf(over, s.pos.x + s.half)
	th.check("shards stop at a wall", not u.shards.is_empty() and over <= 897.0, "%.1f" % over)
	_end(u)

	u = _make(_grid(), 1)
	th.check("param 1 stands on the other side and blows left", u.position.x > p.position.x)
	_run(u, 2.0)
	th.check("its shards fly left", not u.shards.is_empty() and u.shards.all(func(s): return s.melting or s.vel.x < 0.0))
	_end(u)
	th.finish()
