# Sound Settings (page 0x15; setup 0x823ef8f0, input 0x823f0158, layout 0x823f1840, draw 0x823f12d0; docs/menus/sound-settings.md, CONFIRMED unless tagged).
# From Help & Options -> Settings (and the Grimoire's settings row). Rows: Music, SFX, Voices (0..100, save B+0x1c..0x1e), Play All SFX (B+0x1f),
# Music Settings (the per-chapter jukebox on the same page: modes 1 slot list / 2 song list), Defaults, Done.
#   - title "Sound Settings" 16/162 (mlscv 1.5, centred on the left page, y 208); rows arrab 1.5 at x 528 (Defaults / Done x 640), text bottoms
#     270 / 323 / 376 / 429 / 507 / 951 / 1014, tracking -50 / -100 per row, red copy at (-1, -1), pen at the row - (20, 12)
#   - pictures p_ui_equip0 frame 155 "sound00" at (464, 144) and 156 "sound01" at (1168, 144) + OPD origin, under the texts (MN-sound-settings-1)
#   - values: volumes right-aligned at x 1120 on the row; Play All SFX "Off" / "On" centred at (912, 468)
#   - bars (x 786, y = row - 12, length 242, orange 0xff6900ff, fill = v / 100; ui_guid00 track 8 and head 12);
#     two 1 px end ticks at x 1025 / 1026 from y - 17.5 to y - 9.5 (line list 0x824714e0, vertex colour 0x000000ff = black, 0x823f17b4)
#   - markers: left / right pairs at (753, y - 29) / (1031, y - 29) for the three volumes and Play All SFX (y 468); a change pulses that side;
#     up / down pairs of the slot list (794, 550) / (794, 855) and the song list (1270, 280) / (1270, 900)
#   - jukebox (MN-sound-settings-2): slot rows 20..22 "Chapter N <label>" at (548, 610 + 100 k), their songs 23..25 at (560, 650 + 100 k), song list
#     27..38 at (1300, 348 + 48 k), red copies 26 (mode 1) / 39 (mode 2) at - (1, 1), slot pen at the slot row - (30, 12), song pen at the song row
#     - (20, 12); widget 40 "Play Music" / "Stop Music" with the X cell at (1392, 928); scroll bars (1040, 575) L 300 / (1758, 309) L 580
#   - legend OK / Back at (1354, 1016) / (1594, 1016); hints 12/78..82, 12/181, 12/180
# Input: up / down wrap (Music Settings skipped while unusable), SE kind 1. Volumes: left / right with repeat, +-1, past either end only on a fresh
# press, applied at once, SE kind 2 (Voices > 0: the select voice 0.5 s after the last change). Play All SFX: left / right flip, SE kind 2.
# A Music Settings: mode 1. A Defaults: volumes 100, Play All SFX off, slots back to the chapters' own cues, SE kind 4. A Done or B: stop the preview,
# the save message when anything changed (outside a stage), then the page leaves (A kind 4, B kind 0 + 6).
class_name SoundSettings extends MenuFrame
signal closed(changed: bool)
const K := 2.0 / 3.0
const ARRAB := "res://assets/ui/fonts/arrab.fnt"
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const EQUIP := "res://assets/ui/opd_menu/p_ui_equip0"
const PAGE := "sound_settings"                   # exe table of page 0x15 (MN-sound-settings-9): positions / scales / tracking of the static widgets
const ROW_W := [4, 5, 6, 2, 3, 7, 8]             # row k -> widget (red copies 11, 12, 13, 9, 10, 14, 15)
const VALUE_W := [16, 17, 18]                    # volume values; 19 = the Play All SFX value
const PX := 32                                   # arrab x 1.5 x 2/3
const BAR_X := 786.0
const BAR_LEN := 242.0
const BAR_COLOR := Color8(255, 105, 0)
const TICK_X := [1025.0, 1026.0]                 # bar end ticks (0x824714e0), y - 17.5 .. y - 9.5
const MARK_L := 753.0
const MARK_R := 1031.0
const MARK_DY := 29.0
const DEFAULT_VOLUME := 100                     # 0x821d4774
const GREY := Color8(96, 96, 96)
const PICTURES := [[155, Vector2(464, 144)], [156, Vector2(1168, 144)]]   # "sound00" / "sound01" (0x823dae00 frames 0x9b / 0x9c) at these points + the frame's OPD origin (69, 390) / (69, 111), applied in _picture
# jukebox (1080p)
const SLOT_W := 20                               # widgets 20..22 slot rows, 23..25 their songs, 27..38 song list (positions from the table)
const SLOT_SONG_W := 23
const SONG_W := 27
const SLOT_VISIBLE := 3
const SONG_VISIBLE := 12
const SLOT_PEN := Vector2(30.0, 12.0)
const SONG_PEN := Vector2(20.0, 12.0)
const SLOT_BAR := [Vector2(1040.0, 575.0), 300.0]
const SONG_BAR := [Vector2(1758.0, 309.0), 580.0]
const SLOT_MARKS := [Vector2(794.0, 550.0), Vector2(794.0, 855.0)]
const SONG_MARKS := [Vector2(1270.0, 280.0), Vector2(1270.0, 900.0)]
const SLOT_JUMP := 2                             # LB / RB in mode 1
const SONG_JUMP := 11                            # LB / RB in mode 2
const CHAPTERS := 32
const VOICE_DELAY := 0.5                         # Voices sample (0x823f10c8 tail)
# preview player (0x823f2998): 0 idle, 5 menu music fading, 1 loading, 2 playing, 3 stopping, 4 menu music restarting
const MENU_FADE := 1.0                           # Menu music stop request, 1000 ms nominal
const PREVIEW_OUT := 0.5                         # Preview stop or song change, 500 ms nominal
const ROWS := [
	{"id": "music", "text": "Music", "hint": "Adjust the music volume.", "track": -50},
	{"id": "sfx", "text": "SFX", "hint": "Adjust the volume of sound effects.", "track": -50},
	{"id": "voices", "text": "Voices", "hint": "Adjust the volume of voices.", "track": -100},
	{"id": "play_all", "text": "Play All SFX", "hint": "Set whether all SFX and voices play while in full-screen view.", "track": -100},
	{"id": "jukebox", "text": "Music Settings", "hint": "Customize stage and boss music.", "track": -50, "dcolor": GREY, "no_check": true},
	{"id": "defaults", "text": "Defaults", "hint": "Restore the default settings.", "track": -100, "no_check": true},
	{"id": "done", "text": "Done", "hint": "Accept these settings and exit.", "track": -100},
]
var save: SaveData
var in_stage := false
var arrab: Font = null
var table: MenuWidgetTable
var deco := Control.new()
var gauges := Control.new()
var markers: Array = []                          # [left, right] per row 0..3; [4] slot list up / down; [5] song list up / down
var _before := PackedByteArray()
var _before_slots := PackedByteArray()
var _gtex := {}
# jukebox
var mode := 0                                    # +0xf8
var usable := false                              # +0x123
var slots: Array = []                            # [chapter, slot] (+0x13c)
var slot_cur := 0                                # +0x100
var slot_top := 0                                # +0x118
var song_cur := 0                                # +0x104 (kept between visits)
var song_top := 0                                # +0x11c
var slot_pen: AnimatedSprite2D = null
var song_pen: AnimatedSprite2D = null
var slot_bar: BoneScroll = null
var song_bar: BoneScroll = null
var voice_t: float = VOICE_DELAY  # No pending sample on open.
var voice_played: Array = []                     # tests: the cues of the Voices sample
var preview_state := 0                           # +0x12c
var preview_song := -1                           # +0x130 (the song asked for / playing)
var _next_song := -1                             # X on another song while one plays: the one to load after the stop
var _fade_t := 0.0
var preview: BgmPlayer = null
var _menu_bgm: Array = []                        # [player, volume_db] of the menu music faded out for the preview

