# Solo lobby (scene 3 of the root switcher; MENU_REFERENCE.md "Single Player lobby", "Change Characters", "Select a Chapter").
# One MenuFrame with three modes: LOBBY (Change Characters, Select a Chapter, Main Menu, Shop, Start the Game), CHARS (character
# list, Kills and Play Time on the left page; A opens the colour popup) and CHAPTERS (open chapters only, High Score / Best Time of
# the shown difficulty; LB / RB Normal <-> Hard once Chapter 6 is cleared on Normal, LT / RT page). Choices live in the
# SaveData.sel_* statics (original: menu record +0x931 / save +0xfc0..0xfc4); the colour is saved per character (B+0x32c8+id).
# Main Menu opens the Grimoire (M3/05), Shop the Shop (M3/07). Characters without an M2 build are greyed. Card 1 and the colour popup show the
# character's own portrait (g_faceNN, NN = id - 1) and idle sprite (CharacterDef). Gap: Y biography page not built.
class_name SoloLobby extends MenuFrame
signal start_game
signal to_main_menu
signal open_grimoire
signal open_shop
enum Mode { LOBBY, CHARS, CHAPTERS, BIO }
# Level list (number, title, stage id, unlock rule, provenance of the inferred values): LevelDef resources in res://stage/levels/, read by LevelRegistry.
const CHARACTERS := [   # id = character record id (DATA_TABLES.md), playable = Soma, Alucard (M2/06), Jonathan (M2/07), Shanoa (M2/09), Charlotte (M2/08), DLC Julius (M2/15), Richter (M2/16), Simon (M2/19) and Fuma (M2/20); the others with their M2 tasks
	{"id": 1, "name": "Soma Cruz", "short": "Soma", "playable": true, "key": "Soma", "def": "res://characters/soma/soma.tres"},
	{"id": 2, "name": "Alucard", "short": "Alucard", "playable": true, "key": "Alucard", "def": "res://characters/alucard/alucard.tres"},
	{"id": 3, "name": "Jonathan Morris", "short": "Jonathan", "playable": true, "key": "Jonathan", "def": "res://characters/jonathan/jonathan.tres"},
	{"id": 6, "name": "Shanoa", "short": "Shanoa", "playable": true, "key": "Shanoa", "def": "res://characters/shanoa/shanoa.tres"},
	{"id": 7, "name": "Charlotte Aulin", "short": "Charlotte", "playable": true, "key": "Charlotte", "def": "res://characters/charlotte/charlotte.tres"},
	# DLC Julius (M2/15): same placeholder as Richter (unlock rule / position open)
	{"id": 4, "name": "Julius Belmont", "short": "Julius", "playable": true, "key": "Julius", "def": "res://characters/julius/julius.tres"},
	# DLC Richter (M2/16): selectable once built; the DLC unlock rule and list position are open (roadmap "Questions for V"), placeholder: last row, always enabled
	{"id": 5, "name": "Richter Belmont", "short": "Richter", "playable": true, "key": "Richter", "def": "res://characters/richter/richter.tres"},
	# DLC Simon (M2/19): same placeholder as Richter (unlock rule / position open)
	{"id": 10, "name": "Simon Belmont", "short": "Simon", "playable": true, "key": "Simon", "def": "res://characters/simon/simon.tres"},
	# DLC Fuma (M2/20): same placeholder as Richter (unlock rule / position open)
	{"id": 11, "name": "Getsu Fuma", "short": "Fuma", "playable": true, "key": "Fuma", "def": "res://characters/fuma/fuma.tres"},
	# DLC Yoko (M2/18): same placeholder as Richter (unlock rule / position open)
	{"id": 8, "name": "Yoko Belnades", "short": "Yoko", "playable": true, "key": "Yoko", "def": "res://characters/yoko/yoko.tres"},
	# DLC Maria (M2/17): same placeholder as Richter (unlock rule / position open)
	{"id": 9, "name": "Maria Renard", "short": "Maria", "playable": true, "key": "Maria", "def": "res://characters/maria/maria.tres"},
]
const COLOR_COUNT := 8
# Select Character per-character data of the exe record (player_default.def / player_*.def): +0x10 float (feet y of the popup sprites),
# +0x290 idle anim, +0x292 anim played once on the chosen colour, select voice code (VX_<code>_SELECT; ids >= 10 none), biography text index in category 7
# (text_en.json; -1 = Fuma and Simon: the text of their pack, dlc_characters.json).
# Alucard idle: the record says 47, but that number in p_aru_00 is a sword art; Xenia shows him standing (V 2026-12-14), so 0. The mapping of 47 is unread.
const SEL_DATA := {
	1: {"f10": 1, "idle": 0, "sel": 25, "voice": "SOM", "bio": 0}, 2: {"f10": -24, "idle": 0, "sel": 5, "voice": "ALC", "bio": 1},
	3: {"f10": 1, "idle": 0, "sel": 19, "voice": "JON", "bio": 2}, 4: {"f10": 1, "idle": 0, "sel": 25, "voice": "JUL", "bio": 6},
	5: {"f10": -24, "idle": 0, "sel": 38, "voice": "RIC", "bio": 5}, 6: {"f10": 1, "idle": 0, "sel": 17, "voice": "SHA", "bio": 4},
	7: {"f10": 1, "idle": 0, "sel": 17, "voice": "CHA", "bio": 3}, 8: {"f10": 1, "idle": 0, "sel": 22, "voice": "YOK", "bio": 7},
	9: {"f10": -22, "idle": 0, "sel": 38, "voice": "MAR", "bio": 8}, 10: {"f10": 1, "idle": 0, "sel": 0, "voice": "", "bio": -1},
	11: {"f10": 1, "idle": 1, "sel": 0, "voice": "", "bio": -1},
}
const SELECT_UI := "res://assets/ui/opd_menu/p_ui_select0"   # anims 4 = frame waku0, 5 / 6 = arrows
const ARRAB: String = MenuWidgetTable.FONT[1]
const SE_COLOUR_MOVE := 2    # SE_SYS_CURSOL
const SE_COLOUR_OK := 8      # SE_SYS_OK2
# Widget layout = the exe widget tables (MenuWidgetTable, 720p): Select Character 0x82412c48 (`select_character`), Select a Chapter 0x824153b0 (`select_chapter`),
# the lobby 0x8243d358 (`solo_lobby`). Code-set values stay constants: red copy (-1, -1) at 1080p, pen nib offsets (stack values, per page), legend label origin.
const T_LOBBY := "solo_lobby"
const T_CHARS := "select_character"
const T_CHAPTER := "select_chapter"
const RED_COPY := Vector2(-0.67, -0.67)
const PEN_CHARS := Vector2(6.0, 10.0)      # nib = name - (9, 15) at 1080p
const PEN_CHAPTER := Vector2(13.33, 12.67)  # name - (20, 19)
const PEN_LOBBY := Vector2(13.33, 11.33)    # row - (20, 17)
const LEGEND_CELL := Vector2(24.0, 10.0)    # label origin of set_buttons = legend text x - 24, bottom - 10 (25 px legend text)
const CH_MAP_POS := Vector2(842.67, 266.67)
# LB / RB cells beside the difficulty value, Hard unlocked only (0x82415010, CONFIRMED): top-left 1080p (528, 345) / (992, 345), own size x 2/3
const LB_RB_CELLS := [[&"menu_lb", Vector2(352, 230)], [&"menu_rb", Vector2(661.33, 230)]]
const LB_RB_SIZE := Vector2(53.33, 21.33)
# Lobby page pictures (0x8243d108, CONFIRMED): own size, 1080p (464, 368), (464, 800), (1168, 208), (1168, 688)
const LOBBY_PICS := ["matching0", "matching1", "matching1", "matching3"]
const LOBBY_PIC_AT := [Vector2(309.33, 245.33), Vector2(309.33, 533.33), Vector2(778.67, 138.67), Vector2(778.67, 458.67)]
# Right-page chapter title (0x824159e0): garricob, widget 17 scale 1.8 x 2.0, centred at x 1520 x 2/3 (code-placed), bottom 320 x 2/3, +30 x 2/3 with two lines.
const CH_TITLE_X := 1013.33
const CH_TITLE_DROP := 20.0
const CH_TITLE_PX := 26       # garricob cell height (kbf), the native size as mlscv 38 / arrab 32
const CH_TITLE_STEP := 29.0   # garricob line metric (kbf byte 0x0c); as the line pitch INFERRED
const GARRICOB := "res://assets/ui/fonts/garricob.fnt"
static var BIO_TRACK: float = MenuWidgetTable.track_px(-100, 24.0)   # letter spacing -100, style arrab (0x82413c68)
const BIO_PITCH := 30.0      # 720p line pitch of the biography (1080p 45 at scale 1.5)
const POPUP_RECT := Rect2(423.33, 275.33, 744, 276)   # col_card banner (1120 x 416 incl. shadow) at 0.664 = parchment 717 px wide, V's Xenia capture 2026-10-25 (x1.28 from a 1000 px shot)
# Select Character (V capture 2026-10-25): left page = ui_charaF_L0 (banner "Select Character" + frame), three rows of name / Kills / Play Time,
# scrollbar, down arrow; right page = ui_charaF_R0 corners + chara_SELNN art of the cursor row; A OK, B Back on the left page, Y Next on the right.
const CHARS_LIST := Vector2(320, 210)
const CHARS_ROW_H := 122.0
const CHARS_PIC_L := Vector2(309.33, 96.0)
const CHARS_PIC_R := Vector2(778.67, 162.67)
const SEL_ART := "chara_SEL%02d"   # NN = character id - 1
const COLOR_WAIT := 1.0   # A on a colour waits 1.0 s before it is stored (0x82411980)
const INK := Color(0.1, 0.07, 0.05)
var mode := Mode.LOBBY
var left := Control.new()
var cmk_up: MenuMarker
var cmk_down: MenuMarker
var smk_up: MenuMarker
var smk_down: MenuMarker
var stats := Control.new()   # Select Character row stats (under the colour banner, like the list)
var popup_open := false
var popup_sel := 0
var popup_wait := -1.0
var color_char := 1
var _msg: MenuPopup = null
var arrab: Font = null
var garricob: Font = null
var rt_test := -1   # tests: 1 = RT held, 0 = not held, -1 = read the pad
var sel_sprite: AnimatedSprite2D = null   # the chosen colour sprite while its select anim plays
var waku: AnimatedSprite2D = null
var arrows: Array = [null, null]
var bio_char := 1
var _prev_mode := Mode.LOBBY   # mode we came from: the lobby start row follows it (exe 0x8243ce40; MN-solo-lobby-3)
const BASE_TO_CENTER := 13.3   # MenuList baseline = row centre + 0.35 x 38
var boss_icon: AnimatedSprite2D = null   # boss marker on the chapter map: ui_guid00 anim boss_bat (frames bat0-3)
var map := TextureRect.new()
var banner := TextureRect.new()   # colour popup banner (first child of popup_layer)
var popup_layer := Control.new()   # the whole colour popup, flat above the book: inside the page SubViewport the spine meshes warped it (V 2026-12-14)
var popup_text := Control.new()   # popup title, OK / Back and the A / B glyphs
var swatches: Array = []   # colour popup previews (Soma idle, palette k)
var art: Array = []        # page overlay textures of the current mode (matching*, map1_l/r)
const ART_DIR := "res://assets/ui/menu/"
const MAP_DIR := "res://assets/stage00/map00_00.png"   # chapter 1 map (parchment, red rooms)
const GUID_DIR := "res://assets/ui/opd_menu/ui_guid00"
# Boss-room marker per chapter: the stage record's u32 words 2 / 3 (exe table 0x821040f8 / stageNN_def.dat), a point on the 512 x 400 map picture, emitted by
# tools/stagebgm.mjs / rebuild_assets.mjs into stage_bgm.json as `marker` (stages/00_00.md step 11, CONFIRMED data; the lobby draw point is CONFIRMED too (0x82415010: map + marker, ui_guid00 anim 0),
# map point x 2/3 on the 720p map). Vector2.INF = no marker (no record / asset not rebuilt).
static func boss_marker(chapter: int) -> Vector2:
	return StageBgm.marker(LevelRegistry.stage_of(chapter))
