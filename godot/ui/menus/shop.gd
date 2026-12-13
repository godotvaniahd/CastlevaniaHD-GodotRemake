# Shop pages 0x3b (top: Buy / Sell / Exit Shop + Catalog), 0x3c (Buy) and 0x3d (Sell), docs/menus/shop.md (Opus RE 2026-11-22, MN-shop-1..8).
# One MenuFrame with three modes (MAIN = top rows, CATALOG = top with the catalog open, LIST = Buy / Sell list); every widget is drawn from the exe
# tables (1080p x 2/3 = 720p, text bottom = baseline, style 0 mlscv 38 px x scale, style 1 arrab 32 px x scale, tracking v x 0.001 x 36 / 24 x 2/3).
# Rules (DATA_TABLES.md 8): Buy = items the character can equip with shop field 1 (2 after Chapter 6 Normal) and a name; quantity 1..min(9 - owned,
# affordable); Sell = price >> 2, owned copies above the copies the OWNER wears, price != 0, no shop-field test. Catalog = 8 categories, the eighth
# (Hunter Skills: kinds 5..12 and 15 = the ids 1551 / 1651 / 1851 / 1861 / 2061 / 2161 / 2211 / 2221 / 8321) only when its list is non-empty.
# Exit Shop (or B on the top rows) saves only when something was traded this visit; never inside a stage.
# Gaps (docs/menus/shop.md): page flip art (SE only), item icon lanes of 0x82434ca8, up / down marker art (triangles), widgets 35 / 77, X glyph cell,
# number picker class 0x823de348 look, "Create save data now?" box, use-item preview kind 1 ("LV." / "MP") and the kind mapping of kinds 2..4 (INFERRED from o10 / o14).
class_name Shop extends MenuFrame
signal closed(traded: bool)
enum Mode { MAIN, CATALOG, LIST }
const INK := Color(0.1, 0.07, 0.05)
const RED := Color(0.75, 0.05, 0.05)
const BLACK := Color(0, 0, 0)
const GLYPH_PX := 32.0   # legend glyph cells at their own size (MN-shop-9)
const PURE_RED := Color(1, 0, 0)
const PURE_GREEN := Color(0, 1, 0)
const WHITE := Color(1, 1, 1)
const TABS := ["Item", "Weapons", "Head", "Chest", "Legs", "Back", "Accessories", "Hunter Skills"]
const HUNTER_TAB := 7
const HUNTER_KINDS := [5, 6, 7, 8, 9, 10, 11, 12, 15]
const GUARD_CLASS := {2: 1, 3: 2, 4: 4, 5: 3, 6: 5}   # tab -> guard class (o0c)
const GUARD_SLOT := {1: 2, 2: 3, 3: 4, 4: 5, 5: 6}    # guard class -> equip slot (head, chest, back, legs, accessory)
const PRICE_COL := {3: ["o30", "o32", "o92"], 4: ["o42", "o44", "o4a"], 13: ["o2c", "o2e", "o36"], 5: ["o1a", "o1c", "o42"]}   # kind -> price high, low, shop field
const MAX_COUNT := 9
const LATE_CHAPTER := 6
const K := 2.0 / 3.0
## Keep catalog coordinates at 1080p until text, icons and cursor scale to 720p.
const CATALOG_ORIGIN: Vector2 = Vector2(1420, 368)
const ART := "res://assets/ui/menu/%s.png"
const ARRAB := "res://assets/ui/fonts/arrab.fnt"
const BUY_HINT := "Purchase weapons, armor, and items."
const SELL_HINT := "Sell your possessions."
const EXIT_HINT := "Return to the Hunters' Camp."
const SELECT_HINT := "Select from the list."
const TOP_HINTS := [BUY_HINT, SELL_HINT, EXIT_HINT]
const ICON_PAL := "res://assets/ui/opd_menu/p_ui_equip0"   # frames store palette indices, palette variant 0 = lit, 1 = dim
const GUID_PAL := "res://assets/ui/opd_menu/ui_guid00"
const TAB_ICON_FRAME := [26, 161, 20, 21, 22, 23, 165, 163]   # 0x82437730: Item, Weapons, Head, Chest, Legs, Back, Accessories, Hunter Skills
const GUID_GRID := [15, 18, 21, 23, 16, 19, 24, 22, 17, 20, 25]   # 0x821cb4e8, ui_guid00
# Legacy constants kept for the item compendium (it still cuts the resist icons from p_ui_equip0 frame 60 and uses the key-cap frames)
const ICON_SIZE := Vector2(44, 33)
const GRID_FRAME := 60
const GRID_CELL := 48
const KEY_FRAMES := {"LB": 80, "RB": 96}
const GUARD_RESIST_COLS := ["o14", "o16", "o18", "o1a", "o1c", "o1e", "o20", "o22", "o24", "o26", "o28"]
const ROWS_SHOWN := 12
const PICK := 11            # LT / RT page step
const COUNT_UP := 0.2       # gold count-up after a trade
const SE_PUSH := "SE_GM_SWITCH_PUSH"
const SE_BELL := "SE_GM_ELEVATOR_BELL"
var save: SaveData
var char_id := SaveData.SOMA
var mode := Mode.MAIN
var selling := false
var tab_index := 0
var traded := false
var last_saved := false
var qty_id := 0
var qty_open: bool:   # the quantity popup = the shared NumberPicker (MN-shared-8)
	get: return picker.open
