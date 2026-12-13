# Chapter page 0x24 (docs/menus/online-results-extras.md, CONFIRMED): the page shown after Loading, before the stage. The book shows the chapter: pictures map2_l (464, 144) / map2_r (1168, 144),
# the chapter map at (1264, 400) with the boss marker (ui_guid00 anim 0) at (1264 + marker x, 400 + marker y), and the three black widgets of assets/json/menus/chapter_page.json:
# difficulty (16/104 "Normal" / 16/103 "Hard"), "Chapter N", the chapter title (y + 20 with two lines). No input; a timer: at 2.0 s the page leaves (page 1, back flag 2: the book closes and the
# stage starts) = `finished`. Online, a member leaving while the page shows puts the box "%s has left the team." (16/372, mesframe at (1216, 808)) up for 1.5 s each.
# INFERRED: the line pitch of a two-line title (the exe moves the widget down 20 px; the pitch is the widget's own: 40 x scale 1.4 at 1080p, last line on the widget's y + 20).
class_name ChapterPage extends MenuFrame
signal finished
const SHOW_TIME := 2.0
const NOTICE_TIME := 1.5          # DAT_821c67c8
const MAP_AT := Vector2(1264, 400)
const MAP_SIZE := Vector2(512, 400)
const GUID_DIR := SoloLobby.GUID_DIR
const MESFRAME := MenuFrame.PAGE_PIC_FILE % "mesframe"
const NOTICE_RECT := Rect2(608, 491, 405, 96)   # (1216, 808) centre, 608 x 144 at 1080p x 2/3
const TITLE_LINE_PITCH := 56.0                  # 1080p, INFERRED
const W_DIFFICULTY := 0
const W_CHAPTER := 1
const W_TITLE := 2
var chapter := 1
var hard := false
var elapsed := 0.0
var notices: Array = []
var notice := ""
var notice_t := 0.0
var sheet := Control.new()
var map := TextureRect.new()
var marker: AnimatedSprite2D = null
var table: MenuWidgetTable
var _mesframe: Texture2D = null
var _fired := false

func _ready() -> void:
	super()
	list.visible = false
	list.set_active(false)
	set_buttons([])
	hint_label.text = ""
	table = MenuWidgetTable.load_page("chapter_page")
	set_page_pictures("map2_l", "map2_r")
	map.texture = SoloLobby.map_texture(chapter)
	map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map.position = MAP_AT * MenuWidgetTable.K
	map.size = MAP_SIZE * MenuWidgetTable.K
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map)
	_make_marker()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_draw_sheet)
	root.add_child(sheet)

func _make_marker() -> void:
	var bm := SoloLobby.boss_marker(chapter)
	if bm == Vector2.INF or not FileAccess.file_exists(GUID_DIR + "/object.json"):
		return
	marker = AnimatedSprite2D.new()
	marker.sprite_frames = OpdLoader.load_object(GUID_DIR)
	marker.material = OpdLoader.make_material(GUID_DIR)
	var offs: Array = marker.sprite_frames.get_meta("offsets")["a000"]
	marker.centered = false
	marker.offset = offs[0]
	marker.scale = Vector2(MenuWidgetTable.K, MenuWidgetTable.K)
	marker.position = map.position + bm * MenuWidgetTable.K
	root.add_child(marker)
	marker.play("a000")

# a member left during the page (the lobby's `member_left`): "%s has left the team." 1.5 s each, one after the other
func member_left(nm: String) -> void:
	notices.append(GameText.get_text(GameText.CAT_MENU, 372, "%s has left the team.") % nm)

func advance(dt: float) -> void:
	elapsed += dt
	if notice == "" and not notices.is_empty():
		notice = notices.pop_front()
		notice_t = NOTICE_TIME
	elif notice != "":
		notice_t -= dt
		if notice_t <= 0.0:
			notice = ""
	if elapsed >= SHOW_TIME and not _fired:
		_fired = true
		finished.emit()
	sheet.queue_redraw()

func _process(dt: float) -> void:
	advance(dt)

func title_lines() -> PackedStringArray:
	return LevelRegistry.title_of(chapter).split("\n")

func _draw_sheet() -> void:
	table.draw(sheet, W_DIFFICULTY, GameText.difficulty(hard), MenuWidgetTable.INK)
	table.draw(sheet, W_CHAPTER, "%s %d" % [GameText.get_text(12, 179, "Chapter"), chapter], MenuWidgetTable.INK)
	var lines := title_lines()
	var y := table.pos(W_TITLE).y
	if lines.size() > 1:
		y += 20.0 * MenuWidgetTable.K
	for k in lines.size():
		var back := lines.size() - 1 - k   # the last line sits on the widget's baseline
		table.draw(sheet, W_TITLE, lines[k], MenuWidgetTable.INK, NAN, y - back * TITLE_LINE_PITCH * MenuWidgetTable.K)
	if notice != "":
		_draw_notice()

func _draw_notice() -> void:
	if _mesframe == null and ResourceLoader.exists(MESFRAME):
		_mesframe = load(MESFRAME)   # kept referenced: a texture loaded inside a draw callback is freed after it
	if _mesframe != null:
		sheet.draw_texture_rect(_mesframe, NOTICE_RECT, false)
	var f: Font = font if font else ThemeDB.fallback_font
	sheet.draw_string(f, Vector2(NOTICE_RECT.position.x, NOTICE_RECT.position.y + 58), notice, HORIZONTAL_ALIGNMENT_CENTER, NOTICE_RECT.size.x, 26, MenuWidgetTable.INK)
