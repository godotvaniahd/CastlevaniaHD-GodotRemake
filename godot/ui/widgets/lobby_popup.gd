# Lobby popup (exe 0x823ddba0 -> object 0x823dcc50, draw 0x823dcd28, result 0x823ddc70; docs/menus/save-popups-notices.md, CONFIRMED unless tagged).
# A parchment card (err_card0 (0, 0)-(1088, 352)) at (640, 392) 1080p with a black alpha-128 shadow at (+32, +64), one ui_guid00 bat (anim 0)
# 32 px inside each corner, the message (scale 1.5, centred in the box (688, 424) 992 x 224, scale 1.0 when it does not fit) and per type:
#   1: A + "OK" (16/287)   2: A + "Yes" (16/291) | B + "No" (16/286)   3: B + "Back" (16/294)   4: no button; a gauge: track = ui_guid00
#   frame 8 rotated -90 deg x 1.2143 at (776, 648), orange (255, 105, 0) bar x 2..value x 8.16, y -10..-1 from there, head = frame 12 at (776 + w, 640).
# Button texts are centred in a box at y 648, 48 high (types 1 / 3: x 640, 1088 wide; type 2: Yes x 640, No x 1002.67, 725.33 wide each); the
# glyph cell (48 px) sits 56 px left of the text. Input (result): nothing before the popup is 0.3 s old; type 1: A -> 1; type 2: A -> 1, B -> 2;
# type 3: B -> 1; type 4: none. Ours: drawn at 720p (x 2/3); text colour INK (black, CONFIRMED); the message box flag of
# 0x823dd720 (box from the caller vs the 992 x 224 default) is INFERRED = default.
class_name LobbyPopup extends CanvasLayer
signal answered(result: int)
const TYPE_A := 1
const TYPE_YES_NO := 2
const TYPE_BACK := 3
const TYPE_GAUGE := 4
const INPUT_DELAY := 0.3                     # 0x821c1240
const CARD := "res://assets/ui/menu/err_card0.png"
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const S := 2.0 / 3.0                         # 1080p -> 720p
const PANEL := Vector2(640, 392)
const PANEL_SIZE := Vector2(1088, 352)
const SHADOW := Vector2(32, 64)
const CORNERS := [Vector2(672, 424), Vector2(1696, 424), Vector2(672, 712), Vector2(1696, 712)]   # table 0x821d45b0 + panel
const MSG_BOX := Rect2(688, 424, 992, 224)
const MSG_SCALE := 1.5
const BTN_Y := 648.0
const BTN_H := 48.0
const GLYPH_GAP := 56.0
const GAUGE_AT := Vector2(776, 648)          # 0x821f9b00
const GAUGE_PER := 8.16                      # 0x821e02f4: px per value point (100 -> 816 = 672 x 1.2143)
const GAUGE_SCALE := 1.2142857               # 0x821e02fc
const BAR_COLOR := Color8(255, 105, 0)       # bytes ff 69 00 ff (RGBA)
const BASE_PX := 38                          # glyph cell of 03mlscv.kbf (+0x0f), px at scale 1.0, 1080p
const LINE_PX := 43.0                        # its line metric (+0x0c)
const INK := Color(0, 0, 0)                  # glyph vertex colour 0x000000ff (0x823dd720)
var type := TYPE_A
var text_id := 0                             # category << 16 | index
var message := ""                            # used when text_id is 0
var value := 0.0                             # type 4: 0..100
var age := 0.0
var shown := true
var font: Font = null
var canvas := Control.new()                  # card, shadow, buttons, bar
var gauge_layer := Control.new()             # gauge track + head (indexed ui_guid00, palette material)
var msg_layer := Control.new()               # the message (depth above the gauge)
var bat_layer := Control.new()               # corner bats (drawn last)
var _bat_t := 0.0
var _guid: Dictionary = {}

