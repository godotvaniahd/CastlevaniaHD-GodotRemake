# Monster Compendium list page 0x19 (`0x823fa0e0` widgets, input `0x823f9790`; docs/menus/monster-compendium.md "List page"): title, 11 rows (the name once the kill counter is
# > 0, else `???`), the red cursor copy, pen, up / down markers, bone scroll bar, corner vines, "Back" with its B glyph. Widgets come from the exe table
# (assets/json/menus/monster_list.json, MenuWidgetTable); the rows follow the EnemyParam index order. A on a known row = pen check, kind 4, forward riffle (CompendiumRiffle)
# to the two-monster spread (MonsterEntryPage); B on the spread = backward riffle to this list (kept with its cursor / top). Returns to the caller with `closed`.
class_name MonsterCompendium extends MenuFrame
signal closed
const PAGE := "monster_list"
const ROWS := 11
const W_TITLE := 1
const W_BACK := 14
const ROW_X := 1360.0 * MenuWidgetTable.K   # 0x823fa0e0 sets the row x in code (table x 0); title x 816 and Back x 843 likewise
const TITLE_X := 816.0 * MenuWidgetTable.K
const TITLE_Y := 592.0 * MenuWidgetTable.K   # table y 0: set in code (text bottom 592)
const BACK_X := 843.0 * MenuWidgetTable.K
const ROW_BOTTOM_0 := 189.33       # row k text bottom 189.33 + 42.67 k (720p)
const ROW_PITCH := 42.67
const PEN_X := 886.67
const MARKER_UP := Vector2(1000, 133.33)
const MARKER_DOWN := Vector2(1000, 633.33)
const BONE_AT := Vector2(1152, 170.67)
const BONE_LEN := 446.67
const GLYPH_PX := 32.0
const LT_RT_STEP := 10
var save: SaveData
var char_id := SaveData.SOMA
var ctx: MonsterEntry.Ctx
var entries: Array = []   # bestiary records, EnemyParam index order
var table: MenuWidgetTable
var pages := Control.new()
var art := Control.new()
var mk_up: MenuMarker
var mk_down: MenuMarker
var spread: MenuFrame = null
var _last_top := 0

static func create(p_save: SaveData, p_char := SaveData.SOMA) -> MonsterCompendium:
	var c := MonsterCompendium.new()
	c.save = p_save
	c.char_id = p_char
	c.ctx = MonsterEntry.Ctx.for_save(p_save, p_char)
	c.entries = MonsterEntry.bestiary()
	return c

func known(rec: Dictionary) -> bool:
	return MonsterEntry.known(save, rec)

func row_text(rec: Dictionary) -> String:
	return MonsterEntry.name_of(save, rec)

func _ready() -> void:
	super()
	layer = 32
	table = MenuWidgetTable.load_page(PAGE)
	hint_label.text = table.text(0)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(art)
	root.move_child(art, list.get_index())
	GuidFrame.add_vines(art)
	_setup_list()
	pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.draw.connect(_draw_pages)
	ButtonPrompts.bind_redraw(pages)
	root.add_child(pages)
	mk_up = MenuMarker.make(MenuMarker.UP, MARKER_UP, pages)       # 0x823fa2b0: animated pair, pulse 0.5 s on a scroll
	mk_down = MenuMarker.make(MenuMarker.DOWN, MARKER_DOWN, pages)
	set_buttons([])   # the B cell + "Back" are drawn with the widgets
	back.connect(close)
	list.confirmed.connect(_on_confirmed)
	list.button.connect(_on_button)
	var rows := []
	for r in entries:
		var k := known(r)
		rows.append({"text": row_text(r), "value": int(r.index), "hint": hint_label.text, "refuse": not k})   # `???` row: kind 3, nothing opens
	set_rows(rows)
	_refresh_markers()

# list geometry from the exe values (720p): arrab 32 px x 1.5 x 2/3 = 32, tracking -150 -> -2.4, rows from bottom 189.33 pitch 42.67, red copy -0.67, pen (886.67, bottom - 8)
func _setup_list() -> void:
	var f: Font = MenuWidgetTable.font_of(1)
	var row_w := 2   # widget 2 = the first row
	list.check_on_confirm = true
	list.check_page_se = false   # the riffle plays kind 6 per period
	list.wrap_fresh_only = true
	list.middle_scroll = true
	list.scroll_up_row = 3      # up: top - 1 when cursor <= top + 3
	list.scroll_down_row = 7    # down: top + 1 when cursor >= top + 7
	list.font = f
	list.font_size = table.px(row_w)
	list.text_scale = table.scale_of(row_w)
	list.tracking = table.tracking(row_w)
	list.red_offset = Vector2(-0.67, -0.67)
	list.row_h = ROW_PITCH
	list.visible_rows = ROWS
	list.text_x = 0.0
	var top_y := ROW_BOTTOM_0 - (ROW_PITCH * 0.5 + list.font_size * 0.35)
	list.position = Vector2(ROW_X, top_y)
	list.size = Vector2(BONE_AT.x + 18.0 - ROW_X, ROW_PITCH * ROWS)
	list.pen_x = PEN_X - ROW_X
	list.pen_dy = (ROW_BOTTOM_0 - 8.0) - (top_y + ROW_PITCH * 0.5)
	list.bone_y = BONE_AT.y - top_y
	list.bone_len = BONE_LEN

