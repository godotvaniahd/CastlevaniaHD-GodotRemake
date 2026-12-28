# Window Settings (page 0x16; ctor 0x823f4c50, input 0x823f5108, update 0x823f5988, draw 0x823f5b00; docs/menus/window-settings.md
# MN-window-settings-1..7, CONFIRMED unless tagged). From the Settings list (page 0x38) and the Grimoire's settings row.
#   - pictures p_ui_equip0 153 / 154 at (464, 144) / (1168, 144); title "Window Settings" 12/36 mlscv 1.5 (table `window_settings`) centred at (816, 202)
#   - two columns (Selection Windows 16/327 at x 496, Display Windows 16/328 at x 1232): Window Frame Color R / G / B, Window BG Color R / G / B,
#     Window Transparency (values 0..100 right-aligned at x 1080 / 1810), Defaults; Done only on the left. arrab 1.5, red copies at - (1, 1) (table) on the
#     cursor row (label + value)
#   - bars x 606 / 1342, length 354 (R orange, G green, B light blue, transparency purple); marker pairs at x 575 / 981 and 1310 / 1716, animated on
#     the row being edited, a change pulses the side of its direction
#   - preview windows from p_ui_win0 (13 x 4 tiles of 16 px): BG pieces tinted with the column's BG word (alpha = transparency), frame pieces with
#     its frame word; they follow every edit at once
#   - legend OK 16/287 / Back 16/294 at (1354, 1010) / (1594, 1010)
# Input: browse (up / down wrap inside a column, left / right switch column) / edit (left / right +-1 with the 500 / 50 ms repeat, wrap on a fresh
# press only; A keeps the four words in the options, B restores them). Defaults writes that column's two words at once. Done / B leave through
# the save message when a word differs from the copy taken at open (never in a stage).
class_name WindowSettings extends MenuFrame
signal closed(changed: bool)
const K := 2.0 / 3.0
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const EQUIP := "res://assets/ui/opd_menu/p_ui_equip0"
const WIN := GameWindow.FRAMES_DIR
const EDIT_RATE_MS := 50.0                       # repeat object +0x1c in edit mode
const BAR_Y := [353.0, 401.0, 449.0, 634.0, 682.0, 730.0, 841.0]
const MARK_Y := [337.0, 385.0, 433.0, 618.0, 666.0, 714.0, 825.0]
const BAR_X := [606.0, 1342.0]
const BAR_LEN := 354.0
const MARK_X := [[575.0, 981.0], [1310.0, 1716.0]]
const BAR_COLORS := [0xff6900ff, 0x8ab53eff, 0x91b7d1ff, 0xff6900ff, 0x8ab53eff, 0x91b7d1ff, 0xbf85deff]
# pen (nib) per cursor row 0..16 (anchor widget + offset)
const PEN := [Vector2(524, 353), Vector2(524, 401), Vector2(524, 449), Vector2(524, 634), Vector2(524, 682), Vector2(524, 730), Vector2(540, 841),
	Vector2(624, 906), Vector2(624, 982),
	Vector2(1260, 353), Vector2(1260, 401), Vector2(1260, 449), Vector2(1260, 634), Vector2(1260, 682), Vector2(1260, 730), Vector2(1276, 841),
	Vector2(1360, 906)]
const DEFAULTS_ROW := [7, 16]
const DONE_ROW := 8
const PREVIEW_AT := [Vector2(687, 472), Vector2(1423, 472)]
var save: SaveData
var in_stage := false
var row := 0                                       # +0x1bc
var editing := false                               # +0x1c0
var words: Array = [0, 0, 0, 0]                    # page words, save order: 0 sel frame, 1 sel BG, 2 disp frame, 3 disp BG
var _open_copy: Array = []                         # +0x1d0 (options at page open)
var deco := Control.new()
var gauges := Control.new()
var preview := Control.new()
var pen: AnimatedSprite2D = null
var markers: Array = []                            # 14 [left, right] MenuMarker pairs: column 0 rows 0..6, column 1 rows 0..6
var table: MenuWidgetTable
var _gtex := {}
var _leaving := false

static func create(p_save: SaveData, p_in_stage := false) -> WindowSettings:
	var w := WindowSettings.new()
	w.save = p_save
	w.in_stage = p_in_stage
	return w