static func create(p_save: SaveData, p_in_stage := false) -> SoundSettings:
	var s := SoundSettings.new()
	s.save = p_save
	s.in_stage = p_in_stage
	return s

func _ready() -> void:
	super()
	if save == null:
		save = SaveData.current()
	if ResourceLoader.exists(ARRAB):
		arrab = load(ARRAB)
	table = MenuWidgetTable.load_page(PAGE)
	_build_slots()
	usable = not in_stage and not slots.is_empty()
	validate(false)
	_before = _snap()
	_before_slots = _snap_slots()
	_update_legend()
	legend_size = 25
	for fr in PICTURES:   # before the texts
		_picture(fr[0], fr[1])
	for c in [deco, gauges]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(c)
	deco.draw.connect(_draw_deco)
	gauges.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if FileAccess.file_exists(GUID + "/object.json"):
		gauges.material = OpdLoader.make_material(GUID)
	gauges.draw.connect(_draw_gauges)
	if arrab != null:
		list.font = arrab
	list.font_size = PX
	list.row_h = (row_y(1) - row_y(0)) * K
	list.visible_rows = ROWS.size()
	list.position = Vector2(table.pos(ROW_W[0]).x - list.text_x, row_y(0) * K - 0.35 * PX - list.row_h * 0.5)
	list.pen_x = table.pos(ROW_W[0]).x - 20.0 * K - list.position.x
	list.pen_dy = 0.35 * PX - 12.0 * K
	list.red_offset = table.pos(ROW_W[0] + 7) - table.pos(ROW_W[0])
	var rows: Array = []
	for i in ROWS.size():
		var r: Dictionary = ROWS[i].duplicate()
		r["track"] = MenuWidgetTable.track_px(int(r.track), 24.0)
		if i > 0:
			r["gap"] = (row_y(i) - row_y(i - 1)) * K - list.row_h
		if i >= 5:
			r["dx"] = table.pos(ROW_W[i]).x - table.pos(ROW_W[0]).x
		if r.id == "jukebox":
			r["enabled"] = usable
		rows.append(r)
	set_rows(rows)
	list.index = 0
	list._place_pen()
	_on_moved(0)
	for i in 4:
		var y: float = (row_y(i) if i < 3 else w1080(19).y) - MARK_DY
		markers.append(MenuMarker.pair(Vector2(MARK_L, y) * K, Vector2(MARK_R, y) * K, root, true))
	markers.append(MenuMarker.pair(SLOT_MARKS[0] * K, SLOT_MARKS[1] * K, root))
	markers.append(MenuMarker.pair(SONG_MARKS[0] * K, SONG_MARKS[1] * K, root))
	slot_pen = MenuList.make_pen(root)
	song_pen = MenuList.make_pen(root)
	if BoneScroll.available():
		slot_bar = BoneScroll.new()
		song_bar = BoneScroll.new()
		for b in [[slot_bar, SLOT_BAR], [song_bar, SONG_BAR]]:
			b[0].position = b[1][0] * K
			root.add_child(b[0])
	preview = BgmPlayer.create("")
	preview.name = "Preview"
	preview.remove_from_group("bgm")   # not the menu music the preview fades out
	add_child(preview)
	_refresh_jukebox()
	list.confirmed.connect(_on_confirm)
	back.connect(func(): _leave())

