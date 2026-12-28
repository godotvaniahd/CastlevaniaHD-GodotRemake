# Number picker popup of the exe (ctor 0x823de348, layout 0x823df648, input 0x823de668, A / B 0x823df810, draw 0x823de828; docs/menus/shared-widgets.md section 5, CONFIRMED).
# Used by the Shop Buy / Sell popup and the equipment Item tab count picker. Coordinates are the exe's 1080p values x 2/3; (x, y) = (1136, 432) top-left by default.
# Input (per press + repeat for up / down, fresh press for left / right): up = value + 1 (< max), down = value - 1 (> min), left = min, right = max; SE kind 2 on every
# change; A = result value, B = result 0 (cancel). The owning page plays its own SEs for the result. Markers: up while value < max, down while value > min.
class_name NumberPicker extends Control
signal finished(value: int)   # A: the value, B: 0
signal changed(value: int)
const S := 2.0 / 3.0
const SUB_CARD := "res://assets/ui/menu/sub_card.png"
const ERR_CARD := "res://assets/ui/menu/err_card0.png"
const ARRAB := "res://assets/ui/fonts/arrab.fnt"
const MLSCV := "res://assets/ui/fonts/mlscv.fnt"
const INK := Color(0, 0, 0)
const RED := Color(1, 0, 0)
const SE_CHANGE := 2          # SE kind 2 (SE_SYS_CURSOL)
const A_CELL := Rect2(0, 400, 48, 48)
const B_CELL := Rect2(48, 400, 48, 48)
const MARKER_UP := Vector2(1460, 572)
const MARKER_DOWN := Vector2(1460, 652)

var value := 1
var min_v := 1
var max_v := 9
var button_text := "OK"       # +0x18, default 0x10011f "OK"
var cancel_text := "Cancel"   # 0xc004d
var origin := Vector2(1136, 432)   # 1080p top-left (+0x38 / +0x3c)
var title := ""               # text-id line at +(80, 109), left
var literals: Array = []      # [{text, x, align}] lines at (+x, +109); align 0 left, 1 right
var open := false
var up_marker: MenuMarker
var down_marker: MenuMarker
var _card: Texture2D = null
var _err: Texture2D = null
var _arrab: Font = null
var _mlscv: Font = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

func _ready() -> void:
	_card = load(SUB_CARD) if ResourceLoader.exists(SUB_CARD) else null
	_err = load(ERR_CARD) if ResourceLoader.exists(ERR_CARD) else null
	_arrab = load(ARRAB) if ResourceLoader.exists(ARRAB) else null
	_mlscv = load(MLSCV) if ResourceLoader.exists(MLSCV) else null
	up_marker = MenuMarker.make(MenuMarker.UP, MARKER_UP * S, self)
	down_marker = MenuMarker.make(MenuMarker.DOWN, MARKER_DOWN * S, self)
	_sync()

# open with a range; start value 1 (the exe default) clamped into it
func open_picker(p_min: int, p_max: int, p_title := "", p_button := "OK", p_literals: Array = []) -> void:
	min_v = p_min
	max_v = maxi(p_max, p_min)
	value = clampi(1, min_v, max_v)
	title = p_title
	button_text = p_button
	literals = p_literals
	open = true
	visible = true
	_sync()

func close() -> void:
	open = false
	visible = false

func _sync() -> void:
	if up_marker != null:
		up_marker.enabled = open and value < max_v
		down_marker.enabled = open and value > min_v
	queue_redraw()

func _change(v: int, marker: MenuMarker = null) -> void:
	if v == value:
		return
	value = v
	if marker != null:
		marker.pulse()
	MenuList.sfx(SE_CHANGE)
	_sync()
	changed.emit(value)

# one menu action; `fresh` = a new press (left / right ignore repeats). Returns true when consumed.
func handle(action: String, fresh := true) -> bool:
	if not open:
		return false
	match action:
		"menu_up":
			if value < max_v:
				_change(value + 1, up_marker)
		"menu_down":
			if value > min_v:
				_change(value - 1, down_marker)
		"menu_left":
			if fresh:
				_change(min_v)
		"menu_right":
			if fresh:
				_change(max_v)
		"menu_ok":
			if fresh:
				_finish(value)
		"menu_cancel":
			if fresh:
				_finish(0)
		_:
			return false
	return true

func _finish(v: int) -> void:
	close()
	finished.emit(v)

func _unhandled_input(e: InputEvent) -> void:
	if not open:
		return
	var a := MenuInput.action_of(e)
	if a != "" and handle(a, not MenuInput.is_repeat(e)):
		get_viewport().set_input_as_handled()

func _text(f: Font, at: Vector2, txt: String, px: int, col: Color, centre := false) -> void:
	if f == null:
		f = ThemeDB.fallback_font
	MenuList.draw_mesh_text(self, f, at, txt, px, col, Vector2.ONE, centre)

func _draw() -> void:
	if not open or _card == null:
		return
	var o := origin * S
	var sz := _card.get_size() * S
	draw_texture_rect(_card, Rect2(o + Vector2(32, 64) * S, sz), false, Color(0, 0, 0, 0.5))
	draw_texture_rect(_card, Rect2(o, sz), false)
	if _err != null:
		draw_texture_rect_region(_err, Rect2(o + Vector2(128, 256) * S, Vector2(48, 48) * S), A_CELL)
		draw_texture_rect_region(_err, Rect2(o + Vector2(400, 256) * S, Vector2(48, 48) * S), B_CELL)
	var base := o.y + 109.0 * S
	if title != "":
		_text(_arrab, Vector2(o.x + 80.0 * S, base), title, 32, INK)
	for l in literals:
		var x := o.x + float(l.x) * S
		if int(l.get("align", 0)) == 1:
			x -= MenuList.mesh_width(_arrab if _arrab else ThemeDB.fallback_font, str(l.text), 32)
		_text(_arrab, Vector2(x, base), str(l.text), 32, INK)
	_text(_arrab, o + Vector2(140, 204) * S, "Qty.", 32, INK)
	_text(_mlscv, o + Vector2(340, 211.5) * S, "%d" % value, 38, RED if value >= max_v else INK, true)
	_text(_arrab, o + Vector2(184, 293) * S, button_text, 32, INK)
	_text(_arrab, o + Vector2(456, 293) * S, cancel_text, 32, INK)

# colour of the value text (red at max) for tests
func value_color() -> Color:
	return RED if value >= max_v else INK
