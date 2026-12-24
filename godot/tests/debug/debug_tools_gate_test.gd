# Headless test: godot --headless --path godot --script res://tests/debug/debug_tools_gate_test.gd   (debug/debug_tools.gd, roadmap M6)
# V 2026-11-30: developer tools exist only in a debug build (editor F5). DebugTools.override = 0 acts as a release export: the stage
# (main.tscn, 00_00) has no F3 overlay / teleport / time control / frame-time readout, the debug end chest is not placed, F4 opens nothing
# (the DebugInventory node stays: it applies the saved equipment), Esc / V / Tab do nothing. override = 1 = a debug build: all present.
extends SceneTree
var th := TestHarness.new(self)

func _has(main: Node, cls: String) -> bool:
	for c in main.get_children():
		var s: Script = c.get_script()
		if s != null and s.get_global_name() == cls:
			return true
	return false

func _init() -> void:
	GameInput.setup()
	SaveData.set_current(SaveData.new_game())
	SaveData._booted = true
	th.check("editor binary is a debug build", OS.is_debug_build() and DebugTools.enabled())
	for on in [0, 1]:
		DebugTools.override = on
		var tag := "debug: " if on == 1 else "release: "
		var main: Node = load("res://main/main.tscn").instantiate()
		root.add_child(main)
		for i in 3:
			await physics_frame
		for cls in ["DebugOverlay", "DebugTeleport", "DebugTime"]:
			th.check(tag + cls + (" created" if on == 1 else " not created"), _has(main, cls) == (on == 1))
		th.check(tag + "no standalone PerfReadout without --perf", not _has(main, "PerfReadout"))
		th.check(tag + "DebugInventory node present (applies the saved equipment)", _has(main, "DebugInventory"))
		th.check(tag + "debug end chest " + ("placed" if on == 1 else "absent"), (main.objs.debug_chest != null) == (on == 1), str(main.objs.debug_chest))
		var ev := InputEventKey.new()
		ev.keycode = KEY_F4
		ev.pressed = true
		DebugInventory.instance._unhandled_key_input(ev)
		th.check(tag + "F4 menu " + ("opens" if on == 1 else "does nothing"), DebugInventory.instance.open == (on == 1))
		if DebugInventory.instance.open:
			DebugInventory.instance._set_open(false)
		main.cam.intro_state = 6   # the stage intro is over: the player lock goes, the debug keys work
		await th.wait_until(func(): return GameInput.menu_mode == 0, 60, "player unlocked")
		var v0: int = main.player.variant
		var st: String = main.stage_id
		var kv := InputEventKey.new()
		kv.keycode = KEY_V
		kv.pressed = true
		main._unhandled_key_input(kv)
		th.check(tag + "V colour key " + ("works" if on == 1 else "ignored"), (main.player.variant != v0) == (on == 1))
		if on == 0:
			var kt := InputEventKey.new()
			kt.keycode = KEY_TAB
			kt.pressed = true
			main._unhandled_key_input(kt)
			th.check(tag + "Tab stage cycle ignored", main.stage_id == st)
		main.queue_free()
		for i in 3:
			await process_frame
	DebugTools.override = -1
	th.finish()
