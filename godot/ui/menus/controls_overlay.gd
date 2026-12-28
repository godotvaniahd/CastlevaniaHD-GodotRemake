# Controls (Help & Options row 1): the exe's overlay object 0x825a8570 (vt 0x821f4414; init 0x825a8738, update 0x825a8938, draw 0x825a9348;
# docs/menus/controls.md, CONFIRMED unless tagged). Not a book page: drawn over the open book, the frame hint stays.
#   - picture data/menu/controller00 (976 x 656, the parchment panel with the pad and its leader lines baked in) centred at (1180, 610),
#     scale 1.5 (1080p) = top-left (448, 118); here (298.67, 78.67) at its own size
#   - 15 labels (font style 1 = arrab, scale 1.5; the title 2.25) at picture pixel (x, y) x 1.5 + (448, 118); text bottom at y; alignment
#     0 left, 1 centred, 2 right. The labels at the 9 remappable buttons show the action the save map gives that button (0x825a9260), so
#     a remap in Controller Settings moves the texts, not the lines.
#   - the Xbox B prompt uses the bottom sixth of err_card0, including the space above the glyph
#   - states (+0x1c): 0 load, 1 alpha += 1328.125 / s to 255 (0.19 s), 2 wait for B (the page sets +0x28c, no sound), 3 alpha back to 0, 4 gone
class_name ControlsOverlay extends CanvasLayer
signal closed
const K := 2.0 / 3.0
const PIC := "res://assets/ui/menu/controller00.png"
const CARD := "res://assets/ui/menu/err_card0.png"
const PIC_AT := Vector2(448, 118) * K
const FADE_RATE := 1328.125 / 255.0          # 0x821039ec, alpha 0..1 per second
const FONT := "res://assets/ui/fonts/arrab.fnt"
const NATIVE := 32.0                         # arrab native px
const LABEL_SCALE := 1.5                     # 0x821c67c8
const TITLE_SCALE := 2.25                    # 0x821da874
const INK := Color(0.1, 0.07, 0.05)
const TEXT_DROP := 16.0 * K                  # MEASURED (capture menus_help_controls_01, 15 labels, +-1 px): the texts sit this much below the label points of the code; origin not found in 0x825a8938
# text slots +0x248.. (16/xxx): 0 Move, 1 Open menu, 2 Adjust camera, 3 Hunter Skills, 4 Attack 1, 5 Attack 2, 6 Phrases,
# 7 Press to change screen size, 8 Use item, 9 Back-dash, 10 Jump, 11 Controls (title), 12 Personal Skill, 13 Confirm action, 14 Back
const TEXTS := ["Move", "Open menu", "Adjust camera", "Hunter Skills", "Attack 1", "Attack 2", "Phrases", "Press to change screen size",
	"Use item", "Back-dash", "Jump", "Controls", "Personal Skill", "Confirm action", "Back"]
# save map row (Controls.PAD_ACTIONS order) -> text slot (0x825a9260)
const ROW_SLOT := [4, 5, 12, 3, 10, 8, 9, 13, 6]
# label i: picture position, alignment, and either a fixed text slot ("slot") or the pad button whose mapped action it names ("button": 0 A .. 8 Back)
const LABELS := [
	{"at": Vector2(236, 332), "align": 2, "slot": 0},
	{"at": Vector2(376, 459), "align": 2, "slot": 1},
	{"at": Vector2(461, 492), "align": 1, "slot": 2},
	{"at": Vector2(662, 347), "align": 0, "button": 1},
	{"at": Vector2(640, 283), "align": 0, "button": 2},
	{"at": Vector2(641, 238), "align": 0, "button": 3},
	{"at": Vector2(349, 126), "align": 2, "button": 8},
	{"at": Vector2(461, 536), "align": 1, "slot": 7},
	{"at": Vector2(326, 169), "align": 2, "button": 6},
	{"at": Vector2(310, 217), "align": 2, "button": 4},
	{"at": Vector2(658, 435), "align": 0, "button": 0},
	{"at": Vector2(459, 54), "align": 1, "slot": 11},
	{"at": Vector2(604, 170), "align": 0, "button": 5},
	{"at": Vector2(596, 123), "align": 0, "button": 7},
	{"at": Vector2(675, 590), "align": 0, "slot": 14},
]
const B_SOURCE: Rect2 = Rect2(48, 448.0 * 5.0 / 6.0, 48, 448.0 / 6.0)
const B_DEST: Rect2 = Rect2(Vector2(1410.5, 957) * K, Vector2(48, 72) * K)
## Center alternate prompts over the bottom 48 source pixels where the button sits.
const BUTTON_HEIGHT: float = B_DEST.size.y * 48.0 / B_SOURCE.size.y
const BUTTON_RECT: Rect2 = Rect2(B_DEST.position.x, B_DEST.end.y - BUTTON_HEIGHT, B_DEST.size.x, BUTTON_HEIGHT)
enum St { FADE_IN, SHOWN, FADE_OUT, DONE }
var st := St.FADE_IN
var alpha := 0.0
var save: SaveData
var font: Font = null
var pic: Texture2D = null
var card: Texture2D = null
var view := Control.new()