func _picture(frame: int, at: Vector2) -> void:   # at + the frame's OPD origin (as Window Settings), own size x 2/3
	var path := EQUIP + "/frames/%03d.png" % frame
	if not ResourceLoader.exists(path):
		return
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture = load(path)
	var o := Vector2.ZERO
	if FileAccess.file_exists(EQUIP + "/object.json"):
		r.material = OpdLoader.make_material(EQUIP)
		var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EQUIP + "/object.json")).frames[frame]
		o = Vector2(float(fr.ox), float(fr.oy))
	r.position = (at + o) * K
	r.size = r.texture.get_size() * K
	root.add_child(r)
	root.move_child(r, list.get_index())

func _snap() -> PackedByteArray:
	return save.block.slice(SaveData.O_VOLUMES, SaveData.O_VOLUMES + 4)

func _snap_slots() -> PackedByteArray:   # the 32 x 3 slot words (flags not compared, 0x823f2c08)
	var o := SaveData.O_BGM_SLOTS + 12
	return save.block.slice(o, o + CHAPTERS * 12)

func volume(i: int) -> int:
	return clampi(int(save.block[SaveData.O_VOLUMES + i]), 0, 100)

func play_all() -> bool:
	return int(save.block[SaveData.O_VOLUMES + 3]) != 0

