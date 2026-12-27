# Camera Settings (page 0x3a; ctor 0x824244f0, input 0x82424a08 read from the listing, layout 0x82425d90, draw 0x824257a0;
# docs/menus/camera-settings.md, CONFIRMED unless tagged). From the Settings list (page 0x38) row "Camera Settings" and the Grimoire's settings row.
#   - pictures camera_L0 / camera_R0 at (464, 144) / (1168, 144) (book texture group 4, table 0x821d04f4: L0 then R0 = +0x294 / +0x298)
#   - left page: title "Camera Settings" 16/332 centred at (784, 232); rows Transition Time 16/334 (528, 315), Customize Zoom 16/343 (528, 488),
#     Defaults 12/17 (640, 856), Done 12/19 (640, 952); slot labels "1." .. "4." at (624, 552 + 64 k) ("1." grey 64), values at (676, ..):
#     slot 0 "Full Screen" 16/345 grey (fixed), slots 1..3 by value (0 Actual Size 16/347, 1 2x 15/3, 2 3x 15/4, -1 (Off) 16/348), red copy at
#     - (1, 1) on the cursor slot in state 3; all mlscv 1.2 (0.8 in the exe's 720p widget space)
#   - right page: "Zoom Level" 16/344 at (1376, 424); choices Actual Size / 2x / 3x / (Off) at (1376, 507 + 64 k), red copy in state 5
#   - transition bar (the Sound Settings bar class): x 647, y 376.5, length 368, orange, fill = (transition - 1) / 9; arrows ui_obj00 left at (617, 361),
#     right at (1020, 361). Available directions bob while editing and a step highlights that side for 0.15 s.
#   - pens: rows (512, 299 / 472), (624, 840 / 936); slots (600, 600 / 664 / 728) in states 3 / 5; zoom (1376, 491 + 64 k) in state 5
#   - legend OK 11/4 / Back 11/5 at (1344, 952) / (1632, 952); A / B cells at label - (48, 40)
# States (+0xac): 2 rows, 3 slot list, 4 transition, 5 zoom list, 6 commit, 8 leave. Values commit on leaving: B+0x21..0x23 slots, B+0x24 transition
# (only when changed; the save message runs then, never in a stage), and the stage camera reads them (PlayerCamera.load_save).
class_name CameraSettings extends MenuFrame
signal closed(changed: bool)
const K := 2.0 / 3.0
const LEGEND_STYLE: int = 1
const LEGEND_LABELS: Array[Vector2] = [Vector2(1344, 952) * K, Vector2(1632, 952) * K]
const SC := 1.2 * K                              # mlscv 1.2 (1080p) = 0.8 widget scale
const PX := 38
const INK := Color(0.1, 0.07, 0.05)
const RED := Color8(255, 0, 0)
const GREY := Color8(64, 64, 64)
const ROW_AT := [Vector2(528, 315), Vector2(528, 488), Vector2(640, 856), Vector2(640, 952)]
const ROW_TEXT := [[16, 334, "Transition Time"], [16, 343, "Customize Zoom"], [12, 17, "Defaults"], [12, 19, "Done"]]
const ROW_PEN := [Vector2(512, 299), Vector2(512, 472), Vector2(624, 840), Vector2(624, 936)]
const TITLE_AT := Vector2(784, 232)
const SLOT_LABEL_X := 624.0
const SLOT_VALUE_X := 676.0
const SLOT_Y := [552.0, 616.0, 680.0, 744.0]
const SLOT_PEN := [Vector2(600, 600), Vector2(600, 664), Vector2(600, 728)]
const ZOOM_TITLE_AT := Vector2(1376, 424)
const ZOOM_X := 1376.0
const ZOOM_Y := [507.0, 571.0, 635.0, 699.0]
const ZOOM_PEN := [Vector2(1376, 491), Vector2(1376, 555), Vector2(1376, 619), Vector2(1376, 683)]
const ZOOM_VALUES := [0, 1, 2, -1]                 # 0x821cc544: Actual Size, 2x, 3x, (Off)
const BAR_AT := Vector2(647.0, 376.5)
const BAR_LEN := 368.0
const BAR_COLOR := Color8(255, 105, 0)
const ARROW_L := Vector2(617, 361)
const ARROW_R := Vector2(1020, 361)
const ARROW_TIME := 0.15
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const DEFAULT_SLOTS := [0, 2, -1]                  # Defaults: Actual Size, 3x, Off
const DEFAULT_TRANS := 2                           # page value 2 = saved 3 = 0.3 s
enum { ROWS = 2, SLOTS = 3, TRANSITION = 4, ZOOM = 5 }
var save: SaveData
var in_stage := false
var state := ROWS
var row := 0                                       # +0xb0
var slot_cur := 0                                  # +0xb4 (kept between visits)
var zoom_cur := 0                                  # +0xb8 (kept between visits)
var trans := DEFAULT_TRANS                         # +0x134 page value 0..9
var vals: Array = [0, 2, -1]                       # +0x138..+0x140 slots 1..3
var _copy_vals: Array = []
var _copy_trans := 0
var hint_id := 0                                   # +0x130
var arrow_t := [-1.0, -1.0]
var deco := Control.new()
var gauges := Control.new()
var row_pen: AnimatedSprite2D = null
var slot_pen: AnimatedSprite2D = null
var zoom_pen: AnimatedSprite2D = null
var arrows: Array = []                             # [left, right] MenuMarker
var _gtex := {}
var _leaving := false

