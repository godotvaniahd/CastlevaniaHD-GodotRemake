# Staff roll entry page 0x3f (ctor 0x8241c560, flow 0x8241c798, layout 0x8241cc48 / 0x8241caf8; docs/menus/ending.md "0x3f layout", CONFIRMED unless tagged): one book page per
# credit entry. Left picture top-left (464, 144) 1080p own size, right picture (1168, 144) when the file exists (both = MenuFrame.set_page_pictures), the role text (mlscv, scale
# 1.5, centred on (816, 336)) and the names (mlscv, scale 1.3, centred on (1520, 632), one line per "\n"), black, tracking -50 (-1 px at 1080p), line gap +10 (pitch =
# (43 + 10) x scale). The text shows while the page is current: not leaving, not (left leaf turning left and t >= 0.2), not (right leaf turning right and t <= 0.8) (0x8241c898).
# The page stays CreditList.duration(count, index) seconds, then `finished`; Start (fresh press) = `skipped` (the exe sets the entry index to the count and opens 0x3e end).
class_name CreditPage extends MenuFrame
signal finished
signal skipped
const K := 2.0 / 3.0
const ROLE_AT := Vector2(816, 336) * K
const NAMES_AT := Vector2(1520, 632) * K
const ROLE_SCALE := 1.5 * K
const NAMES_SCALE := 1.3 * K
const PX := 38              # glyph cell
const LINE_METRIC := 43.0   # mlscv line metric (kbf byte 0x0c, font vt+0x14; MN-ending-7): the pitch uses it, the glyph cell stays 38
const TRACK := -2.0 / 3.0   # -50: int(-0.05 x 36) = -1 px at 1080p (0x8241cc48)
const LINE_GAP := 10.0      # +0x48 (1080p units, x scale)
var entry: Dictionary = {}
var index := 0
var count := 35
var age := 0.0
var leaving := false
var sheet := Control.new()

func _ready() -> void:
	super()
	layer = 32
	list.visible = false
	list.set_active(false)
	set_buttons([])
	hint_label.text = ""
	set_page_pictures(str(entry.get("left", "")), str(entry.get("right", "")))
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_draw_sheet)
	root.add_child(sheet)
	book.auto_step = true

func duration() -> float:
	return CreditList.duration(count, index)

func _process(dt: float) -> void:
	advance(dt)

# the exe's per-frame update: timer += dt, at the duration the page asks for the next entry (once)
func advance(dt: float) -> void:
	if not leaving:
		age += dt
		if age >= duration():
			leaving = true
			finished.emit()
	sheet.queue_redraw()

func _input(e: InputEvent) -> void:
	if not leaving and e.is_action_pressed("pause") and not e.is_echo():
		leaving = true
		skipped.emit()

# text draw flag (0x8241c898)
func text_visible() -> bool:
	if leaving:
		return false
	var c := book.current()
	if c.is_empty():
		return true
	var l: PageLeaf = c.l
	var r: PageLeaf = c.r
	return not (l.dir == 0 and l.t >= 0.2) and not (r.dir == 1 and r.t <= 0.8)

func _draw_sheet() -> void:
	if not text_visible():
		return
	var f := MenuWidgetTable.font_of(0)
	_block(f, str(entry.get("role", "")), ROLE_AT, ROLE_SCALE)
	_block(f, str(entry.get("names", "")), NAMES_AT, NAMES_SCALE)

## The final line contributes its metric without a trailing gap. Convert the top to a Godot baseline.
static func first_baseline(centre: float, count: int, sc: float, ascent: float) -> float:
	var height := LINE_METRIC + (count - 1) * (LINE_METRIC + LINE_GAP)
	return centre + (ascent - height * 0.5) * sc

func _block(f: Font, txt: String, at: Vector2, sc: float) -> void:
	if txt == "":
		return
	var lines := txt.split("\n")
	var pitch := (LINE_METRIC + LINE_GAP) * sc
	var first := first_baseline(at.y, lines.size(), sc, f.get_ascent(PX))
	for k: int in lines.size():
		var y := first + k * pitch
		MenuList.draw_text(sheet, f, Vector2(at.x, y), lines[k], PX, Color.BLACK, Vector2(sc, sc), TRACK, true)
