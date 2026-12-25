# Headless test: godot --headless --path godot --script res://tests/enemies/anim_pass_test.gd
# Animations the original starts looped keep moving while a state waits for a timer, and the state goes on at a wrap (0x8225c688 bytes +0x49 / +0x4a): Brauner (0x8226e780, 0x82270168)
# and the Moldy Corpse's stand after the rise (0x8232f154).
extends SceneTree
var th := TestHarness.new(self)

class Target extends Node2D:
	var dead := false
	func target_point() -> Vector2: return position + Vector2(0, -20.5)
	func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))

func _init() -> void:
	_go.call_deferred()

func _still(e: EnemyBase, cond: Callable, n: int) -> Array:   # [frames seen in the state, longest standstill]
	var last := ""
	var run := 0
	var most := 0
	var seen := 0
	for i in n:
		await physics_frame
		if not cond.call():
			if seen > 0: break
			continue
		seen += 1
		var now := "%s %d" % [e.spr.animation, e.spr.frame]
		run = run + 1 if now == last else 0
		last = now
		most = maxi(most, run)
	return [seen, most]

func _go() -> void:
	seed(3)
	var tg := Target.new()
	tg.position = Vector2(3400, 594)
	root.add_child(tg)
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [tg]
	m.setup("res://assets/enemies/brau00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/brau00/enemy.json")), tg, false)
	m._ensure_init()
	await physics_frame
	m._go(4)
	var r: Array = await _still(m, func(): return m.state == 4 and m.sub == 2, 200)
	th.check("ink (anim 9, two frames x 2 ticks) trembles for the whole second", r[0] > 50 and r[1] <= 4, str(r))
	r = await _still(m, func(): return m.state == 4 and m.sub == 3 and m.cur_anim() == 11, 200)
	th.check("anim 11 trembles while he waits 1.1 s", r[0] > 50 and r[1] <= 6, str(r))
	r = await _still(m, func(): return m.state == 4 and m.sub == 5 and m.cur_anim() == 17, 600)
	th.check("anim 17 goes on until the shot is over", r[0] > 20 and r[1] <= 7, str(r))
	m.hp = 0.0
	m._go(7)
	r = await _still(m, func(): return m.state == 7 and m.cur_anim() == 0x29, 600)
	th.check("the remains keep moving (anim 0x29, 112 ticks)", r[0] > 200 and r[1] <= 66, str(r))
	m.queue_free()
	var k := EnemyMoldyCorpse.new()
	k.position = Vector2(400, 100)
	root.add_child(k)
	tg.position = Vector2(560, 100)
	k.setup("res://assets/enemies/matan0", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/matan0/enemy.json")), tg)
	for i in 900:
		await physics_frame
		if k.state == EnemyMoldyCorpse.S_STAND: break
	tg.position = Vector2(2000, 100)
	var steps := {}
	for i in 240:
		await physics_frame
		if i > 90: steps[k.spr.frame] = true
	th.check("Moldy Corpse: the stand (anim 5) goes on while nobody is near", k.state == EnemyMoldyCorpse.S_STAND and steps.size() > 1, "%d %s" % [k.state, steps])
	k.queue_free()
	tg.queue_free()
	await physics_frame
	th.finish()
