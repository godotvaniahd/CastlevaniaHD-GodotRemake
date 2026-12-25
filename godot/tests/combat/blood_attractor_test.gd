# suite-timeout: 60
# Headless test: godot --headless --path godot --script res://tests/combat/blood_attractor_test.gd
# Bloody Cross draws in the blood of the stage (attractor 0x821e5798, pull 0x822271e8, droplet states 0x8222c230) and how the Dual Crush objects take a candle (subweapon-shot.md 3).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class Candle extends Node2D:
	var broken := false
	var next_rehit := 0.0
	func hurt_rects() -> Array:
		return [Rect2(position - Vector2(8, 8), Vector2(16, 16))]
	func take_hit(_pw: float, _who) -> void:
		broken = true

func _init() -> void:
	_go.call_deferred()

func _blood(at: Vector2) -> BloodEffect:
	var b := BloodEffect.emitter(root, at, 6.0, 0.0, 0.0, 0.0, 200.0)
	return b

func _go() -> void:
	seed(2)
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(1000, 1000)
	p.attack = CharacterAttack.new()
	p.attack.player = p
	p.add_child(p.attack)
	p.attack.set_physics_process(false)
	var u := UnionObject.make(UnionTable.BLOODY_CROSS)
	u.setup(p, null, UnionTable.BLOODY_CROSS, 0)
	root.add_child(u)
	while u.life < 0.6:
		await physics_frame
	var heart := p.target_point() + Vector2(0, -150)
	var b := _blood(heart + Vector2(90, 0))
	var far := _blood(heart + Vector2(-700, 0))
	for i in 78:
		await physics_frame
	var near := 0
	if is_instance_valid(b):
		for d in b.drops:
			if (b.position + d.pos).distance_to(heart) < 20.0:
				near += 1
	th.check("blood 90 px away streams to the crossing", near > 30, "%d" % near)
	var mean := Vector2.ZERO
	if is_instance_valid(far):
		for d in far.drops:
			mean += d.pos / far.drops.size()
	th.check("blood 700 px away comes too, slowly", is_instance_valid(far) and not far.drops.is_empty() and mean.x > 5.0 and mean.x < 200.0, str(mean))
	u.request_release()
	for i in 5:
		await physics_frame
	var c := _blood(heart + Vector2(60, 0))
	for i in 40:
		await physics_frame
	th.check("no pull after the cross is over: it falls and is gone", not is_instance_valid(c) or c.drops.is_empty())
	if is_instance_valid(u):
		u.queue_free()
	await physics_frame
	# candles
	var st := StageObjects.new()
	st.set_physics_process(false)
	root.add_child(st)
	p.attack.stage = st
	var kinds := {UnionTable.BLOODY_CROSS: Vector2(0, -100), UnionTable.COCYTUS: Vector2(150, -40), UnionTable.HOLY_CROSS: Vector2(-60, 40), UnionTable.PHLEGETHON: Vector2(0, 0)}
	for k in kinds:
		var cd := Candle.new()
		cd.position = p.target_point() + kinds[k]
		root.add_child(cd)
		st.candles = [cd]
		var o := UnionObject.make(k)
		o.setup(p, null, k, 0)
		root.add_child(o)
		o.set_physics_process(false)
		var stopped := false
		while not o.dead and o.life < 2.6:
			o.step(DT)
			if k == UnionTable.COCYTUS and "shards" in o:
				stopped = stopped or o.shards.any(func(s): return s.melting and s.vel == Vector2.ZERO and s.pos.distance_to(cd.position) < 24.0)
		th.check("union %d breaks a candle" % k, cd.broken)
		if k == UnionTable.COCYTUS:
			th.check("a shard stops at the candle and melts (0x82519a90)", stopped)
		if k == UnionTable.BLOODY_CROSS:
			th.check("a candle gives no healing sparkle (0x82510cc0 needs an enemy)", root.get_children().filter(func(n): return n is AlucardSoulParticle).is_empty())
		if is_instance_valid(o):
			o.queue_free()
		cd.queue_free()
		await physics_frame
	th.finish()