static var _map_tex := {}

# Parchment map picture of a chapter (stage_id -> assets/stage<id>/map<id>.png, extracted from mapNN_MM.dds), null when missing.
static func map_texture(chapter: int) -> Texture2D:
	if LevelRegistry.stage_of(chapter) == "":
		return null
	if not _map_tex.has(chapter):
		var id: String = LevelRegistry.stage_of(chapter)
		var p := "res://assets/%s/map%s.png" % ["stage00" if id == "00_00" else "stage" + id, id]
		_map_tex[chapter] = load(p) if ResourceLoader.exists(p) else null
	return _map_tex[chapter]
var grimoire: Grimoire = null
var shop: Shop = null

static func tb(page: String) -> MenuWidgetTable:
	return MenuWidgetTable.load_page(page)

static func cx() -> float:   # left page text centre (lobby widgets 1..4)
	return tb(T_LOBBY).pos(1).x

static func chars_pitch() -> float:   # Select Character row pitch (widgets 2 / 7)
	return tb(T_CHARS).pos(7).y - tb(T_CHARS).pos(2).y

static func ch_pitch() -> float:   # Select a Chapter row pitch (widgets 4 / 9)
	return tb(T_CHAPTER).pos(9).y - tb(T_CHAPTER).pos(4).y

static func ch_track() -> float:   # arrab tracking of the chapter page
	return tb(T_CHAPTER).tracking(5)

