# "Loading..." page (page 0x22 stage start / 0x23 replay start, exe ctor 0x82422a10 on the page-riffle base 0x823db4c0; docs/menus/loading.md):
# the open book of the menu frame with "Loading..." (text 0x10019b, mlscv, black) centred on the left page, (544, 394.67) at 720p, and a page
# flip started every 1.2 x 0.125 = 0.15 s (the first one at the first period end) with SE kind 6 (SE_SYS_PAGE). No minimum time: the switcher shows the page, lets two frames draw,
# then builds the stage (DECISIONS.md: no threaded load, so the riffle only shows what two frames draw). After 30.0 s on the page the exe goes
# to page 0x24 (between-stage wait, not built): `timed_out()` / `fallback` only report it. The difficulty line belongs to page 0x24, not here.
# The flips are the shared riffle (shared-widgets.md "Riffle page", MN-shared-4): 8 leaves of the page's own picture, period 0.125 x 1.2, SE kind 6 at every period end.
class_name LoadingPage extends MenuFrame
signal fallback   # 30 s on the page (exe vt+0x1c): the exe requests page 0x24
const TEXT_AT := Vector2(544.0, 394.67)
const TEXT_PX := 38
const FACTOR := 1.2          # Loading's riffle period factor (base 0.8)
const TIMEOUT := 30.0
var hard := false   # the difficulty the stage will run (set by the switcher; not drawn here, page 0x24's data)
var elapsed := 0.0
var _fired := false
var riffle := PageRiffle.new()
var sheet := Control.new()

func _ready() -> void:
	super()
	layer = 45
	list.visible = false
	list.set_active(false)
	set_buttons([])
	hint_label.text = ""
	for c in static_cards:
		c.visible = true
	riffle.factor = FACTOR
	riffle.se.connect(func(_k: int): MenuList.sfx(MenuList.SE_PAGE))
	book.riffle = riffle
	book.riffle_tex = vp.get_texture()
	book.ready_fn = func() -> bool: return false   # Loading overrides "ready": it never asks for the next page itself (30 s fallback)
	book.auto_step = false
	book.set_process(false)
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_draw_sheet)
	root.add_child(sheet)
	advance(0.0)

# flips started so far (every period end)
var flip_count: int:
	get: return riffle.started

# Time step of the riffle (also used by the tests): the book (leaves, riffle timer, SE kind 6) advances by dt.
func advance(dt: float) -> void:
	elapsed += dt
	book.step(dt)
	if timed_out() and not _fired:
		_fired = true
		fallback.emit()
	sheet.queue_redraw()

func timed_out() -> bool:
	return elapsed >= TIMEOUT

# the text shows only while no leaf of this page is between 0.2 and 0.8 (exe vt+0x14)
func text_visible() -> bool:
	return not book.content_hidden()

func _process(dt: float) -> void:
	advance(dt)

func _draw_sheet() -> void:
	var f: Font = font if font else ThemeDB.fallback_font
	if text_visible():
		MenuList.draw_text(sheet, f, TEXT_AT + Vector2(0.0, 13.3), "Loading...", TEXT_PX, Color.BLACK, Vector2.ONE, MenuWidgetTable.track_px(-100, 24.0), true)