var qty: int:
	get: return picker.value
var qty_max: int:
	get: return picker.max_v
var sort_open := false
var _item_icons := {}
var sort_mode := -1          # -1 = the captured order, else Grimoire sort modes (0 Alphabetical, 1 By Strength, 2 By Value, 3.. By Type)
var tab_cursor: Array = [0, 0, 0, 0, 0, 0, 0, 0]   # per-category cursor memory (+0x168 + 4 c)
var tab_top: Array = [0, 0, 0, 0, 0, 0, 0, 0]
var canvas := Control.new()
var picker := NumberPicker.new()
var mk_up: MenuMarker
var mk_down: MenuMarker
var mk_top := 0   # list.top at the last move: a scroll pulses the marker of that side (0.5 s)
var sort_box := Control.new()
var sort_list := MenuList.new()
var art_l := TextureRect.new()
var art_r := TextureRect.new()
var widgets: Array = []      # {key, text, style, x, y (720p baseline), sx, sy, align 0 left / 1 centre / 2 right, track, col, red (black base + coloured copy at (-1, -1))}
var cat_icons: Array = []
var tab_icons: Array = []
var grid_icons: Array = []
var key_l: TextureRect
var key_r: TextureRect
var arrab: Font = null
var gold_from := 0
var gold_to := 0
var gold_t := 1.0            # seconds since the last trade; >= COUNT_UP = settled
var se_flag := false         # exe byte +0x21d: Buy sets it, the first click plays only when it is set
var se_t := -1.0             # time since the trade while the 0.1 s bell is pending
var se_log: Array = []       # cue names played by the trade (tests)

static func create(p_save: SaveData, p_char := SaveData.SOMA) -> Shop:
	var s := Shop.new()
	s.save = p_save
	s.char_id = p_char
	return s

# ---- rules (static so the tests need no scene)
static func price(id: int) -> int:
	var d := ItemDef.of(id)
	if d == null or not PRICE_COL.has(d.kind):
		return 0
	var c: Array = PRICE_COL[d.kind]
	return (int(d.row.get(c[0], 0)) << 16) | (int(d.row.get(c[1], 0)) & 0xffff)

static func shop_field(id: int) -> int:
	var d := ItemDef.of(id)
	if d == null or not PRICE_COL.has(d.kind):
		return 0
	return int(d.row.get(PRICE_COL[d.kind][2], 0))

static func sell_price(id: int) -> int:
	return price(id) >> 2

static func tab_of(id: int) -> int:   # catalog tab of an item, -1 when it has none
	var d := ItemDef.of(id)
	if d == null:
		return -1
	if d.kind in HUNTER_KINDS:
		return HUNTER_TAB
	if d.kind == ItemDef.KIND_USE:
		return 0
	if d.kind == ItemDef.KIND_WEAPON:
		return 1
	if d.kind == ItemDef.KIND_GUARD:
		for t in GUARD_CLASS:
			if int(GUARD_CLASS[t]) == d.guard_class():
				return t
	return -1

static func tab_ids(t: int) -> Array:   # every item id of a tab in id order
	var out := []
	var kinds: Array = HUNTER_KINDS if t == HUNTER_TAB else ([13] if t == 0 else ([3] if t == 1 else [4]))
	for kind in kinds:
		var first := int(ItemCatalog.THRESHOLDS[kind - 1])
		for i in ItemCatalog.table(kind).size():
			if tab_of(first + i) == t:
				out.append(first + i)
	return out

static func late_open(s: SaveData) -> bool:   # shop field 2 opens once Chapter 6 is cleared on Normal (B+0x36c6)
	return s.cleared(LATE_CHAPTER, false)

static func named(id: int) -> bool:
	var d := ItemDef.of(id)
	return d != null and d.item_name != ""

# Buy list of a tab: items this character may equip with shop field 1 (or 2 after Chapter 6 Normal) and a name.
static func buy_ids(s: SaveData, char: int, t: int) -> Array:
	var out := []
	for id in tab_ids(t):
		var f := shop_field(id)
		if (f == 1 or (f == 2 and late_open(s))) and ItemDef.of(id).can_equip(char) and named(id):
			out.append(id)
	return out

# Copies of `id` that character `c` wears at once (a two-hander in both hands counts once; the carried use item counts its carried number).
static func worn_by(s: SaveData, c: int, id: int) -> int:
	var d := ItemDef.of(id)
	var n := 0
	var hands := 0
	for slot in 8:
		if s.equip(c, slot) == id:
			if slot <= 1:
				hands += 1
			else:
				n += 1
	if d != null and d.weapon_two_handed():
		hands = mini(hands, 1)
	n += hands
	if s.equip(c, 14) == id:
		n += s.use_count(c)
	return n

# Most copies any character wears at once.
static func worn_max(s: SaveData, id: int) -> int:
	var best := 0
	for c in range(1, SaveData.CHARS + 1):
		best = maxi(best, worn_by(s, c, id))
	return best

