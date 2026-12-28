# Item Compendium page 0x1d (`0x823fadf0` ctor, init `0x823fb078`, input `0x823fb310`; docs/menus/item-compendium.md): eight icon tabs (LB / RB), the 12-row list of items held
# at least once, the stat block / resist grid / rarity stars / item icon of the cursor item on the left page, the X sort chooser in the right page. Widgets come from the exe table
# (assets/json/menus/item_compendium.json via MenuWidgetTable); contents, sort and stats are ItemCompendiumData (item tables, text table, save). B returns to the caller with `closed`.
class_name ItemCompendium extends MenuFrame
signal closed
const PAGE := "item_compendium"
const K := MenuWidgetTable.K
const ROWS := 12
const W_TITLE := 1
const W_STAT_LABEL := 2
const W_STAT_VALUE := 9
const W_GRID := 16
const W_NAME := 27
const W_DESC := 28
const W_BACK := 29
const W_SORT := 30
const W_ROW := 31
const W_SORT_LABEL := 44
const TITLE_X := 816.0 * K
const ROW_X := 1300.0 * K
const ROW_BOTTOM_0 := 242.67
const ROW_PITCH := 32.0
const PEN_X := 853.33
const PEN_DY_UP := 9.33    # pen y = row bottom - 9.33
const MARKER_UP := Vector2(1000, 186.67)
const MARKER_DOWN := Vector2(1000, 613.33)
const BONE_AT := Vector2(1170.67, 224.0)
const BONE_LEN := 392.67
const PAGE_STEP := 11
const ICON_AT := Vector2(346.67, 530.0)
const ICON_PX := 32.0
const DESC_PITCH := 42.0 * K
const STAR_X := 1070.0
const STAR_STEP := 26.0
const STAR_Y := 924.0
const TAB_FRAMES := [161, 163, 20, 21, 22, 23, 165, 26]   # lit (current tab); the others use the dimmed frames below (0x823fc6c8)
const TAB_FRAMES_DIM := [162, 164, 71, 72, 73, 74, 166, 77]
const TAB_X0 := 1168.0 + 96.0
const TAB_STEP := 64.0
const TAB_Y := 176.0
const FRAME_ITEM_L := 13
const FRAME_ITEM_R := 14
const FRAME_STAR := 2
const FRAME_LB := 3
const FRAME_RB := 4
const GLYPH_B := Vector2(400, 651.33)
const GLYPH_X := Vector2(560, 651.33)
var save: SaveData
var char_id := SaveData.SOMA
var table: MenuWidgetTable
var tab_index := 0
var sort_key := ItemCompendiumData.KEY_DEFAULT
var sort_label := ""
var ids: Array = []
var cursors: Array = []      # per tab cursor (+0xd4 + 4 tab)
var choosing := false
var chooser_keys: Array = []
var pages := Control.new()
var art := Control.new()
var dyn := Control.new()     # stars of the cursor item
var tab_lit: Array = []
var tab_dim: Array = []
var mk_up: MenuMarker
var mk_down: MenuMarker
var _icons := {}
var _last_top := 0

static func create(p_save: SaveData, p_char := SaveData.SOMA) -> ItemCompendium:
	var c := ItemCompendium.new()
	c.save = p_save
	c.char_id = p_char
	c.cursors.resize(ItemCompendiumData.TABS)
	c.cursors.fill(0)
	return c

func tab_ids(t: int) -> Array:
	return ItemCompendiumData.tab_ids(save, t)

func _ready() -> void:
	super()
	layer = 32
	table = MenuWidgetTable.load_page(PAGE)
	hint_label.text = table.text(0)
	for node in [art, dyn]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(node)
		root.move_child(node, list.get_index())
	GuidFrame.make(art, FRAME_ITEM_L, Vector2(464, 144))
	GuidFrame.make(art, FRAME_ITEM_R, Vector2(1168, 144))
	PromptTab.on(GuidFrame.make(art, FRAME_LB, Vector2(464, 144)), &"menu_lb")
	PromptTab.on(GuidFrame.make(art, FRAME_RB, Vector2(1872, 144)), &"menu_rb")
	for k in ItemCompendiumData.TABS:
		var at := Vector2(TAB_X0 + TAB_STEP * k, TAB_Y)
		tab_lit.append(GuidFrame.make(art, TAB_FRAMES[k], at, 0, 0, GuidFrame.EQUIP))
		tab_dim.append(GuidFrame.make(art, TAB_FRAMES_DIM[k], at, 0, 0, GuidFrame.EQUIP))
	_setup_list()
	pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.draw.connect(_draw_pages)
	ButtonPrompts.bind_redraw(pages)
	root.add_child(pages)
	mk_up = MenuMarker.make(MenuMarker.UP, MARKER_UP, pages)
	mk_down = MenuMarker.make(MenuMarker.DOWN, MARKER_DOWN, pages)
	set_buttons([])   # B / X cells and "Back" / "Sort" are drawn with the widgets
	back.connect(_on_back)
	list.tab.connect(func(d: int): set_tab((tab_index + d + ItemCompendiumData.TABS) % ItemCompendiumData.TABS))
	list.button.connect(_on_button)
	list.confirmed.connect(_on_confirmed)
	set_tab(0)

