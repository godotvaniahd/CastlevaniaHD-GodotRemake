# In-stage pause menu (Start, class 0x825ab0b0, docs/menus/pause.md): the game is NOT paused; opening sets the local player's menu
# mode to 1 (GameInput.menu_mode, 0x82448160) so input goes to this list. Rows (table 0x82103864): Resume Game, Help & Options,
# Achievements, Leaderboards, Download Content, Exit Game. The panel opens / closes with a progress p (+0x6c) at 12 / s (1/12 s,
# 0x825abb20); every element's y offset from the screen centre follows p. Layout = exe 1080p x 2/3 (docs/menus/pause.md "Layout").
# Input only when fully open. B or Start closes (SE kind 0, menu mode 0 at the first frame of the close). Row 5 asks "Any unsaved
# data will be lost. Are you sure?" (0x825ab918); Yes -> `exit_game` (stage result -3). Rows 2..4 behave as signed out
# (DECISIONS: no Xbox services): Achievements SE kind 3, Leaderboards / Download Content the "must sign in" box. Help & Options: SE kind 4,
# the panel shrinks at 24 / s (0x821cba90, state 5) to p = 0, then the in-stage book opens on page 0x34 (`HelpOptions`, state 6); when that
# book closes the panel grows back at 24 / s and takes input again (help-options.md).
class_name PauseMenu extends CanvasLayer
signal resume
signal exit_game
signal late_row_chosen            # Remember the selection even when multiplayer keeps the first pen.
enum State { OPENING, OPEN, CLOSING, BOOK_OUT, BOOK, BOOK_IN }
const ROWS := ["Resume Game", "Help & Options", "Achievements", "Leaderboards", "Download Content", "Exit Game"]
const EXIT_TEXT := "Any unsaved data will be lost. Are you sure?"
const SIGN_IN_TEXT := "You must sign in to Xbox LIVE\nto choose this mode."
const MENU_DIR := "res://assets/ui/opd_menu/p_ui_menu0"
const FONT_STYLE0 := "res://assets/ui/fonts/mlscv.fnt"
const FONT_STYLE2 := "res://assets/ui/fonts/garricob.fnt"
const K := 2.0 / 3.0                          # 1080p -> 720p
const OPEN_RATE := 12.0                       # p per second (0x821bf80c)
const BOOK_RATE := 24.0                       # p per second while the panel makes way for the book (0x821cba90)
const HALF_H := 149.33                        # panel half height at p = 1 (224 x 2/3)
const PANEL_X := 384.0
const PANEL_W := 512.0
const PANEL_COLOR := Color(0, 0, 0, 192.0 / 255.0)
const ROW_X := 426.67
const ROW_PX := 38.0 * 0.8                    # 30.4 px: text scale fields (+0x3c / +0x40) count in the 720-line text space, only positions are x 2/3 (capture menus_pause_01)
const RED_OFFSET := Vector2(-0.67, -0.67)
const PEN_HIDE := 21.33                       # the pen hides while 149.33 p <= 21.33 (32 x 2/3)
const GLYPH_A := Vector2(506.67, 0.0)         # x centres (y = 360 + 109.33 p)
const GLYPH_B := Vector2(677.33, 0.0)
const LEGEND_X := [522.67, 693.33]
const ANIM_CORNER_UL := "a000"
const ANIM_CORNER_DR := "a002"
const ANIM_PEN := ["a004", "a005", "a006"]
var list := MenuList.new()
var popup: MenuPopup = null
var book: HelpOptions = null
var state := State.OPENING
var p := 0.0
var pen_broken := false
var multiplayer_pen := false
var stage_over := false     # opened after the stage result: the first update of the open state closes it (0x825ab6a8: stage flag bit 0x40 clear)
var panel := ColorRect.new()
var rows_ctl := Control.new()
var legend := Control.new()
var corner_ul: AnimatedSprite2D = null
var corner_dr: AnimatedSprite2D = null
var pen: AnimatedSprite2D = null
var font0: Font = null
var font2: Font = null

# --- layout helpers (720p; p = progress) ---
static func half_h(pp: float) -> float:
	return HALF_H * pp

static func row_baseline(r: int, pp: float) -> float:     # white row text bottom: 360 + (32 r - 85.33) p
	return 360.0 + (32.0 * r - 85.33) * pp

static func pen_y(r: int, pp: float) -> float:            # 360 + (32 r - 96) p
	return 360.0 + (32.0 * r - 96.0) * pp

static func legend_baseline(pp: float) -> float:          # "OK" / "Back" text bottom: 360 + 117.33 p
	return 360.0 + 117.33 * pp