func _has_solo_card() -> bool:   # the multiplayer lobby shows the six LobbyCards instead
	return true

func _ready() -> void:
	SoloCard.shown = _has_solo_card()   # 0x8243cad0: 0x82401300(1)
	super()
	MenuMusic.select_group(0)   # BGM_002: the same cue as the main menu keeps playing
	if ResourceLoader.exists(ARRAB):
		arrab = load(ARRAB)
	if ResourceLoader.exists(GARRICOB):
		garricob = load(GARRICOB)
	if not bool(char_info(SaveData.sel_char).get("playable", false)):
		SaveData.sel_char = SaveData.SOMA   # a remembered character that is not playable yet falls back to Soma
	left.set_anchors_preset(Control.PRESET_FULL_RECT)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.draw.connect(_draw_left)
	ButtonPrompts.bind_redraw(left)
	cmk_up = MenuMarker.make(MenuMarker.UP, Vector2(512.67, 272), left)   # Select a Chapter markers (MN-select-character-7 / MN-shared-6)
	cmk_down = MenuMarker.make(MenuMarker.DOWN, Vector2(512.67, 605.33), left)
	stats.set_anchors_preset(Control.PRESET_FULL_RECT)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.draw.connect(_draw_stats)
	smk_up = MenuMarker.make(MenuMarker.UP, Vector2(523.33, 195.33), stats)   # Select Character markers
	smk_down = MenuMarker.make(MenuMarker.DOWN, Vector2(523.33, 595.33), stats)
	root.add_child(stats)
	root.add_child(left)
	_pic(map, MAP_DIR, Rect2(842, 270, 340, 266), root)
	if FileAccess.file_exists(GUID_DIR + "/object.json"):
		boss_icon = AnimatedSprite2D.new()
		boss_icon.sprite_frames = OpdLoader.load_object(GUID_DIR)
		boss_icon.material = OpdLoader.make_material(GUID_DIR)
		var offs: Array = boss_icon.sprite_frames.get_meta("offsets")["a000"]
		boss_icon.centered = false
		boss_icon.offset = offs[0]
		boss_icon.scale = Vector2(2.0 / 3.0, 2.0 / 3.0)   # own size x 2/3 (the 1.2 in f1 is not a scale)
		boss_icon.position = map.position
		boss_icon.visible = false
		root.add_child(boss_icon)
	list.confirmed.connect(_on_confirm)
	list.tab.connect(_on_tab)
	list.button.connect(_on_button)
	back.connect(_on_back)
	popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the page root's filter, which the popup does not inherit
	popup_layer.visible = false
	add_child(popup_layer)   # after the book (MenuFrame._ready), so it draws over both pages
	_pic(banner, ART_DIR + "col_card.png", POPUP_RECT, popup_layer)
	popup_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_text.draw.connect(_draw_popup)
	ButtonPrompts.bind_redraw(popup_text)
	popup_layer.add_child(popup_text)
	_enter(Mode.LOBBY)

# ---- state
static func chapter_rows(save: SaveData, hard: bool) -> Array:
	var rows := []
	for c in LevelRegistry.open_numbers(save, hard):
		rows.append({"text": "Chapter %d" % c, "value": c, "hint": "Select the chapter you want to take on."})
	return rows

func _pic(t: TextureRect, path: String, r: Rect2, parent: Node) -> void:
	if ResourceLoader.exists(path):
		t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = r.position
	t.size = r.size
	parent.add_child(t)

# page overlays for a mode (art drawn above the page paper, below the list)
func _set_art(files: Array, at: Array = [], sc := PAGE_SCALE) -> void:
	for a in art:
		a.queue_free()
	art.clear()
	for k in files.size():
		var path: String = ART_DIR + files[k] + ".png"
		if files[k] == "" or not ResourceLoader.exists(path):
			continue
		var t := TextureRect.new()
		t.texture = load(path)
		t.position = at[k] if k < at.size() else (PAGE_L if k == 0 else PAGE_R)
		t.scale = Vector2(sc, sc)
		root.add_child(t)
		root.move_child(t, list.get_index())
		art.append(t)