func _init() -> void:
	layer = 31
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	var pal: Material = null
	if ResourceLoader.exists(GUID + "/object.json") or FileAccess.file_exists(GUID + "/object.json"):
		var f := FileAccess.open(GUID + "/object.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_guid = d
				pal = OpdLoader.make_material(GUID)
	for pair in [[canvas, _draw_popup, null], [gauge_layer, _draw_gauge, pal], [msg_layer, _draw_msg, null], [bat_layer, _draw_bats, pal]]:
		var c: Control = pair[0]
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if pair[2] == null else CanvasItem.TEXTURE_FILTER_NEAREST   # indexed frames: a filtered read mixes palette indices
		c.material = pair[2]
		c.draw.connect(pair[1])
		add_child(c)
	if ResourceLoader.exists("res://assets/ui/fonts/mlscv.fnt"):
		font = load("res://assets/ui/fonts/mlscv.fnt")

## Shows a new text / type; the age (input delay) starts again (+0x1c is reset by the caller's re-show in the exe: a new popup per question).
func show_popup(p_type: int, p_text_id: int, p_message := "") -> void:
	type = p_type
	text_id = p_text_id
	message = p_message
	shown = true
	age = 0.0
	value = 0.0
	_redraw()

func _redraw() -> void:
	for c in [canvas, gauge_layer, msg_layer, bat_layer]:
		c.queue_redraw()

func hide_popup() -> void:
	shown = false
	_redraw()

## 0x823ddc70: 0 = no answer yet
func result_of(action: String) -> int:
	if not shown or age < INPUT_DELAY:
		return 0
	match type:
		TYPE_A:
			return 1 if action == "menu_ok" else 0
		TYPE_YES_NO:
			return 1 if action == "menu_ok" else (2 if action == "menu_cancel" else 0)
		TYPE_BACK:
			return 1 if action == "menu_cancel" else 0
	return 0

func _process(dt: float) -> void:
	age += dt   # 0x823ddc08
	_bat_t += dt
	_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if not shown:
		return
	var a := MenuInput.action_of(e)
	if a == "" :
		return
	get_viewport().set_input_as_handled()   # the popup owns the input while shown
	if MenuInput.is_repeat(e):
		return
	var r := result_of(a)
	if r != 0:
		answered.emit(r)

func text() -> String:
	if text_id != 0:
		return GameText.get_text(text_id >> 16, text_id & 0xffff, message)
	return message

# ---- draw (720p)
var _tex := {}   # textures held here: one loaded inside a draw call and dropped is freed before the frame renders (drawn blank / white)
func _cached(p: String) -> Texture2D:
	if not _tex.has(p):
		_tex[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex[p]

func _frame_tex(i: int) -> Texture2D:
	return _cached(GUID + "/frames/%03d.png" % i)

func _frame_off(i: int) -> Vector2:
	var fr: Array = _guid.get("frames", [])
	if i < fr.size():
		return Vector2(float(fr[i].get("ox", 0)), float(fr[i].get("oy", 0)))
	return Vector2.ZERO

func _guid_frame(c: CanvasItem, i: int, at: Vector2, rot := 0.0, sc := 1.0) -> void:   # at = 1080p origin
	var tx := _frame_tex(i)
	if tx == null:
		return
	c.draw_set_transform(at * S, rot, Vector2.ONE * sc * S)
	c.draw_texture(tx, _frame_off(i))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

var _target: CanvasItem = null
# text centred in a 1080p box at text scale `sc` on _target; returns the drawn width (1080p)
func _boxed(t: String, box: Rect2, sc: float, wrap := false) -> float:
	if font == null:
		return 0.0
	var l := layout(t, box, sc, wrap)
	var k_: float = l.k
	var wmax := 0.0
	for line: String in l.lines:
		wmax = maxf(wmax, MenuList.mesh_width(font, line, BASE_PX, k_))
	var x := box.position.x * S + (box.size.x * S - wmax) * 0.5   # one mesh: the block is centred, its lines start at the left (0x823dd720, capture menus_multi_01)
	for k in l.lines.size():
		MenuList.draw_mesh_text(_target, font, Vector2(x, l.top + l.pitch * k + font.get_ascent(BASE_PX) * k_), l.lines[k], BASE_PX, INK, Vector2(k_, k_))
	return wmax / S

## The message box: 992 x 224, 272 high for a text-only popup (type 0) (1080p).
func msg_box() -> Rect2:
	var box := MSG_BOX
	if type == 0:
		box.size.y += BTN_H
	return box

## Lines, line pitch, top and glyph scale k (720p, of the 38 px cell) of a text in a 1080p box; only the message wraps (0x823dd720); too tall at 1.5 -> again at 1.0.
func layout(t: String, box: Rect2, sc: float, wrap: bool, retry := false) -> Dictionary:
	var k := sc * S
	var lines := _wrap(t, k, box.size.x * S) if wrap else PackedStringArray(t.split("\n"))
	var pitch := (LINE_PX if retry else LINE_PX - 2.0) * k   # pass 1 passes a line adjustment of -2 to 0x82370bf0, the retry 0
	var h := pitch * lines.size()
	if h > box.size.y * S and wrap and not retry:   # the retry is never retried
		return layout(t, box, 1.0, true, true)
	return {"sc": sc, "k": k, "lines": lines, "pitch": pitch, "top": box.position.y * S + (box.size.y * S - h) * 0.5, "h": h}

# a line wider than the box breaks at spaces (our own texts carry no line breaks; the exe's 16/xxx texts do) INFERRED
func _wrap(t: String, k: float, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for line in t.split("\n"):
		var cur := ""
		for word in line.split(" "):
			var nxt: String = word if cur == "" else cur + " " + word
			if cur != "" and MenuList.mesh_width(font, nxt, BASE_PX, k) > w:
				out.append(cur)
				cur = word
			else:
				cur = nxt
		out.append(cur)
	return out

func _button(label_id: int, action: StringName, box: Rect2) -> void:
	_target = canvas
	var w := _boxed(GameText.get_text(label_id >> 16, label_id & 0xffff, ""), box, 1.0)
	var gx := box.position.x + (box.size.x - w) * 0.5 - GLYPH_GAP
	ButtonPrompts.draw_glyph(canvas, action, Rect2(Vector2(gx, box.position.y) * S, Vector2(48, 48) * S))

func _draw_popup() -> void:
	if not shown:
		return
	var card := _cached(CARD)
	var src := Rect2(Vector2.ZERO, PANEL_SIZE)
	if card != null:
		canvas.draw_texture_rect_region(card, Rect2((PANEL + SHADOW) * S, PANEL_SIZE * S), src, Color(0, 0, 0, 128.0 / 255.0))
		canvas.draw_texture_rect_region(card, Rect2(PANEL * S, PANEL_SIZE * S), src)
	else:
		canvas.draw_rect(Rect2(PANEL * S, PANEL_SIZE * S), Color(0.86, 0.78, 0.60))
	match type:
		TYPE_A:
			_button(0x10011f, &"menu_ok", Rect2(640, BTN_Y, 1088, BTN_H))
		TYPE_YES_NO:
			_button(0x100123, &"menu_ok", Rect2(640, BTN_Y, 725.3333, BTN_H))
			_button(0x10011e, &"menu_cancel", Rect2(1002.6667, BTN_Y, 725.3333, BTN_H))
		TYPE_BACK:
			_button(0x100126, &"menu_cancel", Rect2(640, BTN_Y, 1088, BTN_H))
		TYPE_GAUGE:
			if value > 0.0:
				canvas.draw_rect(Rect2((GAUGE_AT + Vector2(2, -10)) * S, Vector2(value * GAUGE_PER - 2.0, 9.0) * S), BAR_COLOR)

func _draw_gauge() -> void:
	if not shown or type != TYPE_GAUGE:
		return
	_guid_frame(gauge_layer, 8, GAUGE_AT, -PI * 0.5, GAUGE_SCALE)
	_guid_frame(gauge_layer, 12, Vector2(GAUGE_AT.x + value * GAUGE_PER, 640))

func _draw_msg() -> void:
	if not shown:
		return
	_target = msg_layer
	_boxed(text(), msg_box(), MSG_SCALE, true)

func _draw_bats() -> void:
	if not shown:
		return
	var steps: Array = []
	var anims: Array = _guid.get("anims", [])
	if anims.size() > 0:
		steps = anims[0].get("steps", [])
	if steps.size() > 0:
		var total := 0.0
		for s in steps:
			total += float(s.dur)
		var tick := fmod(_bat_t * 60.0, total)
		var fi: int = int(steps[0].frame)
		for s in steps:
			if tick < float(s.dur):
				fi = int(s.frame)
				break
			tick -= float(s.dur)
		for c in CORNERS:
			_guid_frame(bat_layer, fi, c)