static func create(p_save: SaveData) -> ControlsOverlay:
	var o := ControlsOverlay.new()
	o.save = p_save
	return o

func _ready() -> void:
	layer = 31
	if ResourceLoader.exists(FONT):
		font = load(FONT)
	if ResourceLoader.exists(PIC):
		pic = load(PIC)
	if ResourceLoader.exists(CARD):
		card = load(CARD)
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.draw.connect(_draw_view)
	ButtonPrompts.bind_redraw(view)
	add_child(view)

## the text label i shows: fixed, or the action the save map puts on its button
func label_text(i: int) -> String:
	var l: Dictionary = LABELS[i]
	if l.has("slot"):
		return TEXTS[l.slot]
	var row := Controls.pad_map(save).find(int(l.button))
	return TEXTS[ROW_SLOT[row]] if row >= 0 else TEXTS[0]

## label i's anchor on screen (720p): picture pixel x 1.5 + (448, 118), then x 2/3
static func label_at(i: int) -> Vector2:
	return (LABELS[i].at * 1.5 + Vector2(448, 118)) * K

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	match st:
		St.FADE_IN:
			alpha = minf(alpha + FADE_RATE * dt, 1.0)
			if alpha >= 1.0:
				st = St.SHOWN
		St.FADE_OUT:
			alpha = maxf(alpha - FADE_RATE * dt, 0.0)
			if alpha <= 0.0:
				st = St.DONE
				closed.emit()
				queue_free()
				return
	view.queue_redraw()

func close() -> void:
	if st == St.FADE_IN or st == St.SHOWN:
		st = St.FADE_OUT

func _unhandled_input(e: InputEvent) -> void:
	if st == St.DONE:
		return
	var a := MenuInput.action_of(e)
	if a == "":
		return
	get_viewport().set_input_as_handled()   # the overlay owns the menu input while it is up
	if a == "menu_cancel" and not MenuInput.is_repeat(e):
		close()

func _draw_view() -> void:
	var m := Color(1, 1, 1, alpha)
	if pic != null:
		view.draw_texture(pic, PIC_AT, m)
	if font == null:
		return
	for i in LABELS.size():
		var t := label_text(i)
		var sc := (TITLE_SCALE if i == 11 else LABEL_SCALE) * K
		var w := MenuList.mesh_width(font, t, int(NATIVE), sc)
		var at := label_at(i) + Vector2(0, TEXT_DROP + sc)   # + 1 font px: the line top is y - 30 px (0x823717f8), the capitals end 31 px below it
		match int(LABELS[i].align):
			1: at.x -= w * 0.5
			2: at.x -= w
		MenuList.draw_mesh_text(view, font, at, t, int(NATIVE), Color(INK, alpha), Vector2(sc, sc))
	if card != null and ButtonPrompts.layout == ButtonPrompts.Layout.XBOX and ButtonPrompts.button_of(&"menu_cancel") == "B":
		view.draw_texture_rect_region(card, B_DEST, B_SOURCE, m)
	else:
		ButtonPrompts.draw_glyph(view, &"menu_cancel", BUTTON_RECT, m)