static func sell_ids(s: SaveData, t: int) -> Array:
	var out := []
	for id in tab_ids(t):
		if sellable(s, id) > 0 and sell_price(id) > 0 and named(id):
			out.append(id)
	return out

static func sellable(s: SaveData, id: int) -> int:
	return maxi(s.count(id) - worn_max(s, id), 0)

# Hunter Skills tab of the top page (0x82437dc8 Buy / 0x824380b8 Sell): shown only when its list is non-empty.
static func hunter_enabled(s: SaveData, char: int, sell_mode: bool) -> bool:
	return not (sell_ids(s, HUNTER_TAB) if sell_mode else buy_ids(s, char, HUNTER_TAB)).is_empty()

# Quantity limit of a trade: buy min(9 - owned, affordable); sell the sellable copies.
static func buy_max(s: SaveData, id: int) -> int:
	var p := price(id)
	if p <= 0:
		return 0
	return maxi(mini(MAX_COUNT - s.count(id), s.gold() / p), 0)

static func buy(s: SaveData, id: int, n: int) -> bool:
	if n < 1 or n > buy_max(s, id):
		return false
	s.set_gold(s.gold() - price(id) * n)
	s.acquire(id, n)
	return true

static func sell(s: SaveData, id: int, n: int) -> bool:
	if n < 1 or n > sellable(s, id):
		return false
	s.acquire(id, -n)
	s.add_gold(sell_price(id) * n)
	return true

# Sort chooser rows of a category (equipment list rules, MENU_REFERENCE "Sort"): Alphabetical, By Strength (categories 1..5 and 7), By Value,
# then one By Type per weapon type present in Weapons.
static func sort_modes(t: int, ids: Array) -> Array:
	var out := [0]
	if (t >= 1 and t <= 5) or t == HUNTER_TAB:
		out.append(1)
	out.append(2)
	if t == 1:
		for m in range(3, 21):
			if ids.any(func(id): return ItemDef.of(id).kind == ItemDef.KIND_WEAPON and ItemDef.of(id).weapon_type() == Grimoire.TYPE_OF_MODE[m]):
				out.append(m)
	return out

static func sort_ids(ids: Array, mode: int, t: int) -> Array:
	if mode < 0:
		return sorted_ids(ids, t)
	var keyed := []
	for k in ids.size():
		keyed.append([ids[k], k])
	if mode == 0:
		keyed.sort_custom(func(a, b): return ItemDef.of(a[0]).item_name < ItemDef.of(b[0]).item_name if ItemDef.of(a[0]).item_name != ItemDef.of(b[0]).item_name else a[1] < b[1])
	else:
		var asc := mode >= 3
		keyed.sort_custom(func(a, b):
			var ka := Grimoire.sort_key(mode, a[0])
			var kb := Grimoire.sort_key(mode, b[0])
			if ka != kb:
				return ka < kb if asc else ka > kb
			return a[1] < b[1])
	return keyed.map(func(e): return e[0])

# On-screen default order (Xenia capture, INFERRED): weapons grouped by item type in the captured type order, then price ascending; use items by
# effect type then amount; guards by price ascending.
const WEAPON_TYPE_ORDER := [4, 5, 2, 9, 8, 18, 10, 11, 12]   # sword, great sword, knife, axe, katana, lance, knuckles, mace, gun
static func sorted_ids(ids: Array, t: int) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a: int, b: int) -> bool:
		var da := ItemDef.of(a)
		var db := ItemDef.of(b)
		if t == 1:
			var ra := WEAPON_TYPE_ORDER.find(da.weapon_type())
			var rb := WEAPON_TYPE_ORDER.find(db.weapon_type())
			ra = 99 + da.weapon_type() if ra < 0 else ra
			rb = 99 + db.weapon_type() if rb < 0 else rb
			if ra != rb:
				return ra < rb
		elif t == 0:
			if da.use_type() != db.use_type():
				return da.use_type() < db.use_type()
			if da.use_amount() != db.use_amount():
				return da.use_amount() < db.use_amount()
			return a < b
		if price(a) != price(b):
			return price(a) < price(b)
		return a < b)
	return out

# Bonus / resist values shown in the grid for item `id` (11 cells)
static func resist_values(id: int) -> Array:
	var out := []
	var d := ItemDef.of(id) if id != 0 else null
	for k in 11:
		out.append(int(d.row.get(GUARD_RESIST_COLS[k], 0)) if d != null and d.kind == ItemDef.KIND_GUARD else 0)
	return out

# Use-item preview line (0x823e4ab0): [[text, colour, 1080p x], ...]. Type 0 = HP, 1 = MP, 2 = HP + MP (o10), o12 = amount, o14 > 0 = per tick.
# INFERRED mapping of the exe preview kinds 2 / 3 / 4 onto o10 / o14; kind 1 ("LV. %d" / "MP %d") is not mapped.
static func use_line(id: int) -> Array:
	var d := ItemDef.of(id) if id != 0 else null
	if d == null or d.kind != ItemDef.KIND_USE or d.use_type() < 0 or d.use_type() > 2:
		return []
	var v := d.use_amount()
	var tail := "/TIME" if d.use_period() > 0 else ""
	match d.use_type():
		0: return [["HP%+d%s" % [v, tail], BLACK, 536.0]]
		1: return [["MP%+d%s" % [v, tail], BLACK, 536.0]]
	var col := Color8(0, 64, 255) if v > 0 else PURE_RED
	return [["HP", BLACK, 536.0], ["%d" % absi(v), col, 626.0], ["MP", BLACK, 806.0], ["%d" % absi(v), col, 896.0]]

