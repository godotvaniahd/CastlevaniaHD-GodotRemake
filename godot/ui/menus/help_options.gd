# Help & Options (page 0x34, ctor 0x82426c78; docs/menus/help-options.md, CONFIRMED unless tagged) and its Settings list (page 0x38, ctor
# 0x82428b20, settings-list.md, roadmap M3/17). From the main menu row 3 and the pause menu row 1 (in a stage: `in_stage`).
# Page 0x34 (layout 0x82427790, widget table 0x821cc364.. / 0x828fc598.., 1080p x 2/3 here):
#   - page pictures play_L0 / play_R0 (book +0x1c4 / +0x1c8) at (464, 144) / (1168, 144) (0x82427590)
#   - title "Help & Options" (16/273) on the left page scroll: scale 1.5, centred, tracking -100 (-2.4 px), text bottom y 575; the table x is 0
#     and the static init 0x82811db0 sets it to 816 (the centre of play_L0); the whole table is `help_options` of MenuWidgetTable (MN-help-options-1)
#   - rows (black widgets 2..6, red cursor copies 7..11 at (-1, -1)): x 1300, text bottoms 470 + 64 k, scale 1.2 x 1.4, no tracking
#   - pen nib at the row widget - (20, 20) (0x824279e0); hints 16/537, 16/193, 16/538, 16/573, 16/574 in the frame hint
#   - legend: A / B cells (ranktex_0 (0, 32)-(48, 80) / (48, 32)-(96, 80)) at (1300, 803) / (1540, 803), "OK" / "Back" scale 1.0 at (1354, 840) / (1594, 840)
# Input (0x82427100): up / down with hold repeat, wrap 0 <-> 4, SE kind 1; A: SE kind 4, page turn, SE kind 6 (MenuList pen check); targets
# 0x35 How to Play, 0x37 (row 1 spawns the in-game controls overlay 0x825a8570 instead), 0x38 Settings, 0x19 / 0x1d the compendiums; B: SE kind 0
# + 6, back to the main menu (0x27) or, in a stage, page 1 = the book closes. Trial only (S+0x4b50, DECISIONS: no trial): compendium rows grey,
# refused with "Not available in the trial." (type 3).
# How to Play = `HowToPlay` / `HowToPlayTopic`; Controls = `ControlsOverlay`. Page 0x38 (layout 0x82429270, input 0x82428e28) = this class in
# SETTINGS mode: the 0x34 layout with title "Settings" 16/236 at y 570, pictures play1_L0 / play1_R0, rows Controller / Sound / Window / Screen /
# Camera Settings (hints 12/45, 12/42, 16/329, 16/354, 16/333), A = SE 4 + turn to 0x17 / 0x15 / 0x16 / 0x39 / 0x3a, B = SE 0 + 6 back to 0x34.
# Ours: Window / Screen Settings are greyed until their pages exist (M3/08).
class_name HelpOptions extends MenuFrame
signal closed
enum Mode { TOP, SETTINGS }
const TOP_ROWS := [
	{"id": "how_to_play", "text": "How to Play", "hint": "View instructions on how to play."},
	{"id": "controls", "text": "Controls", "hint": "View the game's controls.", "no_check": true},   # SE kind 4 + the overlay, no page turn
	{"id": "settings", "text": "Settings", "hint": "Change various game options."},
	{"id": "monsters", "text": "Monster Compendium", "hint": "View a list of monsters you have encountered in the game."},
	{"id": "items", "text": "Item Compendium", "hint": "View a list of items you have obtained."},
]
const SETTINGS_ROWS := [   # texts / hints as the Grimoire's settings rows (grimoire.gd TOP_PAGES)
	{"id": "controller", "text": "Controller Settings", "hint": "Change your button settings."},
	{"id": "sound", "text": "Sound Settings", "hint": "Change sound settings."},
	{"id": "window", "text": "Window Settings", "hint": "Change window color and transparency."},
	{"id": "screen", "text": "Screen Settings", "hint": "Change screen settings."},
	{"id": "camera", "text": "Camera Settings", "hint": "Customize zoom and transition time."},
]
# Ours (DECISIONS.md "Web save safety"): web build only, appended to the Settings list below the exe rows (the list scrolls).
const WEB_ROWS := [
	{"id": "export_save", "text": "Export Save", "hint": "Download your save file as a backup.", "no_check": true},
	{"id": "import_save", "text": "Import Save", "hint": "Load a save file you exported. Replaces your current save.", "no_check": true},
]
# Ours (DECISIONS.md "Full screen"): web build only, first of our rows (desktop players have the window's own button and F11).
const FULLSCREEN_ROW := {"id": "fullscreen", "text": "Full Screen", "hint": "Fill the whole screen, or go back. F11 and Alt + Enter work anywhere.", "no_check": true}
# Ours (QoL, DECISIONS.md "Error logs"): all builds. Web downloads every error file + the game log as one text file; desktop opens the folder.
const LOG_ROW_WEB := {"id": "error_logs", "text": "Export Error Logs", "hint": "Download the game's error logs to attach to a bug report.", "no_check": true}
const LOG_ROW_DESKTOP := {"id": "error_logs", "text": "Open Error Logs", "hint": "Open the folder with the game's error logs to attach to a bug report.", "no_check": true}
# Ours (QoL, V 2026-12-08): wipe the save to a fresh new game (progress AND settings). All builds, last in the Settings list; confirmed first.
const RESET_ROW := {"id": "reset_save", "text": "Reset Save", "hint": "Erase all save data and start over.", "no_check": true}
const K := 2.0 / 3.0
const PAGE := "help_options"              # exe table of page 0x34: title 1, rows 2..6, red copies 7..11, OK / Back 12 / 13
const PEN_DX := -20.0 * K                 # nib at the row widget - (20, 20)
const TITLE_TEXT := ["Help & Options", "Settings"]                       # 16/273 (page 0x34), 16/236 (page 0x38)
const SETTINGS_TITLE_AT := Vector2(816.0, 570.0) * K                       # page 0x38 (settings-list.md): y 570, x as 0x34
const PICTURES := [["play_L0", "play_R0"], ["play1_L0", "play1_R0"]]        # book +0x1c4 / +0x1c8 (0x34), +0x2b0 / +0x2b4 (0x38)
const BASE_TO_CENTER := 13.3              # MenuList: text baseline = row centre + 0.35 x 38 px
var mode := Mode.TOP
var table: MenuWidgetTable
var save: SaveData
var in_stage := false
var web_build := WebSave.available()   # a var so a test can force it
var web_save: WebSave = null
var sub: MenuFrame = null   # open page on top (compendium / Controller Settings)
var title := Control.new()