func _enter(m: Mode) -> void:
	_prev_mode = mode
	mode = m
	list.text_x = 44.0   # per-mode list styling is reset here; the LOBBY layout sets its own (MN-solo-lobby-1)
	list.text_scale = Vector2.ONE
	list.tracking = 0.0
	list.red_offset = Vector2.ZERO
	list.pen_x = 28.0
	list.pen_dy = 0.0
	list.middle_scroll = false
	list.wrap_fresh_only = false
	list.check_page_se = true
	list.scroll_up_row = 1
	list.tab_se = MenuList.SE_PAGE
	list.bone_y = 0.0
	list.bone_len = -1.0
	list.visible = true
	legend_size = 30
	map.visible = false
	if boss_icon:
		boss_icon.visible = false
	list.row_h = 48.0
	list.text_dy = 0.0
	list.visible_rows = 9
	list.position = Vector2(798, 99)
	list.size = Vector2(420, 520)
	list.font_size = 38
	_set_art([])
	match m:
		Mode.LOBBY:
			_enter_lobby()
		Mode.CHARS:
			_set_art(["ui_charaF_L0", "ui_charaF_R0"], [CHARS_PIC_L, CHARS_PIC_R], 2.0 / 3.0)   # +0x210 / +0x214 at (464, 144) / (1168, 244) (MN-shared-9 / -10)
			# exe widgets 2..17 (MN-select-character-1): names x 362.67 bottoms 260.67 + 120 k, mlscv 0.8 (30.4 px), tracking -0.67, red copy, nib (356.67, bottom - 10)
			var ct := tb(T_CHARS)
			var pitch := chars_pitch()
			list.row_h = pitch
			list.position = Vector2(ct.pos(2).x - list.text_x, ct.pos(2).y - BASE_TO_CENTER - pitch * 0.5)
			list.size = Vector2(417.33, 3 * pitch)
			list.visible_rows = 3
			list.text_scale = ct.scale_of(2)
			list.tracking = ct.tracking(2)
			list.red_offset = RED_COPY
			list.pen_x = ct.pos(2).x - PEN_CHARS.x - list.position.x
			list.pen_dy = BASE_TO_CENTER - PEN_CHARS.y
			list.bone_y = 213.33 - list.position.y   # skull scrollbar at (718, 213.33), 384 long
			list.bone_len = 384.0
			list.middle_scroll = true
			list.wrap_fresh_only = true
			list.check_page_se = false   # A opens the colour popup (no page turn): kind 4 only
			_chars_buttons()
			var rows := []
			var sel := 0
			for i in CHARACTERS.size():
				var c: Dictionary = CHARACTERS[i]
				rows.append({"text": c.name, "enabled": c.playable, "value": c.id, "hint": "Select a character to play as."})
				if c.id == SaveData.sel_char:
					sel = i
			set_rows(rows)
			list.index = sel
			list.top = clampi(sel - 1, 0, maxi(rows.size() - 3, 0))   # exe init: top = clamp(cursor - 1, 0, count - 3)
			list._place_pen()
			_on_moved(sel)
		Mode.CHAPTERS:
			_set_art(["map1_l", "map1_r"])
			# exe widgets 4..17 (MN-select-chapter-1): names x 373.33 bottoms 334.67 + 170.67 k, mlscv 35.47 px, tracking -0.67, red copy, nib (360, bottom - 12.67)
			var pt := tb(T_CHAPTER)
			var pitch := ch_pitch()
			list.row_h = pitch
			list.position = Vector2(pt.pos(4).x - list.text_x, 272.0)
			list.text_dy = pt.pos(4).y - 272.0 - pitch * 0.5 - BASE_TO_CENTER
			list.size = Vector2(384.0, 2 * pitch)
			list.visible_rows = 2
			list.text_scale = pt.scale_of(4)
			list.tracking = pt.tracking(4)
			list.red_offset = RED_COPY
			list.pen_x = pt.pos(4).x - PEN_CHAPTER.x - list.position.x
			list.pen_dy = (pt.pos(4).y - PEN_CHAPTER.y) - (272.0 + pitch * 0.5 + list.text_dy)
			list.bone_y = 288.0 - list.position.y   # skull scrollbar at (695.33, 288), 320 long
			list.bone_len = 320.0
			list.middle_scroll = true
			list.scroll_up_row = 0   # exe: up keeps the cursor on the top row, down on the bottom row while scrolling
			list.wrap_fresh_only = true
			list.tab_se = -1   # LB / RB: kind 2 only, played by _on_tab
			legend_size = 25
			set_buttons([["A", "OK", pt.pos(15) - LEGEND_CELL], ["B", "Back", pt.pos(16) - LEGEND_CELL]], "row_left")   # cells CONFIRMED 0x82415010; no "Difficulty" legend text
			map.position = CH_MAP_POS
			map.size = Vector2(512.0, 400.0) * (2.0 / 3.0)
			_chapter_rows(SaveData.sel_chapter)
	left.queue_redraw()

# The LOBBY mode screen (art, rows, legend). Hook: the online lobby (LobbyScreen) overrides it and the hooks below.
func _enter_lobby() -> void:
	_set_art(LOBBY_PICS, LOBBY_PIC_AT, 2.0 / 3.0)
	# exe widgets 5..14: rows x 842.67, bottoms 297.33 + 47.33 k (Start the Game 534), glyph scale 0.9 x 1.0, tracking -0.67, red copy (-0.67, -0.67), pen nib bottom - 11.33
	var lt := tb(T_LOBBY)
	var pitch := lt.pos(6).y - lt.pos(5).y
	list.row_h = pitch
	list.position = Vector2(lt.pos(5).x - list.text_x, lt.pos(5).y - BASE_TO_CENTER - pitch * 0.5)
	list.size = Vector2(420, 520)
	list.text_scale = lt.scale_of(5)
	list.tracking = lt.tracking(5)
	list.red_offset = RED_COPY
	list.pen_x = lt.pos(5).x - PEN_LOBBY.x - list.position.x
	list.pen_dy = BASE_TO_CENTER - PEN_LOBBY.y
	legend_size = 25
	set_buttons([["A", "OK", lt.pos(15) - LEGEND_CELL], ["B", "Back", lt.pos(16) - LEGEND_CELL]], "row_right")   # cells CONFIRMED 0x8243d108
	set_rows([
		{"text": "Change Characters", "hint": "Select a character to play as.", "id": "chars"},
		{"text": "Select a Chapter", "hint": "Select a chapter to play.", "id": "chapters"},
		{"text": "Main Menu", "hint": "Change equipment and game options.", "id": "grimoire"},
		{"text": "Shop", "hint": "Purchase weapons, armor, and items.", "id": "shop"},
		{"text": "Start the Game", "hint": "Begin playing the selected chapter.", "id": "start", "gap": lt.pos(9).y - lt.pos(8).y - pitch, "confirm_se": MenuList.SE_START},
	])
	list.index = 1 if _prev_mode == Mode.CHAPTERS else 0   # MN-solo-lobby-3: back from Select a Chapter -> row 1, else row 0
	list._place_pen()
	_on_moved(list.index)

func _lobby_confirm(i: int) -> void:
	match list.rows[i].id:
		"chars": turn_page(false, _enter.bind(Mode.CHARS))   # 0x28 -> 0x1e
		"chapters": turn_page(false, _enter.bind(Mode.CHAPTERS))   # -> 0x20
		"grimoire": _open_grimoire()
		"shop": _open_shop()
		"start": _start()

func _lobby_back() -> void:
	to_main_menu.emit()

func _chapter_picked(ch: int) -> void:   # a chapter row confirmed in the CHAPTERS mode
	SaveData.sel_chapter = ch
	turn_page(true, _enter.bind(Mode.LOBBY))

func _char_picked() -> void:   # the colour popup was confirmed (character and colour stored)
	turn_page(true, _enter.bind(Mode.LOBBY))   # V (Xenia): picking a character returns to the Single Player menu

# Left page text of the exe widgets 1..4 (720p; every text drawn at the native 38 px with scale = px / 38; y = text bottom used as the baseline)
func lobby_left_items() -> Array:
	var title := LevelRegistry.title_of(SaveData.sel_chapter)
	var lines := title.split("\n")
	var lt := tb(T_LOBBY)
	var ty := lt.pos(4).y + (13.33 if lines.size() > 1 else 0.0)   # exe: y + 20 (1080p) with more than one line
	var items := [
		{"text": "Single Player", "y": lt.pos(1).y, "scale": lt.scale_of(1), "tracking": lt.tracking(1)},
		{"text": GameText.difficulty(SaveData.sel_hard), "y": lt.pos(2).y, "scale": lt.scale_of(2), "tracking": lt.tracking(2)},
		{"text": "Chapter %d" % SaveData.sel_chapter, "y": lt.pos(3).y, "scale": lt.scale_of(3), "tracking": lt.tracking(3)},
	]
	var step := LobbyLayout.TITLE_LINE_PITCH * LobbyLayout.K
	for k in lines.size():   # bottom-anchored: the last line sits on ty, earlier lines above it
		items.append({"text": lines[k], "y": ty - step * (lines.size() - 1 - k), "scale": lt.scale_of(4), "tracking": lt.tracking(4)})
	return items