func set_volume(i: int, v: int) -> void:   # 0x823df8a0: the byte and the bus at once
	save.block[SaveData.O_VOLUMES + i] = clampi(v, 0, 100)
	if i == SoundVolume.Group.MUSIC and is_inside_tree():
		SoundVolume.apply(get_tree())
		if preview != null and preview.playing and preview_state == 2:
			preview.volume_db = preview._level()
	if i in [SoundVolume.Group.SFX, SoundVolume.Group.VOICE] and is_inside_tree():
		SePlayer.apply_volume(i)
	_redraw()

func _redraw() -> void:
	deco.queue_redraw()
	gauges.queue_redraw()

## left / right on the cursor row; `fresh` = a new press (not a held repeat)
func step(dir: int, fresh := true) -> void:
	var i := list.index
	if i <= 2:
		var v := volume(i) + dir
		if v > 100:
			v = 0 if fresh else 100
		elif v < 0:
			v = 100 if fresh else 0
		if v == volume(i):
			return
		set_volume(i, v)
		# Only a positive Voices step restarts the delay. Defaults preserves a pending sample.
		if i == SoundVolume.Group.VOICE and v > 0:
			voice_t = 0.0
		markers[i][0 if dir < 0 else 1].pulse_t = MenuMarker.PULSE_TIME
		MenuList.sfx(2)
	elif i == 3:
		save.block[SaveData.O_VOLUMES + 3] = 0 if play_all() else 1
		markers[3][0 if dir < 0 else 1].pulse_t = MenuMarker.PULSE_TIME
		_redraw()
		MenuList.sfx(2)

func defaults() -> void:   # 0x823f28c8
	for i in 3:
		set_volume(i, DEFAULT_VOLUME)
	save.block[SaveData.O_VOLUMES + 3] = 0
	if usable:
		validate(true)
	_refresh_jukebox()

func changed() -> bool:   # 0x823f2c08
	return _snap() != _before or _snap_slots() != _before_slots

# ---- jukebox data (MN-sound-settings-6)
# slot entries (0x823ef8f0): chapters in stage-list order, listed when cleared on Normal or Hard; (N, 0), (N, 1), and (N, 2) with a third track
func _build_slots() -> void:
	slots.clear()
	for d in LevelRegistry.all():
		var n: int = d.number
		if n < 1 or n > CHAPTERS or n > SaveData.CHAPTERS:
			continue
		if not (save.cleared(n, false) or save.cleared(n, true)):
			continue
		slots.append([n, 0])
		slots.append([n, 1])
		if StageBgm.record_cue(d.stage_id, 2) != "":
			slots.append([n, 2])

func own_hash(chapter: int, slot: int) -> int:   # the chapter's own cue for that slot (0 when empty)
	var c := StageBgm.record_cue(LevelRegistry.stage_of(chapter), slot)
	return MusicList.fnv1(c) if c != "" else 0

# 0x823f27a8(page, force): a slot keeps its word only if its flag is set, the word is not 0 and is a listed song; else flag 1 and the own cue
func validate(force: bool) -> void:
	for e in slots:
		var w := save.bgm_slot(e[0], e[1])
		if force or not save.bgm_flag(e[0], e[1]) or w == 0 or MusicList.index_of(w) < 0:
			save.set_bgm_flag(e[0], e[1], true)
			save.set_bgm_slot(e[0], e[1], own_hash(e[0], e[1]))