static func create(p_save: SaveData, p_in_stage := false) -> CameraSettings:
	var c := CameraSettings.new()
	c.save = p_save
	c.in_stage = p_in_stage
	return c

func _ready() -> void:
	super()
	if save == null:
		save = SaveData.current()
	for i in 3:
		vals[i] = save.camera_slot(i + 1)
	trans = clampi(save.camera_transition() - 1, 0, 9)
	_copy_vals = vals.duplicate()
	_copy_trans = trans
	list.visible = false
	list.set_active(false)
	set_page_pictures("camera_L0", "camera_R0")
	set_buttons([["A", GameText.get_text(11, 4, "OK")], ["B", GameText.get_text(11, 5, "Back")]])
	legend_size = MenuWidgetTable.NATIVE_PX[LEGEND_STYLE]
	for c in [deco, gauges]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(c)
	deco.draw.connect(_draw_deco)
	gauges.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if FileAccess.file_exists(GUID + "/object.json"):
		gauges.material = OpdLoader.make_material(GUID)
	gauges.draw.connect(_draw_gauges)
	arrows = MenuMarker.pair(ARROW_L * K, ARROW_R * K, root, true)
	for marker: MenuMarker in arrows:
		marker.set_process(false)  # This page owns the steady highlight instead of the usual pulse.
	row_pen = MenuList.make_pen(root)
	slot_pen = MenuList.make_pen(root)
	zoom_pen = MenuList.make_pen(root)
	_refresh()

# ---- text of a slot / zoom value
static func value_text(v: int) -> String:
	match v:
		0: return GameText.get_text(16, 347, "Actual Size")
		1: return GameText.get_text(15, 3, "2x")
		2: return GameText.get_text(15, 4, "3x")
	return GameText.get_text(16, 348, "(Off)")

static func hint_text(id: int) -> String:   # 0x82424a08 tail (+0x130 -> 0x823dc740)
	match id:
		0: return GameText.get_text(16, 335, "Set the amount of time it takes to switch cameras.")
		1: return GameText.get_text(16, 336, "Set the type and order of camera switching.")
		2: return GameText.get_text(12, 181, "Restore the default settings.")
		3: return GameText.get_text(12, 180, "Accept these settings and exit.")
		4: return GameText.get_text(16, 352, "Display the game at native resolution.")
		5: return GameText.get_text(15, 5, "Display the game at 2 times native resolution.")
		6: return GameText.get_text(15, 6, "Display the game at 3 times native resolution.")
	return GameText.get_text(16, 353, "Choose this if not registering a camera.")

func _hint_for_state() -> int:
	match state:
		ROWS: return row
		SLOTS: return 1
		ZOOM: return 4 + zoom_cur
	return 0   # state 4 keeps hint 0

