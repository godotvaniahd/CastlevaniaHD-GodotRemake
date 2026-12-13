# Controller Settings (page 0x17, ctor 0x823e6af8, update 0x823e6eb0; docs/menus/controller-settings.md, roadmap M3/17).
# Rows (CONFIRMED): 0-8 the actions Attack 1, Attack 2, Personal Skill, Hunter Skills, Jump, Use item, Back-dash, Confirm action, Display phrases;
# Vibration (left / right toggle, test rumble when switched on); Defaults (the 9 bytes only, SE 4 + pen check); Done. 12 exe rows + ours, wrap, SE 1 on move.
# Ours (DECISIONS.md 2026-11-28): a "Keyboard Settings" row between Defaults and Done opens KeyboardSettings.
# The exe has no slot for it: our bottom rows are tighter, Defaults 912, Keyboard Settings 960, Done 1008 (DECISIONS.md 2026-12-04).
# Input (CONFIRMED, 0x823e6eb0 / 0x823e7c60): on an action row A, B, X, Y, LB, RB, LT, RT or Back assigns that button (swap with the row that had it,
# SE 2); A on Defaults / Done acts, B leaves only from Done (SE 0); B is ignored on Vibration / Defaults. The map lives in the save block and is applied
# at once (Controls.assign_pad); leaving saves only when the 9 bytes or vibration changed, never in a stage (S+0xfc7).
# Right page: controller01.png with the highlight controller01_<button> of the cursor row's button (exe icons 0x3a..0x42 indexed by the map, 0x823e75a8).
# Layout (MN-controller-settings-1..5, assets/json/menus/controller_settings.json via MenuWidgetTable): title (816, 231), rows at x 544 (actions y 336 + 56 k, Vibration 840, Defaults 928 at x 640,
# Done 992), arrab 1.5, tracking -100 x 36, red copy at (-1, -1) on the cursor row; Off / On centred at (976, 840) with a left / right marker pair at (848, 809) / (1072, 809) on the Vibration row;
# the button icon of each action = the equipment slot OPD frame of its mapped button at (944, y - 40); `controller01` at (1264, 448) own size; the cursor starts on Done; hints 12/45 / 181 / 180.
class_name ControllerSettings extends MenuFrame
signal closed(changed: bool)
const K := MenuWidgetTable.K
const INK := Color(0.1, 0.07, 0.05)
const RED := Color(0.75, 0.05, 0.05)
const ROW_VIBRATION := 9
const ROW_DEFAULTS := 10
const ROW_KEYBOARD := 11   # ours
const ROW_DONE := 12
const SE_ASSIGN := 2       # 0x823dc270 kind 2 (SE_SYS_CURSOL)
const BOTTOM_Y := {ROW_DEFAULTS: 912.0, ROW_KEYBOARD: 960.0, ROW_DONE: 1008.0}   # 1080p baselines (ours; exe: Defaults 928, Done 992)
const HINT_KEYBOARD := "Change your keyboard settings."                    # ours
const OVERLAY := {"A": "a", "B": "b", "X": "x", "Y": "y", "LB": "lb", "RB": "rb", "LT": "lt", "RT": "rt", "Back": "bk"}
const PIC_DIR := "res://assets/ui/menu/"
const PIC_AT := Vector2(1264, 448)         # controller picture on the right page, own size
const ICON_X := 944.0
const ICON_DY := -40.0
const ICON_FRAME := [78, 15, 11, 12, 80, 13, 82, 19, 84]   # equipment OPD frame by map value A, B, X, Y, LB, RB, LT, RT, Back (equipment-pages.md, FUN_823e00f8 variant 0, not dimmed)
const ICON_PAL := Grimoire.ICON_PAL
const PEN_OFFSET := Vector2(20, 13)
const W_TITLE := 1
const W_VALUE := 26
const MARKER_L := Vector2(848, 809)
const MARKER_R := Vector2(1072, 809)
var save: SaveData
var in_stage := false
var snapshot := PackedByteArray()     # the 10 bytes (map + vibration) at open: Done compares against them
var pages := Control.new()
var pic := TextureRect.new()
var hilite := TextureRect.new()
var icons: Array = []                 # 9 TextureRects, one per action row
var table: MenuWidgetTable
var markers: Array = []               # Vibration left / right MenuMarker
var keyboard: MenuFrame = null
var _trig_down := {}

