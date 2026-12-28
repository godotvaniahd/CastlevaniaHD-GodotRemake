# Results page 0x26 (docs/menus/results.md): a MenuFrame page after the stage. Left page "Results" with the six scores, right page "Clear Time", online also
# "Team Ranking"; legend = the A glyph + "Next". Exe: page class 0x823d9de8 / vtable 0x821e8e8c, widgets + values 0x8241ef18, input 0x8241e600.
# All widget values are the exe's widget table `results` (MenuWidgetTable, 0x8241ef18; 720p = 1080p x 2/3): text bottom = baseline, px = native (mlscv 38 / garricob 26) x scale x 2/3, tracking = v x 0.001 x (36 style 0 mlscv / 24 style 2 garricob) x 2/3.
# A (or, online only, 30.0 s without A) = SE kind 8, then leave with SE kind 6: solo -> `next` (lobby), or `ending` when chapter 6 (00_08) was cleared and someone listens
# (the ending page 0x3e is not built: without a listener `next` goes to the lobby); online -> `next` (team lobby). B and X do nothing (X = Save Film is cut with Replays, DECISIONS).
# Gaps: the "Create save data now?" box (save-popups-notices.md), the shared frame's page picture ids and
# the solo character art = chara_SELnn top-left (774, 222.67) own size x 2/3 (MN-results-7, built).
class_name ResultsScreen extends MenuFrame
signal next
signal ending     # chapter 6 cleared (exe: next page 0x3e); emitted instead of `next` when connected
const ROWS := ["Kill Score", "Gold Score", "Item Score", "Time Bonus", "No Damage Bonus", "Total Score"]
const K := 2.0 / 3.0
const TAG_SHEET := "res://assets/ui/menu/gamertag0.png"
const TAG_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
const TAG_CELL := Vector2(14, 21)
const TAG_COLUMNS := 13
const TAG_FIRST_ROW := 10
const PAGE_PIC_L := Vector2(309.33, 96.0)    # 1080p (464, 144) / (1168, 144)
const PAGE_PIC_R := Vector2(778.67, 96.0)
const PAGE := "results"
const NEXT_W := 25   # "Next" without a film (widget 24 = with a film; Replays are cut)
const GLYPH_AT := Vector2(972.0, 608.0)   # the A cell = the Next label - (54, 37) at 1080p
const GLYPH_PX := 32.0   # the exe draws the 48 px cell at its own size = 32 px at 720p (MN-results-7)
const ART_AT := Vector2(774.0, 222.67)    # solo character art top-left (MN-results-7)
const ART_PATH := "res://assets/ui/menu/chara_SEL%02d.png"   # NN = character id - 1
const FONT2 := "res://assets/ui/fonts/garricob.fnt"
const GARRICOB_PX := 26                      # garricob native cell (0x82370bf0 draws glyphs at font texel size)
const AUTO_ADVANCE := 30.0                   # 0x821bfa84, online only
const SE_NEXT := 8                           # A / timeout: SE_SYS_OK2
const SE_LEAVE := 6                          # SE_SYS_PAGE
const CLEARED_STAGE := "00_08"               # chapter 6: the ending branch (stage `+0x10` == 6 and cleared)
var values: Array = []
var clear_time := -1.0                       # seconds, already min(elapsed, limit); < 0 = not cleared
var others: Array = []                       # the other players' lines [{name, total}] in slot order
var members: Array = []                      # online: every member [{name, total}] (the local player included)
var online := false
var char_id := 0                             # solo character art: chara_SEL(id - 1); 0 = none
var cleared_last_chapter := false
var first_clear := false                     # save +0xfc9 < 2: the Normal chapter 6 clear flag was not set before this stage end (read before the record is written)
var texts: Array = []                        # widgets: {key, text, style, x, y, sx, sy, align, track}; y = baseline (720p)
var elapsed := 0.0
var leaving := false
var sounds: Array = []                       # SE kinds played (tests)
var riffle := PageRiffle.new()
var font2: Font = null
var _tag_sheet: Texture2D
var canvas := Control.new()
var _pages_tex: Array = []
var draw_stats := {}                         # what the last _draw_page drew {art, glyph, names, widgets} (tests)
var _art_tex: Texture2D = null   # kept referenced: a texture loaded inside the draw callback is freed right after it (lobby_screen mesframe)

static func create(s: StageSession) -> ResultsScreen:
	var r := ResultsScreen.new()
	var total := s.total()
	r.values = [s.kill, s.gold, s.item, s.time_bonus, s.no_damage_bonus, total]
	var ct: float = s.clear_time
	if ct >= 0.0:
		var limit: float = s.hud.time_limit if s.hud != null and s.hud.time_limit > 0.0 else 5999.0   # limit <= 0 -> 5999 (0x821df6c8)
		ct = minf(ct, limit)
	r.clear_time = ct
	var slots: Array = s.other_scores.keys()
	slots.sort()
	for k in slots:
		r.others.append(s.other_scores[k])
	r.online = not s.player_names.is_empty() or not s.other_scores.is_empty()
	if r.online:
		var me := {"name": str(s.player_names[s.local_slot]) if s.local_slot < s.player_names.size() else "Player", "total": total}
		r.members = [me] + r.others
	var lp := s.local_player()
	var d = lp.get("def") if lp != null else null
	r.char_id = int(d.char_id) if d != null and d.get("char_id") != null else 0
	r.cleared_last_chapter = s.result == 1 and s.stage_id == CLEARED_STAGE
	r.first_clear = r.cleared_last_chapter and not r.online and not SaveData.sel_hard and not SaveData.current().cleared(SaveData.BASE_CHAPTERS, false)
	return r

