# Menu list widget: rows with the pen cursor, greyed rows the cursor skips, scrolling with a scrollbar, wrap-around, menu sounds.
# Row = {text, enabled (default true), value (any), hint}. The selected row is red, greyed rows are grey (MENU_REFERENCE.md "Shared frame").
# Cursor (exe 0x823DC9A0, shared by 44 menus): data/opd/menu/p_pen2.opd, anim 0 "pen2" looped while idle (the gold nib nudges
# right), anim 1 "check" once on confirm (the pen draws a red check mark, 0x823DCA50); the next screen opens when it ends.
# Sounds: menu sound table 0x823DC270 (SE_KINDS below). Move = kind 1, A = kind 4 then kind 6 when the check ends, B = kind 0 + 6.
# Font: menu text style 0 = mlscv in the English build (0x82370628: styles 0..2 + 3 when the language is not Japanese).
class_name MenuList extends Control
signal moved(index: int)
signal confirmed(index: int)
signal cancelled
signal refused(index: int)    # confirm on a row the owner refuses (SE kind 3, no pen check)
signal tab(dir: int)            # LB = -1, RB = +1
signal button(action: String)   # menu_x, menu_y, menu_lt, menu_rt
# 0x823DC270 kind -> cue (kind 4 plays kind 1 first)
const SE_KINDS := ["SE_SYS_CANSEL", "SE_SYS_CURSOL2", "SE_SYS_CURSOL", "SE_SYS_NG", "SE_SYS_OK2", "SE_SYS_OK1", "SE_SYS_PAGE", "SE_SYS_POPUP", "SE_SYS_OK2", "SE_SYS_NET_LOGON"]
const SE_CANCEL := 0
const SE_MOVE := 1
const SE_NG := 3
const SE_OK := 4
const SE_PAGE := 6
const SE_POPUP := 7
const SE_START := 5             # SE_SYS_OK1 only (solo lobby Start the Game, exe kind 5)
const PEN_DIR := "res://assets/ui/opd_menu/p_pen2"
const OPD_SCALE := Vector2(2.0 / 3.0, 2.0 / 3.0)   # menu OPD art has its own size in the exe's 1080-line menu space; the pages are laid out at 720 lines
const FONT_PATH := "res://assets/ui/fonts/mlscv.fnt"
var rows: Array = []
var index := 0
var top := 0
var visible_rows := 9
var row_h := 48.0               # main menu row pitch measured on menus_main_01.jpg (INFERRED, by eye)
var wrap := true
var text_dy := 0.0              # shifts the row text and pen inside a row (chapter select draws stats below the name)
var active := true
var cursor_only := false        # an active list that only moves the cursor (menu_up / menu_down + SE kind 1): the pause menu while its panel slides (0x825aca38 runs before the state check)
var dim_when_inactive := false  # an inactive list draws its cursor row black (the lobby preview page next to the focused list)
var check_on_confirm := true    # book-page lists: pen check before `confirmed`; off for popups
var font_size := 38             # mlscv native size (bitmap font)
var font: Font = null
var text_x := 44.0              # row text x inside the list
var text_scale := Vector2.ONE   # horizontal / vertical glyph scale (main menu 0.9 x 1.0, MN-main-menu-1)
var tracking := 0.0             # extra px after every glyph (main menu -2.88)
var red_offset := Vector2.ZERO  # non-zero: the cursor row is a black text with a red copy at this offset (exe widgets 1..9 / 10..18)
var middle_scroll := false      # exe Select Character: the window scrolls when the cursor leaves the middle row (top = cursor - 1)
var scroll_down_row := 1        # middle_scroll: moving down scrolls when the old cursor is at or below top + this row (shop list 7)
var scroll_up_row := 1          # middle_scroll: moving up scrolls when the old cursor is at or above top + this row (Select Character 1, Select a Chapter 0)
var tab_se := SE_PAGE           # LB / RB sound kind (-1 = none: the screen plays its own)
var wrap_fresh_only := false    # the wrap past either end happens only on a fresh press, not on a held repeat
var cancel_se := true            # B plays kind 0 (off where B does nothing: the lobby left lists before Ready)
var inactive_check := false     # an inactive list keeps its pen as the check mark (the lobby left list while the right list is used, or under its popup)
var cancel_page_se := true      # B plays kind 6 after kind 0 (off where B only steps back inside a page: shop catalog)
var check_page_se := true       # play kind 6 when the pen check ends (off where the confirm opens a popup, not a page)
var pen_dy := 0.0              # extra pen y offset (solo lobby nib sits 2 px below the row centre)
var pen_x := 28.0               # pen nib x inside the list (Grimoire slot pages put icons between the pen and the text)
var draw_enabled := true        # off: the owner draws the rows itself (pause menu), the list only keeps cursor, input and sounds
var use_pen := true             # off: no p_pen2 nib (the owner draws its own pen)
var pen: AnimatedSprite2D = null
var bone: BoneScroll = null     # skull scrollbar (shown only when the rows do not fit)
var bone_y := 0.0                  # bone track offset from the list top (px)
var bone_len := -1.0                # bone track length (px); -1 = the visible rows
var pen_hold := 0.0             # > 0 while the pen holds its check pose after an equip (reset after 2.0 s, 0x823e8d60 pen +0x14)
var _check_t := -1.0            # > 0 while the check animation runs (input ignored)

