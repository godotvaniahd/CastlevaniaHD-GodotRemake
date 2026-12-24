# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/ui/save_message_test.gd
# Lobby popup (0x823ddba0 / 0x823ddc70) and the save message (0x823dbcc0 / 0x823dbc00), docs/menus/save-popups-notices.md:
# 0.3 s input delay, result per type, "Saving…" gauge (value from the timer, 1.0 s) then the write, "Create save data now?" when no save exists.
extends SceneTree
var th := TestHarness.new(self)
const TMP := "user://save_message_test.rchd"

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	# ---- popup result rules
	var p := LobbyPopup.new()
	root.add_child(p)
	p.show_popup(LobbyPopup.TYPE_YES_NO, 0x100194)
	th.check_eq("no answer before 0.3 s", p.result_of("menu_ok"), 0)
	p.age = 0.3
	th.check_eq("type 2: A = 1 (Yes)", p.result_of("menu_ok"), 1)
	th.check_eq("type 2: B = 2 (No)", p.result_of("menu_cancel"), 2)
	p.type = LobbyPopup.TYPE_BACK
	th.check_eq("type 3: B = 1, A nothing", [p.result_of("menu_cancel"), p.result_of("menu_ok")], [1, 0])
	p.type = LobbyPopup.TYPE_A
	th.check_eq("type 1: A = 1, B nothing", [p.result_of("menu_ok"), p.result_of("menu_cancel")], [1, 0])
	p.type = LobbyPopup.TYPE_GAUGE
	th.check_eq("type 4: no input", [p.result_of("menu_ok"), p.result_of("menu_cancel")], [0, 0])
	th.check_eq("texts", [GameText.get_text(16, 404), GameText.get_text(11, 21)], ["Create save data now?", "Saving…"])
	th.check_eq("INK black", LobbyPopup.INK, Color(0, 0, 0))
	if p.font != null:
		p.type = LobbyPopup.TYPE_A
		th.check_eq("message box 224 high with a button", p.msg_box().size.y, 224.0)
		p.type = 0
		var b := p.msg_box()
		th.check_eq("type 0 box 272 high, centre y 560", [b.size.y, b.position.y + b.size.y * 0.5], [272.0, 560.0])
		var one := p.layout("Hi", b, 1.5, true)
		th.check_eq("one line at 1.5, centred on 560", [one.sc, absf(one.top + one.h * 0.5 - 560.0 * LobbyPopup.S) < 0.01], [1.5, true])
		var many := p.layout("a\nb\nc\nd\ne", LobbyPopup.MSG_BOX, 1.5, true)
		th.check_eq("too tall at 1.5 falls back to 1.0", many.sc, 1.0)
		# font metrics of 03mlscv.kbf (docs/menus/save-popups-notices.md "Font 3 metrics"): 38 px cell, 43 px line; pass 1 pitch (43 - 2) x scale, the retry 43
		th.check_eq("pass 1 at 1080p: glyphs 57 px, pitch 61.5, four lines 246 px high", [snappedf(38.0 * one.k / LobbyPopup.S, 0.01), snappedf(one.pitch / LobbyPopup.S, 0.01), snappedf(p.layout("a\nb\nc\nd", b, 1.5, true).h / LobbyPopup.S, 0.01)], [57.0, 61.5, 246.0])
		var four := p.layout("a\nb\nc\nd", LobbyPopup.MSG_BOX, 1.5, true)
		th.check_eq("four lines do not fit 224 px: glyphs 38 px, pitch 43", [four.sc, snappedf(38.0 * four.k / LobbyPopup.S, 0.01), snappedf(four.pitch / LobbyPopup.S, 0.01)], [1.0, 38.0, 43.0])
		var btn := p.layout("a very long button text " .repeat(10), Rect2(640, 648, 1088, 48), 1.0, false)
		th.check_eq("button text does not wrap", btn.lines.size(), 1)
	p.queue_free()
	# ---- not booted (tests, before Press Start): no popup, nothing written
	var host := Control.new()
	root.add_child(host)
	await process_frame
	var was_booted := SaveData._booted
	SaveData._booted = false
	th.check_eq("not booted: returns false at once", await SaveMessage.save(host), false)
	th.check_eq("in a stage: returns false at once", await SaveMessage.save(host, true), false)
	th.check_eq("no popup left", host.get_children().filter(func(c): return c is SaveMessage).size(), 0)
	# ---- booted, save exists: gauge 1.0 s then the write
	var old_path := SaveData.path
	var old_exists := SaveData.save_exists
	SaveData.path = TMP
	SaveData._booted = true
	SaveData.save_exists = true
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(TMP)
	var res := [null]
	var run := func() -> void: res[0] = await SaveMessage.save(host)
	run.call()
	await process_frame
	var m: SaveMessage = host.get_children().filter(func(c): return c is SaveMessage)[0] if host.get_children().any(func(c): return c is SaveMessage) else null
	th.check_eq("saving popup shown (type 4, Saving…)", m != null and m.type == LobbyPopup.TYPE_GAUGE and m.text_id == 0xb0015, true)
	await create_timer(0.5).timeout
	var mid: float = m.value if is_instance_valid(m) else -1.0
	th.check_eq("gauge about half way at 0.5 s", mid > 35.0 and mid < 65.0, true)
	th.check_eq("not written yet at 0.5 s", FileAccess.file_exists(TMP), false)
	await create_timer(0.7).timeout
	await _frames(2)
	th.check_eq("written after 1.0 s, returns true", [FileAccess.file_exists(TMP), res[0]], [true, true])
	th.check_eq("popup gone", is_instance_valid(m), false)
	DirAccess.remove_absolute(TMP)
	# ---- no save yet: Create save data now? No -> nothing saved
	SaveData.save_exists = false
	res[0] = null
	run.call()
	await process_frame
	m = host.get_children().filter(func(c): return c is SaveMessage)[0]
	th.check_eq("asks Create save data now? (type 2)", [m.type, m.text_id], [LobbyPopup.TYPE_YES_NO, 0x100194])
	m.age = 0.3
	m._on_answer(2)
	await _frames(2)
	th.check_eq("No: nothing written, false", [FileAccess.file_exists(TMP), res[0], SaveData.save_exists], [false, false, false])
	# Yes -> saving -> written, save flag set
	res[0] = null
	run.call()
	await process_frame
	m = host.get_children().filter(func(c): return c is SaveMessage)[0]
	m._on_answer(1)
	th.check_eq("Yes: the saving gauge", m.type, LobbyPopup.TYPE_GAUGE)
	await create_timer(1.2).timeout
	await _frames(2)
	th.check_eq("Yes: written, true, save flag 1", [FileAccess.file_exists(TMP), res[0], SaveData.save_exists], [true, true, true])
	DirAccess.remove_absolute(TMP)
	SaveData.path = old_path
	SaveData.save_exists = old_exists
	SaveData._booted = was_booted
	host.queue_free()
	await process_frame
	th.finish()