static func create(p_save: SaveData, p_in_stage := false) -> ControllerSettings:
	var c := ControllerSettings.new()
	c.save = p_save
	c.in_stage = p_in_stage
	return c

func _init() -> void:
	var rl := RemapList.new()   # replaces the frame's list before _ready builds the page
	rl.page = self
	list.free()
	list = rl

func _ready() -> void:
	super()
	if save == null:
		save = SaveData.current()
	table = MenuWidgetTable.load_page("controller_settings")
	snapshot = save.block.slice(SaveData.O_BUTTONS, SaveData.O_VIBRATION + 1)
	for k in 2:
		var t := hilite if k == 0 else pic   # draw-order keys: highlight 1.0 under the picture 1.1 (MN-controller-settings-11, 0x823e75a8)
		t.position = PIC_AT * K
		t.scale = Vector2(K, K)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(t)
	if ResourceLoader.exists(PIC_DIR + "controller01.png"):
		pic.texture = load(PIC_DIR + "controller01.png")
	pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.draw.connect(_draw_pages)
	root.add_child(pages)
	ButtonPrompts.bind_redraw(pages)
	_make_icons()
	markers = [MenuMarker.make(MenuMarker.LEFT, MARKER_L * K, root, true), MenuMarker.make(MenuMarker.RIGHT, MARKER_R * K, root, true)]
	set_buttons([])   # no legend cells on this page
	var rows := build_rows()
	list.draw_enabled = false
	list.row_h = 56.0 * K
	list.visible_rows = rows.size()
	list.size = Vector2(440, 700)
	var first_x: float = table.at(2).x
	list.position = Vector2((first_x - PEN_OFFSET.x) * K, (row_y(0) - PEN_OFFSET.y) * K - list.row_h * 0.5)
	list.pen_x = 0.0
	var prev := row_y(0) - 56.0
	# Follow the black labels, including Keyboard Settings on the Defaults column.
	for i: int in rows.size():
		rows[i]["dx"] = (float(table.at(widget_of(i)).x) - first_x) * K
		var y: float = row_y(i)
		rows[i]["gap"] = (y - prev - 56.0) * K if absf(y - prev - 56.0) > 0.5 else 0.0   # negative on the 48 px bottom rows
		prev = y
	set_rows(rows)
	list.index = ROW_DONE   # the exe starts on Done
	list._place_pen()
	list.confirmed.connect(_on_confirm)
	_on_moved(list.index)

# 1080p baseline y of row i (actions 2..10 and Vibration 11 of the table; the bottom three = BOTTOM_Y)
func row_y(i: int) -> float:
	return float(BOTTOM_Y[i]) if BOTTOM_Y.has(i) else float(table.at(widget_of(i)).y)

static func widget_of(i: int) -> int:
	return 2 + i if i <= ROW_DEFAULTS else (13 if i == ROW_DONE else 12)

func build_rows() -> Array:
	var r := []
	var action := GameText.get_text(12, 45, "Change your button settings.")
	for i in Controls.PAD_NAMES.size():
		r.append({"text": Controls.PAD_NAMES[i], "hint": action})
	r.append({"text": "Vibration", "hint": action})
	r.append({"text": "Defaults", "hint": GameText.get_text(12, 181, "Restore the default settings.")})
	r.append({"text": "Keyboard Settings", "hint": HINT_KEYBOARD})
	r.append({"text": "Done", "hint": GameText.get_text(12, 180, "Accept these settings and exit.")})
	return r

