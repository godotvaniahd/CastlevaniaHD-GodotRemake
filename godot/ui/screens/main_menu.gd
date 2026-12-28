# Main menu (page 0x27, scene 2 of the root switcher 0x8247f3d8; docs/menus/main-menu.md). Entries: Single Player, Multiplayer,
# Help & Options, Exit Game. Leaderboards, Replays, Achievements, Storage Device and Download Content are cut (DECISIONS.md, V),
# and there is no Continue / New Game entry (exe never references those texts). Multiplayer opens Online Play (M5/20; the exe's
# offline popup 16/397 "You must sign in to Xbox LIVE..." is not used). B = "Return to the title screen?" Yes / No (exe 0x8243dee8),
# the legend still reads "Exit Game" (text 0x1001cb); Exit Game asks "Any unsaved data will be lost. Are you sure?" first.
# Layout (720p) read from the exe widget table `main_menu` (MenuWidgetTable, tables 0x828fdd58 x 2/3): rows x 842.67, text bottoms 155.33 + 47.33 k (the four
# rows close up), glyph scale 0.9 x 1.0, tracking -1.33 (-2 px at 1080p), red cursor copy (-0.67, -0.67), pen nib (row x - 13.33, bottom - 13.33), hint centre x 640 bottom 58, legend x 885.33.
class_name MainMenu extends MenuFrame
signal single_player
signal online_play
signal help_options
signal exit_game
signal to_title
const SIGN_IN_TEXT := "You must sign in to Xbox LIVE to choose this mode."
const RETURN_TEXT := "Return to the title screen?"
const EXIT_TEXT := "Any unsaved data will be lost.\nAre you sure?"
const PAGE := "main_menu"
const PEN_DX := 13.33   # pen nib = row x - 20 x 2/3 (`0x820f8cdc` = 20)
const LEGEND_CELL := Vector2(24.0, 10.0)   # label origin of MenuFrame.set_buttons = legend text x - 24, bottom - 10 (25 px legend text)
const BASE_TO_CENTER := 13.3    # MenuList: text baseline = row centre + 0.35 x 38 px
const ROWS := [
	{"text": "Single Player", "hint": "Play solo.", "id": "single"},
	{"text": "Multiplayer", "hint": "Play with other people.", "id": "multi"},
	{"text": "Help & Options", "hint": "Change settings or learn how to play the game.", "id": "help"},
	{"text": "Exit Game", "hint": "Exit game.", "id": "exit"},
]
# previous page -> start row (exe 0x8243dd10: 0x02 Online Play -> Multiplayer, 0x28 solo lobby -> Single Player, 0x34 Help & Options)
const START_ROW := {"online": 1, "lobby": 0, "help": 2}
var popup: MenuPopup = null
var fade_in := false   # after the title: a black cover clears over FADE_IN (exe state 16, 0x825a24b8)
const FADE_IN := 0.5
var fade := ColorRect.new()
var _fade_t := 0.0
var from := ""   # name of the screen we come from (SceneFlow args "from")

static func start_row(prev: String) -> int:
	return int(START_ROW.get(prev, 0))

func _ready() -> void:
	SoloCard.shown = false   # 0x8243dd10: 0x82401300(0)
	super()
	MenuMusic.select_group(0)   # BGM_002 (factory 0x82417e48 -> select 0x82419f08)
	if fade_in:
		fade.color = Color.BLACK
		fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(fade)
	else:
		fade.free()   # never shown: a cover outside the tree would leak when the menu is freed
	var tb := MenuWidgetTable.load_page(PAGE)
	set_buttons([["A", "OK", tb.pos(19) - LEGEND_CELL], ["B", "Exit Game", tb.pos(20) - LEGEND_CELL]], "stack")   # widgets 19 / 20
	legend_size = 25
	legend_glyphs = true   # real A / B cells (ButtonPrompts) at the text position - (36, 24.67), the Results rule
	ButtonPrompts.bind_redraw(buttons)
	var left := "res://assets/ui/menu/title_m_e.png"   # left page: game logo art
	if ResourceLoader.exists(left):
		var t := TextureRect.new()
		t.texture = load(left)
		t.position = PAGE_L
		t.scale = Vector2(PAGE_SCALE, PAGE_SCALE)
		root.add_child(t)
	# row layout (MN-main-menu-1)
	var row_pitch := tb.pos(2).y - tb.pos(1).y   # widgets 1..9 (rows), 10..18 (red copies)
	list.row_h = row_pitch
	list.position = Vector2(tb.pos(1).x - list.text_x, tb.pos(1).y - BASE_TO_CENTER - row_pitch * 0.5)
	list.pen_x = tb.pos(1).x - PEN_DX - list.position.x
	list.text_scale = tb.scale_of(1)
	list.tracking = tb.tracking(1)
	list.red_offset = tb.pos(10) - tb.pos(1)
	SaveData.current().init_all_characters()   # page init 0x8243dd10: start equipment of every character, lost items out of the slots (0x82224dd0)
	set_rows(ROWS.duplicate(true))
	list.index = start_row(from)   # MN-main-menu-3
	list._place_pen()
	_on_moved(list.index)
	list.confirmed.connect(_on_confirm)
	back.connect(_on_back)

func _process(dt: float) -> void:
	advance_fade(dt)

func advance_fade(dt: float) -> void:
	if fade_in and is_instance_valid(fade) and fade.get_parent() != null:
		_fade_t += dt
		fade.color.a = clampf(1.0 - _fade_t / FADE_IN, 0.0, 1.0)
		if _fade_t >= FADE_IN:
			fade.queue_free()
			fade_in = false   # done: the freed cover must not be touched again

func _on_confirm(i: int) -> void:
	match ROWS[i].id:
		"single": single_player.emit()
		"multi": online_play.emit()   # Online Play (OnlineMenu, M5/20); no Xbox LIVE popup (V, 2026-10-24)
		"help": help_options.emit()
		"exit": _ask(EXIT_TEXT, func(yes: bool): if yes: exit_game.emit())   # Xbox system message box (stand-in look)

# B on any row: Yes / No "Return to the title screen?" (SE kind 7 on open = MenuPopup; No / B = SE kind 0)
func _on_back() -> void:
	if popup != null:
		return
	_ask(RETURN_TEXT, _leave_if_yes, LobbyPopup.TYPE_YES_NO)   # lobby popup 0x100261

# Yes saves first (save message 0x823dbc00), then the page request to the title once its busy flag clears (PS3-main-menu-2).
func _leave_if_yes(yes: bool) -> void:
	if not yes:
		return
	await SaveMessage.save(self)
	to_title.emit()

func _ask(text: String, done: Callable, lobby_type := 0) -> void:
	popup = MenuPopup.ask(root, text, list, false, lobby_type)
	popup.list.font = font
	popup.list.confirmed.connect(func(i: int): if i == 1: MenuList.sfx(MenuList.SE_CANCEL))
	popup.answered.connect(func(yes: bool):
		if lobby_type != 0 and not yes:
			MenuList.sfx(MenuList.SE_CANCEL)   # No / B = SE kind 0
		popup = null
		done.call(yes))