# ---- input (MN-camera-settings-2)
func handle(a: String, fresh := true) -> void:
	if _leaving:
		return
	match state:
		ROWS:
			match a:
				"menu_up", "menu_down":
					row = posmod(row + (-1 if a == "menu_up" else 1), 4)
					MenuList.pen_idle(row_pen)
					MenuList.sfx(MenuList.SE_MOVE)
				"menu_ok":
					match row:
						0, 1:
							MenuList.sfx(MenuList.SE_OK)
							MenuList.pen_check(row_pen)
							state = TRANSITION if row == 0 else SLOTS
						2:
							defaults()
							MenuList.sfx(MenuList.SE_OK)
						3:
							MenuList.sfx(MenuList.SE_OK)
							MenuList.pen_check(row_pen)
							commit()
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)
					commit()
		SLOTS:
			match a:
				"menu_up", "menu_down":
					slot_cur = posmod(slot_cur + (-1 if a == "menu_up" else 1), 3)
					MenuList.sfx(MenuList.SE_MOVE)
				"menu_ok":
					MenuList.sfx(MenuList.SE_OK)
					MenuList.pen_check(slot_pen)
					state = ZOOM
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)
					MenuList.pen_idle(row_pen)
					state = ROWS
		TRANSITION:
			match a:
				"menu_left", "menu_right":
					var d := -1 if a == "menu_left" else 1
					if (d < 0 and trans > 0) or (d > 0 and trans < 9):
						trans += d
						arrow_t = [-1.0, -1.0]
						arrow_t[0 if d < 0 else 1] = ARROW_TIME
						MenuList.sfx(2)
				"menu_ok":
					MenuList.sfx(MenuList.SE_OK)
					MenuList.pen_idle(row_pen)
					state = ROWS
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)   # no undo: the value already changed
					MenuList.pen_idle(row_pen)
					state = ROWS
		ZOOM:
			match a:
				"menu_up", "menu_down":
					zoom_cur = posmod(zoom_cur + (-1 if a == "menu_up" else 1), 4)
					MenuList.sfx(MenuList.SE_MOVE)
				"menu_ok":
					apply_zoom(slot_cur, ZOOM_VALUES[zoom_cur])
					MenuList.sfx(MenuList.SE_OK)
					MenuList.pen_idle(slot_pen)
					state = SLOTS
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)
					MenuList.pen_idle(slot_pen)
					state = SLOTS
	_refresh()

# 0x82425650: the zoom levels in slots 1..3 are unique; another slot holding the chosen value (not Off) becomes Off
func apply_zoom(slot: int, v: int) -> void:
	if v != -1:
		for i in 3:
			if i != slot and vals[i] == v:
				vals[i] = -1
	vals[slot] = v

func defaults() -> void:   # row 2: slots {Actual Size, 3x, Off}, transition 0.3 s; stays in state 2
	vals = DEFAULT_SLOTS.duplicate()
	trans = DEFAULT_TRANS
	_refresh()

func changed() -> bool:
	return vals != _copy_vals or trans != _copy_trans

# state 6: unchanged -> leave; else write B+0x21..0x23 (outside -1..3 -> -1) and B+0x24 (1..10), the save message, then leave (state 8, SE kind 6)
func commit() -> void:
	if _leaving:
		return
	_leaving = true
	var c := changed()
	if c:
		for i in 3:
			var v: int = vals[i]
			save.set_camera_slot(i + 1, v if v >= -1 and v <= 3 else -1)
		if trans + 1 >= 1 and trans + 1 <= 10:
			save.set_camera_transition(trans + 1)
		PlayerCamera.load_save(save)   # the next R3 switch uses it (the exe camera reads the options block at each switch)
		if not in_stage:
			await SaveMessage.save(self)
	MenuList.sfx(MenuList.SE_PAGE)
	closed.emit(c)
	queue_free()

func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	var a := MenuInput.action_of(e)
	if a in ["menu_up", "menu_down", "menu_left", "menu_right", "menu_ok", "menu_cancel"]:
		get_viewport().set_input_as_handled()
		handle(a, not MenuInput.is_repeat(e))

func _process(dt: float) -> void:
	for i: int in arrows.size():
		if arrow_t[i] >= 0.0:
			arrow_t[i] -= dt
		_set_arrow(i)