static func create(p_save: SaveData, p_in_stage := false, p_mode := Mode.TOP) -> HelpOptions:
	var h := HelpOptions.new()
	h.mode = p_mode
	h.save = p_save
	h.in_stage = p_in_stage
	return h

func _ready() -> void:
	super()
	if not in_stage:   # The stage player keeps running while the pause menu is open.
		MenuMusic.select_group(2)
	if save == null:
		save = SaveData.current()
	set_page_pictures(PICTURES[mode][0], PICTURES[mode][1])
	table = MenuWidgetTable.load_page(PAGE)
	set_buttons([["A", "OK", table.pos(12) - Vector2(24.0, 10.0)], ["B", "Back", table.pos(13) - Vector2(24.0, 10.0)]])
	legend_size = 25   # scale 1.0: 38 x 2/3
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.draw.connect(_draw_title)
	root.add_child(title)
	var pitch := table.pos(3).y - table.pos(2).y
	list.row_h = pitch
	list.position = Vector2(table.pos(2).x - list.text_x, table.pos(2).y - BASE_TO_CENTER - pitch * 0.5)
	list.pen_x = table.pos(2).x + PEN_DX - list.position.x
	list.text_scale = table.scale_of(2)
	list.red_offset = table.pos(7) - table.pos(2)
	list.visible_rows = 5
	_enter(mode)
	list.confirmed.connect(_on_confirm)
	back.connect(_on_back)

func _draw_title() -> void:
	if font == null:
		return
	var y := NAN if mode == Mode.TOP else SETTINGS_TITLE_AT.y
	table.draw(title, 1, TITLE_TEXT[mode], MenuWidgetTable.INK, NAN, y)

func _enter(m: Mode, row := 0) -> void:
	mode = m
	var rows: Array = (TOP_ROWS if m == Mode.TOP else SETTINGS_ROWS).duplicate(true)
	if m == Mode.SETTINGS:
		if web_build:
			rows.append(FULLSCREEN_ROW.duplicate(true))
			rows.append_array(WEB_ROWS.duplicate(true))
		rows.append((LOG_ROW_WEB if web_build else LOG_ROW_DESKTOP).duplicate(true))
		rows.append(RESET_ROW.duplicate(true))
	set_rows(rows)
	list.index = row
	list._place_pen()
	_on_moved(row)
	title.queue_redraw()

