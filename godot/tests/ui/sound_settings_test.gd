# Sound Settings page 0x15 (docs/menus/sound-settings.md): rows, volume steps and wrap, Play All SFX, Defaults, live bus level, Done / save;
# jukebox MN-sound-settings-2..6 (music list, slots, validation, modes 1 / 2, X preview states, Voices sample) and the stage BGM override (-7).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	_check_book_gauge()
	MenuInput.setup()
	SaveData.set_current(SaveData.new_game())
	var s := SoundSettings.create(SaveData.current())
	root.add_child(s)
	await process_frame
	th.check_eq("rows", s.list.rows.map(func(r): return r.text), ["Music", "SFX", "Voices", "Play All SFX", "Music Settings", "Defaults", "Done"])
	th.check_eq("Music Settings not usable without a cleared chapter: grey, skipped", s.list.is_enabled(4), false)
	th.check_eq("no scroll bars while the jukebox is not usable (0x823f12d0, +0x123)", [s.slot_bar.visible, s.song_bar.visible], [false, false])
	th.check_eq("defaults 100 / 100 / 100, Play All SFX off", [s.volume(0), s.volume(1), s.volume(2), s.play_all()], [100, 100, 100, false])
	var y4 := s.list.position.y + s.list.row_y(4) + s.list.row_h * 0.5 + 0.35 * 32
	var y6 := s.list.position.y + s.list.row_y(6) + s.list.row_h * 0.5 + 0.35 * 32
	th.check_eq("row bottoms 507 / 1014 x 2/3", [snappedf(y4, 0.01), snappedf(y6, 0.01)], [338.0, 676.0])
	th.check_eq("static widgets from the exe table `sound_settings`: 43, title (816, 208), volume value x 1120 right-aligned, Play All value centred at (912, 468), list text x 528 x 2/3", [s.table.count(), s.table.at(1).x, s.table.at(1).y, s.table.at(16).x, s.table.at(16).align, s.table.at(19).x, s.table.at(19).y, snappedf(s.list.position.x + s.list.text_x, 0.01)], [43, 816.0, 208.0, 1120.0, 2.0, 912.0, 468.0, 352.0])
	th.check_eq("no pending sample on open", s.voice_t, 0.5)
	_check_live_levels(s)
	th.check_eq("Defaults does not schedule a voice", s.voice_t, 0.5)
	s.list.index = 0
	s.step(-1)
	th.check_eq("left: Music 99, the bus follows (-0.087 dB)", [s.volume(0), roundi(SoundVolume.offset_db(0) * 1000.0)], [99, -87])
	s.step(1)
	s.step(1, false)
	th.check_eq("held right at 100 stops", s.volume(0), 100)
	s.step(1, true)
	th.check_eq("fresh right at 100 wraps to 0 (silent)", [s.volume(0), SoundVolume.offset_db(0)], [0, SoundVolume.SILENT_DB])
	s.step(-1, true)
	th.check_eq("fresh left at 0 wraps to 100", s.volume(0), 100)
	s.list.index = 3
	s.step(1)
	th.check_eq("Play All SFX flips on", s.play_all(), true)
	s.list.index = 2
	s.step(-1)
	s.list.index = 5
	s.list.confirm()
	th.check_eq("Defaults: 100s, Play All SFX off", [s.volume(2), s.play_all()], [100, false])
	th.check_eq("nothing changed after Defaults", s.changed(), false)
	th.check_eq("Defaults checks immediately", s.list.pen.animation, &"a001")
	s.list._process(s.list._check_time() + 1.99)
	th.check_eq("Defaults holds the completed check", s.list.pen.animation, &"a001")
	s.list._process(0.02)
	th.check_eq("Defaults check expires", s.list.pen.animation, &"a000")
	s.list.confirm()
	s.list.move(-1)
	th.check_eq("moving clears the Defaults check", [s.list.pen.animation, s.list.pen_hold], [&"a000", 0.0])
	s.list.index = 1
	s.step(-1)
	var got := []
	s.closed.connect(func(c): got.append(c))
	await s._leave()
	th.check_eq("Done after a change: closed(true) (no save before boot)", got, [true])
	s.queue_free()
	await process_frame
	await _leave_reapply()
	await _jukebox()
	_override()
	th.finish()

