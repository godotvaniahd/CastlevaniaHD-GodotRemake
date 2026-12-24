# Headless test: godot --headless --path godot --script res://tests/enemies/touch_switch_test.gd
# The touch switch of the joint enemies (EnemyBase.touch_switch; 0x82360348 / 0x8230e108 / 0x8235a538 / 0x82302190 / 0x82367100 -> 0x823c4e00(sensor, 0x40000003),
# pair test 0x823c4ec8): any player's body, guard region or attack region in the sensor; recomputed every update; held only by an accepted hit. Also vt+0x48
# (0x8224bb40 hands the nearest player to the class: Harpy 0x822d3070 and Sniper 0x822ee1d0 refuse it in most states).
extends SceneTree
var th := TestHarness.new(self)

class Dummy extends Node2D:
	var guard_shield: Node = null
	func body_rect() -> Rect2: return Rect2(position - Vector2(6, 40), Vector2(12, 40))
	func target_point() -> Vector2: return position

class Shield extends Node:
	var r := Rect2()
	func guard_rect() -> Rect2: return r

func _init() -> void:
	SePlayer.enabled = false
	create_timer(100.0).timeout.connect(func() -> void: th.check("watchdog", false); th.finish())
	var a := Dummy.new()
	var b := Dummy.new()
	root.add_child(a)
	root.add_child(b)
	a.position = Vector2(5000, 0)
	b.position = Vector2(6000, 0)
	var sensor := Rect2(-90, -100, 180, 155)
	var e := EnemyBase.new()
	e.target = a
	e.touch_players = [a, b]
	e.touch_attacks = HitCheck.PlayerAttacks.new()
	th.check("nobody near: off", not e.touch_switch(true, sensor))
	b.position = Vector2(20, 0)
	th.check("a player who is not the target switches it on", e.touch_switch(false, sensor))
	b.position = Vector2(6000, 0)
	th.check("he leaves: off (no latch)", not e.touch_switch(true, sensor))
	var sh := Shield.new()
	sh.r = Rect2(80, -20, 30, 30)
	root.add_child(sh)
	a.guard_shield = sh
	th.check("a guard region alone switches it on", e.touch_switch(false, sensor))
	a.guard_shield = null
	e.touch_attacks.register(a, [Rect2(60, -20, 100, 10)])
	th.check("an attack region alone switches it on", e.touch_switch(false, sensor))
	await physics_frame
	th.check("... also seen by an enemy that thinks before the players' next step", e.touch_switch(false, sensor))
	await physics_frame
	await physics_frame
	th.check("... and gone when it is no longer registered", not e.touch_switch(false, sensor))
	e._touch_hit = true
	th.check("an accepted hit holds it for one update", e.touch_switch(true, sensor) and not e.touch_switch(true, sensor))
	e._touch_hit = true
	th.check("a hit does not switch it on by itself", not e.touch_switch(false, sensor))
	e.spr.free()
	e.free()
	# the classes run it: a second player near, the target far away
	var got := {}
	for c in [["Treant", EnemyTreant, "ent00"], ["Dullahan", EnemyDullahan, "dula00"], ["Fire Demon", EnemyFireDemon, "frdm00"], ["Thunder Demon", EnemyThunderDemon, "thdm00"], ["Sea Demon", EnemySeaDemon, "sedm00"], ["Man-eating Plant", EnemyManEatingPlant, "fu_he"]]:
		var dir: String = "res://assets/enemies/%s" % c[2]
		if not FileAccess.file_exists(dir + "/enemy.json"):
			th.check("asset folder of " + c[0], false, dir)
			continue
		var x: EnemyBase = c[1].new()
		x.position = Vector2(300, 300)
		x.facing = 1
		x.touch_players = [a, b]
		root.add_child(x)
		x.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")), a)
		x._ensure_init()
		got[c[0]] = x
	var flag := {"Treant": "near", "Dullahan": "touched", "Fire Demon": "touched", "Thunder Demon": "touched", "Sea Demon": "near", "Man-eating Plant": "awake"}
	for n in got:
		var x: EnemyBase = got[n]
		a.position = Vector2(5000, 300)
		b.position = Vector2(6000, 300)
		if n == "Sea Demon": x.state = EnemySeaDemon.S_INIT
		for i in 3: await physics_frame
		var off: bool = not x.get(flag[n])
		b.position = x.position + Vector2(10, 10)
		if n == "Man-eating Plant": b.position = x._side_rect(EnemyManEatingPlant.SENSOR).get_center() + Vector2(0, 20)
		var on := false
		for i in 20:
			await physics_frame
			if x.get(flag[n]): on = true; break
		b.position = Vector2(6000, 300)
		for i in 3: await physics_frame
		var gone: bool = not x.get(flag[n])
		th.check(n + ": off, on for the second player, off when he leaves", off and on and gone, "%s %s %s" % [off, on, gone])
		x.queue_free()
	# vt+0x48: who may change the target
	var hp := EnemyHarpy.new()
	th.check("Harpy: a new player only while patrolling", _states(hp, 8) == [EnemyHarpy.S_PATROL], str(_states(hp, 8)))
	var sn := EnemySniper.new()
	th.check("Sniper: only while waiting or drifting", _states(sn, 13) == [EnemySniper.S_WAIT, EnemySniper.S_DRIFT], str(_states(sn, 13)))
	# through the stage's chooser: b comes nearer than a
	var so := StageObjects.new()
	var ses := StageSession.new()
	ses.players = [a, b]
	so.session = ses
	so.static_enemies.append(hp)
	a.position = Vector2(100, 0)
	b.position = Vector2(20, 0)
	hp.target = a
	hp.state = EnemyHarpy.S_HOVER
	so._retarget()
	var kept: bool = hp.target == a
	hp.state = EnemyHarpy.S_PATROL
	so._retarget()
	th.check("stage chooser: a hovering Harpy keeps her player, a patrolling one takes the nearer", kept and hp.target == b)
	hp.target = null
	hp.state = EnemyHarpy.S_HOVER
	so._retarget()
	th.check("without a target she takes one in any state", hp.target == b)
	hp.spr.free(); hp.free(); sn.spr.free(); sn.free(); so.free(); ses.free()
	th.finish()

func _states(x: EnemyBase, n: int) -> Array:
	var out := []
	for s in n:
		x.state = s
		if x.accepts_target(): out.append(s)
	return out
