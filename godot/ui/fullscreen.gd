# Full screen (ours, no original equivalent; DECISIONS.md "Full screen", roadmap M6/01). F11 or Alt + Enter anywhere (SceneFlow owns the node), on the web also the
# "Full Screen" row of Help & Options > Settings. On the web the engine calls the browser's Fullscreen API on the canvas; the canvas follows the window size
# (canvas_resize_policy 2), so the picture keeps its aspect. A browser only allows it right after a click or a key (a pad button does not count): a refused
# request waits for the next one (`armed`).
class_name Fullscreen extends Node

const CHECK_T := 0.6   # s until a request counts as refused
static var current: Fullscreen = null
var web := OS.has_feature("web")
var get_mode: Callable = _mode        # test hooks
var set_mode: Callable = func(m: int) -> void: DisplayServer.window_set_mode(m)
var armed := false     # a refused request: the next click or key repeats it
var _wait := -1.0
var _before := DisplayServer.WINDOW_MODE_WINDOWED

# The engine's own mode says full screen as soon as it has asked the browser, also when the browser then refuses: on the web the page is asked instead.
func _mode() -> int:
	if web:
		return DisplayServer.WINDOW_MODE_FULLSCREEN if JavaScriptBridge.eval("!!document.fullscreenElement", true) else DisplayServer.WINDOW_MODE_WINDOWED
	return DisplayServer.window_get_mode()

func _init() -> void:
	name = "Fullscreen"
	process_mode = Node.PROCESS_MODE_ALWAYS
	current = self

func _exit_tree() -> void:
	if current == self:
		current = null

func is_on() -> bool:
	var m: int = get_mode.call()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func toggle() -> void:
	armed = false
	_wait = -1.0
	if is_on():
		set_mode.call(_before)
		return
	_before = get_mode.call()
	_request()

func _request() -> void:
	if web:
		set_mode.call(DisplayServer.WINDOW_MODE_WINDOWED)   # else the engine takes a repeated request for done
	set_mode.call(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if web:
		_wait = CHECK_T

func _process(dt: float) -> void:
	if _wait < 0.0:
		return
	_wait -= dt
	if is_on():
		_wait = -1.0
	elif _wait < 0.0:
		armed = true

static func is_key(e: InputEvent) -> bool:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	return k.keycode == KEY_F11 or (k.alt_pressed and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER))

func _input(e: InputEvent) -> void:   # before every menu, so Alt + Enter does not confirm a row as well
	if is_key(e):
		toggle()
		if is_inside_tree():
			get_viewport().set_input_as_handled()
	elif armed and (e is InputEventMouseButton or e is InputEventKey) and e.is_pressed():
		armed = false
		_request()