func current_record() -> Dictionary:
	return entries[list.index] if not list.rows.is_empty() and list.index < entries.size() else {}

func _on_moved(_i: int) -> void:
	hint_label.text = table.text(0)
	_refresh_markers()
	pages.queue_redraw()

# up when top > 0, down when count > 11 and top < count - 11; a scroll pulses the marker of its direction
func _refresh_markers() -> void:
	if mk_up == null:
		return
	mk_up.enabled = list.top > 0
	mk_down.enabled = entries.size() > ROWS and list.top < entries.size() - ROWS
	if list.top < _last_top:
		mk_up.pulse()
	elif list.top > _last_top:
		mk_down.pulse()
	_last_top = list.top

# LT / RT (0x823f9790): cursor -+ 10 clamped, top max(top - 10, 0) / min(top + 10, max(count - 11, 0)); kind 1 even when nothing moves
func _on_button(action: String) -> void:
	if action != "menu_lt" and action != "menu_rt":
		return
	var n := entries.size()
	if n == 0:
		return
	if action == "menu_lt":
		list.index = maxi(list.index - LT_RT_STEP, 0)
		list.top = maxi(list.top - LT_RT_STEP, 0)
	else:
		list.index = mini(list.index + LT_RT_STEP, n - 1)
		list.top = mini(list.top + LT_RT_STEP, maxi(n - ROWS, 0))
	list._place_pen()
	list.queue_redraw()
	MenuList.sfx(MenuList.SE_MOVE)
	_on_moved(list.index)

func close() -> void:
	closed.emit()
	queue_free()

# ---- page graph: 0x19 -A-> 0x1c riffle -> 0x1a; 0x1a -B-> 0x1b riffle -> 0x19; LB / RB re-open 0x1a on the previous / next known spread
func _on_confirmed(i: int) -> void:
	if i < 0 or i >= entries.size() or not known(entries[i]):
		return
	list.set_active(false)
	_riffle(false, func(): _show_spread(i - (i % 2), false))

func _riffle(backward: bool, then: Callable) -> void:
	var r := CompendiumRiffle.new()
	r.backward = backward
	add_child(r)
	r.done.connect(func():
		then.call()
		remove_child(r)   # the next page linked to the riffle first, so its exit turns nothing
		r.queue_free())

func _show_spread(left: int, turn_back: bool) -> void:
	var sp := MonsterEntryPage.create(self, left)
	sp.turn_back = turn_back
	sp.leave.connect(_on_spread_left)
	sp.step.connect(_on_spread_step)
	var old := spread
	spread = sp
	add_child(sp)
	if old != null:
		remove_child(old)
		old.queue_free()

# next / previous known spread (RB / LB): a backward or forward turn of the same page
func _on_spread_step(dir: int) -> void:
	var left := (spread as MonsterEntryPage).left
	var target := MonsterEntryPage.neighbour(entries, save, left, dir)
	if target < 0:
		return
	MenuList.sfx(MenuList.SE_PAGE)
	_show_spread(target, dir < 0)

func _on_spread_left(left: int) -> void:
	var sp := spread
	# B: state[0] (the even index) + 1 when its entry is unknown; top = clamp(cursor - 5, 0, count - 11)
	var cur := left + (1 if not known(entries[left]) else 0)
	_riffle(true, func():
		spread = null
		if sp != null and sp.get_parent() == self:
			remove_child(sp)
			sp.queue_free()
		list.index = clampi(cur, 0, entries.size() - 1)
		list.top = clampi(list.index - 5, 0, maxi(entries.size() - ROWS, 0))   # 0x823f95e0 recentres on every init
		list._place_pen()
		list.set_active(true)
		_on_moved(list.index))

func _draw_pages() -> void:
	table.draw(pages, W_TITLE, table.text(W_TITLE), MenuWidgetTable.INK, TITLE_X, TITLE_Y)
	table.draw(pages, W_BACK, table.text(W_BACK), MenuWidgetTable.INK, BACK_X)
	var bw := table.width(W_BACK, table.text(W_BACK))
	ButtonPrompts.draw_glyph(pages, &"menu_cancel", Rect2(Vector2(BACK_X - bw * 0.5 - 36.0, 618.67), Vector2(GLYPH_PX, GLYPH_PX)))