# ---- screen
func _ready() -> void:
	super()
	layer = 32
	arrab = load(ARRAB) if ResourceLoader.exists(ARRAB) else font
	gold_from = save.gold()
	gold_to = gold_from
	set_buttons([])
	for c in [canvas]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for a in [art_l, art_r]:
		a.scale = Vector2(K, K)
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(a)
		root.move_child(a, list.get_index())   # under the list and the text
	art_l.position = Vector2(309.33, 96.0)
	art_r.position = Vector2(778.67, 96.0)
	list.draw_enabled = false   # the page draws the rows (exe widgets, red / green copies)
	list.middle_scroll = true
	list.wrap_fresh_only = true
	root.add_child(canvas)
	canvas.draw.connect(_draw_page)
	ButtonPrompts.bind_redraw(canvas)
	for k in 11:
		grid_icons.append(_guid_icon(GUID_GRID[k], Vector2(333.33 + 96.0 * (k & 3), 330.67 + 32.0 * (k >> 2))))
	key_l = _guid_icon(3, Vector2(309.33, 96.0))
	key_r = _guid_icon(4, Vector2(1188.0, 96.0))   # frame 4 sits at x 1872 with its OPD origin -90
	for k in TABS.size():
		cat_icons.append(_icon(Vector2.ZERO, 0))
		tab_icons.append(_icon(Vector2(842.67 + 42.67 * k, 106.67), 1))
		var tex := load(ICON_PAL + "/frames/%03d.png" % TAB_ICON_FRAME[k]) if ResourceLoader.exists(ICON_PAL + "/frames/%03d.png" % TAB_ICON_FRAME[k]) else null
		cat_icons[k].texture = tex
		tab_icons[k].texture = tex
	picker.finished.connect(_on_picker)
	picker.changed.connect(func(_v): _picker_literals())
	root.add_child(picker)
	mk_up = MenuMarker.make(MenuMarker.UP, Vector2(1000, 186.67), canvas)   # up / down markers (MN-shared-6; the list scroll marker pair)
	mk_down = MenuMarker.make(MenuMarker.DOWN, Vector2(1000, 613.33), canvas)
	mk_up.enabled = false
	mk_down.enabled = false
	sort_box.position = Vector2(800, 220)
	sort_box.size = Vector2(380, 360)
	sort_box.visible = false
	sort_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sort_box.draw.connect(func():
		sort_box.draw_rect(Rect2(Vector2.ZERO, sort_box.size), MenuPopup.COVER)
		sort_box.draw_rect(Rect2(Vector2.ZERO, sort_box.size).grow(-8.0), MenuPopup.PAPER))
	sort_list.position = Vector2(24, 24)
	sort_list.size = Vector2(330, 320)
	sort_list.font = font
	sort_list.font_size = 30
	sort_list.row_h = 34.0
	sort_list.visible_rows = 9
	sort_list.check_on_confirm = false
	sort_list.confirmed.connect(_on_sort_picked)
	sort_list.cancelled.connect(_close_sort)
	sort_list.set_active(false)
	sort_box.add_child(sort_list)
	root.add_child(sort_box)
	list.confirmed.connect(_on_confirm)
	list.button.connect(_on_list_button)
	list.tab.connect(_on_tab)
	back.connect(_on_back)
	_enter(Mode.MAIN)

func _icon(pos: Vector2, variant: int) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.position = pos
	r.size = Vector2(64, 48) * K
	if ResourceLoader.exists(ICON_PAL + "/object.json"):
		var m := OpdLoader.make_material(ICON_PAL)
		m.set_shader_parameter("palette_offset", variant)
		r.material = m
	root.add_child(r)
	return r