func slot_text(k: int) -> String:   # 0x823f1ae0: "%s %s" of "Chapter N" and the slot label
	var e: Array = slots[k]
	var label := GameText.get_text(12, 93, "Stage Music")
	if e[1] == 1:
		label = GameText.get_text(16, 613, "Boss Music 1") if _has_third(e[0]) else GameText.get_text(12, 92, "Boss Music")
	elif e[1] == 2:
		label = GameText.get_text(16, 614, "Boss Music 2")
	return "%s %d %s" % [GameText.get_text(16, 289, "Chapter"), e[0], label]

func _has_third(chapter: int) -> bool:
	return StageBgm.record_cue(LevelRegistry.stage_of(chapter), 2) != ""

func slot_song_text(k: int) -> String:   # the song whose hash is the slot's word (blank when none)
	var i := MusicList.index_of(save.bgm_slot(slots[k][0], slots[k][1]))
	return String(MusicList.entries()[i].name) if i >= 0 else ""

func song_text(i: int) -> String:
	return String(MusicList.entries()[i].name) if i >= 0 and i < MusicList.count() else ""

# ---- modes 1 / 2 (MN-sound-settings-3)
func enter_slots() -> void:   # A on row 4: SE kind 4 (played by the list), pen check, mode 1
	mode = 1
	list.inactive_check = true
	list.set_active(false)
	_refresh_jukebox()

func slot_move(d: int, fresh := true, jump := false) -> void:
	var n := slots.size()
	if n == 0:
		return
	var c := slot_cur
	var wraps := c + d < 0 or c + d >= n
	if jump:
		c = clampi(slot_cur + d * SLOT_JUMP, 0, n - 1)
		slot_top = clampi(slot_top + (c - slot_cur), 0, maxi(n - SLOT_VISIBLE, 0))
	else:
		c += d
		if c < 0 or c >= n:
			if not fresh:
				return
			c = posmod(c, n)
	if c == slot_cur:
		return
	if not jump:
		slot_top = _scrolled(slot_cur, slot_top, d, wraps, SLOT_VISIBLE, n, 1, 1)
	slot_cur = c
	markers[5 if jump else 4][0 if d < 0 else 1].pulse_t = MenuMarker.PULSE_TIME   # LB / RB light the song list's marker (0x823f0b58, as compiled)
	MenuList.sfx(MenuList.SE_MOVE)
	_refresh_jukebox()

func song_move(d: int, fresh := true, jump := false) -> void:
	var n := MusicList.count()
	if n == 0:
		return
	var c := song_cur
	var wraps := c + d < 0 or c + d >= n
	if jump:
		c = clampi(song_cur + d * SONG_JUMP, 0, n - 1)
		song_top = clampi(song_top + (c - song_cur), 0, maxi(n - SONG_VISIBLE, 0))
	else:
		c += d
		if c < 0 or c >= n:
			if not fresh:
				return
			c = posmod(c, n)
	if c == song_cur:
		return
	if not jump:
		song_top = _scrolled(song_cur, song_top, d, wraps, SONG_VISIBLE, n, 8, 3)
	song_cur = c
	markers[5][0 if d < 0 else 1].pulse_t = MenuMarker.PULSE_TIME
	MenuList.sfx(MenuList.SE_MOVE)
	_refresh_jukebox()

# 0x823f0158: the window's top after a step from row `cur`: it scrolls before the edge, down from row top + `down` on, up from row top + `up`.
static func _scrolled(cur: int, top: int, d: int, wraps: bool, vis: int, n: int, down: int, up: int) -> int:
	var last := maxi(n - vis, 0)
	if wraps:
		return 0 if d > 0 else last
	if d > 0:
		return top + 1 if cur >= top + down and top < last else top
	return top - 1 if cur <= top + up and top > 0 else top

func enter_songs() -> void:   # A in mode 1: the song cursor from the last visit, window top = clamp(cursor - 6, 0, songs - 12)
	mode = 2
	song_top = clampi(song_cur - 6, 0, maxi(MusicList.count() - SONG_VISIBLE, 0))
	MenuList.sfx(MenuList.SE_OK)
	_refresh_jukebox()