func _jukebox() -> void:
	th.check_eq("FNV-1 32 of \"a\" (0x825bff28)", MusicList.fnv1("a"), 0x050c5d7e)
	var e: Array = MusicList.entries()
	th.check_eq("music list: 17 base cues first, then DLC songs", [e.size() >= 17, e[0].cue, e[0].name, e[16].cue], [true, "BGM_1_1", "Ruined Castle Corridor", "BGM_3_B4"])
	var sv := SaveData.new_game()
	sv.set_cleared(1, false)
	sv.set_cleared(6, true)
	sv.set_bgm_flag(1, 0, true)
	sv.set_bgm_slot(1, 0, MusicList.fnv1("BGM_2_1"))   # a valid choice is kept
	sv.set_bgm_slot(1, 1, 12345)                       # flag off -> reset to the own cue
	SaveData.set_current(sv)
	var s := SoundSettings.create(sv)
	root.add_child(s)
	await process_frame
	th.check_eq("usable with a cleared chapter", [s.usable, s.list.is_enabled(4)], [true, true])
	th.check_eq("the song list has its scroll bar then", s.song_bar.visible, true)
	th.check_eq("slots: ch 1 stage / boss, ch 6 stage / boss 1 / boss 2 (third track)", s.slots, [[1, 0], [1, 1], [6, 0], [6, 1], [6, 2]])
	th.check_eq("slot texts", [s.slot_text(0), s.slot_text(1), s.slot_text(3), s.slot_text(4)], ["Chapter 1 Stage Music", "Chapter 1 Boss Music", "Chapter 6 Boss Music 1", "Chapter 6 Boss Music 2"])
	th.check_eq("validation keeps a valid word, resets the rest to the own cue", [MusicList.cue_of(sv.bgm_slot(1, 0)), MusicList.cue_of(sv.bgm_slot(1, 1)), MusicList.cue_of(sv.bgm_slot(6, 2)), sv.bgm_flag(1, 1)], ["BGM_2_1", "BGM_1_B1", "BGM_3_B3", true])
	th.check_eq("validation alone is no change", s.changed(), false)
	th.check_eq("widget 40 shown, Play Music", [s.play_shown(), s.play_label()], [true, "Play Music"])
	s.list.index = 4
	_check_highlights(s, [])
	s.enter_slots()
	th.check_eq("A on Music Settings: mode 1", [s.mode, s.list.active], [1, false])
	_check_pens(s, true, false)
	s.handle_jukebox("menu_up", false)
	th.check_eq("held up at the top does not wrap", s.slot_cur, 0)
	s.handle_jukebox("menu_up", true)
	th.check_eq("fresh up wraps to the last slot, window follows", [s.slot_cur, s.slot_top], [4, 2])
	_check_highlights(s, [26])
	s.handle_jukebox("menu_lb", true)
	th.check_eq("LB: cursor - 2 and the window with it", [s.slot_cur, s.slot_top], [2, 0])
	# the windows scroll before the edge (0x823f0158): slots down from row top + 1, up from top + 1; songs down from top + 8, up from top + 3
	var seq := func(cur: String, top: String, d: String, n: int) -> Array:
		var out := []
		for i in n:
			s.handle_jukebox(d, true)
			out.append([s.get(cur), s.get(top)])
		return out
	s.slot_cur = 0
	s.slot_top = 0
	th.check_eq("slots down: the cursor stays on the middle row", seq.call("slot_cur", "slot_top", "menu_down", 5), [[1, 0], [2, 1], [3, 2], [4, 2], [0, 0]])
	s.handle_jukebox("menu_up", true)
	th.check_eq("slots up: the same", seq.call("slot_cur", "slot_top", "menu_up", 4), [[3, 2], [2, 1], [1, 0], [0, 0]])
	for m in s.markers: for h in m: h.pulse_t = 0.0
	s.handle_jukebox("menu_rb", true)
	th.check_eq("RB in the slot list lights the song list's marker (as compiled)", [s.markers[4][1].pulse_t > 0.0, s.markers[5][1].pulse_t > 0.0], [false, true])
	s.enter_songs()
	s.song_cur = 0
	s.song_top = 0
	th.check_eq("songs down: from row top + 8", seq.call("song_cur", "song_top", "menu_down", 10).slice(7), [[8, 0], [9, 1], [10, 2]])
	th.check_eq("songs up: from row top + 3", seq.call("song_cur", "song_top", "menu_up", 7).slice(4), [[5, 2], [4, 1], [3, 0]])
	s.handle_jukebox("menu_cancel", true)
	s.slot_top = 0
	s.slot_cur = 1
	s.song_cur = 20
	s.handle_jukebox("menu_ok", true)
	th.check_eq("A: mode 2, song top = clamp(cursor - 6)", [s.mode, s.song_top], [2, 14 if MusicList.count() >= 26 else maxi(MusicList.count() - 12, 0)])
	_check_highlights(s, [26, 39])
	_check_pens(s, true, true)
	s.song_cur = 5
	s.press_x()
	th.check_eq("X: menu music fades (state 5)", [s.preview_state, s.preview_song], [5, 5])
	s.handle_jukebox("menu_down", true)
	th.check_eq("mode 2 input ignored while loading", s.song_cur, 5)
	s.preview_tick(1.0)
	th.check_eq("after the fade: state 1 (no menu music)", s.preview_state, 1)
	s.preview_tick(0.016)
	th.check_eq("state 2: the preview plays BGM_2_1", [s.preview_state, s.preview.cue_name], [2, "BGM_2_1"])
	th.check_eq("preview starts at the configured cue level", is_equal_approx(s.preview.volume_db, s.preview._level()), true)
	s.preview_tick(0.25)
	th.check_eq("playing preview holds its level", is_equal_approx(s.preview.volume_db, s.preview._level()), true)
	th.check_eq("cursor on the playing song: Stop Music", s.play_label(), "Stop Music")
	s.song_cur = 6
	s.press_x()
	th.check_eq("X on another song: stop, then that one", [s.preview_state, s.preview_song, s._next_song], [3, -1, 6])
	s.preview_tick(0.5)
	s.preview_tick(0.016)
	th.check_eq("the new song plays", [s.preview_state, s.preview.cue_name], [2, "BGM_2_2"])
	th.check_eq("switched preview starts at its own cue level", is_equal_approx(s.preview.volume_db, s.preview._level()), true)
	s.choose_song()
	_check_pens(s, true, false)
	th.check_eq("A: the hash goes into the slot, preview stops, mode 1", [MusicList.cue_of(sv.bgm_slot(1, 1)), s.preview_state, s.mode], ["BGM_2_2", 3, 1])
	s.preview_tick(0.5)
	s.preview_tick(0.016)
	th.check_eq("menu music back: state 0", s.preview_state, 0)
	th.check_eq("a slot change counts as changed", s.changed(), true)
	s.enter_songs()
	s.handle_jukebox("menu_cancel", true)
	_check_pens(s, true, false)
	s.handle_jukebox("menu_cancel", true)
	_check_pens(s, false, false)
	th.check_eq("B in mode 1: mode 0, list active", [s.mode, s.list.active], [0, true])
	s.defaults()
	th.check_eq("Defaults resets the slots to the chapters' own cues", [MusicList.cue_of(sv.bgm_slot(1, 0)), MusicList.cue_of(sv.bgm_slot(1, 1))], ["BGM_1_1", "BGM_1_B1"])
	SaveData.sel_char = SaveData.SOMA
	s.voice_played.clear()
	s.list.index = 2
	s.step(-1)
	s.step(1)
	s._process(0.3)
	th.check_eq("no voice before 0.5 s", s.voice_played, [])
	s.defaults()
	th.check_eq("Defaults preserves elapsed voice delay", is_equal_approx(s.voice_t, 0.3), true)
	s._process(0.25)
	th.check_eq("Voices sample: Soma's select voice 0.5 s after the last change", s.voice_played, ["VX_SOM_SELECT"])
	s.queue_free()
	await process_frame
	var st := SoundSettings.create(sv, true)
	root.add_child(st)
	await process_frame
	th.check_eq("in a stage: Music Settings grey, no widget 40", [st.usable, st.list.is_enabled(4), st.play_shown()], [false, false, false])
	st.queue_free()
	await process_frame