func _setup_list() -> void:
	list.font = MenuWidgetTable.font_of(1)
	list.font_size = table.px(W_ROW)
	list.text_scale = table.scale_of(W_ROW)
	list.tracking = table.tracking(W_ROW)
	list.red_offset = Vector2(-0.67, -0.67)
	list.check_on_confirm = false   # A does nothing
	list.wrap_fresh_only = true
	list.middle_scroll = true
	list.scroll_up_row = 3     # up: top - 1 when cursor <= top + 3
	list.scroll_down_row = 8   # down: top + 1 when cursor >= top + 8
	list.tab_se = -1
	list.row_h = ROW_PITCH
	list.visible_rows = ROWS
	list.text_x = 0.0
	var top_y := ROW_BOTTOM_0 - (ROW_PITCH * 0.5 + list.font_size * 0.35)
	list.position = Vector2(ROW_X, top_y)
	list.size = Vector2(BONE_AT.x + 18.0 - ROW_X, ROW_PITCH * ROWS)
	list.pen_x = PEN_X - ROW_X
	list.pen_dy = (ROW_BOTTOM_0 - PEN_DY_UP) - (top_y + ROW_PITCH * 0.5)
	list.bone_y = BONE_AT.y - top_y
	list.bone_len = BONE_LEN

# ---- tabs, sort, list
func set_tab(t: int) -> void:
	if t != tab_index and not cursors.is_empty() and not list.rows.is_empty() and not choosing:
		cursors[tab_index] = list.index
	var changed := t != tab_index
	tab_index = t
	choosing = false
	sort_key = ItemCompendiumData.KEY_DEFAULT   # the list build ends with key 0x16
	if changed:
		MenuList.sfx(2)
	_rebuild(int(cursors[t]) if changed else 0, false)

# rebuild the list of the tab under the current sort key; `reset_cursor` = after a sort (cursor 0 / first weapon of the type)
func _rebuild(cursor: int, after_sort: bool) -> void:
	var mode := ItemCompendiumData.apply_key(sort_key, tab_index)
	sort_label = mode.label
	ids = ItemCompendiumData.sort_ids(tab_ids(tab_index), int(mode.mode))
	var rows := []
	for id in ids:
		rows.append({"text": ItemDef.of(id).item_name, "value": id, "hint": hint_label.text, "confirm_se": -1})
	list.set_rows(rows)
	var c := ItemCompendiumData.cursor_after(ids, sort_key) if after_sort else clampi(cursor, 0, maxi(ids.size() - 1, 0))
	_place(c)

func _place(cursor: int) -> void:
	list.index = cursor
	list.top = ItemCompendiumData.top_for(cursor, list.rows.size(), ROWS)
	list._place_pen()
	list.queue_redraw()
	_last_top = list.top
	_on_moved(cursor)

func current_id() -> int:
	if choosing or list.rows.is_empty():
		return 0
	return int(list.current().get("value", 0))

func _on_moved(_i: int) -> void:
	hint_label.text = table.text(0)
	_refresh_markers()
	_refresh_dyn()
	pages.queue_redraw()

func _refresh_markers() -> void:
	if mk_up == null:
		return
	var n := list.rows.size()
	mk_up.enabled = list.top > 0
	mk_down.enabled = n >= ROWS + 1 and list.top < n - ROWS
	if list.top < _last_top:
		mk_up.pulse()
	elif list.top > _last_top:
		mk_down.pulse()
	_last_top = list.top
	for k in tab_lit.size():
		tab_lit[k].visible = k == tab_index
		tab_dim[k].visible = k != tab_index

func _refresh_dyn() -> void:
	for c in dyn.get_children():
		c.queue_free()
		dyn.remove_child(c)
	var id := current_id()
	if id == 0:
		return
	for j in ItemCompendiumData.rarity(ItemDef.of(id)):   # rarity stars from x 1070 leftwards
		GuidFrame.make(dyn, FRAME_STAR, Vector2(STAR_X - STAR_STEP * j, STAR_Y))

# ---- input: X chooser, LT / RT, B
func _on_button(action: String) -> void:
	if action == "menu_x":
		if not choosing and not list.rows.is_empty():
			_open_chooser()
	elif action == "menu_lt" or action == "menu_rt":
		_page_step(-PAGE_STEP if action == "menu_lt" else PAGE_STEP)