func _draw_lobby_left(c: Control, f: Font) -> void:   # "Single Player" banner, difficulty, chapter label and title centred on the page scroll
	for it in lobby_left_items():
		MenuList.draw_text(c, f, Vector2(cx(), it.y), it.text, 38, INK, it.scale, it.tracking, true)

func _chapter_rows(select: int) -> void:
	var rows := chapter_rows(SaveData.current(), SaveData.sel_hard)
	set_rows(rows)
	for i in rows.size():
		if rows[i].value == select:
			list.index = i
			break
	list.top = clampi(list.index, 0, maxi(rows.size() - list.visible_rows, 0))   # exe init: top = cursor (cursor - 1 when it is the last)
	list._place_pen()
	_on_moved(list.index)

func _on_moved(i: int) -> void:
	super(i)
	if mode == Mode.CHARS and i < list.rows.size():
		_sel_art(int(list.rows[i].value))
	left.queue_redraw()
	stats.queue_redraw()

func _chars_buttons() -> void:   # widgets 18..20: OK / Back left, Next right; cells at text - (36, 24.67), CONFIRMED 0x824125f0
	legend_size = 25
	var ct := tb(T_CHARS)
	set_buttons([["A", "OK", ct.pos(18) - LEGEND_CELL], ["B", "Back", ct.pos(19) - LEGEND_CELL], ["Y", "Next", ct.pos(20) - LEGEND_CELL]])

func _sel_art(char_id: int) -> void:   # right-page artwork of the cursor character (third overlay of the CHARS mode)
	var path: String = ART_DIR + SEL_ART % (char_id - 1) + ".png"
	if art.size() < 2 or not ResourceLoader.exists(path):
		return
	if art.size() < 3:
		var t := TextureRect.new()
		t.position = CHARS_PIC_R   # the character art: top-left (1168, 244) own size, above ui_charaF_R0 (MN-shared-10)
		t.scale = Vector2(2.0 / 3.0, 2.0 / 3.0)
		root.add_child(t)
		root.move_child(t, list.get_index())
		art.append(t)
	art[2].texture = load(path)

func _on_confirm(i: int) -> void:
	match mode:
		Mode.LOBBY:
			_lobby_confirm(i)
		Mode.CHARS:
			_open_color(int(list.rows[i].value))
		Mode.CHAPTERS:
			_chapter_picked(int(list.rows[i].value))

# Main Menu = the Grimoire (M3/05): a second MenuFrame on top; B on its top list closes it (and saves if the equipment changed).
func _open_grimoire() -> void:
	open_grimoire.emit()
	grimoire = Grimoire.create(SaveData.current(), false, Callable(), SaveData.sel_char)
	list.set_active(false)
	grimoire.closed.connect(func(_changed: bool):
		grimoire = null
		list.set_active(true))
	add_child(grimoire)

# Shop (M3/07): a MenuFrame on top; Exit Shop saves only after a trade.
func _open_shop() -> void:
	open_shop.emit()
	shop = Shop.create(SaveData.current(), SaveData.sel_char)
	list.set_active(false)
	shop.closed.connect(func(_traded: bool):
		shop = null
		list.set_active(true))
	add_child(shop)

func _on_back() -> void:
	if popup_open or grimoire != null or shop != null or mode == Mode.BIO:
		return
	if mode == Mode.LOBBY:
		_lobby_back()
	else:
		turn_page(true, _enter.bind(Mode.LOBBY))

func _on_tab(dir: int) -> void:
	if mode != Mode.CHAPTERS or not SaveData.current().hard_unlocked():
		return   # LB / RB work only once Hard is unlocked (0x82414908)
	SaveData.sel_hard = not SaveData.sel_hard
	var open := LevelRegistry.open_numbers(SaveData.current(), SaveData.sel_hard)
	MenuList.sfx(2)   # SE_SYS_CURSOL, no move SE
	_chapter_rows(open[0])   # a switch moves the cursor to the first chapter and rebuilds the list
	left.queue_redraw()

func _on_button(action: String) -> void:
	if mode == Mode.CHARS:
		var n := list.rows.size()
		match action:
			"menu_lt", "menu_rt":   # exe 0x82411980: LT cursor and top - 2 (min 0), RT + 2 (max count - 1 / count - 3)
				var d := -2 if action == "menu_lt" else 2
				(smk_up if d < 0 else smk_down).pulse()
				var j := clampi(list.index + d, 0, n - 1)
				if j != list.index:
					list.index = j
					list.top = clampi(list.top + d, 0, maxi(n - list.visible_rows, 0))
					list._place_pen()
					MenuList.sfx(MenuList.SE_MOVE)
					_on_moved(j)
			"menu_y":   # Next -> biography page 0x1f: SE kind 4 then 6
				MenuList.sfx(MenuList.SE_OK)
				MenuList.sfx(MenuList.SE_PAGE)
				_open_bio(int(list.current().value))
		return
	if mode == Mode.CHAPTERS and action in ["menu_lt", "menu_rt"]:   # exe: LT cursor and top - 1 (min 0), RT + 1 (max n - 1 / n - 2)
		var d := -1 if action == "menu_lt" else 1
		(cmk_up if d < 0 else cmk_down).pulse()
		var n := list.rows.size()
		var j := clampi(list.index + d, 0, n - 1)
		if j != list.index:
			list.index = j
			list.top = clampi(list.top + d, 0, maxi(n - list.visible_rows, 0))
			list._place_pen()
			MenuList.sfx(MenuList.SE_MOVE)
			_on_moved(j)

func _start() -> void:
	var ch := SaveData.sel_chapter
	if LevelRegistry.stage_of(ch) == "":
		_msg = MenuPopup.ask(root, "This chapter is not available yet.", list, true, LobbyPopup.TYPE_BACK)   # ours (no such chapter in the exe); the trial notice's type 3
		return
	SaveData.sel_hard = SaveData.sel_hard and SaveData.current().hard_unlocked()
	# the start equipment of a character never confirmed on this save (0x82224dd0 runs on every character select in the
	# exe; here the colour popup does it, so a character still selected from before a Reset / Import Save gets it now)
	SaveData.current().init_character(SaveData.sel_char, _start_equipment(SaveData.sel_char))
	if LevelRegistry.has_records(ch):
		SaveData.current().set_byte_at(SaveData.O_LAST_STAGE, ch)   # a save byte: chapters 1..SaveData.CHAPTERS only
	SaveData.current().set_byte_at(SaveData.O_LAST_CHAR, SaveData.sel_char)
	start_game.emit()