func _override() -> void:   # MN-sound-settings-7 (0x82593438)
	var sv := SaveData.new_game()
	SaveData.set_current(sv)
	th.check_eq("no slot word: the record cues", [StageBgm.cue_slot("00_00", -1), StageBgm.cue_slot("00_00", 0), StageBgm.cue_slot("00_08", 1)], ["BGM_1_1", "BGM_1_B1", "BGM_3_B3"])
	sv.set_bgm_slot(1, 0, MusicList.fnv1("BGM_3_3"))
	sv.set_bgm_slot(1, 1, MusicList.fnv1("BGM_2_B2"))
	sv.set_bgm_slot(6, 2, MusicList.fnv1("BGM_1_B2"))
	th.check_eq("slot words override stage / boss / extra", [StageBgm.cue_slot("00_00", -1), StageBgm.cue_slot("00_00", 0), StageBgm.cue_slot("00_08", 1)], ["BGM_3_3", "BGM_2_B2", "BGM_1_B2"])
	th.check_eq("no extra: the (overridden) boss cue", StageBgm.cue_slot("00_00", 1), "BGM_2_B2")
	var b := BgmPlayer.create("00_00")
	root.add_child(b)
	b.play_stage()
	th.check_eq("BgmPlayer.play_stage uses the override", b.cue_name, "BGM_3_3")
	b.queue_free()
	SaveData.set_current(SaveData.new_game())

