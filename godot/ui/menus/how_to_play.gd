# How to Play topic list (page 0x35, ctor 0x82423868; setup 0x82423ae0, layout 0x824240b8, input 0x82423c10, draw-prep 0x82423ef8, cursor
# 0x82424340, scroll 0x82424438; docs/menus/how-to-play.md, CONFIRMED unless tagged). Help & Options row 0.
#   - pictures play2_L0 / play2_R0; hint 16/190 "Select an item to see more info."
#   - title "How to Play" 16/434: mlscv scale 1.5, centred, tracking -100; table x 0 like the Help & Options title: x 816 = the left page
#     centre (MEASURED on menus_howtoplay_01.jpg), text bottom y 240
#   - 13 topic rows (table 0x821cc6f4): arrab scale 1.5, x 560, text bottoms 340 + 48 k, tracking -100 (-1 px at 1080p), black; one red (255, 0, 0)
#     copy on the cursor row at (-1, -1); pen at the row - (20, 14)
#   - right page: 16/169 (the game's goal, own line breaks), arrab scale 1.5 at x 1232, top-anchored (+0x7c 0) so its first line ends at
#     y 292; line pitch 48 (MEASURED, 1080p)
#   - legend A / B cells at (600, 948) / (840, 948), OK / Back scale 1.0 at (654, 985) / (894, 985)
# Input: up / down with repeat; past either end only on a fresh press (0x823dc3f8 / 0x82445228); SE kind 1 on a change. A: SE kind 4, page
# turn to the topic page 0x36, cursor kept in S+0xfca (reset to 0 unless coming back from 0x36). B: SE kind 0 + 6, back to Help & Options.
# 13 rows fit, so the scroll window (13 rows, top = cursor - 6 clamped) never moves with the shipped topic count.
class_name HowToPlay extends MenuFrame
signal closed
const K := 2.0 / 3.0
# [name 16/x, body 16/x, left picture] per topic (0x821cc6f4 list names; 0x821cc750 page name / body pairs; 0x821cc7b8 picture slots)
const TOPICS := [
	["The Grimoire", 0xab, "play3_L0"], ["Double Jump", 0x146, "play15_L0"], ["Treasure Chests", 0x141, "play13_L0"],
	["Skeleton Form", 0xbb, "play11_L0"], ["Reviving", 0xbd, "play12_L0"], ["Mastery", 0x143, "play14_L0"], ["Soul", 0xad, "play4_L0"],
	["Dark Magic", 0xaf, "play5_L0"], ["Martial Arts", 0xb1, "play6_L0"], ["Bound Spells", 0xb3, "play7_L0"], ["Glyph", 0xb5, "play8_L0"],
	["Magnes", 0xb7, "play9_L0"], ["Dual Crush", 0xb9, "play10_L0"],
]
const HINT := "Select an item to see more info."
const ARRAB := "res://assets/ui/fonts/arrab.fnt"
const ROW_X := 560.0 * K
const ROW_BOTTOM0 := 340.0 * K
const ROW_PITCH := 48.0 * K
const ROW_PX := 32                         # arrab native x scale 1.5 x 2/3
const TITLE_AT := Vector2(816.0, 240.0) * K
const TEXT_X := 1232.0 * K
const TEXT_FIRST_BOTTOM := 292.0 * K
const TEXT_PITCH := 48.0 * K
const INK := Color(0.1, 0.07, 0.05)
static var last_topic := 0                 # S+0xfca
var from_topic := false                    # opened back from page 0x36 (keeps last_topic)
var arrab: Font = null
var deco := Control.new()

static func create(p_from_topic := false) -> HowToPlay:
	var h := HowToPlay.new()
	h.from_topic = p_from_topic
	h.turn_back = p_from_topic
	return h

static func body_text(topic: int) -> String:
	return GameText.get_text(16, int(TOPICS[topic][1]), "")

func _ready() -> void:
	super()
	if ResourceLoader.exists(ARRAB):
		arrab = load(ARRAB)
	if not from_topic:
		last_topic = 0
	set_page_pictures("play2_L0", "play2_R0")
	set_buttons([["A", "OK", Vector2(654.0 * K - 24.0, 985.0 * K - 10.0)], ["B", "Back", Vector2(894.0 * K - 24.0, 985.0 * K - 10.0)]])
	legend_size = 25
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_deco)
	root.add_child(deco)
	if arrab != null:
		list.font = arrab
	list.font_size = ROW_PX
	list.row_h = ROW_PITCH
	list.visible_rows = TOPICS.size()
	list.position = Vector2(ROW_X - list.text_x, ROW_BOTTOM0 - 0.35 * ROW_PX - ROW_PITCH * 0.5)
	list.pen_x = (560.0 - 20.0) * K - list.position.x
	list.pen_dy = 0.35 * ROW_PX - 14.0 * K   # nib at the text bottom - 14 (1080p)
	list.tracking = MenuWidgetTable.track_px(-100, 24.0)
	list.red_offset = Vector2(-K, -K)
	list.wrap_fresh_only = true
	var rows: Array = []
	for t in TOPICS:
		rows.append({"text": t[0], "hint": HINT, "red": Color(1, 0, 0)})
	set_rows(rows)
	list.index = clampi(last_topic, 0, TOPICS.size() - 1)
	list._place_pen()
	_on_moved(list.index)
	list.confirmed.connect(func(i: int): last_topic = i)
	back.connect(func(): closed.emit())

func _draw_deco() -> void:
	if font != null:
		MenuList.draw_text(deco, font, TITLE_AT, "How to Play", 38, INK, Vector2.ONE, MenuWidgetTable.track_px(-100, 36.0), true)
	if arrab == null:
		return
	var lines := GameText.get_text(16, 0xa9, "").split("\n")
	for k in lines.size():
		MenuList.draw_text(deco, arrab, Vector2(TEXT_X, TEXT_FIRST_BOTTOM + TEXT_PITCH * k), lines[k], ROW_PX, INK)
