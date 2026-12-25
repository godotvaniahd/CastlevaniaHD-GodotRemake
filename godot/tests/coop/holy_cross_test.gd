# Headless test: godot --headless --path godot --script res://tests/coop/holy_cross_test.gd
# Holy Cross as the exe runs it (0x82524380 / 0x82526760, docs/attacks/union/holy-cross.md): the pillar of light hits nothing; crosses start one by one 90 px to the right, swing
# round the pillar and climb; each fades 230 px up.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var hits := 0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-4, -4), Vector2(8, 8))]
	func receive_hit(pw: float, _fl: int) -> float:
		hits += 1
		return pw

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	seed(9)
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(1000, 1000)
	p.attack = CharacterAttack.new()
	p.attack.player = p
	p.add_child(p.attack)
	p.attack.set_physics_process(false)
	var foot := p.target_point() + Vector2(0, 60)
	var spots := {"right, a round later": Vector2(90, -150), "left of the pillar": Vector2(-84, -40), "150 px up": Vector2(0, -200), "outside, 160 px right": Vector2(160, -60), "250 px left, below the light": Vector2(-250, 0), "500 px up": Vector2(0, -500)}
	var d := {}
	for k in spots:
		d[k] = Dummy.new()
		d[k].position = foot + spots[k]
		root.add_child(d[k])
	p.attack.enemies = d.values()
	var u := UnionObject.make(UnionTable.HOLY_CROSS)
	u.setup(p, null, UnionTable.HOLY_CROSS, 0)
	root.add_child(u)
	u.set_physics_process(false)
	while u.life < 0.25:
		u.step(DT)
	th.check("nothing is hit while the pillar rises", d.values().all(func(e): return e.hits == 0))
	while not u.dead and u.life < 4.2:
		u.step(DT)
	th.check("crosses hit on the right, on the left and high up", d["right, a round later"].hits >= 5 and d["left of the pillar"].hits >= 5 and d["150 px up"].hits >= 4, str(d.keys().map(func(k): return d[k].hits)))
	th.check("not beside their path", d["outside, 160 px right"].hits == 0 and d["250 px left, below the light"].hits == 0 and d["500 px up"].hits == 0)
	if "crosses" in u:
		th.check("one cross every 0.5 s for 3 s", u.released == 6 or u.released == 7, str(u.released))
		th.check("each is gone 230 px up", u.crosses.size() <= 2, str(u.crosses.size()))
	else:
		th.check("one cross every 0.5 s for 3 s", false)
	var before: Array = d.values().map(func(e): return e.hits)
	while not u.dead and u.life < 7.0:
		u.step(DT)
	var after: Array = d.values().map(func(e): return e.hits)
	th.check("the spreading light hits nobody", after[3] == 0 and after[4] == 0 and after[5] == 0 and after[0] - before[0] <= 1, "%s %s" % [before, after])
	th.check("over about 6 s after the start", u.dead and u.life > 5.8 and u.life < 6.1, "%.2f" % u.life)
	var m := ModelMesh.build("res://assets/gimmicks_arc/sp00/sp00.json", 180.0)
	var bb := m.get_aabb() if m != null else AABB()
	th.check("the golden cross: 350 triangles, 77 x 111 px", m != null and m.surface_get_array_index_len(0) == 1050 and absf(bb.size.x - 77.4) < 1.0 and absf(bb.size.y - 110.7) < 1.0, str(bb.size))
	th.finish()