func _make_icons() -> void:
	for i in 9:
		var r := TextureRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if ResourceLoader.exists(ICON_PAL + "/object.json"):
			r.material = OpdLoader.make_material(ICON_PAL)
		root.add_child(r)
		icons.append(r)
	_update_icons()

func opd_icons() -> bool:   # the equipment slot icons stand in for the glyph column on the Xbox / keyboard layouts; other pads keep their glyph art
	var l := ButtonPrompts.layout
	return (l == ButtonPrompts.Layout.XBOX or l == ButtonPrompts.Layout.KEYBOARD) and ResourceLoader.exists(ICON_PAL + "/frames/%03d.png" % ICON_FRAME[0])

func _update_icons() -> void:
	var m := Controls.pad_map(save)
	for i in icons.size():
		var path := ICON_PAL + "/frames/%03d.png" % ICON_FRAME[m[i]]
		icons[i].visible = opd_icons()
		if icons[i].visible:
			icons[i].texture = load(path)
			icons[i].size = icons[i].texture.get_size() * K
			icons[i].position = Vector2(ICON_X, row_y(i) + ICON_DY) * K

func _on_moved(i: int) -> void:
	super(i)
	_update_hilite()
	for k in markers.size():
		markers[k].visible = i == ROW_VIBRATION
	pages.queue_redraw()

func _update_hilite() -> void:
	var i := list.index
	hilite.texture = null
	if i < Controls.PAD_ACTIONS.size():
		var b: String = Controls.BUTTONS[Controls.pad_map(save)[i]]
		var p: String = PIC_DIR + "controller01_%s.png" % OVERLAY[b]
		if ResourceLoader.exists(p):
			hilite.texture = load(p)

# ---- actions -----------------------------------------------------------------------------------------------------------
func assign(row: int, code: int) -> void:
	Controls.assign_pad(save, row, code)
	MenuList.sfx(SE_ASSIGN)
	_update_hilite()
	_update_icons()
	pages.queue_redraw()

func toggle_vibration(dir := 1) -> void:
	Controls.set_vibration(save, not Controls.vibration(save))
	MenuList.sfx(SE_ASSIGN)
	markers[0 if dir < 0 else 1].pulse()
	pages.queue_redraw()

func defaults() -> void:
	Controls.reset_pad(save)
	MenuList.sfx(MenuList.SE_OK)
	if list.pen != null:   # the pen check plays (0x823dca50) but the page stays
		list.pen.play("a001")
		list.pen.animation_finished.connect(func(): list.pen.play("a000"), CONNECT_ONE_SHOT)
	_update_hilite()
	_update_icons()
	pages.queue_redraw()

func changed() -> bool:
	return save.block.slice(SaveData.O_BUTTONS, SaveData.O_VIBRATION + 1) != snapshot

func _on_confirm(i: int) -> void:
	if i == ROW_KEYBOARD:
		open_keyboard()
	elif i == ROW_DONE:
		leave()

# Done (A after the pen check, or B on the Done row): save when something changed, outside a stage only
func leave() -> void:
	var c := changed()
	if c and not in_stage:
		await SaveMessage.save(self)   # "Saving…" popup (0x823dbcc0)
	MenuList.sfx(MenuList.SE_PAGE)   # the turn: after the save when it ran, else as soon as the pen check / B ends
	closed.emit(c)
	queue_free()

func open_keyboard() -> void:
	var k := KeyboardSettings.new()
	list.set_active(false)
	k.closed.connect(func(_c):
		keyboard = null
		list.set_active(true))
	keyboard = k
	add_child(k)

# raw pad input the list does not see as a menu action: Back (map value 8), and the triggers only on their press edge
func raw_input(e: InputEvent) -> bool:
	if not list.active or list.busy():
		return false
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_BACK:
		if list.index < Controls.PAD_ACTIONS.size():
			assign(list.index, 8)
		return true
	if e is InputEventJoypadMotion and (e.axis == JOY_AXIS_TRIGGER_LEFT or e.axis == JOY_AXIS_TRIGGER_RIGHT):
		var down: bool = e.axis_value > 0.5
		var was := bool(_trig_down.get(e.axis, false))
		_trig_down[e.axis] = down
		if down and not was:
			list.handle("menu_lt" if e.axis == JOY_AXIS_TRIGGER_LEFT else "menu_rt")
		return true
	return false

