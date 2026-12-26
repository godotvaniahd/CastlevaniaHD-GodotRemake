# Screen Settings (page 0x39; ctor 0x82427bd8, input 0x82427ea0, draw 0x824284e0, widgets 0x82428850; docs/menus/screen-settings.md
# MN-screen-settings-1..4, CONFIRMED unless tagged). From the Settings list (page 0x38) and the Grimoire's settings row.
#   - pictures screen_L0 / screen_R0 at (464, 144) / (1168, 144) (book texture group 5)
#   - mlscv 1.2 widgets: title "Screen Settings" 16/437 centred at (784, 229); rows Member Windows 16/341 (528, 440), Defaults 12/17 (640, 638),
#     Done 12/19 (640, 734); value "On" 12/183 / "Off" 12/182 centred at (824, 522); no red copies
#   - arrows ui_obj00 frame 10 at (669, 490) / frame 12 at (947, 490), the pressed side animates for 0.15 s
#   - pen at the row anchor - (16, 16): (512, 424), (624, 622), (624, 718)
#   - legend OK 11/4 / Back 11/5 arrab 1.5 at (680, 948) / (936, 948)
# States (+0xac): 2 rows, 3 value (left / right flip; B keeps the value), 4 commit (B+0x25 written + save message only when changed), 6 leave.
# The HUD comrade markers read B+0x25 every update (Hud.markers_enabled).
class_name ScreenSettings extends MenuFrame
signal closed(changed: bool)
const K := 2.0 / 3.0
const SC := 1.2 * K
const PX := 38
const INK := Color(0.1, 0.07, 0.05)
const ROW_AT := [Vector2(528, 440), Vector2(640, 638), Vector2(640, 734)]
const ROW_TEXT := [[16, 341, "Member Windows"], [12, 17, "Defaults"], [12, 19, "Done"]]
const ROW_PEN := [Vector2(512, 424), Vector2(624, 622), Vector2(624, 718)]
const TITLE_AT := Vector2(784, 229)
const VALUE_AT := Vector2(824, 522)
const ARROW_L := Vector2(669, 490)
const ARROW_R := Vector2(947, 490)
const ARROW_TIME := 0.15
enum { ROWS = 2, VALUE = 3 }
var save: SaveData
var in_stage := false
var state := ROWS
var row := 0                                       # +0xbc
var value := 1                                     # +0xb8
var _copy := 1                                     # +0xb9
var arrow_t := [-1.0, -1.0]                        # +0xec / +0xf0
var deco := Control.new()
var pen: AnimatedSprite2D = null
var arrows: Array = []
var _leaving := false

static func create(p_save: SaveData, p_in_stage := false) -> ScreenSettings:
	var s := ScreenSettings.new()
	s.save = p_save
	s.in_stage = p_in_stage
	return s

func _ready() -> void:
	super()
	if save == null:
		save = SaveData.current()
	value = 1 if save.member_windows() else 0
	_copy = value
	list.visible = false
	list.set_active(false)
	set_page_pictures("screen_L0", "screen_R0")
	set_buttons([["A", GameText.get_text(11, 4, "OK"), Vector2(680.0 * K - 24.0, 948.0 * K - 10.0)], ["B", GameText.get_text(11, 5, "Back"), Vector2(936.0 * K - 24.0, 948.0 * K - 10.0)]])
	legend_size = 25
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(deco)
	deco.draw.connect(_draw_deco)
	arrows = [MenuMarker.make(MenuMarker.LEFT, ARROW_L * K, root, false), MenuMarker.make(MenuMarker.RIGHT, ARROW_R * K, root, false)]
	pen = MenuList.make_pen(root)
	_refresh()

static func value_text(v: int) -> String:   # 0x82428468
	return GameText.get_text(12, 183, "On") if v != 0 else GameText.get_text(12, 182, "Off")

static func hint_text(r: int) -> String:
	match r:
		1: return GameText.get_text(12, 181, "Restore the default settings.")
		2: return GameText.get_text(12, 180, "Accept these settings and exit.")
	return GameText.get_text(16, 358, "Choose whether to show or hide member windows while playing.")

# ---- input (MN-screen-settings-2)
func handle(a: String, _fresh := true) -> void:
	if _leaving:
		return
	match state:
		ROWS:
			match a:
				"menu_up", "menu_down":
					row = posmod(row + (-1 if a == "menu_up" else 1), 3)
					MenuList.pen_idle(pen)
					MenuList.sfx(MenuList.SE_MOVE)
				"menu_ok":
					match row:
						0:
							MenuList.pen_check(pen)
							MenuList.sfx(MenuList.SE_OK)
							state = VALUE
						1:
							value = 1
							MenuList.pen_check(pen, 2.0)
							MenuList.sfx(MenuList.SE_OK)
						2:
							MenuList.pen_check(pen)
							MenuList.sfx(MenuList.SE_OK)
							commit()
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)
					commit()
		VALUE:
			match a:
				"menu_left", "menu_right":
					value ^= 1
					arrow_t = [-1.0, -1.0]
					arrow_t[0 if a == "menu_left" else 1] = ARROW_TIME
					MenuList.sfx(2)
				"menu_ok":
					MenuList.sfx(MenuList.SE_OK)
					MenuList.pen_idle(pen)
					state = ROWS
				"menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)   # no undo: the value is committed on leaving
					MenuList.pen_idle(pen)
					state = ROWS
	_refresh()

func changed() -> bool:
	return value != _copy

# state 4: unchanged -> leave; else B+0x25 := value, the save message (never in a stage), then leave (state 6, SE kind 6)
func commit() -> void:
	if _leaving:
		return
	_leaving = true
	var c := changed()
	if c:
		save.set_member_windows(value != 0)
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
	for i in 2:
		if arrow_t[i] >= 0.0:
			arrow_t[i] -= dt
		_set_arrow(i, arrow_t[i] >= 0.0)

func _set_arrow(i: int, on: bool) -> void:
	if i >= arrows.size() or arrows[i].sprite.sprite_frames == null:
		return
	var anim := "a%03d" % MenuMarker.anim_id(arrows[i].kind, on)
	if arrows[i].sprite.animation != anim:
		arrows[i].sprite.play(anim)

func _refresh() -> void:
	hint_label.text = hint_text(row)   # state 3 keeps row 0's
	if pen != null:
		pen.position = ROW_PEN[row] * K
	deco.queue_redraw()

func _t(at: Vector2, txt: String, centre := false) -> void:
	if font != null:
		MenuList.draw_text(deco, font, at * K, txt, PX, INK, Vector2.ONE * SC, 0.0, centre)

func _draw_deco() -> void:
	_t(TITLE_AT, GameText.get_text(16, 437, "Screen Settings"), true)
	for i in 3:
		_t(ROW_AT[i], GameText.get_text(ROW_TEXT[i][0], ROW_TEXT[i][1], ROW_TEXT[i][2]))
	_t(VALUE_AT, value_text(value), true)