# 0..99999 for display (< 0 -> 0, > 99999 -> 99999); format %d
static func clamp_score(v: int) -> int:
	return clampi(v, 0, 99999)

# "%2d:%02d.%02d" of cs = int(t x 100) truncated; < 0 = "--:--.--" (0x821e8430 / 0x821e843c)
static func format_time(t: float) -> String:
	if t < 0.0:
		return "--:--.--"
	var cs := int(t * 100.0)
	return "%2d:%02d.%02d" % [cs / 6000, (cs % 6000) / 100, cs % 100]

# rank text of every entry of a score list sorted high to low: ties share the rank of the first entry with that score (1, 1, 3)
static func ranks(scores: Array) -> Array:
	var out: Array = []
	for k in scores.size():
		var first := k
		for j in k:
			if int(scores[j]) == int(scores[k]):
				first = j
				break
		out.append(first + 1)
	return out

# the sorted online list (score high to low; equal scores keep the roster order: the exe's merge / insertion sort 0x82420d68 is stable;
# the roster order itself, local first, is INFERRED). sort_custom is not stable in Godot, so the original index is the tie break.
func team_entries() -> Array:
	var idx: Array = range(members.size())
	idx.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(members[a].total)
		var sb := int(members[b].total)
		return sa > sb or (sa == sb and a < b))
	return idx.map(func(i: int): return members[i])

func _ready() -> void:
	super()
	layer = 30
	list.visible = false
	list.set_active(false)
	set_buttons([])
	hint_label.text = ""
	font2 = load(FONT2) if ResourceLoader.exists(FONT2) else font
	if online:
		_tag_sheet = load(TAG_SHEET)
	for p in ["res://assets/ui/menu/result_l0.png", "res://assets/ui/menu/result_r0.png" if online else "res://assets/ui/menu/s_result_r0.png"]:   # +0x244 / +0x248 online, +0x24c solo (MN-shared-9)
		_pages_tex.append(load(p) if ResourceLoader.exists(p) else null)
	_build_texts()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_page)
	ButtonPrompts.bind_redraw(canvas)
	root.add_child(canvas)
	book.auto_step = false
	book.set_process(false)   # advance() steps the book
	book.riffle = riffle   # page 0x25 before Results = the shared riffle (base factor 0.8: period 0.1 s, SE kind 6 at each period end, ready at 0.75 s; MN-results-8)
	book.riffle_tex = vp.get_texture()
	riffle.se.connect(func(_k: int):
		sounds.append(MenuList.SE_PAGE)
		MenuList.sfx(MenuList.SE_PAGE))
	advance(0.0)

# widget `i` of the exe table with the page's text (x / y / scale / tracking / align / style from MenuWidgetTable)
func _t(key: String, text: String, i: int) -> void:
	var tb := MenuWidgetTable.load_page(PAGE)
	var p := tb.pos(i)
	var sc := tb.scale_of(i)
	texts.append({"key": key, "text": text, "style": int(tb.at(i).style), "x": p.x, "y": p.y, "sx": sc.x, "sy": sc.y, "align": int(tb.at(i).align), "track": tb.tracking(i)})

func _build_texts() -> void:
	texts.clear()
	_t("Results", "Results", 1)
	for i in 6:
		_t(ROWS[i] + "_label", ROWS[i], 2 + 2 * i)
		_t(ROWS[i], str(clamp_score(int(values[i]))), 3 + 2 * i)
	_t("Clear Time_label", "Clear Time", 14)
	_t("Clear Time", format_time(clear_time), 15)
	if online:
		_t("Team Ranking", "Team Ranking", 16)
		var ent := team_entries()
		var rk := ranks(ent.map(func(e): return int(e.total)))
		for k in mini(ent.size(), 6):
			_t("rank%d" % k, str(rk[k]), 17 + k)
			texts.append({"key": "name%d" % k, "text": str(ent[k].name), "x": 1344.0 * K, "y": (517.0 + 64.0 * k) * K, "book": true})
	_t("Next", "Next", NEXT_W)

# text of a widget (tests / other screens)
func text_of(key: String) -> String:
	for t in texts:
		if t.key == key:
			return t.text
	return ""

func widget(key: String) -> Dictionary:
	for t in texts:
		if t.key == key:
			return t
	return {}

## The book scales the advances by 1.5 at 1080p, cancelling the conversion to 720p.
static func tag_advance(ch: String) -> int:
	match ch:
		"I", "1": return 11
		"i", " ": return 7
		"j": return 10
		"l": return 8
		"r", "t": return 13
	return 14