# MN-sound-settings-8: leaving re-picks the sound camera mode from the stage camera's zoom (Full Screen + Play All SFX -> mode 11)
func _leave_reapply() -> void:
	var host := Node2D.new()
	var cam := PlayerCamera.new()
	host.add_child(cam)
	root.add_child(host)
	cam.setup(Vector2(2000, 1000))
	cam.make_current()
	for i in PlayerCamera.slots.size():
		if PlayerCamera.slots[i] == PlayerCamera.FULL:
			cam.slot = i
	th.check_near("Full Screen: sound zoom 0", cam.sound_zoom(), 0.0)
	var s := SoundSettings.create(SaveData.current())
	root.add_child(s)
	await process_frame
	s.save.block[SaveData.O_VOLUMES + 3] = 1
	SePlayer.cam_mode = 9
	await s._leave()
	th.check_eq("leave with Play All SFX in Full Screen: mode 11", SePlayer.cam_mode, 11)
	var s2 := SoundSettings.create(SaveData.current())
	root.add_child(s2)
	await process_frame
	s2.save.block[SaveData.O_VOLUMES + 3] = 0
	await s2._leave()
	th.check_eq("Play All SFX off: mode 10", SePlayer.cam_mode, 10)
	host.queue_free()
	await process_frame


## Exercise fractional scrolling and a subpixel fill independently of the art assets.
func _check_book_gauge() -> void:
	const Gauge = GuidFrame.BookGauge
	_check_slider_span(Vector2(SoundSettings.BAR_X, 258), SoundSettings.BAR_LEN, 238)
	for x: float in WindowSettings.BAR_X:
		_check_slider_span(Vector2(x, WindowSettings.BAR_Y[0]), WindowSettings.BAR_LEN, 350)
	_check_slider_span(CameraSettings.BAR_AT, CameraSettings.BAR_LEN, 364)
	var at: Vector2 = Vector2(10.75, -3.75)
	var k: float = 2.0 / 3.0
	th.check("track snaps after camera offset", Gauge.track_origin(at).is_equal_approx(Vector2(10, 2) * k))
	var rates: Array[float] = [0.0, 0.01, 0.5, 1.0]
	var lengths: Array[float] = [0.0, 0.75, 37.5, 75.0]
	var centers: Array[int] = [10, 11, 48, 85]
	for i: int in rates.size():
		var rect: Rect2 = Gauge.fill_rect(at, 79.0, rates[i])
		var expected: Rect2 = Rect2(Vector2(12.75, -8.75) * k, Vector2(lengths[i], 9) * k)
		th.check("gauge fill at %s" % rates[i], rect.is_equal_approx(expected))
		var center: Vector2 = Gauge.head_origin(at, 79.0, rates[i])
		th.check("gauge head at %s" % rates[i], center.is_equal_approx(Vector2(centers[i], -2) * k))