static var record := false      # tests: log every kind played
static var recorded: Array = []

static func sfx(kind: int) -> void:
	if record:
		recorded.append(kind)
	if kind == SE_OK:
		sfx(SE_MOVE)
	SePlayer.play_cue(SE_KINDS[clampi(kind, 0, SE_KINDS.size() - 1)])

func _init() -> void:
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	if font == null and ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH)
	if use_pen and FileAccess.file_exists(PEN_DIR + "/object.json"):
		pen = AnimatedSprite2D.new()
		pen.sprite_frames = OpdLoader.load_object(PEN_DIR)
		pen.sprite_frames.set_animation_loop("a001", false)
		OpdLoader.exact_loop(pen.sprite_frames, "a000")
		pen.material = OpdLoader.make_material(PEN_DIR)
		pen.centered = false
		pen.scale = OPD_SCALE   # about the nib tip (OPD origin)
		pen.frame_changed.connect(_pen_offset)
		pen.animation_changed.connect(_pen_offset)
		add_child(pen)
		pen.play("a000")
	_place_pen()

func _pen_offset() -> void:
	var offs: Array = pen.sprite_frames.get_meta("offsets")[pen.animation]
	pen.offset = offs[mini(pen.frame, offs.size() - 1)]

# the nib tip (OPD origin) sits just left of the row text (INFERRED placement)
func _place_pen() -> void:
	if pen:
		pen.visible = (active or inactive_check) and is_enabled(index) and index >= top and index < top + visible_rows
		if not active and inactive_check and pen.animation != "a001":
			pen.play("a001")   # the check mark stays (the animation does not loop)
		elif active and pen.animation == "a001" and _check_t <= 0.0 and pen_hold <= 0.0:
			pen.play("a000")
		pen.position = Vector2(pen_x + _row_dx(index), row_y(index) + row_h * 0.5 + text_dy + pen_dy)

# per-row x shift ("dx": Sound Settings Defaults / Done sit right of the other rows) and tracking ("track")
func _row_dx(i: int) -> float:
	return float(rows[i].get("dx", 0.0)) if i >= 0 and i < rows.size() else 0.0

# y of row i inside the list; a row with "gap" (px) leaves that much room above it (the lobby separator before Start the Game)
func row_y(i: int) -> float:
	var y := (i - top) * row_h
	for k in range(top, i + 1):
		y += float(rows[k].get("gap", 0.0)) if k < rows.size() else 0.0
	return y

func set_rows(r: Array, keep_index := false) -> void:
	rows = r
	if not keep_index:
		index = 0
		top = 0
	index = clampi(index, 0, maxi(rows.size() - 1, 0))
	if not is_enabled(index):
		index = _step(index, 1, true)
	_scroll()
	_place_pen()
	queue_redraw()

func set_active(on: bool) -> void:
	active = on
	_place_pen()
	queue_redraw()

func is_enabled(i: int) -> bool:
	return i >= 0 and i < rows.size() and bool(rows[i].get("enabled", true))

func current() -> Dictionary:
	return rows[index] if index >= 0 and index < rows.size() else {}

func busy() -> bool:
	return _check_t > 0.0

func _enabled_count() -> int:
	var n := 0
	for i in rows.size():
		n += int(is_enabled(i))
	return n