func _ready() -> void:
	super()
	if save == null:
		save = SaveData.current()
	table = MenuWidgetTable.load_page("window_settings")
	words = options_words()
	_open_copy = words.duplicate()
	list.visible = false
	list.set_active(false)
	_picture(153, Vector2(464, 144))
	_picture(154, Vector2(1168, 144))
	set_buttons([["A", GameText.get_text(16, 287, "OK"), Vector2(1354.0 * K - 24.0, 1010.0 * K - 10.0)], ["B", GameText.get_text(16, 294, "Back"), Vector2(1594.0 * K - 24.0, 1010.0 * K - 10.0)]])
	legend_size = 25
	for c in [preview, deco, gauges]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(c)
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if FileAccess.file_exists(WIN + "/object.json"):
		preview.material = OpdLoader.make_material(WIN)
	preview.draw.connect(_draw_preview)
	deco.draw.connect(_draw_deco)
	gauges.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if FileAccess.file_exists(GUID + "/object.json"):
		gauges.material = OpdLoader.make_material(GUID)
	gauges.draw.connect(_draw_gauges)
	for col in 2:
		for r in 7:
			markers.append(MenuMarker.pair(Vector2(MARK_X[col][0], MARK_Y[r]) * K, Vector2(MARK_X[col][1], MARK_Y[r]) * K, root, true, false))
	pen = MenuList.make_pen(root)
	_refresh()

func _exit_tree() -> void:
	MenuInput.rate_override = -1.0

func _picture(frame: int, at: Vector2) -> void:   # as Sound Settings' 155 / 156 (order 1.2, under the texts)
	var path := EQUIP + "/frames/%03d.png" % frame
	if not ResourceLoader.exists(path):
		return
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture = load(path)
	var o := Vector2.ZERO   # + the OPD origin (153: (16, 128), 154: (48, 128); capture menus_window_01: the boxes start under the headers)
	if FileAccess.file_exists(EQUIP + "/object.json"):
		r.material = OpdLoader.make_material(EQUIP)
		var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EQUIP + "/object.json")).frames[frame]
		o = Vector2(fr.get("ox", 0), fr.get("oy", 0))
	r.position = (at + o) * K
	r.size = r.texture.get_size() * K
	root.add_child(r)
	root.move_child(r, list.get_index())

# ---- words and values (MN-window-settings-4)
func options_words() -> Array:
	var out := []
	for i in 4:
		out.append(save._r32(SaveData.O_WINDOW_COLORS + 4 * i))
	return out

func _write_options(idx: Array) -> void:
	for i in idx:
		save._w32(SaveData.O_WINDOW_COLORS + 4 * i, words[i])

static func column_of(r: int) -> int:
	return 0 if r <= DONE_ROW else 1

static func local_of(r: int) -> int:   # 0..6 colour rows, 7 Defaults, 8 Done (left only)
	return r if r <= DONE_ROW else (r - 9 if r < 16 else 7)

# (word index, byte 0 R .. 3 A) edited by a colour row; transparency edits the BG word's alpha only
static func target_of(r: int) -> Array:
	var c := column_of(r)
	var l := local_of(r)
	if l <= 2:
		return [2 * c, l]
	if l <= 5:
		return [2 * c + 1, l - 3]
	return [2 * c + 1, 3]

static func byte_of(word: int, b: int) -> int:
	return (word >> (24 - 8 * b)) & 0xff

static func to_value(byte: int) -> int:     # 0x823f6ca0
	return byte * 100 / 255

static func to_byte(v: int) -> int:         # 0x823f6d60 ceil table
	return (v * 255 + 99) / 100

func value_of(col: int, l: int) -> int:
	var t := target_of(l if col == 0 else l + 9)
	return to_value(byte_of(words[t[0]], t[1]))

func set_value(r: int, v: int) -> void:
	var t := target_of(r)
	var sh: int = 24 - 8 * int(t[1])
	words[t[0]] = (int(words[t[0]]) & ~(0xff << sh) & 0xffffffff) | (to_byte(v) << sh)

static func word_color(w: int) -> Color:
	return Color8((w >> 24) & 0xff, (w >> 16) & 0xff, (w >> 8) & 0xff, w & 0xff)

# ---- hint (MN-window-settings-5)
static func hint_text(r: int) -> String:
	var l := local_of(r)
	if r == DONE_ROW:
		return GameText.get_text(12, 180, "Accept these settings and exit.")
	if l <= 2:
		return GameText.get_text(12, 4, "Adjust the window frame color.")
	if l <= 5:
		return GameText.get_text(12, 3, "Adjust the window background color.")
	if l == 6:
		return GameText.get_text(12, 7, "Adjust window transparency.")
	return GameText.get_text(12, 181, "Restore the default settings.")

