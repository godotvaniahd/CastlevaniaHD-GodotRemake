# Headless: godot --headless --path godot --script res://tests/stage/stage_lock_test.gd
# suite-timeout: 90
# The player's lock at both ends of a stage, and the HUD in Full Screen (docs/CAMERA.md "Player lock", docs/HUD.md "Full Screen"), on the real 00_00 through
# main.tscn: right held from the first tick moves nobody and Start opens nothing until the intro camera is done (0x8247c3b0 clears +0x94c); after the stage
# result (0x8245cfa0) the player stands still, takes no hit and no menu opens; in Full Screen the gauge and clock go and the small map gauges come.
extends SceneTree
var th := TestHarness.new(self)
var main: Node

func _init() -> void:
	call_deferred("_run")

func _menu_open() -> bool:
	return not main.find_children("*", "PauseMenu", true, false).is_empty()

func _press(a: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = down
		Input.parse_input_event(e)
		await physics_frame

func _run() -> void:
	await th.setup()
	SePlayer.enabled = false
	main = load("res://main/main.tscn").instantiate()
	main.stage_id = "00_00"
	root.add_child(main)
	Input.action_press("right")   # after the scene's own GameInput.setup()
	await physics_frame
	var p: Player = main.player
	var x0: float = p.position.x
	var hud: Hud = main.find_children("*", "Hud", true, false)[0]
	var gauges := main.find_children("*", "MapGauges", true, false)
	th.check("the map gauges exist in a solo stage", gauges.size() == 1)
	var n := 0
	var moved_at := -1
	while main.cam.intro_state != 6 and n < 600:
		if moved_at < 0 and absf(p.position.x - x0) > 0.01:
			moved_at = n
		if n == 40:
			await _press("pause")
		n += 1
		await physics_frame
	th.check("the player stands through the intro (%d ticks; first moved at %d, x %.0f -> %.0f)" % [n, moved_at, x0, p.position.x], moved_at < 0 and n > 60)
	th.check("Start in the intro opens nothing", not _menu_open())
	for i in 5:
		await physics_frame
	th.check("then he walks (%.1f px)" % (p.position.x - x0), p.position.x > x0 + 2.0)
	Input.action_release("right")

	# Full Screen
	var digits := func() -> int: return hud._digits.filter(func(s): return s.visible).size()
	main.cam._switch(PlayerCamera.ACTUAL, 0.0)
	await process_frame
	await process_frame
	var g: Node = gauges[0] if not gauges.is_empty() else null
	th.check("Actual Size: HP / MP digits shown, no map gauges", digits.call() > 0 and (g == null or not g.visible))
	main.cam._switch(PlayerCamera.FULL, 0.3)
	await physics_frame
	await process_frame
	th.check("zooming out: the HUD is still there", digits.call() > 0 and main.cam.z_rate != 0.0)
	await th.wait_until(func(): return main.cam.z_rate == 0.0, 60)
	await process_frame
	await process_frame
	th.check("the map stands: no gauge, the small gauges are there", digits.call() == 0 and g != null and g.visible, str(digits.call()))
	if g != null:
		var r := p.body_rect()
		th.check_eq("anchor = body centre x, body top", MapGauges.anchor(p), Vector2(r.get_center().x, r.position.y))
		p.hp -= 50.0
		var l0: float = g.lag[0][0]
		g.step(0.1)
		var l1: float = g.lag[0][0]
		for i in 10:
			g.step(1.0 / 60.0)
		th.check("the white part waits 0.2 s, then falls at 2 x max per s", l1 == l0 and g.lag[0][0] < l0, "%s %s %s" % [l0, l1, g.lag[0][0]])
	main.cam._switch(PlayerCamera.ACTUAL, 0.3)
	await process_frame
	await process_frame
	th.check("next R3: the HUD is back at once", digits.call() > 0 and (g == null or not g.visible))
	await th.wait_until(func(): return main.cam.z_rate == 0.0, 60)

	# stage end
	var session: StageSession = main.find_children("*", "StageSession", true, false)[0]
	session.end(1)
	for i in 20:
		await physics_frame
	var x1: float = p.position.x
	var hp: float = p.hp
	Input.action_press("right")
	for i in 30:
		await physics_frame
	th.check("after the result: right moves nobody (%.1f px)" % (p.position.x - x1), absf(p.position.x - x1) < 0.01)
	Input.action_release("right")
	p.damage.take_hit(20.0)
	th.check("after the result: a hit of 20 takes nothing", p.hp == hp, "%s -> %s" % [hp, p.hp])
	await _press("pause")
	th.check("after the result: no pause menu", not _menu_open())
	(load("res://input/input_map.gd") as GDScript).set("stage_lock", false)
	GameInput.menu_mode = 0
	main.free()
	th.finish()