func _on_back() -> void:
	closed.emit()   # page 0x34: to the main menu / the book closes; page 0x38: back to 0x34 (its frame turns back on row 2)

func _on_confirm(i: int) -> void:
	var id: String = list.rows[i].id
	match id:
		"how_to_play": _open_how_to_play(false)
		"controls": _open_controls()
		"settings": _open(HelpOptions.create(save, in_stage, Mode.SETTINGS))   # page 0x38 (0x82428b20): its own page
		"monsters": _open(MonsterCompendium.create(save))
		"items": _open(ItemCompendium.create(save))
		"controller": _open(ControllerSettings.create(save, in_stage))
		"sound": _open(SoundSettings.create(save, in_stage))
		"window": _open(WindowSettings.create(save, in_stage))   # page 0x16 (MN-window-settings-7)
		"screen": _open(ScreenSettings.create(save, in_stage))   # page 0x39 (MN-screen-settings-4)
		"camera": _open(CameraSettings.create(save, in_stage))   # page 0x3a (MN-camera-settings-5)
		"fullscreen":
			if Fullscreen.current != null:
				var was := Fullscreen.current.is_on()
				Fullscreen.current.toggle()
				if not was:
					_show_message("If nothing happens, click the game once.")
		"export_save":
			WebSave.export_save()
			_show_message("Save file downloaded.")
		"import_save": _import_save()
		"error_logs":
			ErrorLog.export_logs()
			_show_message("Error logs downloaded." if web_build else "Error log folder opened.")
		"reset_save": _confirm_reset()

# Reset Save: a Yes / No card (LobbyPopup) first, since the wipe cannot be undone; the list waits until it is answered.
var reset_popup: LobbyPopup = null
func _confirm_reset() -> void:
	list.set_active(false)
	reset_popup = LobbyPopup.new()
	add_child(reset_popup)
	reset_popup.show_popup(LobbyPopup.TYPE_YES_NO, 0, "Erase all save data and start over?\nThis cannot be undone.")
	reset_popup.answered.connect(_on_reset_answer)

func _on_reset_answer(r: int) -> void:
	if reset_popup != null:
		reset_popup.queue_free()
		reset_popup = null
	list.set_active(true)
	if r != 1:   # No / Back: nothing changed
		return
	var ok := SaveData.reset_save()
	save = SaveData.current()   # the fresh save replaces the one this page edits
	_show_message("Save reset." if ok else "Save reset (could not write to disk).")

func _import_save() -> void:
	web_save = WebSave.new()
	web_save.imported.connect(_on_imported)
	web_save.pick_and_import()

func _on_imported(error: String) -> void:
	if error == "":
		save = SaveData.current()   # the imported save replaces the one this page edits
	_show_message("Save imported." if error == "" else error)

func _show_message(text: String) -> void:
	hint_label.text = text   # shown until the cursor moves (the hint line)

# How to Play: topic list (page 0x35) <-> topic pages (0x36); each new page turns from the one it replaces
var htp: MenuFrame = null
func _open_how_to_play(from_topic: bool) -> void:
	list.set_active(false)
	var h := HowToPlay.create(from_topic)
	h.closed.connect(func():   # B on the list: back to Help & Options row 0
		h.queue_free()
		htp = null
		list.set_active(true))
	h.list.confirmed.connect(func(i: int): _open_topic(i, false))
	_swap_htp(h)

func _open_topic(t: int, backward: bool) -> void:
	var p := HowToPlayTopic.create(t, backward)
	p.closed.connect(func(): _open_how_to_play(true))
	p.flip.connect(func(to: int): _open_topic(to, to < t))
	_swap_htp(p)

func _swap_htp(f: MenuFrame) -> void:
	var old := htp
	htp = f
	add_child(f)
	if old != null and is_instance_valid(old):
		old.queue_free()

var controls: ControlsOverlay = null
func _open_controls() -> void:   # 0x82427100 row 1: the overlay object 0x825a8570; the list waits until it is gone (sub-state 1)
	list.set_active(false)
	controls = ControlsOverlay.create(save)
	controls.closed.connect(func():
		controls = null
		list.set_active(true))
	add_child(controls)

func _open(f: MenuFrame) -> void:
	list.set_active(false)
	f.connect("closed", func(_a = null):   # compendiums: closed(); Controller Settings: closed(changed); the Settings page: closed()
		if f is HelpOptions:   # Reset / Import Save on the Settings page: this page goes on with the new save too
			save = f.save
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			f.queue_free()
		sub = null
		list.set_active(true))
	sub = f
	add_child(f)