# ---- input (MN-window-settings-3)
func handle(a: String, fresh := true) -> void:
	if _leaving:
		return
	if editing:
		match a:
			"menu_left", "menu_right": step(-1 if a == "menu_left" else 1, fresh)
			"menu_ok":
				_write_options([0, 1, 2, 3])
				_end_edit()
				MenuList.sfx(MenuList.SE_OK)
			"menu_cancel":
				words = options_words()
				_end_edit()
				MenuList.sfx(MenuList.SE_CANCEL)
		_refresh()
		return
	match a:
		"menu_up", "menu_down":
			var c := column_of(row)
			var n := 9 if c == 0 else 8
			var base := 0 if c == 0 else 9
			row = base + posmod(row - base + (-1 if a == "menu_up" else 1), n)
			MenuList.pen_idle(pen)
			MenuList.sfx(MenuList.SE_MOVE)
		"menu_left", "menu_right":
			row = 16 if row == DONE_ROW else (row + 9 if row < DONE_ROW else row - 9)
			MenuList.pen_idle(pen)
			MenuList.sfx(MenuList.SE_MOVE)
		"menu_ok":
			if row in DEFAULTS_ROW:
				defaults(column_of(row))
				MenuList.pen_check(pen, 2.0)
				MenuList.sfx(MenuList.SE_OK)
			elif row == DONE_ROW:
				MenuList.sfx(MenuList.SE_OK)
				_pen_check()
				leave()
			else:
				editing = true
				MenuInput.rate_override = EDIT_RATE_MS
				_set_animated(row, true)
				_pen_check()
				MenuList.sfx(MenuList.SE_OK)
		"menu_cancel":
			MenuList.sfx(MenuList.SE_CANCEL)
			leave()
	_refresh()

func _end_edit() -> void:
	editing = false
	MenuInput.rate_override = -1.0
	_set_animated(row, false)
	MenuList.pen_idle(pen)

## left / right in edit mode; `fresh` = a new press (a held repeat stops at the ends)
func step(dir: int, fresh := true) -> void:
	var t := target_of(row)
	var old := to_value(byte_of(words[t[0]], t[1]))
	var v := old + dir
	if v > 100:
		v = 0 if fresh else 100
	elif v < 0:
		v = 100 if fresh else 0
	if v == old:
		return
	set_value(row, v)
	var m := _marker_pair(row)
	if not m.is_empty():
		m[1 if v > old else 0].pulse_t = MenuMarker.PULSE_TIME   # the fresh wrap 100 -> 0 pulses the left one
	MenuList.sfx(2)
	_refresh()

func defaults(col: int) -> void:   # the column's two words into the page and the options at once
	words[2 * col] = SaveData.DEFAULT_WINDOW_COLORS[2 * col]
	words[2 * col + 1] = SaveData.DEFAULT_WINDOW_COLORS[2 * col + 1]
	_write_options([2 * col, 2 * col + 1])
	_refresh()

func changed() -> bool:
	return options_words() != _open_copy

func leave() -> void:
	if _leaving:
		return
	_leaving = true
	MenuInput.rate_override = -1.0
	var c := changed()
	if c and not in_stage:
		await SaveMessage.save(self)
	MenuList.sfx(MenuList.SE_PAGE)
	closed.emit(c)
	queue_free()

func _pen_check() -> void:
	MenuList.pen_check(pen)

func _marker_pair(r: int) -> Array:
	var l := local_of(r)
	if l > 6 or markers.is_empty():
		return []
	return markers[column_of(r) * 7 + l]

func _set_animated(r: int, on: bool) -> void:
	for m in _marker_pair(r):
		m.animated = on
		if m.sprite.sprite_frames != null:
			m.sprite.play("a%03d" % MenuMarker.anim_id(m.kind, on))

func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	var a := MenuInput.action_of(e)
	if a in ["menu_up", "menu_down", "menu_left", "menu_right", "menu_ok", "menu_cancel"]:
		get_viewport().set_input_as_handled()
		handle(a, not MenuInput.is_repeat(e))

func _refresh() -> void:
	hint_label.text = hint_text(row)
	if pen != null:
		pen.position = PEN[row] * K
	preview.queue_redraw()
	deco.queue_redraw()
	gauges.queue_redraw()