# next enabled row from i in direction d (stays on i when there is none)
func _step(i: int, d: int, allow_wrap: bool) -> int:
	var n := rows.size()
	var j := i
	for _k in n:
		j += d
		if j < 0 or j >= n:
			if not allow_wrap:
				return i
			j = (j + n) % n
		if is_enabled(j):
			return j
	return i

func _scroll() -> void:
	if middle_scroll:
		top = clampi(top, 0, maxi(rows.size() - visible_rows, 0))
		return
	if index < top:
		top = index
	elif index >= top + visible_rows:
		top = index - visible_rows + 1
	top = clampi(top, 0, maxi(rows.size() - visible_rows, 0))

func move(d: int, fresh := true) -> void:
	if _enabled_count() <= 1:
		return
	var old := index
	var n := rows.size()
	var wraps := old + d < 0 or old + d >= n
	if wraps and wrap_fresh_only and not fresh:
		return
	var j := _step(index, d, wrap)
	if j != index:
		index = j
		if middle_scroll:
			var last_top := maxi(n - visible_rows, 0)
			if wraps:
				top = last_top if d < 0 else 0
			elif d < 0:
				if old <= top + scroll_up_row and top > 0:
					top -= 1
			elif old >= top + scroll_down_row and n > visible_rows and top < last_top:
				top += 1
		else:
			_scroll()
		_place_pen()
		if pen_hold > 0.0:   # 0x823dc940 with every pen move
			pen_hold = 0.0
			pen.play("a000")
		sfx(SE_MOVE)
		moved.emit(index)
		queue_redraw()

func confirm() -> void:
	if not is_enabled(index) or bool(rows[index].get("refuse", false)):   # "refuse": the owner's rule says no (shop: gold short / at the cap): kind 3, no pen check
		sfx(SE_NG)
		refused.emit(index)
		return
	var kind := int(rows[index].get("confirm_se", SE_OK))   # per-row confirm sound kind (Start the Game = 5; -1 = none)
	if not check_on_confirm or bool(rows[index].get("no_check", false)):   # "no_check": this row acts at once (Help & Options Controls overlay)
		if kind >= 0:
			sfx(kind)
		confirmed.emit(index)
		return
	if kind >= 0:
		sfx(kind)
	_check_t = _check_time()
	if pen:
		pen.play("a001")

# a free-standing p_pen2 nib (pages with several pens: Sound Settings slot / song pens, Camera Settings); null when the art is missing.
# The node position = the nib tip (OPD origin); "a000" idle, "a001" the check once.
static func make_pen(parent: Node) -> AnimatedSprite2D:
	if not FileAccess.file_exists(PEN_DIR + "/object.json"):
		return null
	var p := AnimatedSprite2D.new()
	p.sprite_frames = OpdLoader.load_object(PEN_DIR)
	p.sprite_frames.set_animation_loop("a001", false)
	OpdLoader.exact_loop(p.sprite_frames, "a000")
	p.material = OpdLoader.make_material(PEN_DIR)
	p.centered = false
	p.scale = OPD_SCALE
	var upd := func():
		var offs: Array = p.sprite_frames.get_meta("offsets")[p.animation]
		p.offset = offs[mini(p.frame, offs.size() - 1)]
	p.frame_changed.connect(upd)
	p.animation_changed.connect(upd)
	parent.add_child(p)
	p.play("a000")
	return p

# 0x823dca50(hold) on a pen whose page stays: the check mark; `hold` < 0 = it stays until pen_idle, else it ends `hold` s after its animation (0x823dcb20).
static func pen_check(p: AnimatedSprite2D, hold := -1.0) -> void:
	if p == null:
		return
	pen_idle(p)
	p.play("a001")
	if hold >= 0.0:
		var t := p.create_tween()
		t.tween_callback(pen_idle.bind(p)).set_delay(_frames_time(p) + hold)
		p.set_meta("check_end", t)

# 0x823dc940: the idle nib (every pen move, and the return to the pen's own list).
static func pen_idle(p: AnimatedSprite2D) -> void:
	if p == null:
		return
	var t = p.get_meta("check_end") if p.has_meta("check_end") else null   # a null default counts as "none given" and the engine reports an error
	if t != null:
		(t as Tween).kill()
		p.remove_meta("check_end")
	if p.animation != &"a000":
		p.play("a000")