# ---- colour popup (A / Y on a character; MENU_REFERENCE "Choose a character color")
func _open_color(char_id: int) -> void:
	color_char = char_id
	popup_open = true
	popup_sel = SaveData.current().char_color(char_id) % COLOR_COUNT
	popup_wait = -1.0
	list.set_active(false)
	_make_swatches()
	popup_layer.visible = true
	popup_text.queue_redraw()
	set_buttons([])   # OK / Back are drawn inside the banner (_draw_popup); A on a row plays kind 4 only (MenuList), no popup SE
	left.queue_redraw()

func _make_swatches() -> void:
	_free_swatches()
	var d := char_def(color_char)   # the character's idle sprite (Soma: c_soma.col palettes 0-7; Alucard: C_X2BASE.COL)
	var dir := d.sprite_dir if d != null else "res://assets/soma"
	if not FileAccess.file_exists(dir + "/object.json"):
		return
	# The picker record already positions the pivot. Gameplay adds a separate
	# feet-relative origin which would lift these previews a second time.
	var data: Dictionary = SEL_DATA.get(color_char, SEL_DATA[1])
	var sf: SpriteFrames = OpdLoader.load_object(dir, d != null and d.use_pivot, Vector2.ZERO, ["a%03d" % int(data.idle)])
	var idle := _anim_of(sf, int(data.idle))
	var offs: Array = sf.get_meta("offsets")[idle]
	for k in COLOR_COUNT:
		var sp := AnimatedSprite2D.new()
		sp.sprite_frames = sf
		sp.material = OpdLoader.make_material(dir)
		(sp.material as ShaderMaterial).set_shader_parameter("palette_offset", k)
		sp.centered = false
		sp.offset = offs[0]
		sp.animation = idle
		sp.frame = 0
		sp.scale = Vector2(1.3333, 1.3333)   # exe 2.0 x 2/3
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # indexed texture: any blending of neighbouring palette indices picks wrong colours
		sp.position = Vector2(_swatch_x(k), swatch_feet_y(color_char))
		popup_layer.add_child(sp)
		swatches.append(sp)
	# frame (anim 4 waku0) and arrows (5 yaji_left, 6 yaji_right) of p_ui_select0 on the cursor swatch (the A / B glyphs are ranktex cells, see popup_glyph_cells)
	waku = _opd_sprite("a004", Vector2.ZERO, 2.0 / 3.0)   # own size in 1080-line space (capture menus_charcolor_01)
	arrows = [_opd_sprite("a005", Vector2.ZERO, 2.0 / 3.0), _opd_sprite("a006", Vector2.ZERO, 2.0 / 3.0)]
	_place_frame()

# the colour popup's A / B cells as {action, rect}: ranktex_0 cells at their own 32 px (720p), popup origin + (198.67, 186.67) / (424.67, 186.67) (PS3-select-character-1)
func popup_glyph_cells() -> Array:
	if not popup_open:
		return []
	var o := POPUP_RECT.position
	return [{"action": &"menu_ok", "rect": Rect2(o + Vector2(198.67, 186.67), Vector2(32, 32))}, {"action": &"menu_cancel", "rect": Rect2(o + Vector2(424.67, 186.67), Vector2(32, 32))}]

# animation "aNNN" of a sprite set for the exe anim number n (a000 when the set has no such animation: numbering of the other characters' sets not verified)
func _anim_of(sf: SpriteFrames, n: int) -> String:
	var name := "a%03d" % n
	return name if sf.has_animation(name) else "a000"

# feet y of the popup sprites: 2 x (record +0x10 + 310) x 2/3 (Soma 414.67, Alucard 381.33)
static func swatch_feet_y(char_id: int) -> float:
	return 2.0 * (float(SEL_DATA.get(char_id, SEL_DATA[1]).f10) + 310.0) * 2.0 / 3.0

func _opd_sprite(anim: String, pos: Vector2, scl: float) -> AnimatedSprite2D:
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = OpdLoader.load_object(SELECT_UI, false, Vector2.ZERO, [anim])
	sp.material = OpdLoader.make_material(SELECT_UI)
	sp.centered = false
	sp.scale = Vector2(scl, scl)
	sp.position = pos
	var upd := func() -> void:
		var o: Array = sp.sprite_frames.get_meta("offsets")[sp.animation]
		sp.offset = o[mini(sp.frame, o.size() - 1)]
	sp.frame_changed.connect(upd)
	sp.animation_changed.connect(upd)
	OpdLoader.exact_loop(sp.sprite_frames, anim)
	sp.play(anim)
	upd.call()
	popup_layer.add_child(sp)
	return sp

# frame at (502 + 80 sel, 426) = exe (753 + 120 sel, 639) x 2/3; the arrows sit on the same point (left when sel > 0, right when sel < 7)
func _place_frame() -> void:
	if waku == null:
		return
	var p := Vector2(_swatch_x(popup_sel), 426.0)
	waku.position = p
	arrows[0].position = p
	arrows[1].position = p
	arrows[0].visible = popup_sel > 0
	arrows[1].visible = popup_sel < COLOR_COUNT - 1

func _free_swatches() -> void:
	for sp in swatches:
		sp.queue_free()
	swatches.clear()
	for n in [waku, arrows[0], arrows[1]]:
		if n != null:
			n.queue_free()
	waku = null
	arrows = [null, null]
	sel_sprite = null

func _close_color() -> void:
	_free_swatches()
	popup_layer.visible = false
	_chars_buttons()
	popup_open = false
	popup_wait = -1.0
	list.set_active(true)
	left.queue_redraw()

func rt_held() -> bool:
	if rt_test >= 0:
		return rt_test == 1
	return Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.5 or (InputMap.has_action("menu_rt") and Input.is_action_pressed("menu_rt"))

## The English build latches RT on colour confirmation. Sound Settings reads the same session choice.
static var japanese_select_voice: bool = false

## Selection and the Voices preview share one cue table. Characters without a select line stay silent.
static func select_voice(char_id: int, japanese: bool) -> String:
	var code := str(SEL_DATA.get(char_id, {}).get("voice", ""))
	return "" if code == "" else ("VXJ_" if japanese else "VX_") + code + "_SELECT"

