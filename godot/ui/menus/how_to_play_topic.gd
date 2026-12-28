# How to Play topic page (page 0x36, ctor 0x82422d00; layout 0x82423500, input 0x824230b0, draw-prep 0x82423370, arrows 0x82422ff0;
# docs/menus/how-to-play.md, CONFIRMED unless tagged). One page per topic (cursor S+0xfca = HowToPlay.last_topic).
#   - left picture per topic (0x821cc7b8: play3_L0, play15_L0, ...), right picture play3_R0
#   - topic name: mlscv scale 1.0 (720p), centred on x 816, top-anchored (+0x7c 0) at y 224 (1080p)
#   - body: arrab scale 1.0 (720p), left at x 1232, vertically centred (+0x7c 1) on y 592 = the right page's middle, tracking -1;
#     line pitch 48 (1080p) as the topic list's text (metric 38, gap -6 in every language but Japanese, x 1.5: 0x82423500)
#   - "Back" 11/5 (arrab) centred on y 976 at x 784, B cell (ranktex_0 (48, 32)-(96, 80)) at (736, 952)
#   - ui_guid00 frame 3 (LB) at (464, 144) while there is a previous topic, frame 4 (RB) at (1872, 144) while there is a next one
# Input (once the page has been open 0.15 s, 0x821c448c): LB = previous topic (backward turn), RB = next (forward turn), SE kind 6 only;
# B: SE kind 0 + 6, back to the topic list on this topic.
class_name HowToPlayTopic extends MenuFrame
signal closed            # B: back to the list
signal flip(to: int)     # LB / RB: show topic `to`
const K := 2.0 / 3.0
const ARRAB := "res://assets/ui/fonts/arrab.fnt"
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const MIN_OPEN := 0.15
const NAME_AT := Vector2(816.0, 224.0) * K
const BODY_X := 1232.0 * K
const BODY_MID := 592.0 * K
const PITCH := 48.0 * K
const PX := 32
const BODY_TRACK := -1.0   # +0x44 = -1 px at 1080p (0x82423500)
const BACK_AT := Vector2(784.0, 976.0) * K
const B_CELL := Rect2(Vector2(736.0, 952.0) * K, Vector2(32, 32))
const INK := Color(0.1, 0.07, 0.05)
var topic := 0
var age := 0.0
var arrab: Font = null
var deco := Control.new()
var lb: TextureRect = null
var rb: TextureRect = null

static func create(p_topic: int, backward := false) -> HowToPlayTopic:
	var t := HowToPlayTopic.new()
	t.topic = clampi(p_topic, 0, HowToPlay.TOPICS.size() - 1)
	t.turn_back = backward
	return t

func has_prev() -> bool:
	return topic > 0

func has_next() -> bool:
	return topic < HowToPlay.TOPICS.size() - 1

func _ready() -> void:
	super()
	if ResourceLoader.exists(ARRAB):
		arrab = load(ARRAB)
	set_page_pictures(str(HowToPlay.TOPICS[topic][2]), "play3_R0")
	set_buttons([])
	list.visible = false
	list.set_active(false)
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	deco.draw.connect(_draw_deco)
	ButtonPrompts.bind_redraw(deco)
	root.add_child(deco)
	lb = _guid_icon(3, Vector2(309.33, 96))   # (464, 144), OPD origin 0
	rb = _guid_icon(4, Vector2(1188.0, 96))   # (1872, 144), OPD origin -90
	PromptTab.on(lb, &"menu_lb")
	PromptTab.on(rb, &"menu_rb")
	lb.visible = has_prev()
	rb.visible = has_next()
	hint_label.text = ""
	_hint_seen = ""

func _guid_icon(frame: int, pos: Vector2) -> TextureRect:   # as grimoire.gd (indexed frame + palette material)
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.position = pos
	r.size = Vector2(64, 32)
	var p := GUID + "/frames/%03d.png" % frame
	if ResourceLoader.exists(p):
		r.texture = load(p)
	if ResourceLoader.exists(GUID + "/object.json"):
		r.material = OpdLoader.make_material(GUID)
	root.add_child(r)
	return r

func _process(dt: float) -> void:
	age += dt

func _unhandled_input(e: InputEvent) -> void:
	var a := MenuInput.action_of(e)
	if a == "" or MenuInput.is_repeat(e):
		return
	match a:
		"menu_cancel":
			get_viewport().set_input_as_handled()
			MenuList.sfx(MenuList.SE_CANCEL)
			MenuList.sfx(MenuList.SE_PAGE)
			closed.emit()
		"menu_lb", "menu_rb":
			get_viewport().set_input_as_handled()
			var to := topic + (1 if a == "menu_rb" else -1)
			if age < MIN_OPEN or to < 0 or to >= HowToPlay.TOPICS.size():
				return
			HowToPlay.last_topic = to
			MenuList.sfx(MenuList.SE_PAGE)
			flip.emit(to)

func _draw_deco() -> void:
	if font != null:
		MenuList.draw_text(deco, font, NAME_AT + Vector2(0, font.get_ascent(38)), str(HowToPlay.TOPICS[topic][0]), 38, INK, Vector2.ONE, 0.0, true)
	if arrab == null:
		return
	var lines := HowToPlay.body_text(topic).split("\n")
	var h := PITCH * lines.size()
	var first := BODY_MID - h * 0.5 + arrab.get_ascent(PX)
	for k in lines.size():
		MenuList.draw_text(deco, arrab, Vector2(BODY_X, first + PITCH * k), lines[k].strip_edges(false, true), PX, INK, Vector2.ONE, BODY_TRACK)
	MenuList.draw_text(deco, arrab, Vector2(BACK_AT.x, BACK_AT.y + arrab.get_ascent(PX) * 0.5), "Back", PX, INK)
	ButtonPrompts.draw_glyph(deco, &"menu_cancel", B_CELL)