func _guid_icon(frame: int, pos: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var p := GUID_PAL + "/frames/%03d.png" % frame
	if ResourceLoader.exists(p):
		r.texture = load(p)
		r.size = r.texture.get_size() * K
	if ResourceLoader.exists(GUID_PAL + "/object.json"):
		r.material = OpdLoader.make_material(GUID_PAL)
	r.position = pos
	root.add_child(r)
	return r

func _art(n: int) -> void:
	for side in ["l", "r"]:
		var p: String = ART % ("shop%d_%s0" % [n, side])
		(art_l if side == "l" else art_r).texture = load(p) if ResourceLoader.exists(p) else null

func cat_count() -> int:   # catalog rows of the current top row (7, or 8 with Hunter Skills)
	return TABS.size() if hunter_enabled(save, char_id, selling) else TABS.size() - 1

func hunter_shown() -> bool:
	return hunter_enabled(save, char_id, selling)

func _enter(m: Mode, row := 0) -> void:
	mode = m
	sort_open = false
	sort_box.visible = false
	var n_cat := cat_count()
	for k in TABS.size():
		cat_icons[k].visible = m == Mode.CATALOG and k < n_cat
		tab_icons[k].visible = m == Mode.LIST and (k < TABS.size() - 1 or hunter_shown())
	for gi in grid_icons:
		gi.visible = m == Mode.LIST
	key_l.visible = m == Mode.LIST
	key_r.visible = m == Mode.LIST
	list.middle_scroll = m == Mode.LIST
	list.tab_se = MenuList.SE_MOVE if m == Mode.LIST else -1
	list.use_pen = true
	list.cancel_page_se = m != Mode.CATALOG
	match m:
		Mode.MAIN:
			_art(1)
			list.row_h = 85.0 * K
			list.position = Vector2(360, (368.0 - 16.0) * K - list.row_h * 0.5)
			list.pen_x = (600.0 - 20.0) * K - list.position.x
			list.size = Vector2(300, 170)
			list.visible_rows = 3
			list.check_page_se = false   # the pen check only opens the catalog; Exit Shop plays kind 6 when it leaves
			list.wrap_fresh_only = true
			var rows := []
			for k in 3:
				rows.append({"text": ["Buy", "Sell", "Exit Shop"][k], "id": ["buy", "sell", "exit"][k], "hint": TOP_HINTS[k]})
			set_rows(rows)
		Mode.CATALOG:
			_art(1)
			var pitch: float = _catalog_pitch(n_cat) * K
			list.row_h = pitch
			list.position = Vector2(840, (CATALOG_ORIGIN.y - 16.0) * K - pitch * 0.5)
			list.pen_x = (CATALOG_ORIGIN.x - 120.0) * K - list.position.x
			list.size = Vector2(320, 400)
			list.visible_rows = n_cat
			list.check_page_se = true    # the leave plays kind 6 after the pen check
			list.wrap_fresh_only = true
			var rows := []
			for t in n_cat:
				rows.append({"text": TABS[t], "hint": SELL_HINT if selling else BUY_HINT})
			set_rows(rows)
		Mode.LIST:
			_art(2)
			list.position = Vector2(800, 216.0)
			list.pen_x = 20.0
			list.size = Vector2(400, 396)
			list.row_h = 32.0
			list.visible_rows = ROWS_SHOWN
			list.scroll_down_row = 7
			list.scroll_up_row = 4
			list.check_page_se = false   # A opens the quantity popup, not a page
			list.wrap_fresh_only = true
			_fill_list(true)
			mk_top = list.top
			_refresh_icons()
			_collect()
			canvas.queue_redraw()
			return
	list.index = clampi(row, 0, list.rows.size() - 1)
	list._scroll()
	list._place_pen()
	_on_moved(list.index)
	_refresh_icons()
	_collect()
	canvas.queue_redraw()

## Both catalog sizes end at y 812. Preserve the eight-row pitch from Xenon.
static func _catalog_pitch(rows: int) -> float:
	return 74.0 if rows == 7 else 63.42856979370117

func _refresh_icons() -> void:
	var pitch: float = _catalog_pitch(cat_count())
	for k in TABS.size():
		var bottom: float = (CATALOG_ORIGIN.y + pitch * k) * K
		cat_icons[k].position = Vector2(893.33, bottom - 30.67)
		if mode == Mode.LIST:
			(tab_icons[k].material as ShaderMaterial).set_shader_parameter("palette_offset", 0 if k == tab_index else 1)

func list_ids() -> Array:
	var ids := sell_ids(save, tab_index) if selling else buy_ids(save, char_id, tab_index)
	if sort_mode >= 0 and sort_mode not in sort_modes(tab_index, ids):
		sort_mode = -1
	return sort_ids(ids, sort_mode, tab_index)

func _row_for(id: int) -> Dictionary:
	var unit := sell_price(id) if selling else price(id)
	var refuse := (not selling and (save.gold() < unit or save.count(id) >= MAX_COUNT))
	return {"text": ItemDef.of(id).item_name, "value": id, "hint": SELECT_HINT, "price": unit, "equipped": worn_by(save, char_id, id) > 0, "refuse": refuse}

# keep: restore the category's remembered cursor; keep_id: put the cursor on that item (after a trade)
func _fill_list(restore := false, keep_id := 0) -> void:
	var rows := []
	var sel := -1
	for id in list_ids():
		rows.append(_row_for(id))
		if id == keep_id:
			sel = rows.size() - 1
	list.set_rows(rows)
	var top := 0
	if sel >= 0:
		list.index = sel
		top = int(tab_top[tab_index])
	elif restore:
		list.index = clampi(int(tab_cursor[tab_index]), 0, maxi(rows.size() - 1, 0))
		top = int(tab_top[tab_index])
	_set_top(top)
	if rows.is_empty():
		hint_label.text = SELECT_HINT
	else:
		_on_moved(list.index)

# top clamped to the window rules, the cursor kept inside the window
func _set_top(top: int) -> void:
	var n := list.rows.size()
	list.top = clampi(top, 0, maxi(n - ROWS_SHOWN, 0))
	if list.index < list.top:
		list.top = list.index
	elif list.index >= list.top + ROWS_SHOWN:
		list.top = list.index - ROWS_SHOWN + 1
	list._place_pen()

func current_id() -> int:
	return int(list.current().get("value", 0)) if mode == Mode.LIST and not list.rows.is_empty() else 0

func _on_moved(i: int) -> void:
	super(i)
	if mode == Mode.LIST:
		if list.top != mk_top:
			(mk_up if list.top < mk_top else mk_down).pulse()
			mk_top = list.top
		tab_cursor[tab_index] = list.index
		tab_top[tab_index] = list.top
	_collect()
	canvas.queue_redraw()

func _on_list_button(a: String) -> void:
	if mode != Mode.LIST or qty_open or sort_open:
		return
	match a:
		"menu_x":
			if not list.rows.is_empty():
				_open_sort()
		"menu_lt", "menu_rt":
			var n := list.rows.size()
			if n == 0:
				return
			var d := -PICK if a == "menu_lt" else PICK
			list.index = clampi(list.index + d, 0, n - 1)
			var last_top := maxi(n - ROWS_SHOWN, 0)
			list.top = maxi(list.top - PICK, 0) if d < 0 else mini(list.top + PICK, last_top)
			_set_top(list.top)
			MenuList.sfx(MenuList.SE_MOVE)
			_on_moved(list.index)

func _on_tab(d: int) -> void:   # LB / RB: category -1 / +1 wrapping, Hunter Skills skipped while its list is empty
	if mode != Mode.LIST or qty_open or sort_open:
		return
	var n := TABS.size()
	var t := tab_index
	for _i in n:
		t = (t + d + n) % n
		if t != HUNTER_TAB or hunter_shown():
			break
	tab_cursor[tab_index] = list.index
	tab_top[tab_index] = list.top
	tab_index = t
	_fill_list(true)
	_refresh_icons()
	_collect()
	canvas.queue_redraw()

func _on_confirm(i: int) -> void:
	match mode:
		Mode.MAIN:
			match str(list.rows[i].id):
				"buy", "sell":
					selling = list.rows[i].id == "sell"
					if tab_index == HUNTER_TAB and not hunter_shown():
						tab_index = 0
					_enter(Mode.CATALOG, tab_index)
				"exit":
					close(true)
		Mode.CATALOG:
			tab_index = i
			_enter(Mode.LIST)
		Mode.LIST:
			_open_qty(current_id())

func _on_back() -> void:
	if qty_open or sort_open:
		return
	match mode:
		Mode.MAIN:
			close(false)
		Mode.CATALOG:
			_enter(Mode.MAIN, 1 if selling else 0)
		Mode.LIST:
			_enter(Mode.CATALOG, tab_index)

# Exit Shop: save only when something was traded in this visit, never inside a stage (the shop is only reached from the lobby).
func close(play_leave := false) -> void:
	last_saved = false
	if play_leave:
		MenuList.sfx(MenuList.SE_PAGE)   # A on Exit Shop; B already played kind 0 + 6
	if traded:
		last_saved = await SaveMessage.save(self)   # "Saving…" popup (0x823dbcc0)
	closed.emit(traded)
	queue_free()

# ---- sort chooser (X)
func _open_sort() -> void:
	var ids: Array = list_ids()
	var modes := sort_modes(tab_index, sell_ids(save, tab_index) if selling else buy_ids(save, char_id, tab_index))
	var rows := []
	var sel := 0
	for m in modes:
		rows.append({"text": Grimoire.sort_name(m), "sort": m})
		if m == sort_mode:
			sel = rows.size() - 1
	if ids.is_empty():
		return
	sort_open = true
	sort_box.visible = true
	list.set_active(false)
	sort_list.set_rows(rows)
	sort_list.index = sel
	sort_list._place_pen()
	sort_list.set_active(true)
	MenuList.sfx(MenuList.SE_OK)

func _on_sort_picked(i: int) -> void:
	sort_mode = int(sort_list.rows[i].sort)
	_close_sort()
	_fill_list(false, current_id())
	_collect()
	canvas.queue_redraw()

func _close_sort() -> void:
	sort_open = false
	sort_box.visible = false
	sort_list.set_active(false)
	list.set_active(true)

# ---- quantity popup (title "Buy" / "Sell", body = item name; ranges 0x82436690 / 0x8243c8f0)
func _open_qty(id: int) -> void:
	if id == 0:
		return
	var mx := clampi(sellable(save, id) if selling else buy_max(save, id), 0, MAX_COUNT)
	if mx < 1:
		MenuList.sfx(MenuList.SE_NG)
		return
	qty_id = id
	root.move_child(picker, root.get_child_count() - 1)
	list.set_active(false)
	picker.open_picker(1, mx, ItemDef.of(id).item_name, "Sell" if selling else "Buy")
	_picker_literals()

# literal lines of the exe popup: the total (n x price, "%d") right-aligned at +600, "G" at +607 (0x82436690 / 0x8243c8f0)
func _picker_literals() -> void:
	var unit := sell_price(qty_id) if selling else price(qty_id)
	picker.literals = [{"text": "%d" % (unit * picker.value), "x": 600.0, "align": 1}, {"text": "G", "x": 607.0, "align": 0}]
	picker.queue_redraw()

func qty_input(action: String) -> void:   # kept for tests: one menu action into the picker
	picker.handle(action)

func _on_picker(v: int) -> void:
	if v == 0:
		MenuList.sfx(MenuList.SE_CANCEL)   # popup result 0
		_close_qty()
	else:
		_trade(v)

func _trade(n: int) -> void:
	var before := save.gold()
	var ok := sell(save, qty_id, n) if selling else buy(save, qty_id, n)
	if ok:
		traded = true
		gold_from = before
		gold_to = save.gold()
		gold_t = 0.0
		se_t = 0.0
		if not selling:
			se_flag = true   # Buy sets +0x21d at the trade, Sell does not
		if se_flag:
			_cue(SE_PUSH)
			se_flag = false
	var keep_idx := list.index
	_close_qty()
	_fill_list(false, 0)
	list.index = clampi(keep_idx, 0, maxi(list.rows.size() - 1, 0))   # the cursor stays on its row (Sell: the next item slides in)
	_set_top(int(tab_top[tab_index]))
	_on_moved(list.index)

func _cue(name: String) -> void:
	se_log.append(name)
	SePlayer.play_cue(name)

func _close_qty() -> void:
	picker.close()
	list.set_active(true)

func gold_shown() -> int:
	var f := clampf(gold_t / COUNT_UP, 0.0, 1.0)
	return int(roundf(lerpf(float(gold_from), float(gold_to), f)))

func advance(dt: float) -> void:
	if gold_t < COUNT_UP:
		gold_t = minf(gold_t + dt, COUNT_UP)
		_collect()
		canvas.queue_redraw()
	if se_t >= 0.0:
		se_t += dt
		if se_t >= 0.1:
			se_t = -1.0
			_cue(SE_BELL)
			_cue(SE_PUSH)
			se_flag = true

func _process(dt: float) -> void:
	advance(dt)

# ---- widgets
# table of the page being drawn: the top table in MAIN / CATALOG, the Buy or Sell table in LIST (exe widget tables, MenuWidgetTable)
func _tbl() -> MenuWidgetTable:
	if mode != Mode.LIST:
		return MenuWidgetTable.load_page("shop_top")
	return MenuWidgetTable.load_page("shop_sell" if selling else "shop_buy")

# widget `i` of the page table with the page's text / colour; x / y (1080p) override the values the page code places
func _t(key: String, text: String, i: int, col := BLACK, red := false, x := NAN, y := NAN) -> void:
	var tb := _tbl()
	var w := tb.at(i)
	var p := tb.pos(i)
	if not is_nan(x):
		p.x = x * K
	if not is_nan(y):
		p.y = y * K
	var sc := tb.scale_of(i)
	widgets.append({"key": key, "text": text, "style": int(w.style), "x": p.x, "y": p.y, "sx": sc.x, "sy": sc.y, "align": int(w.align), "track": tb.tracking(i), "col": col, "red": red})

func widget(key: String) -> Dictionary:
	for w in widgets:
		if w.key == key:
			return w
	return {}

func text_of(key: String) -> String:
	return str(widget(key).get("text", ""))

func _collect() -> void:
	widgets.clear()
	if save == null:
		return
	var gold := gold_shown()
	match mode:
		Mode.MAIN, Mode.CATALOG:
			_t("shop", "Shop", 1)
			for k in 3:
				var cur := mode == Mode.MAIN and list.index == k
				_t("row%d" % k, ["Buy", "Sell", "Exit Shop"][k], 2 + k, PURE_RED if cur else BLACK, cur)
			_t("gold_label", "Gold", 5)
			_t("gold", str(gold), 6)
			if mode == Mode.CATALOG:
				_t("catalog", "Catalog", 7)
				var n: int = cat_count()
				var pitch: float = _catalog_pitch(n)
				for t in n:
					var cur: bool = list.index == t
					_t("cat%d" % t, TABS[t], 8 + t, PURE_RED if cur else BLACK, cur, CATALOG_ORIGIN.x, CATALOG_ORIGIN.y + pitch * t)
		Mode.LIST:
			_collect_list(gold)
	_t("ok", "OK", 17 if mode != Mode.LIST else 78)
	_t("back", "Back", 18 if mode != Mode.LIST else 79)

func _collect_list(gold: int) -> void:
	_t("shop", "Shop", 1)
	_t("mode", "Sell" if selling else "Buy", 2)
	var id := current_id()
	var d := ItemDef.of(id) if id != 0 else null
	var cur := GrimoireStats.compute(save, char_id)
	var aft: Dictionary = cur if (d == null or selling or tab_index == 0 or tab_index == HUNTER_TAB) else GrimoireStats.compute(save, char_id, words_for(id))
	for k in GrimoireStats.ORDER.size():
		var n: String = GrimoireStats.ORDER[k]
		_t("stat%d" % k, n, 3 + k)
		_t("cur%d" % k, str(cur[n]), 10 + k)
		var col := BLACK
		if aft[n] != cur[n]:
			col = Color8(0, 64, 255) if aft[n] > cur[n] else PURE_RED
		_t("new%d" % k, str(aft[n]), 17 + k, col)
	var rv := resist_values(id)
	for k in 11:
		_t("res%d" % k, "%+d" % rv[k], 24 + k)
	if d != null:
		_t("name", d.item_name, 36)
		var lines := _wrap(d.desc, 360.0)
		var pitch := floorf(28.0 - lines.size() + 0.5)
		for k in lines.size():
			_t("desc%d" % k, lines[k], 37, BLACK, false, NAN, 876.0 - lines.size() * 1.5 + pitch * 1.5 * k)
		for k in use_line(id).size():
			var u: Array = use_line(id)[k]
			_t("use%d" % k, u[0], 38, u[1], false, u[2])
	var owned := save.count(id) if d != null else -1
	var unit := 0 if d == null else (sell_price(id) if selling else price(id))
	_t("stock_label", "Stock:", 46)
	_t("gold_label", "Gold", 47)
	if d != null:
		_t("stock", str(owned), 48, PURE_RED if owned >= MAX_COUNT else BLACK)
	_t("gold", str(gold), 49, PURE_RED if (d != null and not selling and save.gold() < unit) else BLACK)
	for k in ROWS_SHOWN:
		var i := list.top + k
		if i >= list.rows.size():
			break
		var r: Dictionary = list.rows[i]
		var is_cur := i == list.index
		var col := PURE_RED if is_cur else (PURE_GREEN if r.equipped else BLACK)
		var red := is_cur or bool(r.equipped)
		_t("name%d" % k, r.text, 50 + k, col, red)
		_t("price%d" % k, str(r.price), 62 + k, col, red)
	_t("cat_title", TABS[tab_index], 74, WHITE)
	_t("items", "Items", 75)
	_t("cost", "Cost", 76)
	_t("sort", "Sort", 80)
	_t("sort_label", sort_label(), 77, WHITE)   # widget 77 (MN-shop-11): white arrab, the current sort label

# label of the current sort ("" for the default record order, the mode name, "By Type" for every weapon-type key)
func sort_label() -> String:
	if sort_mode < 0:
		return ""
	return Grimoire.SORT_NAME[sort_mode] if sort_mode < 3 else "By Type"

func _wrap(text: String, width: float) -> Array:
	var f: Font = arrab if arrab else ThemeDB.fallback_font
	var out := []
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" "):
			var t := word if line == "" else line + " " + word
			if MenuList.text_width(f, t, 32, 1.0, -1.6) > width and line != "":
				out.append(line)
				line = word
			else:
				line = t
		out.append(line)
	return out