func color_input(action: String, fresh := true) -> void:
	if popup_wait > 0.0:
		return
	match action:
		"menu_left", "menu_right":
			var d := 1 if action == "menu_right" else -1
			var wraps := popup_sel + d < 0 or popup_sel + d >= COLOR_COUNT
			if wraps and not fresh:
				return   # the wrap past either end only on a fresh press
			popup_sel = (popup_sel + d + COLOR_COUNT) % COLOR_COUNT
			MenuList.sfx(SE_COLOUR_MOVE)
			_place_frame()
		"menu_ok":
			MenuList.sfx(SE_COLOUR_OK)   # kind 8 + the select voice
			japanese_select_voice = rt_held()
			SePlayer.play_cue(select_voice(color_char, japanese_select_voice))
			popup_wait = COLOR_WAIT
			if popup_sel < swatches.size():   # the chosen sprite plays the record anim +0x292 once, the others keep +0x290
				sel_sprite = swatches[popup_sel]
				var sf: SpriteFrames = sel_sprite.sprite_frames
				var a := _anim_of(sf, int(SEL_DATA.get(color_char, SEL_DATA[1]).sel))
				sf.set_animation_loop(a, false)
				sel_sprite.offset = (sf.get_meta("offsets")[a] as Array)[0]
				sel_sprite.play(a)
		"menu_cancel":
			MenuList.sfx(MenuList.SE_CANCEL)
			_close_color()
	left.queue_redraw()

func _confirm_color() -> void:
	var save := SaveData.current()
	SaveData.sel_char = color_char
	save.set_char_color(color_char, popup_sel)
	save.init_character(color_char, _start_equipment(color_char))
	save.set_byte_at(SaveData.O_LAST_CHAR, color_char)   # remembered for every next session (V 2026-10-26)
	SaveData.save_point()
	MenuList.sfx(MenuList.SE_PAGE)   # kind 6 when the page turns back to the lobby
	_close_color()
	stats.queue_redraw()
	_char_picked()

static func char_info(char_id: int) -> Dictionary:
	for c in CHARACTERS:
		if c.id == char_id:
			return c
	return {}

static func char_name(char_id: int) -> String:   # full name (list, Grimoire)
	return str(char_info(char_id).get("name", "Character %d" % char_id))

static func char_def(char_id: int) -> CharacterDef:
	var p: String = char_info(char_id).get("def", "")
	return load(p) as CharacterDef if p != "" and ResourceLoader.exists(p) else null

func _start_equipment(char_id: int) -> Dictionary:   # player_default.def start gear (ItemCatalog.START_EQUIPMENT), {} for characters not built yet
	for c in CHARACTERS:
		if c.id == char_id and c.has("key"):
			return ItemCatalog.START_EQUIPMENT[c.key]
	return {}

func _process(dt: float) -> void:
	if popup_wait > 0.0:
		popup_wait -= dt
		if popup_wait <= 0.0:
			_confirm_color()

func _unhandled_input(e: InputEvent) -> void:
	if not popup_open and mode != Mode.BIO:
		return
	var a := MenuInput.action_of(e)
	if a != "":
		if popup_open:
			color_input(a, not MenuInput.is_repeat(e))
		else:
			bio_input(a)
		get_viewport().set_input_as_handled()

# ---- biography page 0x1f (Y on Select Character; B back to the same row, SE kind 0 + 6)
func _open_bio(char_id: int) -> void:
	bio_char = char_id
	var keep := list.index
	var keep_top := list.top
	var snap := begin_turn()
	_enter(Mode.BIO)
	list.index = keep
	list.top = keep_top
	list.set_active(false)
	list.visible = false
	_set_art(["ui_charaF_L0", "ui_charaF_R0"], [CHARS_PIC_L, CHARS_PIC_R], 2.0 / 3.0)   # the scroll and the corners of Select Character stay, with this character's art
	_sel_art(char_id)
	legend_size = 25
	set_buttons([["B", "Back", Vector2(498.67, 648.67)]])
	left.queue_redraw()
	stats.queue_redraw()   # else the list page's texts stay on the page
	hint_label.text = ""   # its hint widget has the empty text 0xf0000
	end_turn(snap, false)   # 0x1e -> 0x1f

func bio_input(action: String) -> void:
	if action == "menu_cancel":
		MenuList.sfx(MenuList.SE_CANCEL)
		MenuList.sfx(MenuList.SE_PAGE)
		var keep := list.index
		var keep_top := list.top
		turn_page(true, _enter.bind(Mode.CHARS))
		list.set_active(true)   # _open_bio switched it off
		list.index = keep   # the cursor returns on this character
		list.top = keep_top
		list._place_pen()
		_on_moved(keep)

func bio_text(char_id: int) -> String:
	var i := int(SEL_DATA.get(char_id, {}).get("bio", -1))
	return GameText.get_text(7, i, "") if i >= 0 else _pack_bio(char_name(char_id))

## Fuma and Simon: the text list of their pack, name (category 6), biography (7), short name (8) in a row.
func _pack_bio(full_name: String) -> String:
	const PATH := "res://assets/json/dlc_characters.json"
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if d is Dictionary:
		for c: Dictionary in d.get("characters", []):
			var i: int = (c.get("textEn", []) as Array).find(full_name)
			if i >= 0 and i + 1 < c.textEn.size():
				return str(c.textEn[i + 1])
	return ""

# ---- left page
static func format_play_time(sec: int) -> String:
	return "%d:%02d:%02d" % [sec / 3600, (sec / 60) % 60, sec % 60]

static func format_score(v: int) -> String:   # unset = 8 dashes (exe "--------")
	return "--------" if v < 0 else str(v)

static func format_best(cs: int) -> String:   # shared with the Grimoire Time Left (its own exe format is read in the Grimoire batch)
	if cs >= 600000:
		return "--:--.--"
	return "%02d:%02d.%02d" % [cs / 6000, (cs / 100) % 60, cs % 100]

static func format_best_chapter(cs: int) -> String:   # Select a Chapter Best Time: exe "% 2d:%02d.%02d" (minutes space-padded to 2)
	if cs >= 600000:
		return "--:--.--"
	return "%2d:%02d.%02d" % [cs / 6000, (cs / 100) % 60, cs % 100]

# the LB / RB cells of Select a Chapter as {action, rect}: none until Hard is unlocked
func difficulty_cells() -> Array:
	if mode != Mode.CHAPTERS or not SaveData.current().hard_unlocked():
		return []
	return LB_RB_CELLS.map(func(c): return {"action": c[0], "rect": Rect2(c[1], LB_RB_SIZE)})

func _draw_popup_glyphs() -> void:
	for c in popup_glyph_cells():
		ButtonPrompts.draw_glyph(popup_text, c.action, c.rect)

func _draw_difficulty_cells() -> void:
	for c in difficulty_cells():   # draw_glyph takes the 48 px cell square (32 px) and centres the wider cell in it
		ButtonPrompts.draw_glyph(left, c.action, Rect2((c.rect as Rect2).get_center() - Vector2(16, 16), Vector2(32, 32)), Color.WHITE, true)