static func glyph_center_y(pp: float) -> float:           # 360 + 109.33 p
	return 360.0 + 109.33 * pp

## Multiplayer keeps the initial pen across row changes and subsequent menu opens.
static func pen_anim(row: int, broken: bool, multiplayer: bool) -> String:
	if multiplayer:
		return ANIM_PEN[0]
	if broken:
		return ANIM_PEN[2]
	return ANIM_PEN[0] if row < 2 else ANIM_PEN[1]

# p_ui_menu0 sprite (corners, pens): scale 2/3, the frame origin offset from object.json applied per frame
static func menu_sprite(anim: String, dir := MENU_DIR) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = OpdLoader.load_object(dir)
	s.material = OpdLoader.make_material(dir)
	s.centered = false
	s.scale = Vector2(K, K)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var upd := func():
		var offs: Array = s.sprite_frames.get_meta("offsets")[s.animation]
		s.offset = offs[mini(s.frame, offs.size() - 1)]
	s.frame_changed.connect(upd)
	s.animation_changed.connect(upd)
	OpdLoader.exact_loop(s.sprite_frames, anim)
	s.play(anim)
	upd.call()
	return s

func _ready() -> void:
	layer = 29
	if ResourceLoader.exists(FONT_STYLE0):
		font0 = load(FONT_STYLE0)
	if ResourceLoader.exists(FONT_STYLE2):
		font2 = load(FONT_STYLE2)
	panel.color = PANEL_COLOR
	add_child(panel)
	if FileAccess.file_exists(MENU_DIR + "/object.json"):
		corner_ul = menu_sprite(ANIM_CORNER_UL)
		corner_dr = menu_sprite(ANIM_CORNER_DR)
		pen = menu_sprite(pen_anim(0, pen_broken, multiplayer_pen))
		add_child(corner_ul)
		add_child(corner_dr)
		add_child(pen)
	rows_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows_ctl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the scaled font
	rows_ctl.draw.connect(_draw_rows)
	add_child(rows_ctl)
	legend.set_anchors_preset(Control.PRESET_FULL_RECT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	legend.draw.connect(_draw_legend)
	ButtonPrompts.bind_redraw(legend)
	add_child(legend)
	# the list only keeps the cursor, wrap, input and move sounds; this class draws the rows and the pen
	list.draw_enabled = false
	list.use_pen = false
	list.check_on_confirm = false
	list.visible_rows = ROWS.size()
	list.cursor_only = true   # the cursor works from the first frame of the slide; A / B / Start only when fully open (PS3-pause-1)
	var rows: Array = []
	for t in ROWS:
		rows.append({"text": t})
	rows[0]["confirm_se"] = MenuList.SE_CANCEL   # Resume: SE kind 0
	rows[1]["confirm_se"] = MenuList.SE_OK       # Help & Options: kind 4, then the book
	rows[2]["confirm_se"] = MenuList.SE_NG       # signed out
	rows[3]["confirm_se"] = -1                   # popup only
	rows[4]["confirm_se"] = MenuList.SE_NG       # popup + kind 3
	list.set_rows(rows)
	list.confirmed.connect(_on_confirm)
	list.moved.connect(func(_i: int): _update_pen())
	list.cancelled.connect(close)
	add_child(list)
	GameInput.menu_mode = 1
	MenuList.sfx(MenuList.SE_POPUP)
	_apply()

func _process(dt: float) -> void:
	advance(dt)

# one step of the open / close slide (0x825abb20): p += 12 dt to 1 (then input works), p -= 12 dt to 0 (then the object goes)
func advance(dt: float) -> void:
	match state:
		State.OPENING:
			p = minf(p + OPEN_RATE * dt, 1.0)
			if p >= 1.0 - 1e-6:
				p = 1.0
				state = State.OPEN
				if popup == null:
					list.cursor_only = false
		State.OPEN when stage_over:
			close()
		State.CLOSING:
			p = maxf(p - OPEN_RATE * dt, 0.0)
			if p <= 0.0:
				queue_free()
				return
		State.BOOK_OUT:
			p = maxf(p - BOOK_RATE * dt, 0.0)
			if p <= 0.0:
				state = State.BOOK
				list.set_active(false)   # state 6: no cursor
				_open_book()
		State.BOOK_IN:
			p = minf(p + BOOK_RATE * dt, 1.0)
			if p >= 1.0 - 1e-6:
				p = 1.0
				state = State.OPEN
				list.set_active(true)
				list.cursor_only = false
	_apply()

func is_open() -> bool:
	return state == State.OPEN

func _update_pen() -> void:
	if pen != null:
		var a := pen_anim(list.index, pen_broken, multiplayer_pen)
		if pen.animation != a:
			pen.play(a)
	_apply()

func pen_visible() -> bool:
	return half_h(p) > PEN_HIDE

# positions / alpha follow p
func _apply() -> void:
	var h := half_h(p)
	panel.position = Vector2(PANEL_X, 360.0 - h)
	panel.size = Vector2(PANEL_W, 2.0 * h)
	if corner_ul != null:
		corner_ul.position = Vector2(PANEL_X, 360.0 - h)
		corner_dr.position = Vector2(PANEL_X + PANEL_W, 360.0 + h)
		corner_ul.modulate.a = p
		corner_dr.modulate.a = p
	if pen != null:
		pen.position = Vector2(ROW_X, pen_y(list.index, p))
		pen.visible = pen_visible()
	rows_ctl.queue_redraw()
	legend.queue_redraw()

func _on_confirm(i: int) -> void:
	if i >= 2 and not pen_broken:
		pen_broken = true
		late_row_chosen.emit()
		_update_pen()
	match i:
		0: close()
		3, 4:
			popup = MenuPopup.ask(self, SIGN_IN_TEXT, list, true)
			popup.answered.connect(func(_yes: bool): popup = null)
		5:
			popup = MenuPopup.ask(self, EXIT_TEXT, list)
			popup.answered.connect(func(yes: bool):
				popup = null
				if yes:
					exit_game.emit())
		1:
			list.cursor_only = true
			state = State.BOOK_OUT
		_: pass   # 2: the sound only (see the header)

# Help & Options in a stage (page 0x34 in the stage book); B there closes the book, then the panel comes back
func _open_book() -> void:
	book = HelpOptions.create(SaveData.current(), true)
	book.closed.connect(func():
		book.queue_free()
		book = null
		if state == State.BOOK:
			state = State.BOOK_IN)
	add_child(book)

# Close: menu mode 0 at the first frame (input returns to the player while the panel shrinks), then p -> 0. The sound (kind 0) is
# played by the caller: the Resume row / B through the list, Start in _unhandled_input.
func close() -> void:
	if state == State.CLOSING:
		return
	GameInput.menu_mode = 0
	state = State.CLOSING
	list.cursor_only = true
	resume.emit()

func _unhandled_input(e: InputEvent) -> void:
	if state != State.OPEN or popup != null:
		return
	if e.is_action_pressed("pause"):   # Start closes from any row (0x825ab6a8)
		MenuList.sfx(MenuList.SE_CANCEL)
		close()
		get_viewport().set_input_as_handled()

func _draw_rows() -> void:
	var f: Font = font0 if font0 else ThemeDB.fallback_font
	var sc := Vector2(ROW_PX / 38.0, ROW_PX / 38.0)
	for r in ROWS.size():
		var at := Vector2(ROW_X, row_baseline(r, p))
		MenuList.draw_text(rows_ctl, f, at, ROWS[r], 38, Color.WHITE, sc, MenuList.DEFAULT_SPACING * sc.x)
		if r == list.index:   # red copy at (-1, -1) x 2/3, only on the cursor row
			MenuList.draw_text(rows_ctl, f, at + RED_OFFSET, ROWS[r], 38, Color(1, 0, 0), sc, MenuList.DEFAULT_SPACING * sc.x)

static func legend_scale() -> Vector2:
	return Vector2(0.8, 0.8)

func _draw_legend() -> void:
	var h := 16.0 * p
	var cy := glyph_center_y(p)
	ButtonPrompts.draw_glyph(legend, &"menu_ok", Rect2(Vector2(GLYPH_A.x - 16.0, cy - h), Vector2(32.0, 2.0 * h)))
	ButtonPrompts.draw_glyph(legend, &"menu_cancel", Rect2(Vector2(GLYPH_B.x - 16.0, cy - h), Vector2(32.0, 2.0 * h)))
	var f: Font = font2 if font2 else ThemeDB.fallback_font
	var native := 26.0   # garricob native cell; drawn at scale 0.8 = 20.8 px (MN-pause-7, corrected 2026-12-28)
	var sc := legend_scale()
	for k in 2:
		MenuList.draw_text(legend, f, Vector2(LEGEND_X[k], legend_baseline(p)), "OK" if k == 0 else "Back", int(native), Color.WHITE, sc, MenuList.DEFAULT_SPACING * sc.x)