func choose_song() -> void:   # A in mode 2: the song's hash into the slot, SE kind 4, preview stopped, mode 1
	var e: Array = slots[slot_cur]
	save.set_bgm_slot(e[0], e[1], int(MusicList.entries()[song_cur].hash))
	save.set_bgm_flag(e[0], e[1], true)
	MenuList.sfx(MenuList.SE_OK)
	stop_preview()
	mode = 1
	_refresh_jukebox()

func back_mode() -> void:   # B in modes 1 / 2: SE kind 0, preview stopped, one mode back
	MenuList.sfx(MenuList.SE_CANCEL)
	stop_preview()
	mode -= 1
	if mode == 0:
		list.inactive_check = false
		list.set_active(true)
	_refresh_jukebox()

func preview_input_ok() -> bool:   # mode 2 input only while the preview is idle or playing
	return preview_state == 0 or preview_state == 2

# ---- X preview player (MN-sound-settings-4)
func press_x() -> void:
	if preview_state == 0:
		preview_song = song_cur
		_next_song = -1
		_fade_menu_out()
		preview_state = 5
	elif preview_state == 2:
		if song_cur == preview_song:
			stop_preview()
		else:
			stop_preview()
			_next_song = song_cur   # stop, then load the new one
	_update_legend()

func stop_preview() -> void:   # 0x823f2b78: only a playing preview stops (state 3, message 0xd over 0.5 s), song = -1
	if preview_state != 2:
		return
	preview_state = 3
	preview_song = -1
	_next_song = -1
	_fade_t = 0.0
	_update_legend()

func _fade_menu_out() -> void:
	_menu_bgm.clear()
	_fade_t = 0.0
	if not is_inside_tree():
		return
	for b in get_tree().get_nodes_in_group("bgm"):
		if b is AudioStreamPlayer and b.playing:
			_menu_bgm.append([b, b.volume_db])

func _menu_playing() -> bool:
	for m in _menu_bgm:
		if is_instance_valid(m[0]) and m[0].playing:
			return true
	return false

func preview_tick(dt: float) -> void:   # 0x823f2998 per frame
	match preview_state:
		5:   # the menu music fades (1.0 s), then stops; next state when no music plays
			_fade_t += dt
			var f := clampf(_fade_t / MENU_FADE, 0.0, 1.0)
			for m in _menu_bgm:
				if is_instance_valid(m[0]):
					m[0].volume_db = lerpf(m[1], -80.0, f)
					if f >= 1.0:
						m[0].stop()
			if f >= 1.0 and not _menu_playing():
				preview_state = 1
		1:   # Xenon starts at the configured cue level set by play_named.
			var c: String = String(MusicList.entries()[preview_song].cue) if preview_song >= 0 and preview_song < MusicList.count() else ""
			preview.play_named(c)
			preview_state = 2
			_update_legend()
		3:   # the stop ramps 0.5 s; when the cue is gone: the next song, or the menu music back
			_fade_t += dt
			var lv := preview._level()
			preview.volume_db = lerpf(lv, -80.0, clampf(_fade_t / PREVIEW_OUT, 0.0, 1.0))
			if _fade_t >= PREVIEW_OUT:
				preview.stop_music()
				if _next_song >= 0:
					preview_song = _next_song
					_next_song = -1
					preview_state = 1
				else:
					_restore_menu()
					preview_state = 4
		4:   # waits until music plays again
			if _menu_bgm.is_empty() or _menu_playing():
				_menu_bgm.clear()
				preview_state = 0
				_update_legend()

func _restore_menu() -> void:   # 0x82419f08(menu manager +0x53c): the menu music starts again
	for m in _menu_bgm:
		if is_instance_valid(m[0]):
			m[0].volume_db = m[0]._level() if m[0] is BgmPlayer else m[1]
			if m[0].stream != null and not m[0].playing:
				m[0].play()

func _stop_preview_now() -> void:   # leaving the page: no fades left running
	if preview != null and (preview.playing or preview_state != 0):
		preview.stop_music()
	if preview_state != 0:
		_restore_menu()
	_menu_bgm.clear()
	preview_state = 0
	preview_song = -1
	_next_song = -1