func _cached(p: String) -> Texture2D:
	if not _gtex.has(p):
		_gtex[p] = load(p) if ResourceLoader.exists(p) else null
	return _gtex[p]

# ---- drawing (every static widget from the exe table `window_settings`, MN-window-settings-8; column 1 = column 0 + 36 widgets)
const COL_W := 36
func _w(col: int, i: int, s: String, red := false) -> void:   # widget i of column col (black) + its red copy (table order: 3 on, 1 on for the transparency pair, Defaults 2 / 1, Done 2)
	table.draw(deco, i + COL_W * col, s)
	if red:
		var d := 3
		if i == 29 or i == 32:
			d = 1
		elif i == 34:
			d = 2 - col
		elif i == 35:
			d = 2
		table.draw(deco, i + COL_W * col + d, s, MenuWidgetTable.RED)

static func label_widget(l: int) -> int:   # colour row 0..5 -> label widget (column 0)
	return 4 + l if l < 3 else 17 + l - 3

static func value_widget(l: int) -> int:   # row 0..6 -> value widget (column 0)
	return 10 + l if l < 3 else (23 + l - 3 if l < 6 else 32)

func _draw_deco() -> void:
	table.draw(deco, 1, table.text(1))
	for col in 2:
		var cur := local_of(row) if column_of(row) == col else -1
		var b := 2 + COL_W * col   # the column's first widget (2 / 38)
		table.draw(deco, b, table.text(b))
		table.draw(deco, 3 + COL_W * col, table.text(3))
		table.draw(deco, 16 + COL_W * col, table.text(16))
		_w(col, 29, table.text(29), cur == 6)
		for l in 7:
			if l < 6:
				_w(col, label_widget(l), table.text(label_widget(l)), cur == l)
			_w(col, value_widget(l), str(value_of(col, l)), cur == l)
		_w(col, 34, table.text(34), cur == 7)
	_w(0, 35, table.text(35), row == DONE_ROW)
	for col in 2:
		for l in 7:
			var at := Vector2(BAR_X[col], BAR_Y[l])
			GuidFrame.BookGauge.draw_fill(deco, at, BAR_LEN, value_of(col, l) / 100.0, word_color(BAR_COLORS[l]))

func _draw_gauges() -> void:
	var track := _cached(GUID + "/frames/008.png")
	var head := _cached(GUID + "/frames/012.png")
	for col in 2:
		for l in 7:
			var at := Vector2(BAR_X[col], BAR_Y[l])
			GuidFrame.BookGauge.draw_art(gauges, at, BAR_LEN, value_of(col, l) / 100.0, track, head)

# 0x823f6788: [BG id, frame id (-1 none), count] runs per tile row
static func preview_rows(col: int) -> Array:
	if col == 0:
		var mid := [[36, 26, 1], [41, -1, 11], [37, 27, 1]]
		return [[[31, 21, 1], [35, 25, 11], [32, 22, 1]], mid, mid, [[33, 23, 1], [38, 28, 5], [40, 30, 1], [38, 28, 5], [34, 24, 1]]]
	var m2 := [[15, 5, 1], [20, -1, 11], [16, 6, 1]]
	return [[[10, 0, 1], [14, 4, 11], [11, 1, 1]], m2, m2, [[12, 2, 1], [17, 7, 5], [19, 9, 1], [17, 7, 5], [13, 3, 1]]]

func _tile(id: int, at: Vector2, tint: Color) -> void:
	var tex := _cached(WIN + "/frames/%03d.png" % id)
	if tex != null:   # frame origin (-8, -8) at the tile centre
		preview.draw_texture_rect(tex, Rect2((at - Vector2(8, 8)) * K, tex.get_size() * K), false, tint)

func _draw_preview() -> void:
	for col in 2:
		var bg := word_color(words[2 * col + 1])
		var fr := word_color(words[2 * col])
		for pass_i in 2:   # BG pieces (order 1.2) under the frame pieces (1.3)
			var rows := preview_rows(col)
			for r in rows.size():
				var c := 0
				for run in rows[r]:
					for k in int(run[2]):
						var at: Vector2 = PREVIEW_AT[col] + Vector2(16 * c, 16 * r)
						if pass_i == 0:
							_tile(run[0], at, bg)
						elif run[1] >= 0:
							_tile(run[1], at, fr)
						c += 1
