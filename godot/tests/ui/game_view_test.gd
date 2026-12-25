# Headless: godot --headless --path godot --script res://tests/ui/game_view_test.gd
# suite-timeout: 60
# The game's picture (main/game_view.gd, docs/CAMERA.md "Screen size"): drawn with at least 1080 lines and laid out in 1280 x 720, input goes in, sounds and the
# closing book live inside it.
extends SceneTree
var th := TestHarness.new(self)

class Probe extends Node:
	var seen: Array = []
	var handled: Array = []
	func _input(e: InputEvent) -> void:
		seen.append(e)
		if e is InputEventKey and e.keycode == KEY_F9:
			get_viewport().set_input_as_handled()

class RootProbe extends Node:
	var unhandled: Array = []
	func _unhandled_input(e: InputEvent) -> void:
		unhandled.append(e)

func _init() -> void:
	call_deferred("_run")

func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)

func _run() -> void:
	SaveData.path = OS.get_cache_dir().path_join("rchd_game_view_test/savedata.rchd")   # never the player's save
	th.check_eq("the project starts in GameView", ProjectSettings.get_setting("application/run/main_scene"), "res://main/game_view.tscn")
	th.check_eq("lines: 1280 x 720, 900 x 900, 1920 x 1080, 2560 x 1440, 1920 x 1200", [Vector2i(1280, 720), Vector2i(900, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1920, 1200)].map(GameView.lines_for), [1080, 1080, 1080, 1440, 1080])
	SePlayer.enabled = false
	var rp := RootProbe.new()
	root.add_child(rp)
	var g: GameView = load("res://main/game_view.tscn").instantiate()
	root.add_child(g)
	await process_frame
	th.check("the flow runs inside", g.view.get_child(0) is SceneFlow)
	th.check_eq("drawn 1920 x 1080, laid out 1280 x 720", [g.view.size, g.view.get_visible_rect().size], [Vector2i(1920, 1080), Vector2(1280, 720)])
	th.check("shown with linear filtering over the whole window", g.shown.texture == g.view.get_texture() and g.shown.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR and g.shown.size == root.get_visible_rect().size, str(g.shown.size))
	var p := Probe.new()
	g.view.add_child(p)
	await process_frame
	_key(KEY_F9)
	await process_frame
	await process_frame
	th.check("a key arrives inside once", p.seen.filter(func(e): return e is InputEventKey and e.keycode == KEY_F9).size() == 1, str(p.seen.size()))
	th.check("handled inside = handled outside", rp.unhandled.is_empty(), str(rp.unhandled))
	var m := InputEventMouseButton.new()
	m.position = Vector2(root.size) * 0.5
	m.button_index = MOUSE_BUTTON_LEFT
	m.pressed = true
	Input.parse_input_event(m)
	await process_frame
	await process_frame
	var ms := p.seen.filter(func(e): return e is InputEventMouseButton)
	th.check("a click in the middle arrives at (640, 360)", ms.size() == 1 and ms[0].position.distance_to(Vector2(640, 360)) < 1.0, str(ms))
	SePlayer._get_host()
	await process_frame
	th.check("the sound host lives in the game's viewport", SePlayer._get_host() != null and SePlayer._get_host().get_viewport() == g.view)
	th.check("... which is a 2D listener", g.view.audio_listener_enable_2d)
	th.finish()