static func _frames_time(p: AnimatedSprite2D) -> float:
	var t := 0.0
	for i in p.sprite_frames.get_frame_count("a001"):
		t += p.sprite_frames.get_frame_duration("a001", i)
	return t / 60.0

# "check" anim length: the sum of its step durations at 60 ticks/s (13 ticks)
func _check_time() -> float:
	if pen == null:
		return 13.0 / 60.0
	return _frames_time(pen)

# the list's own pen: the check, then idle `hold` s after its animation (Defaults rows, equipment list: 2.0 s) or at the next cursor move
func pen_check_hold(hold: float) -> void:
	if pen:
		pen.play("a001")
		pen_hold = _check_time() + hold

func _process(delta: float) -> void:
	if pen_hold > 0.0:
		pen_hold -= delta
		if pen_hold <= 0.0 and pen:
			pen.play("a000")
	if _check_t > 0.0:
		_check_t -= delta
		if _check_t <= 0.0:
			_check_t = -1.0
			if pen:
				pen.play("a000")
			if check_page_se and not rows[index].has("no_page_se"):   # "no_page_se": the row opens no page (the lobby's Invite to Team moves the cursor right)
				sfx(SE_PAGE)
			confirmed.emit(index)

# One menu action (also used by the tests); returns true when the list used it.
func handle(action: String, fresh := true) -> bool:
	if not active or busy():
		return false
	if cursor_only and action != "menu_up" and action != "menu_down":
		return false
	match action:
		"menu_up":
			move(-1, fresh)
		"menu_down":
			move(1, fresh)
		"menu_ok":
			confirm()
		"menu_cancel":
			if cancel_se:
				sfx(SE_CANCEL)
			if check_on_confirm and cancel_page_se:
				sfx(SE_PAGE)
			cancelled.emit()
		"menu_lb":
			if tab_se >= 0:
				sfx(tab_se)
			tab.emit(-1)
		"menu_rb":
			if tab_se >= 0:
				sfx(tab_se)
			tab.emit(1)
		"menu_x", "menu_y", "menu_lt", "menu_rt":
			button.emit(action)
		_:
			return false
	return true

func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var a := MenuInput.action_of(e)
	if a == "":
		return
	# handle() can tear this list out of the tree in the same call (e.g. RB on a compendium spread opens a
	# new spread and frees the old one), leaving get_viewport() null -- capture it first, then guard. (V 2026-12-08)
	var vp := get_viewport()
	if handle(a, not MenuInput.is_repeat(e)) and vp != null and is_instance_valid(vp):
		vp.set_input_as_handled()

# ---- the exe's second text engine 0x82370bf0 (popup cards, notice boxes, prompts and speech bubbles, phrase wheel, colour picker, player card, controls page): the pen moves by the
# letter's INK width (the advance field only for a blank) plus half its left bearing, and the ink starts at the pen. The fonts keep both: the .fnt rect is the ink with a 1 px border.
static func ink_of(f: Font, px: int, code: int) -> Vector2:   # x = ink width, y = left bearing, in font pixels
	var ff := f as FontFile
	if ff == null:
		return Vector2(-1, 0)
	var sz := Vector2i(px, 0)
	var g := ff.get_glyph_index(px, code, 0)
	return Vector2(ff.get_glyph_size(0, sz, g).x - 2.0, ff.get_glyph_offset(0, sz, g).x + 1.0)