# cursor -+ 11, top - 11 / min(top + 11, count - 12); kind 1 only when the cursor moved
func _page_step(d: int) -> void:
	var n := list.rows.size()
	if n == 0:
		return
	var c := clampi(list.index + d, 0, n - 1)
	var t := maxi(list.top + d, 0) if d < 0 else mini(list.top + d, maxi(n - ROWS, 0))
	if c == list.index:
		return
	list.index = c
	list.top = t
	list._place_pen()
	list.queue_redraw()
	MenuList.sfx(MenuList.SE_MOVE)
	_on_moved(c)

func _open_chooser() -> void:
	choosing = true
	chooser_keys = ItemCompendiumData.sort_keys(tab_index, ids)
	var rows := []
	for key in chooser_keys:
		rows.append({"text": ItemCompendiumData.key_name(key), "value": key, "hint": hint_label.text})
	MenuList.sfx(MenuList.SE_OK)
	list.set_rows(rows)
	var c := maxi(chooser_keys.find(sort_key), 0)   # cursor on the current key, top = clamp(c - 6, 0, n - 12)
	list.index = c
	list.top = clampi(c - 6, 0, maxi(rows.size() - ROWS, 0))
	list._place_pen()
	_last_top = list.top
	_on_moved(c)

func _on_confirmed(i: int) -> void:
	if not choosing:
		return
	sort_key = int(chooser_keys[i])
	choosing = false
	_rebuild(0, true)

func _on_back() -> void:
	if choosing:   # B: close the chooser and re-apply the old key (the cursor resets too); kind 0 was played by the list
		choosing = false
		_rebuild(0, true)
		return
	MenuList.sfx(MenuList.SE_PAGE)
	closed.emit()
	queue_free()

# ---- widgets
func _draw_pages() -> void:
	var ink := MenuWidgetTable.INK
	var id := current_id()
	var d := ItemDef.of(id) if id != 0 else null
	var fixed := left_texts(d)
	for w: int in fixed:
		table.draw(pages, w, fixed[w], ink, TITLE_X if w == W_TITLE else NAN)
	if d != null:
		_draw_item(d, ink)
	for k in 7:   # ATK .. LCK labels
		table.draw(pages, W_STAT_LABEL + k, table.text(W_STAT_LABEL + k), ink)
	table.draw(pages, W_BACK, table.text(W_BACK), ink)
	table.draw(pages, W_SORT, table.text(W_SORT), ink)
	table.draw(pages, W_SORT_LABEL, sort_label, Color.WHITE)
	ButtonPrompts.draw_glyph(pages, &"menu_cancel", Rect2(GLYPH_B, Vector2(32, 32)))
	ButtonPrompts.draw_glyph(pages, &"menu_x", Rect2(GLYPH_X, Vector2(32, 32)))

## Title and numbers of the left page: the title is the fixed text 0x100007 "Item Compendium" (widget 1 of `0x821d1a60`; `0x823fc4d8` writes the item's name into widget 27
## only), and draw-prep `0x823fbaa0` always prints all 7 stats and 11 resistances, 0 where the item (or an empty list) has none (capture docs/ref/menus/menus_items_01.jpg).
func left_texts(d: ItemDef) -> Dictionary:
	var out := {W_TITLE: table.text(W_TITLE)}
	var sb := ItemCompendiumData.stat_block(d) if d != null else {}
	for k in 7:
		out[W_STAT_VALUE + k] = "%d" % ItemCompendiumData.clamp_stat(int(sb.get(ItemCompendiumData.STAT_ORDER[k], 0)))
	var g: Array = ItemCompendiumData.resist_grid(d) if d != null else []
	for k in 11:
		out[W_GRID + k] = "%+d" % ItemCompendiumData.clamp_stat(int(g[k]) if d != null else 0)
	return out

func _draw_item(d: ItemDef, ink: Color) -> void:
	table.draw(pages, W_NAME, d.item_name, ink)
	var lines: PackedStringArray = d.desc.split("\n")
	for k in lines.size():
		table.draw(pages, W_DESC, lines[k], ink, NAN, table.pos(W_DESC).y + DESC_PITCH * k)
	var id := current_id()
	if not _icons.has(id):   # keep the texture alive: the canvas only holds its RID
		_icons[id] = Pickup.icon_texture(id)
	var t: Texture2D = _icons[id]
	if t != null:
		pages.draw_texture_rect(t, Rect2(ICON_AT, Vector2(ICON_PX, ICON_PX)), false)   # 0x823c9448 cell, drawn 48 px = 32 at 720p