func _check_slider_span(at: Vector2, width: float, span: float) -> void:
	const Gauge = GuidFrame.BookGauge
	for rate: float in [0.0, 0.5, 1.0]:
		var expected := Rect2(at + Vector2(2, -5), Vector2(span * rate, 9))
		var rect := Gauge.fill_rect(at, width, rate)
		th.check("fill at %s rate %s" % [at, rate], Rect2(rect.position * 1.5, rect.size * 1.5).is_equal_approx(expected))
		var head := Gauge.head_origin(at, width, rate) * 1.5
		th.check("head at %s rate %s" % [at, rate], head.is_equal_approx(Vector2(at.x + span * rate, int(at.y + 1))))

func _check_live_levels(s: SoundSettings) -> void:
	var effect := AudioStreamPlayer2D.new()
	var voice := AudioStreamPlayer.new()
	root.add_child(effect)
	root.add_child(voice)
	effect.volume_db = -12.0
	voice.volume_db = -3.0
	SePlayer._track(effect, "test_effect", {}, -12.0, 0.0)
	SePlayer._track(voice, "test_voice", {"voice": true}, -3.0, 0.0)
	s.set_volume(1, 50)
	th.check_eq("live SFX keeps distance gain and leaves voice alone", [roundi(effect.volume_db * 100), voice.volume_db], [-1802, -3.0])
	s.set_volume(2, 0)
	th.check_eq("live voice mutes independently", [roundi(effect.volume_db * 100), voice.volume_db], [-1802, -83.0])
	s.defaults()
	th.check_eq("defaults restore both active levels", [effect.volume_db, voice.volume_db], [-12.0, -3.0])
	SePlayer._set_fade_progress(0.5, SePlayer._active.back())
	s.set_volume(2, 50)
	th.check_eq("mid-fade slider keeps progress", roundi(voice.volume_db * 100), -4451)
	SePlayer._set_fade_progress(1.0, SePlayer._active.back())
	th.check_eq("fade ends at updated voice level", roundi(voice.volume_db * 100), -902)
	s.defaults()
	effect.queue_free()
	voice.queue_free()

class HighlightRecorder extends MenuWidgetTable:
	var highlights: Dictionary = {}

	func draw(_canvas: CanvasItem, index: int, title: String, color: Color = INK, x: float = NAN, y: float = NAN, _copy: Vector2 = Vector2.ZERO) -> void:
		if color == RED:
			highlights[index] = [title, Vector2(x, y)]

func _check_highlights(s: SoundSettings, expected: Array) -> void:
	var original: MenuWidgetTable = s.table
	var recorder := HighlightRecorder.new()
	recorder.widgets = original.widgets
	s.table = recorder
	s._draw_jukebox()
	s.table = original
	th.check_eq("red song rows in mode %d" % s.mode, recorder.highlights.keys(), expected)
	if 26 in expected:
		var at: Vector2 = original.pos(23 + s.slot_cur - s.slot_top) - Vector2.ONE * MenuWidgetTable.K
		th.check_eq("highlight follows the assigned song", recorder.highlights.get(26), [s.slot_song_text(s.slot_cur), at])

func _check_pens(s: SoundSettings, row_checked: bool, slot_checked: bool) -> void:
	for pen: AnimatedSprite2D in [s.list.pen, s.slot_pen]:
		if pen.animation == &"a001":
			pen.animation_finished.emit()
	th.check_eq("row pen after check animation in mode %d" % s.mode,
		[s.list.pen.visible, s.list.pen.animation], [true, &"a001" if row_checked else &"a000"])
	th.check_eq("slot pen after check animation in mode %d" % s.mode,
		[s.slot_pen.visible, s.slot_pen.animation], [row_checked, &"a001" if slot_checked else &"a000"])
	th.check_eq("song pen in mode %d" % s.mode, s.song_pen.visible, slot_checked)
