# Headless test: godot --headless --path godot --script res://tests/gimmicks/enemy_switch_test.gd   (docs/gimmicks/enemySwitch.md fix list 1-5)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0


class FakeEnemy extends Node2D:
	var removed := false
	var killed := false
	var active := true

class FakeDoor extends Node:
	var got: Array = []
	func message(b: bool) -> void:
		got.append(b)

class FakeStage extends Node2D:
	var enemies: Array = []
	var session = null
	func all_enemies() -> Array:
		return enemies
	func _room_at(p: Vector2) -> int:
		return 1 if p.x < 1000.0 else 2

func _run(g: GimmickEnemySwitch, secs: float) -> void:
	for i in int(secs / DT + 0.5):
		if g.dead:
			return
		g.step(DT)

func _init() -> void:
	await th.setup()
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	# ---- real 00_10 / 00_11: switches and their bossDoor children
	for stage in ["00_10", "00_11"]:
		var hit := StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [stage, stage])
		p.hit = hit
		for hard in [false, true]:
			var so := StageObjects.new()
			so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
			root.add_child(so)
			so.setup(hit, stage, [p], hard)
			so.process_mode = Node.PROCESS_MODE_DISABLED
			var sw := []
			for c in so.get_children():
				if c is GimmickEnemySwitch:
					sw.append(c)
			var n := 5 if stage == "00_10" else 4
			var kids := 0
			for s in sw:
				kids += s.children.size()
			th.check("%s %s: %d enemySwitch, all mode 1, bossDoor children linked" % [stage, "Hard" if hard else "Normal", n], sw.size() == n and sw.all(func(s): return s.mode == 1) and kids >= n, "n=%d kids=%d" % [sw.size(), kids])
			if stage == "00_10":
				var s74: GimmickEnemySwitch = so.nodes_by_index[74]
				th.check("#74 has the two doors 75 / 76", s74.children.size() == 2, str(s74.children.size()))
				for i in 150:
					s74.step(DT)
				var tn: String = s74.target.get_script().resource_path.get_file() if s74.target != null else "none"
				th.check("#74 finds the guardian of its room within 2.5 s (Medusa)", s74.target != null and tn == "enemy_dll_fcmedusa.gd" and not s74.done, tn)
			so.queue_free()
	# ---- synthetic behaviour
	var st := FakeStage.new()
	root.add_child(st)
	var e := FakeEnemy.new()
	e.position = Vector2(500, 500)
	st.enemies.append(e)
	var far := FakeEnemy.new()
	far.position = Vector2(1500, 500)   # another room
	st.enemies.append(far)
	var g := GimmickEnemySwitch.add_to(st, {"x": 520, "y": 500, "index": 74, "params": [1]})
	var d1 := FakeDoor.new()
	var d2 := FakeDoor.new()
	st.add_child(d1)
	st.add_child(d2)
	g.children = [d1, d2]
	th.check("first look delay = (index % 100) x 0.01 = 0.74 s", absf(g.delay - 0.74) < 1e-6)
	_run(g, 0.7)
	th.check("no look before the delay", not g.target_found)
	_run(g, 0.2)
	th.check("the nearest live enemy of the same room is the target (not the far room one)", g.target == e and g.target_found)
	_run(g, 2.0)
	th.check("enemy alive: nothing sent", d1.got.is_empty() and not g.done)
	e.killed = true   # dying
	_run(g, 0.1)
	th.check("a dying enemy counts as dead: 0x20a byte 1 to both doors", d1.got == [true] and d2.got == [true] and g.done, str(d1.got))
	_run(g, 0.1)
	th.check("the switch removes itself after sending once", g.dead)
	# no enemy in the room: gives up after the 11th try (about 10.x s), doors open
	var st2 := FakeStage.new()
	root.add_child(st2)
	var g2 := GimmickEnemySwitch.add_to(st2, {"x": 520, "y": 500, "index": 5, "params": [1]})
	var d3 := FakeDoor.new()
	st2.add_child(d3)
	g2.children = [d3]
	var t := 0.0
	while not g2.done and t < 20.0:
		g2.step(DT)
		t += DT
	th.check("no enemy: done about 10.05 s after load (11 tries, first look 0.05 s)", absf(t - 10.05) < 0.1 and g2.tries == 11, "t=%.2f tries=%d" % [t, g2.tries])
	_run(g2, 0.1)
	th.check("... and the doors get the request", d3.got == [true])
	# modes 0 / 2
	var st3 := FakeStage.new()
	root.add_child(st3)
	var g3 := GimmickEnemySwitch.add_to(st3, {"x": 520, "y": 500, "index": 0, "params": [2]})
	var d4 := FakeDoor.new()
	st3.add_child(d4)
	g3.children = [d4]
	g3.done = true
	g3.step(DT)
	g3.step(DT)
	th.check("mode 2 sends 0x20a byte 0", d4.got == [false])
	# a client does not check the target
	var st4 := FakeStage.new()
	root.add_child(st4)
	var g4 := GimmickEnemySwitch.add_to(st4, {"x": 520, "y": 500, "index": 0, "params": [1]})
	g4.target_found = true
	g4.target = null
	th.finish()
