# Headless test: godot --headless --path godot --script res://tests/coop/bloody_cross_test.gd
# Bloody Cross as the exe runs it (0x82510768, boxes 0x82515088, sparkles 0x82510548 -> 0x8253d6d0, docs/attacks/union/bloody-cross.md): 250 px up, 50 px down, the bar 150 px up and
# 115 px wide; every enemy struck gives back 1 HP to the caster and 1 HP to the partner.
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

func _player(at: Vector2) -> Player:
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.position = at
	p.hp = p.max_hp - 20.0
	p.attack = CharacterAttack.new()
	p.attack.player = p
	p.add_child(p.attack)
	p.attack.set_physics_process(false)
	return p

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	seed(4)
	var a := _player(Vector2(1000, 1000))
	var b := _player(Vector2(1040, 1000))
	var c := a.target_point()
	var spots := {"top": Vector2(0, -265), "bar right": Vector2(110, -150), "bar left": Vector2(-110, -150), "foot": Vector2(0, 50), "beside the stem": Vector2(60, -60), "above the bar's end": Vector2(80, -190), "under the foot": Vector2(0, 90), "at 95 px, bar 92 px up": Vector2(95, -92)}
	var d := {}
	for k in spots:
		d[k] = Dummy.new()
		d[k].position = c + spots[k]
		root.add_child(d[k])
	a.attack.enemies = d.values()
	var u := UnionObject.make(UnionTable.BLOODY_CROSS)
	u.setup(a, b, UnionTable.BLOODY_CROSS, 0)
	root.add_child(u)
	u.set_physics_process(false)
	while u.life < 0.22:
		u.step(DT)
	th.check("the bar comes after 0.24 s", d["bar right"].hits == 0 and d["bar left"].hits == 0 and d["top"].hits == 0)
	while u.life < 0.7:
		u.step(DT)
	for k in ["top", "bar right", "bar left", "foot"]:
		th.check("hit: %s" % k, d[k].hits == 1, str(d[k].hits))
	for k in ["beside the stem", "above the bar's end", "under the foot", "at 95 px, bar 92 px up"]:
		th.check("not hit: %s" % k, d[k].hits == 0, str(d[k].hits))
	a.attack.enemies = []
	for i in 400:
		await physics_frame
	th.check_near("4 enemies struck: 4 HP for the caster", a.hp - (a.max_hp - 20.0), 4.0, 0.001)
	th.check_near("and 4 HP for the partner", b.hp - (b.max_hp - 20.0), 4.0, 0.001)
	while not u.dead and u.life < 3.8:
		u.step(DT)
	th.check("no region once it thins out at 3.5 s", u.regions().is_empty())
	th.finish()