static func mesh_advance(f: Font, px: int, ch: String) -> float:
	var ink := ink_of(f, px, ch.unicode_at(0))
	if ink.x < 0.0:
		return f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return (ink.x if ink.x >= 1.0 else f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + float(int(ink.y * 0.5))

static func mesh_width(f: Font, txt: String, px: int, scale_x := 1.0) -> float:
	var w := 0.0
	for ch in txt:
		w += mesh_advance(f, px, ch)
	return w * scale_x

static func draw_mesh_text(c: CanvasItem, f: Font, at: Vector2, txt: String, px: int, col: Color, gscale := Vector2.ONE, centre := false) -> void:
	c.draw_set_transform(Vector2(at.x - (mesh_width(f, txt, px, gscale.x) * 0.5 if centre else 0.0), at.y), 0.0, gscale)
	var x := 0.0
	for ch in txt:
		c.draw_string(f, Vector2(x - maxf(ink_of(f, px, ch.unicode_at(0)).y, -4.0), 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		x += mesh_advance(f, px, ch)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ---- the menu text engine (0x82637810 / 0x82635000): the pen moves by (advance field + spacing) x text scale; spacing +0x44 is a whole number of font pixels, 1 unless a page sets it
const DEFAULT_SPACING := 1.0
static func text_width(f: Font, txt: String, px: int, scale_x := 1.0, track := 0.0) -> float:
	var w := 0.0
	for k in txt.length():
		w += f.get_string_size(txt[k], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * scale_x + track
	return w

static func draw_text(c: CanvasItem, f: Font, at: Vector2, txt: String, px: int, col: Color, gscale := Vector2.ONE, track := 0.0, centre := false) -> void:
	var x0 := at.x - (text_width(f, txt, px, gscale.x, track) - track) * 0.5 if centre else at.x
	c.draw_set_transform(Vector2(x0, at.y), 0.0, gscale)
	var x := 0.0
	for k in txt.length():
		c.draw_string(f, Vector2(x, 0), txt[k], HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		x += f.get_string_size(txt[k], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track / gscale.x
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	if not draw_enabled:
		return
	var f: Font = font if font else ThemeDB.fallback_font
	for k in visible_rows:
		var i := top + k
		if i >= rows.size():
			break
		var y := row_y(i)
		var col := Color(0.1, 0.07, 0.05)
		var on_cursor := false
		if not is_enabled(i):
			col = rows[i].get("dcolor", Color(0.5, 0.45, 0.4))   # per-row greyed colour (Grimoire Martial Arts 96 grey)
		elif i == index and (active or not dim_when_inactive):
			col = rows[i].get("red", Color(0.75, 0.05, 0.05))   # per-row cursor copy colour (Grimoire trial rows grey)
			on_cursor = true
		elif rows[i].has("color"):
			col = rows[i].color
		if rows[i].get("over", false) and is_enabled(i):   # a copy drawn over the row and over the red cursor copy (equipment list, sort chooser: widget 61 after 60)
			col = rows[i].color
			on_cursor = true
		var base := y + row_h * 0.5 + font_size * 0.35 + text_dy
		var txt := str(rows[i].get("text", ""))
		var tx := text_x + _row_dx(i)
		var trk := float(rows[i].get("track", tracking))
		if text_scale != Vector2.ONE or tracking != 0.0 or red_offset != Vector2.ZERO or rows[i].has("track"):
			if red_offset != Vector2.ZERO and on_cursor:
				MenuList.draw_text(self, f, Vector2(tx, base), txt, font_size, Color(0.1, 0.07, 0.05), text_scale, trk)
				MenuList.draw_text(self, f, Vector2(tx, base) + red_offset, txt, font_size, col, text_scale, trk)
			else:
				MenuList.draw_text(self, f, Vector2(tx, base), txt, font_size, col, text_scale, trk)
		else:
			draw_string(f, Vector2(text_x, base), txt, HORIZONTAL_ALIGNMENT_LEFT, size.x - 60, font_size, col)
		if rows[i].has("right"):   # right-aligned column (shop cost)
			draw_string(f, Vector2(0, base), str(rows[i].right), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24, font_size, col)
		if i == index and active and pen == null:   # stand-in when the pen asset is missing
			var c := Vector2(20, y + row_h * 0.5 + text_dy)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -9), c + Vector2(9, 0), c + Vector2(-9, 9)]), Color(0.9, 0.7, 0.1))
	if rows.size() > visible_rows:   # scrollbar (bone with a skull thumb, BoneScroll; plain bar when the art is missing)
		var h := visible_rows * row_h
		if bone == null and BoneScroll.available():
			bone = BoneScroll.new()
			add_child(bone)
		if bone != null:
			bone.position = Vector2(size.x - 18.0, bone_y)
			bone.layout(h if bone_len < 0.0 else bone_len, rows.size(), visible_rows, top)
		else:
			draw_rect(Rect2(size.x - 8, 0, 4, h), Color(0.3, 0.2, 0.1, 0.5))
			var th := h * visible_rows / float(rows.size())
			draw_rect(Rect2(size.x - 8, (h - th) * top / float(maxi(rows.size() - visible_rows, 1)), 4, th), Color(0.6, 0.15, 0.1))
	elif bone != null:
		bone.visible = false
