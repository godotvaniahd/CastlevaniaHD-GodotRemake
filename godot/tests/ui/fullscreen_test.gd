# Headless test: godot --headless --path godot --script res://tests/ui/fullscreen_test.gd   (ui/fullscreen.gd, DECISIONS.md "Full screen", roadmap M6/01)
extends SceneTree
var th := TestHarness.new(self)
var mode := DisplayServer.WINDOW_MODE_WINDOWED
var refuse := false
var asked := 0

func _key(k: Key, alt := false, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.alt_pressed = alt
	e.pressed = true
	e.echo = echo
	return e

var engine := DisplayServer.WINDOW_MODE_WINDOWED   # what the engine believes: it skips a mode it already has
func _apply(m: int) -> void:
	if m == engine:
		return
	engine = m
	asked += int(m == DisplayServer.WINDOW_MODE_FULLSCREEN)
	if not refuse:
		mode = m

func _init() -> void:
	create_timer(30.0).timeout.connect(func() -> void: th.check("watchdog", false); th.finish())
	await th.setup()
	var f := Fullscreen.new()
	f.web = false
	f.get_mode = func() -> int: return mode
	f.set_mode = _apply
	root.add_child(f)
	th.check("keys: F11 and Alt + Enter, no plain Enter, no key repeat", Fullscreen.is_key(_key(KEY_F11)) and Fullscreen.is_key(_key(KEY_ENTER, true)) and not Fullscreen.is_key(_key(KEY_ENTER)) and not Fullscreen.is_key(_key(KEY_F11, false, true)))
	mode = DisplayServer.WINDOW_MODE_MAXIMIZED
	f._input(_key(KEY_F11))
	th.check("F11 goes full screen", f.is_on())
	f._input(_key(KEY_ENTER, true))
	th.check("Alt + Enter goes back to the window as it was", mode == DisplayServer.WINDOW_MODE_MAXIMIZED)
	# a browser that refuses (pad press): the next click repeats the request
	f.web = true
	mode = DisplayServer.WINDOW_MODE_WINDOWED
	engine = mode
	refuse = true
	f.toggle()
	f._process(0.3)
	th.check("still waiting for the browser's answer", not f.armed)
	f._process(0.4)
	th.check("refused: armed for the next click or key", f.armed and not f.is_on())
	refuse = false
	var click := InputEventMouseButton.new()
	click.pressed = true
	f._input(click)
	th.check("the click repeats it", f.is_on() and not f.armed)
	asked = 0
	f._input(click)
	th.check("later clicks do nothing", asked == 0)
	# the options row, web only
	for web in [true, false]:
		var h := HelpOptions.create(SaveData.new(), false, HelpOptions.Mode.SETTINGS)
		h.web_build = web
		root.add_child(h)
		h._enter(HelpOptions.Mode.SETTINGS)
		var ids: Array = h.list.rows.map(func(r: Dictionary) -> String: return r.id)
		th.check("options row %s" % ("on the web, after the 5 original rows" if web else "not on desktop"), ids.find("fullscreen") == (5 if web else -1), str(ids))
		if web:
			h._on_confirm(5)
			th.check("the row toggles it", not f.is_on())
		h.queue_free()
	f.queue_free()
	await process_frame
	th.check("the node clears itself", Fullscreen.current == null)
	th.finish()