## Results uses the third colour set. The quad helper insets the UVs again after the metrics lookup.
static func tag_region(index: int) -> Rect2:
	@warning_ignore("integer_division")
	var cell := Vector2(index % TAG_COLUMNS, TAG_FIRST_ROW + index / TAG_COLUMNS)
	return Rect2(cell * TAG_CELL + Vector2.ONE, TAG_CELL - Vector2.ONE * 1.5)

func _draw_tag(text: String, origin: Vector2) -> void:
	draw_tag(canvas, _tag_sheet, text, origin)

## A profile name in the bitmap tag font, black set (`0x823db1d8`); also on the player card.
static func draw_tag(c: CanvasItem, tag_sheet: Texture2D, text: String, origin: Vector2) -> void:
	var at := origin + Vector2.ONE * 0.5
	for ch: String in text:
		var index := TAG_CHARS.find(ch)
		if index >= 0:
			c.draw_texture_rect_region(tag_sheet, Rect2(at, TAG_CELL - Vector2.ONE * 0.5), tag_region(index))
		elif ch != " ":
			# Preserve nickname characters outside the console alphabet.
			var fallback := ThemeDB.fallback_font
			var px := int(TAG_CELL.y)
			c.draw_string(fallback, at + Vector2(0, fallback.get_ascent(px)), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.BLACK)
		at.x += tag_advance(ch)

# draw x of a widget: left edge for align 0, centre for 1, right edge for 2 (as given); the exe y is the baseline
func _draw_widget(t: Dictionary) -> void:
	var f: Font = font if t.style == 0 else font2
	if f == null:
		f = ThemeDB.fallback_font
	var sc := Vector2(t.sx, t.sy)
	var at := Vector2(t.x, t.y)
	var px := native_px(t.style)
	if t.align == 2:
		at.x -= MenuList.text_width(f, t.text, px, sc.x, t.track) - t.track
	MenuList.draw_text(canvas, f, at, t.text, px, Color.BLACK, sc, t.track, t.align == 1)

# native cell of the widget's font (kbf): mlscv (style 0) 38 px, garricob (style 2) 26 px (MN-results-9)
static func native_px(style: int) -> int:
	return 38 if style == 0 else GARRICOB_PX

func text_visible() -> bool:
	return not book.content_hidden()   # the widgets hide while a leaf of the page is between 0.2 and 0.8 (exe `+0x14d`, shared-widgets.md)

func advance(dt: float) -> void:
	elapsed += dt
	book.step(dt)
	if online and not leaving and elapsed > AUTO_ADVANCE:   # the 30 s timer runs online only (state 0)
		_leave()
	canvas.queue_redraw()

func _process(dt: float) -> void:
	advance(dt)

func _draw_page() -> void:
	for k in 2:   # page pictures (the shared frame's ids for page 0x26 are unread: result_l0 / result_r0)
		if _pages_tex.size() > k and _pages_tex[k] != null:
			var tex: Texture2D = _pages_tex[k]
			canvas.draw_texture_rect(tex, Rect2(PAGE_PIC_L if k == 0 else PAGE_PIC_R, tex.get_size() * K), false)
	# draw-prep 0x8241eaf8 (not gated by the flip window): character art, glyph, team names; only draw 0x8241e4b8's widgets hide (PS3-results-4)
	draw_stats = {"art": false, "glyph": false, "names": 0, "widgets": 0}
	var art := art_rect()
	if art.size != Vector2.ZERO:
		canvas.draw_texture_rect(_art_tex, art, false)
		draw_stats.art = true
	ButtonPrompts.draw_glyph(canvas, &"menu_ok", Rect2(GLYPH_AT, Vector2(GLYPH_PX, GLYPH_PX)))   # A glyph cell next to the single "Next"
	draw_stats.glyph = true
	var show := text_visible()
	for t in texts:
		if t.has("book"):
			_draw_tag(t.text, Vector2(t.x, t.y))
			draw_stats.names += 1
		elif show:
			_draw_widget(t)
			draw_stats.widgets += 1

func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A) or (InputMap.has_action("jump") and e.is_action_pressed("jump")):
		_leave()

# A or the online timeout: SE kind 8, the save request (state 2 waits for the save message: "Saving…" popup, 0x823dbc00 / 0x823dbcc0),
# then the page leaves with SE kind 6
func _leave() -> void:
	if leaving:
		return
	leaving = true
	sounds.append(SE_NEXT)
	MenuList.sfx(SE_NEXT)
	await SaveMessage.save(self)
	sounds.append(SE_LEAVE)
	MenuList.sfx(SE_LEAVE)
	if cleared_last_chapter and not online and not ending.get_connections().is_empty():
		ending.emit()
	else:
		next.emit()

# solo character art rect (774, 222.67), own texture size x 2/3 (469.33 x 597.33); empty online / without a character / without the file
func art_rect() -> Rect2:
	if online or char_id < 1 or not ResourceLoader.exists(ART_PATH % (char_id - 1)):
		return Rect2()
	if _art_tex == null or _art_tex.resource_path != ART_PATH % (char_id - 1):
		_art_tex = load(ART_PATH % (char_id - 1))
	return Rect2(ART_AT, _art_tex.get_size() * K)
