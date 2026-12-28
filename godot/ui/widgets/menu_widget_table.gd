# Exe menu widget tables as data (tools/menu_tables.mjs -> assets/json/menus/<page>.json; docs/menus/monster-compendium.md "Exe data"): a page ctor walks six parallel
# .rdata arrays (text id, font style, align, tracking, x / y, scale). This loader reads one page's table and draws a widget at the exe's values x 2/3:
# style 0 = mlscv (38 px native), 1 = arrab (32 px native), align 0 left / 1 centre / 2 right, tracking = `track_px` (whole pixels at 1080p),
# y = text bottom = baseline. Widgets whose x is 0 in the table are placed by the page code (the page doc lists them); colours are page code too.
class_name MenuWidgetTable extends RefCounted
const K := 2.0 / 3.0
const DIR := "/menus/%s.json"
const FONT := ["res://assets/ui/fonts/mlscv.fnt", "res://assets/ui/fonts/arrab.fnt"]
const NATIVE_PX := [38, 32]
const TRACK_UNIT := [36.0, 24.0]
const INK := Color(0.1, 0.07, 0.05)
const RED := Color(1, 0, 0)
const FILLED_BY_CODE := 15   # text category 15 = the page fills the string in (rows, values, descriptions)
static var _cache := {}
static var _fonts := {}
var name := ""
var widgets: Array = []
var track_unit := -1.0   # the page's own tracking unit (px per 1000 at 1080p) when its code uses one unit for every style (Controller Settings: 36)

static func load_page(page: String) -> MenuWidgetTable:
	if not _cache.has(page):
		var t := MenuWidgetTable.new()
		t.name = page
		var p: String = ItemCatalog.default_json_dir() + DIR % page
		if FileAccess.file_exists(p):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				t.widgets = d.widgets
				t.track_unit = float(d.track_unit) if d.has("track_unit") else -1.0
		_cache[page] = t
	return _cache[page]

static func font_of(style: int) -> Font:
	var s := clampi(style, 0, 1)
	if not _fonts.has(s):
		_fonts[s] = load(FONT[s]) if ResourceLoader.exists(FONT[s]) else ThemeDB.fallback_font
	return _fonts[s]

func count() -> int:
	return widgets.size()

func at(i: int) -> Dictionary:
	return widgets[i] if i >= 0 and i < widgets.size() else {}

# the table's fixed string (GameText), "" for the widgets the page fills
func text(i: int) -> String:
	var w := at(i)
	if w.is_empty():
		return ""
	var id := int(w.text)
	if (id >> 16) == FILLED_BY_CODE:
		return ""
	return GameText.get_text(id >> 16, id & 0xffff)

func pos(i: int) -> Vector2:   # 720p
	var w := at(i)
	return Vector2(float(w.x), float(w.y)) * K

func scale_of(i: int) -> Vector2:   # glyph scale on the native px size, 720p
	var w := at(i)
	return Vector2(float(w.sx), float(w.sy)) * K

# Letter spacing of the exe's tracking value `t` (0x823dc5c0 + the page code, the same at all 44 call sites): in English a value below -50 is halved, then
# t x 0.001 x unit (36 mlscv / 24 arrab) is cut to a whole pixel at 1080p. So -50 .. -100 = -1 px, the main menu's -120 = -2 px. Here in 720p px.
# spacing in screen px of a text drawn at glyph scale `sx`: the exe stores whole FONT pixels (+0x44), so it grows with the text (corrected 2026-12-28; before: x 2/3 at every size)
static func track_px(t: int, unit: float, sx := 1.0) -> float:
	var v := t / 2 if t < -50 else t
	return float(int(v * 0.001 * unit)) * sx

func tracking(i: int) -> float:   # px at 720p
	var w := at(i)
	return track_px(int(w.tracking), track_unit if track_unit > 0.0 else float(TRACK_UNIT[clampi(int(w.style), 0, 1)]), scale_of(i).x)

func px(i: int) -> int:
	return int(NATIVE_PX[clampi(int(at(i).style), 0, 1)])

# Width of the string as this widget draws it (720p)
func width(i: int, s: String) -> float:
	return MenuList.text_width(font_of(int(at(i).style)), s, px(i), scale_of(i).x, tracking(i)) - tracking(i)

# Draw widget i with `s` (default: its table text); `x` / `y` override the code-placed coordinates (720p; NAN = table); `copy` = offset of a red copy.
func draw(c: CanvasItem, i: int, s: String, col := INK, x := NAN, y := NAN, copy := Vector2.ZERO) -> void:
	var w := at(i)
	if w.is_empty() or s == "":
		return
	var p := pos(i)
	if not is_nan(x):
		p.x = x
	if not is_nan(y):
		p.y = y
	var f := font_of(int(w.style))
	var al := int(w.align)
	var x0 := p.x - width(i, s) if al == 2 else p.x
	MenuList.draw_text(c, f, Vector2(x0, p.y), s, px(i), col, scale_of(i), tracking(i), al == 1)
	if copy != Vector2.ZERO:
		MenuList.draw_text(c, f, Vector2(x0, p.y) + copy, s, px(i), RED, scale_of(i), tracking(i), al == 1)