func _process(dt: float) -> void:
	preview_tick(dt)
	if voice_t < VOICE_DELAY:   # the Voices sample: the current character's select voice 0.5 s after the last change
		voice_t += dt
		if voice_t >= VOICE_DELAY:
			_play_voice()

func _play_voice() -> void:
	var cue: String = SoloLobby.select_voice(SaveData.sel_char, SoloLobby.japanese_select_voice)
	if cue.is_empty():
		return
	voice_played.append(cue)
	SePlayer.play_cue(cue)

# ---- legend, pens, markers, bars (0x823f12d0)
func play_shown() -> bool:   # widget 40: while usable and the preview state is 0 or 2
	return usable and (preview_state == 0 or preview_state == 2)

func play_label() -> String:
	if preview_state == 2 and song_cur == preview_song:
		return GameText.get_text(12, 86, "Stop Music")
	return GameText.get_text(12, 84, "Play Music")

func _update_legend() -> void:
	var l: Array = [["A", "OK", table.pos(41) - Vector2(24.0, 10.0)], ["B", "Back", table.pos(42) - Vector2(24.0, 10.0)]]
	if play_shown():
		l.append(["X", play_label(), table.pos(40) - Vector2(24.0, 10.0)])
	set_buttons(l)

func _refresh_jukebox() -> void:
	if slot_pen != null:
		slot_pen.visible = mode >= 1 and not slots.is_empty()
		# The parent stays checked until the player returns to its list.
		var animation: StringName = &"a001" if mode == 2 else &"a000"
		if slot_pen.animation != animation:
			slot_pen.play(animation)
		slot_pen.position = (w1080(SLOT_W + slot_cur - slot_top) - SLOT_PEN) * K
	if song_pen != null:
		song_pen.visible = mode == 2
		song_pen.position = (w1080(SONG_W + song_cur - song_top) - SONG_PEN) * K
	if markers.size() > 5:
		markers[4][0].enabled = usable and slot_top > 0
		markers[4][1].enabled = usable and slot_top < slots.size() - SLOT_VISIBLE
		markers[5][0].enabled = usable and song_top > 0
		markers[5][1].enabled = usable and song_top < MusicList.count() - SONG_VISIBLE
	if slot_bar != null:
		slot_bar.layout(SLOT_BAR[1] * K, slots.size(), SLOT_VISIBLE, slot_top)
	if song_bar != null:
		song_bar.layout(SONG_BAR[1] * K, MusicList.count(), SONG_VISIBLE, song_top)
	for b: BoneScroll in [slot_bar, song_bar]:
		if b != null:
			b.visible = b.visible and usable   # 0x823f12d0: both scroll bars only while +0x123 is set
	_update_legend()
	_redraw()

func _on_confirm(i: int) -> void:
	match ROWS[i].id:
		"jukebox": enter_slots()
		"defaults":
			defaults()
			if list.pen:
				list.pen.stop()
				list.pen_check_hold(2.0)
		"done": _leave()

var _leaving := false
# 0x823f0158 (Done and B, before the save check): with a stage camera, re-pick the sound camera mode from its zoom so a changed Play All SFX applies at once (MN-sound-settings-8)
func reapply_sound_camera() -> void:
	var cam := get_viewport().get_camera_2d() if is_inside_tree() else null
	if cam is PlayerCamera:
		SePlayer.set_camera_zoom((cam as PlayerCamera).sound_zoom())

func _leave() -> void:   # 0x823f2b78 stops the preview, then the save message when changed (0x823f2c08), then the page goes
	if _leaving:
		return
	_leaving = true
	_stop_preview_now()
	list.set_active(false)
	reapply_sound_camera()
	var c := changed()
	if c and not in_stage:
		await SaveMessage.save(self)
	closed.emit(c)
	queue_free()

func _unhandled_input(e: InputEvent) -> void:
	if _leaving:
		return
	var a := MenuInput.action_of(e)
	if a == "":
		return
	var fresh := not MenuInput.is_repeat(e)
	if mode == 0:
		if not list.active:
			return
		if a == "menu_left" or a == "menu_right":
			get_viewport().set_input_as_handled()
			step(-1 if a == "menu_left" else 1, fresh)
		return
	get_viewport().set_input_as_handled()
	handle_jukebox(a, fresh)