## Freeze unavailable directions in place. A recent step can still highlight a frozen arrow.
func _set_arrow(i: int) -> void:
	var marker: MenuMarker = arrows[i]
	var can_step: bool = trans > 0 if i == 0 else trans < 9
	marker.sprite.speed_scale = 1.0 if state == TRANSITION and can_step else 0.0
	marker.row = 2 if arrow_t[i] >= 0.0 else 0
	if marker.sprite.material is ShaderMaterial:
		(marker.sprite.material as ShaderMaterial).set_shader_parameter("palette_offset", marker.row)

func _refresh() -> void:
	for i: int in arrows.size():
		_set_arrow(i)
	var h := _hint_for_state()
	if h != hint_id or hint_label.text == "":
		hint_id = h
	hint_label.text = hint_text(hint_id)
	if row_pen != null:
		row_pen.position = ROW_PEN[row] * K
	if slot_pen != null:
		slot_pen.visible = state == SLOTS or state == ZOOM
		slot_pen.position = SLOT_PEN[slot_cur] * K
	if zoom_pen != null:
		zoom_pen.visible = state == ZOOM
		zoom_pen.position = ZOOM_PEN[zoom_cur] * K
	deco.queue_redraw()
	gauges.queue_redraw()

func _cached(p: String) -> Texture2D:
	if not _gtex.has(p):
		_gtex[p] = load(p) if ResourceLoader.exists(p) else null
	return _gtex[p]

func _t(at: Vector2, txt: String, col: Color, centre := false) -> void:
	if font != null:
		MenuList.draw_text(deco, font, at * K, txt, PX, col, Vector2.ONE * SC, 0.0, centre)

## Camera prompts sit one cell left and 40 source pixels above each text anchor.
static func legend_cell(i: int) -> Rect2:
	return Rect2(LEGEND_LABELS[i] - Vector2(48, 40) * K, Vector2(48, 48) * K)

## Keep the frame's prompt redraw binding while using the camera page's native arrab labels.
func _draw_buttons() -> void:
	var label_font: Font = MenuWidgetTable.font_of(LEGEND_STYLE)
	for i: int in legend.size():
		if legend_glyphs:
			ButtonPrompts.draw_glyph(buttons, ButtonPrompts.MENU_ACTION[legend[i][0]], legend_cell(i))
		MenuList.draw_text(buttons, label_font, LEGEND_LABELS[i], legend[i][1], legend_size, Color.BLACK)

func _draw_deco() -> void:
	_t(TITLE_AT, GameText.get_text(16, 332, "Camera Settings"), INK, true)
	for i in 4:
		_t(ROW_AT[i], GameText.get_text(ROW_TEXT[i][0], ROW_TEXT[i][1], ROW_TEXT[i][2]), INK)
	for k in 4:
		_t(Vector2(SLOT_LABEL_X, SLOT_Y[k]), "%d." % (k + 1), GREY if k == 0 else INK)
	_t(Vector2(SLOT_VALUE_X, SLOT_Y[0]), GameText.get_text(16, 345, "Full Screen"), GREY)
	for i in 3:
		var at := Vector2(SLOT_VALUE_X, SLOT_Y[i + 1])
		_t(at, value_text(vals[i]), INK)
		if state == SLOTS and i == slot_cur:
			_t(at - Vector2.ONE, value_text(vals[i]), RED)
	_t(ZOOM_TITLE_AT, GameText.get_text(16, 344, "Zoom Level"), INK)
	for k in 4:
		var at := Vector2(ZOOM_X, ZOOM_Y[k])
		_t(at, value_text(ZOOM_VALUES[k]), INK)
		if state == ZOOM and k == zoom_cur:
			_t(at - Vector2.ONE, value_text(ZOOM_VALUES[k]), RED)
	GuidFrame.BookGauge.draw_fill(deco, BAR_AT, BAR_LEN, trans / 9.0, BAR_COLOR)

func _draw_gauges() -> void:
	var track := _cached(GUID + "/frames/008.png")
	var head := _cached(GUID + "/frames/012.png")
	GuidFrame.BookGauge.draw_art(gauges, BAR_AT, BAR_LEN, trans / 9.0, track, head)
