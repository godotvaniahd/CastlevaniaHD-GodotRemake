# Headless: godot --headless --path godot --script res://tests/ui/stage_debug_keys_test.gd
# Correctness audit 2026-11-28: main.gd's debug keys (Esc quit, C zoom, V colour, Tab next stage) run in _unhandled_key_input, which Godot calls BEFORE
# the menus' _unhandled_input. While a menu is open (GameInput.menu_mode != 0) they must leave the keys to it: Esc = Back closes the pause menu instead
# of quitting the game, C (menu X) does not change the camera zoom.
extends SceneTree
var th := TestHarness.new(self)
var f: SceneFlow

func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	var r := InputEventKey.new()
	r.keycode = k
	r.physical_keycode = k
	r.pressed = false
	Input.parse_input_event(r)
	await process_frame

func _init() -> void:
	SaveData.path = OS.get_cache_dir().path_join("rchd_stage_debug_keys_test/savedata.rchd")   # never the player's save
	f = load("res://main/flow.tscn").instantiate()
	root.add_child(f)
	for i in 5:
		await process_frame
	f.go("loading")
	var waited := 0.0
	while f.stage == null and waited < 6.0:   # Loading (2 frames), the chapter page (2.0 s), then the stage
		await create_timer(0.1).timeout
		waited += 0.1
	for i in 20:
		await process_frame
	var st = f.stage
	th.check("stage built", st != null)
	if st == null:
		th.finish()
		return
	var sm: StageMenu = null
	for c in st.get_children():
		if c is StageMenu:
			sm = c
	st.cam._mode_zoom()   # the stage intro is over: until then the player is locked and no menu opens (0x825ac310)
	st.cam.intro_state = 6
	for i in 5:
		await physics_frame
	var pm := sm.open_pause()
	for i in 30:
		await process_frame
	th.check("pause open, menu mode 1", is_instance_valid(pm) and GameInput.menu_mode == 1)
	var slot: int = st.cam.slot
	await _key(KEY_C)
	th.check("C in the pause menu: camera zoom unchanged", st.cam.slot == slot, str(st.cam.slot))
	var pl = st.player
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	st._unhandled_key_input(tab)   # direct: a reload is synchronous, so a broken guard shows here (Esc would only end the run)
	th.check("Tab in the pause menu: no stage reload (the menu would be freed with menu_mode stuck at 1)", st.player == pl and is_instance_valid(pm) and GameInput.menu_mode == 1)
	await _key(KEY_ESCAPE)
	for i in 30:
		await process_frame
	th.check("Esc in the pause menu closes it (Back), the game keeps running", not is_instance_valid(pm) or pm.state == PauseMenu.State.CLOSING)
	th.check("same stage still loaded", f.stage == st and is_instance_valid(st))
	f.queue_free()
	await process_frame
	th.finish()
