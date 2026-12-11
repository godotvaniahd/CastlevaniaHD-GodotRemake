# Headless test: godot --headless --path godot/godot --script res://tests/enemies/part_speed_test.gd   (docs/ENEMY_AI.md "Part anim speed")
# The part anim speed (vt+0xec 0x8225d170) is not written by the anim start 0x8225cec0: EnemyBase.play keeps it until a class writes it again, while a
# hold (spr.speed_scale = 0, the exe's play mode +0x4c) is cleared by the start. Zombie on Hard: anim 1 at x1.5 (0x8236e9e0), the sink (anim 2) and the next
# rise (anim 0) keep the 1.5; on Normal it stays 1.0.
extends SceneTree
var th := TestHarness.new(self)

func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = 40
	h.data.resize(120 * 40 * 2)
	for x in 120:
		for y in 40:
			h.data[(y * 120 + x) * 2 + 1] = 3 if y >= 13 else 0
	return h

func _make(target: Node2D, hard: bool) -> EnemyZombie:
	var z := EnemyZombie.new()
	z.position = Vector2(100, 200)
	z.hit = _grid()
	z.is_solid = z.hit.point
	root.add_child(z)
	z.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")), target, hard)
	return z

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call():
			return true
	return false

func _cycle(z: EnemyZombie, label: String, walk_speed: float) -> void:
	z.timer = 0.0
	await _until(func(): return z.state == EnemyZombie.S_RISING, 10)
	th.check_near("%s: rise anim 0 speed" % label, z.spr.speed_scale, 1.0 if label.ends_with("first") else walk_speed, 0.0001)
	th.check("%s: rise anim 0" % label, z.spr.animation == &"a000")
	await _until(func(): return z.state == EnemyZombie.S_WALK, 120)
	th.check_near("%s: walk anim 1 speed" % label, z.spr.speed_scale, walk_speed, 0.0001)
	z.walk_t = 9.99
	await _until(func(): return z.state == EnemyZombie.S_SINK, 10)
	th.check("%s: sink anim 2" % label, z.spr.animation == &"a002")
	th.check_near("%s: sink anim 2 keeps the walk speed" % label, z.spr.speed_scale, walk_speed, 0.0001)
	await _until(func(): return z.state == EnemyZombie.S_HIDDEN, 240)

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(400, 200)
	root.add_child(p)
	for hard in [true, false]:
		var z := _make(p, hard)
		await physics_frame
		await physics_frame
		await _cycle(z, "hard first" if hard else "normal first", 1.5 if hard else 1.0)
		await _cycle(z, "hard again" if hard else "normal again", 1.5 if hard else 1.0)
		z.queue_free()
		await physics_frame
	# a hold is not the speed: the next start clears it, the speed stays
	var e := _make(p, false)
	await physics_frame
	e.play(1, true, 0.5)
	th.check_near("explicit speed written", e.spr.speed_scale, 0.5, 0.0001)
	e.spr.speed_scale = 0.0
	e.play(2, true)
	th.check_near("hold cleared by the next start, kept speed back", e.spr.speed_scale, 0.5, 0.0001)
	e.play(0, true, 1.0)
	th.check_near("explicit 1.0", e.spr.speed_scale, 1.0, 0.0001)
	th.finish()