func handle_jukebox(a: String, fresh := true) -> void:
	if mode == 2 and not preview_input_ok():
		return   # loading / stopping: mode 2 input ignored
	var lr := a == "menu_lb" or a == "menu_rb"
	if lr and not fresh:
		return   # LB / RB act on the pressed edge only
	if mode == 1:
		match a:
			"menu_up", "menu_down": slot_move(-1 if a == "menu_up" else 1, fresh)
			"menu_lb", "menu_rb": slot_move(-1 if a == "menu_lb" else 1, true, true)
			"menu_ok": enter_songs()
			"menu_cancel": back_mode()
	elif mode == 2:
		match a:
			"menu_up", "menu_down": song_move(-1 if a == "menu_up" else 1, fresh)
			"menu_lb", "menu_rb": song_move(-1 if a == "menu_lb" else 1, true, true)
			"menu_x":
				if fresh:
					press_x()
			"menu_ok": choose_song()
			"menu_cancel": back_mode()

func _cached(p: String) -> Texture2D:
	if not _gtex.has(p):
		_gtex[p] = load(p) if ResourceLoader.exists(p) else null
	return _gtex[p]

func row_y(k: int) -> float:   # text bottom of cursor row k (1080p)
	return float(table.at(ROW_W[k]).y)

func w1080(i: int) -> Vector2:   # table position of widget i (1080p)
	return Vector2(float(table.at(i).x), float(table.at(i).y))

func _draw_deco() -> void:
	if font != null:
		table.draw(deco, 1, table.text(1))
	for i in 3:   # bar end ticks (0x824714e0)
		for x in TICK_X:
			deco.draw_line(Vector2(x, row_y(i) - 17.5) * K, Vector2(x, row_y(i) - 9.5) * K, Color.BLACK, 1.0)
	if arrab == null:
		return
	for i in 3:
		table.draw(deco, VALUE_W[i], str(volume(i)))
	table.draw(deco, 19, "On" if play_all() else "Off")
	for i in 3:
		var at := Vector2(BAR_X, row_y(i) - 12.0)
		GuidFrame.BookGauge.draw_fill(deco, at, BAR_LEN, volume(i) / 100.0, BAR_COLOR)
	_draw_jukebox()

func _draw_jukebox() -> void:   # widgets 20..39 (0x823f1ae0 / 0x823f1d60 / 0x823f1e58 / 0x823f26b0)
	var col := MenuWidgetTable.INK if usable else GREY
	var red := Vector2(-K, -K)   # the red copies 26 / 39 share the black widget's table position; the code shifts them by (-1, -1)
	for k in SLOT_VISIBLE:
		var i := slot_top + k
		if i >= slots.size():
			break
		table.draw(deco, SLOT_W + k, slot_text(i), col)
		table.draw(deco, SLOT_SONG_W + k, slot_song_text(i), col)
		if mode != 0 and i == slot_cur:   # Keep the assigned song visible while browsing replacements.
			table.draw(deco, 26, slot_song_text(i), MenuWidgetTable.RED, table.pos(SLOT_SONG_W + k).x + red.x, table.pos(SLOT_SONG_W + k).y + red.y)
	for k in SONG_VISIBLE:
		var i := song_top + k
		if i >= MusicList.count():
			break
		table.draw(deco, SONG_W + k, song_text(i), col)
		if mode == 2 and i == song_cur:   # widget 39
			table.draw(deco, 39, song_text(i), MenuWidgetTable.RED, table.pos(SONG_W + k).x + red.x, table.pos(SONG_W + k).y + red.y)

func _draw_gauges() -> void:
	var track := _cached(GUID + "/frames/008.png")
	var head := _cached(GUID + "/frames/012.png")
	for i in 3:
		var at := Vector2(BAR_X, row_y(i) - 12.0)
		GuidFrame.BookGauge.draw_art(gauges, at, BAR_LEN, volume(i) / 100.0, track, head)