func _draw_widget(w: Dictionary) -> void:
	var f: Font = font if w.style == 0 else arrab
	if f == null:
		f = ThemeDB.fallback_font
	var px := 38 if w.style == 0 else 32
	var sc := Vector2(w.sx, w.sy)
	var at := Vector2(w.x, w.y)
	if w.align == 2:
		at.x -= MenuList.text_width(f, w.text, px, sc.x, w.track) - w.track
	if w.red:
		MenuList.draw_text(canvas, f, at, w.text, px, BLACK, sc, w.track, w.align == 1)
		MenuList.draw_text(canvas, f, at + Vector2(-1, -1), w.text, px, w.col, sc, w.track, w.align == 1)
	else:
		MenuList.draw_text(canvas, f, at, w.text, px, w.col, sc, w.track, w.align == 1)

func _draw_page() -> void:
	for w in widgets:
		_draw_widget(w)
	ButtonPrompts.draw_glyph(canvas, &"menu_ok", Rect2(Vector2(401.33, 648.67), Vector2(GLYPH_PX, GLYPH_PX)))   # legend glyph cells (0x82437530), own size
	ButtonPrompts.draw_glyph(canvas, &"menu_cancel", Rect2(Vector2(561.33, 648.67), Vector2(GLYPH_PX, GLYPH_PX)))
	mk_up.enabled = false
	mk_down.enabled = false
	if mode != Mode.LIST:
		return
	ButtonPrompts.draw_glyph(canvas, &"menu_x", Rect2(Vector2(844.0, 616.67), Vector2(GLYPH_PX, GLYPH_PX)))   # X cell of "Sort" (widget 1320, 962 -> 880, 641.33): text - (36, 24.67), INFERRED (the exe cell position is unread)
	_draw_item_icon()
	var n := list.rows.size()
	mk_up.enabled = list.top > 0
	mk_down.enabled = n > ROWS_SHOWN and list.top < n - ROWS_SHOWN

# the cursor item's icon (MN-shop-11, 0x823c9448 cell): 16 x 16 sheet tile drawn 48 px = 32 at (346.67, 530) while the list is not empty
func item_icon_rect() -> Rect2:
	return Rect2(Vector2(346.67, 530.0), Vector2(GLYPH_PX, GLYPH_PX))

func _draw_item_icon() -> void:
	var id := current_id()
	if id == 0:
		return
	if not _item_icons.has(id):   # keep the texture alive: the canvas only holds its RID
		_item_icons[id] = Pickup.icon_texture(id)
	var t: Texture2D = _item_icons[id]
	if t != null:
		canvas.draw_texture_rect(t, item_icon_rect(), false)

# equip words with `id` in its slot, for the "after" stats (a two-hander fills both hands)
func words_for(id: int) -> Dictionary:
	var d := ItemDef.of(id)
	if d.kind == ItemDef.KIND_WEAPON:
		return {0: id, 1: id} if d.weapon_two_handed() else {0: id}
	if d.kind == ItemDef.KIND_GUARD and GUARD_SLOT.has(d.guard_class()):
		return {int(GUARD_SLOT[d.guard_class()]): id}
	return {}