# the title lines as {text, at}: at = centre x, text bottom; the block's bottom line sits on the widget's y
static func chapter_title_lines(title: String) -> Array:
	var lines := title.split("\n")
	var wt := tb(T_CHAPTER)
	var bottom := wt.pos(17).y + (CH_TITLE_DROP if lines.size() > 1 else 0.0)
	var step := CH_TITLE_STEP * wt.scale_of(17).y
	var out := []
	for k in lines.size():
		out.append({"text": lines[k], "at": Vector2(CH_TITLE_X, bottom - step * (lines.size() - 1 - k))})
	return out

func _draw_chapter_title(title: String) -> void:
	var wt := tb(T_CHAPTER)
	var f: Font = garricob if garricob else ThemeDB.fallback_font
	for line in chapter_title_lines(title):
		MenuList.draw_text(left, f, line.at, line.text, CH_TITLE_PX, INK, wt.scale_of(17), wt.tracking(17), true)

func _draw_left() -> void:
	cmk_up.enabled = false
	cmk_down.enabled = false
	var f: Font = font if font else ThemeDB.fallback_font
	var save := SaveData.current()
	var hard := SaveData.sel_hard
	var dn := GameText.difficulty(hard)
	match (-1 if popup_open else mode):
		Mode.LOBBY:
			_draw_lobby_left(left, f)
		Mode.BIO:
			_draw_bio(left, f)
		Mode.CHAPTERS:   # banner + framed list on the left page, title banner + map on the right page
			var ct := tb(T_CHAPTER)
			ct.draw(left, 1, "Select a Chapter", INK)
			if save.hard_unlocked():   # exe: "Difficulty" + the value only when Hard is unlocked
				ct.draw(left, 2, "Difficulty", INK)
				ct.draw(left, 3, dn, INK)
				_draw_difficulty_cells()
			for k in list.visible_rows:
				var r := list.top + k
				if r >= list.rows.size():
					break
				var ch := int(list.rows[r].value)
				if not LevelRegistry.has_records(ch):
					continue   # debug levels (999) keep no High Score / Best Time
				var i := SaveData.rec_index(ch, hard)
				ct.draw(left, 5 + 5 * k, "High Score", INK)   # row k: widgets 4 + 5 k name, then label / value pairs
				ct.draw(left, 6 + 5 * k, format_score(save.high_score(i)), INK)
				ct.draw(left, 7 + 5 * k, "Best Time", INK)
				ct.draw(left, 8 + 5 * k, format_best_chapter(save.best_time(i)), INK)
			cmk_up.enabled = list.top > 0   # MenuMarker pair (0x823db980)
			cmk_down.enabled = list.top + list.visible_rows < list.rows.size()
			if not list.rows.is_empty():
				var cur := int(list.current().value)
				_draw_chapter_title(LevelRegistry.title_of(cur))
				var mt := map_texture(cur)
				map.visible = mt != null
				if mt != null:
					map.texture = mt
				if boss_icon:
					var bm := boss_marker(cur)
					boss_icon.visible = mt != null and bm != Vector2.INF
					if bm != Vector2.INF:
						boss_icon.position = map.position + bm * (2.0 / 3.0)
					boss_icon.play("a000")

# col_card banner: title, 8 idle sprites with palettes 0-7 (nodes), frame + arrows (nodes), A / B glyphs, OK / Back texts inside
func _draw_popup() -> void:
	if not popup_open:
		return
	var af: Font = arrab if arrab else (font if font else ThemeDB.fallback_font)
	var o := POPUP_RECT.position
	MenuList.draw_mesh_text(popup_text, af, o + Vector2(360, 35.33), "Choose a character color.", 32, INK, Vector2.ONE, true)   # 0x824110f8 -> 0x82370bf0
	MenuList.draw_mesh_text(popup_text, af, o + Vector2(234.67, 211.33), "OK", 32, INK)
	MenuList.draw_mesh_text(popup_text, af, o + Vector2(460.67, 211.33), "Back", 32, INK)
	_draw_popup_glyphs()

# Biography page: name (arrab 38.4 px) and text (arrab 32 px, line pitch 30) are CENTRED vertically on their points (520, 146.67) and (353.33, 393.33):
# 0x82413c68 sets +0x7c = 1 on both widgets.
func _draw_bio(c: Control, f: Font) -> void:
	var af: Font = arrab if arrab else f
	MenuList.draw_text(c, af, Vector2(520, 146.67 + centre_to_base(af, 32) * 1.2), char_name(bio_char), 32, INK, Vector2(1.2, 1.2), BIO_TRACK * 1.2, true)
	var lines := bio_text(bio_char).split("\n")
	for k in lines.size():
		MenuList.draw_text(c, af, Vector2(353.33, bio_line_y(af, lines.size(), k)), lines[k], 32, INK, Vector2.ONE, BIO_TRACK)

static func centre_to_base(f: Font, px: int) -> float:
	return (f.get_ascent(px) - f.get_descent(px)) * 0.5

static func bio_line_y(f: Font, n: int, k: int) -> float:
	return 393.33 + BIO_PITCH * (k - (n - 1) * 0.5) + centre_to_base(f, 32)

# Select Character page (under the colour banner): title in the ui_charaF_L0 scroll, Kills / Play Time under each visible name (no check mark: V, Xenia 2026-10-26)
# of the chosen character, down arrow while rows are hidden below. Positions from V's capture 2026-10-25 (by eye, INFERRED).
func _draw_stats() -> void:
	smk_up.enabled = false
	smk_down.enabled = false
	if mode != Mode.CHARS or list.rows.is_empty():
		return
	var save := SaveData.current()
	var ct := tb(T_CHARS)
	ct.draw(stats, 1, "Select Character", INK)
	for k in list.visible_rows:
		var r := list.top + k
		if r >= list.rows.size():
			break
		var id := int(list.rows[r].value)
		var col := INK if list.is_enabled(r) else Color(0.5, 0.45, 0.4)
		var w := 2 + 5 * k   # row k: name, "Kills", kills, "Play Time", time
		ct.draw(stats, w + 1, "Kills", col)
		ct.draw(stats, w + 2, str(save.kills(id)), col)
		ct.draw(stats, w + 3, "Play Time", col)
		ct.draw(stats, w + 4, format_play_time(save.play_time(id)), col)
	smk_up.enabled = list.top > 0   # MenuMarker pair (0x823db980)
	smk_down.enabled = list.top + list.visible_rows < list.rows.size()

static func _swatch_x(k: int) -> float:
	return 502.0 + 80.0 * k
