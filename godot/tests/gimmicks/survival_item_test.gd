# Headless: godot --headless --path godot --script res://tests/gimmicks/survival_item_test.gd
# survivalItem (docs/gimmicks/survivalItem.md): item id from p0, spawn at once when p1 <= 0, first spawn after p1, respawn after p2, one-shot when p2 <= 0.
# The online take (kind 6) is not built.
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _step(g: Node, seconds: float) -> void:   # long waits: step the spawner itself (the pickup keeps its own timing)
	var n := int(seconds * 60.0)
	for i in n:
		g._physics_process(1.0 / 60.0)

func _run() -> void:
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00_03/stage00_03_hit.bin")
	var pl := Player.new()
	pl.hit = hit
	pl.position = Vector2(-1000, -1000)
	root.add_child(pl)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	so.hit = hit
	so.players = [pl]
	root.add_child(so)
	# real Survival placement: p0 852023 (cat 13 idx 55 = 2376), p1 0, p2 30.0 (0x41f00000)
	var g := GimmickSurvivalItem.add_to(so, {"index": 90, "x": 616, "y": 1791, "params": [852023, 0, 1106247680]})
	th.check("item id 2376, p1 0, p2 30", g.item_id == 2376 and g.first_delay == 0.0 and g.respawn == 30.0)
	th.check("period = p1 > 0 ? p1 : p2 = 30", g.period == 30.0)
	await _frames(3)
	th.check("p1 <= 0: spawned at once, never-expiring pickup", g.spawned == 1 and g.pickup != null and g.pickup.persistent and g.pickup.id == 2376)
	th.check("the spawner is invisible: no draw, no box (a bare Node2D)", g.get_script().get_script_method_list().filter(func(m): return m.name == "_draw").is_empty())
	var pk: Pickup = g.pickup
	pk.collected.emit(pk, pl)   # the take (0x217)
	pk.free()
	th.check("take: no item out, respawn timer started", g.pickup == null and g.taken == 1 and g.period == 30.0 and g.timer == 0.0)
	_step(g, 29.0)
	th.check("no respawn before 30 s", g.spawned == 1)
	_step(g, 2.0)
	th.check("respawn after p2 = 30 s", g.spawned == 2 and g.pickup != null)
	# first delay p1 = 5 s (0x40a00000), respawn 0 -> one-shot
	var h := GimmickSurvivalItem.add_to(so, {"index": 91, "x": 648, "y": 1791, "params": [852023, 0x40a00000, 0]})
	th.check("period = p1 = 5", h.period == 5.0)
	_step(h, 4.0)
	th.check("not before p1", h.spawned == 0)
	_step(h, 2.0)
	th.check("first spawn after p1 s", h.spawned == 1 and h.pickup != null)
	var pk2: Pickup = h.pickup
	pk2.collected.emit(pk2, pl)
	pk2.free()
	th.check("p2 <= 0: one-shot, the spawner turns itself off", h.gone and h.taken == 1)
	await _frames(3)
	th.check("and is removed from the stage", not is_instance_valid(h))
	th.finish()