# ---- drawing -----------------------------------------------------------------------------------------------------------
func _draw_pages() -> void:
	table.draw(pages, W_TITLE, table.text(W_TITLE), INK)
	for i in list.rows.size():
		var w := widget_of(i)
		var on := i == list.index
		table.draw(pages, w, str(list.rows[i].text), INK, NAN, row_y(i) * K, Vector2(-1.0, -1.0) * K if on else Vector2.ZERO)
		if i < Controls.PAD_ACTIONS.size() and not opd_icons():
			draw_button(pages, Controls.BUTTONS[Controls.pad_map(save)[i]], Vector2(ICON_X * K, row_y(i) * K), RED if on else INK)
	table.draw(pages, W_VALUE, GameText.get_text(12, 183 if Controls.vibration(save) else 182, "On" if Controls.vibration(save) else "Off"), INK)

# glyph of a pad button at a text baseline: the convsym character on Xbox (and keyboard: this page is the pad's), our own cell art on other pads
static func draw_button(c: CanvasItem, button: String, at: Vector2, col: Color) -> void:
	var l := ButtonPrompts.layout
	if l == ButtonPrompts.Layout.XBOX or l == ButtonPrompts.Layout.KEYBOARD:
		var cf := ButtonPrompts.convsym()
		var ch: String = ButtonPrompts.XBOX_CHARS.get(button, "")
		if cf != null and ch != "":
			c.draw_string(cf, at + Vector2(0, 2), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
			return
		c.draw_string(ThemeDB.fallback_font, at, button, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
		return
	var g := ButtonPrompts.glyph_for_button(button)
	if g.texture != null:
		var h := 32.0
		var w: float = h * g.region.size.x / maxf(g.region.size.y, 1.0)
		c.draw_texture_rect_region(g.texture, Rect2(at + Vector2(0, -h * 0.8), Vector2(w, h)), g.region)

# The page's list: on the action rows the menu buttons are pad buttons to assign (A = 0 .. RT = 7); Done / Defaults / Vibration as the exe.
class RemapList extends MenuList:
	const CODE := {"menu_ok": 0, "menu_cancel": 1, "menu_x": 2, "menu_y": 3, "menu_lb": 4, "menu_rb": 5, "menu_lt": 6, "menu_rt": 7}
	var page: ControllerSettings = null

	func handle(action: String, fresh := true) -> bool:
		if not active or busy() or page == null:
			return false
		if action == "menu_up" or action == "menu_down":
			return super(action, fresh)
		var row := index
		if row < Controls.PAD_ACTIONS.size():
			if CODE.has(action):
				page.assign(row, int(CODE[action]))
				return true
			return action == "menu_left" or action == "menu_right"
		match row:
			ControllerSettings.ROW_VIBRATION:
				if action == "menu_left" or action == "menu_right":
					page.toggle_vibration(-1 if action == "menu_left" else 1)
			ControllerSettings.ROW_DEFAULTS:
				if action == "menu_ok":
					page.defaults()
			ControllerSettings.ROW_KEYBOARD:
				if action == "menu_ok":
					return super(action, fresh)
			ControllerSettings.ROW_DONE:
				if action == "menu_ok":
					check_page_se = false   # SE 6 comes with the turn, after the save (leave)
					return super(action, fresh)
				if action == "menu_cancel":
					MenuList.sfx(MenuList.SE_CANCEL)
					page.leave()
		return CODE.has(action) or action == "menu_left" or action == "menu_right"

	func _unhandled_input(e: InputEvent) -> void:
		if not is_visible_in_tree():
			return
		if page != null and page.raw_input(e):
			get_viewport().set_input_as_handled()
			return
		super(e)
