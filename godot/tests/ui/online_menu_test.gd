# Headless test: godot --headless --path godot --script res://tests/ui/online_menu_test.gd
# Online menus (roadmap M5/20): Online Play -> Co-op Mode (Match Setup) -> Create a Team / Join by IP. Rows, hints, greyed rows the cursor
# skips, back path, arrow rows (Player Max wraps 2..6, Hard only once unlocked), Port / Address entry (typed, pasted "ip:port"), the settings
# dict and the join request, the main menu entry (no Xbox LIVE popup).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SaveData.debug_open_all = false
	OnlineConfig.path = "user://online_test.cfg"   # never touch the real user config
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OnlineConfig.path))   # defaults, not the last run
	await th.setup()
	MenuInput.setup()
	await process_frame
	SaveData.set_current(SaveData.new())
	SaveData.sel_chapter = 1
	SaveData.sel_hard = false
	# main menu -> online
	var mm := MainMenu.new()
	root.add_child(mm)
	await process_frame
	var got := []
	mm.online_play.connect(func(): got.append("online"))
	mm.list.index = 1
	mm._on_confirm(1)
	th.check_eq("Multiplayer opens Online Play", got, ["online"])
	mm.queue_free()
	# Online Play
	var m := OnlineMenu.new()
	root.add_child(m)
	await process_frame
	th.check_eq("Online Play rows", m.list.rows.map(func(r): return r.text), ["Co-op Mode", "Survival Mode"])
	th.check_eq("Survival Mode enabled (M5/28)", m.list.is_enabled(1), true)
	th.check_eq("hint Co-op Mode", m.hint_label.text, "Join forces online and fight your way through the halls of Castlevania.")
	m.list.move(1)
	th.check_eq("cursor moves to Survival Mode", m.list.index, 1)
	m.list.move(-1)
	th.check_eq("and back to Co-op Mode", m.list.index, 0)
	# a real input event reaches the list in the book page (OnlineMenu._input must pass it on to MenuFrame._input; V 2026-11-28: controls froze)
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = &"menu_down"
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame
		await process_frame
	th.check_eq("menu_down input event moves the cursor", m.list.index, 1)
	m.list.move(-1)
	var back_main := []
	m.to_main_menu.connect(func(): back_main.append(1))
	# Match Setup
	m.list.check_on_confirm = false
	m.list.handle("menu_ok")
	th.check_eq("Co-op Mode -> Match Setup", m.page, OnlineMenu.Page.MATCH)
	th.check_eq("Match Setup rows (Join by Code / Join by IP hidden 2026-11-28; Nickname last)", m.list.rows.map(func(r): return r.text), ["Quick Match", "Custom Match", "Create a Team", "Nickname"])
	th.check_eq("left page shows the current name", m.nick_text(), OnlineConfig.player_name())
	th.check_eq("Quick / Custom enabled (M5/32; the server does the matching)", [m.list.is_enabled(0), m.list.is_enabled(1), m.list.is_enabled(2), m.list.is_enabled(3)], [true, true, true, true])
	th.check_eq("cursor starts on Quick Match", m.list.index, 0)
	th.check_eq("hint Quick Match", m.hint_label.text, "Join a Quick Match team.")
	m.list.move(1)
	m.list.move(1)
	th.check_eq("hint Create a Team", m.hint_label.text, "Create a team.")
	m.list.move(-1)
	m.list.move(-1)
	m.list.move(-1)   # wraps to Nickname
	th.check_eq("wrap", m.list.index, 3)
	th.check_eq("hint Nickname", m.hint_label.text, "Choose the name other players see.")
	# Nickname on Match Setup: typed with spaces (shown in the row while typing), saved, 16 characters at most
	m.list.handle("menu_ok")
	th.check_eq("A on Nickname starts typing", m.edit_row, 3)
	m.edit_text("Count Dracula the Third")
	th.check_eq("left page shows the text being typed", [m.nick_editing(), m.nick_text()], [true, "Count Dracula th_"])
	m.edit_commit()
	th.check_eq("nickname typed, trimmed to 16, saved", [OnlineConfig.player_name(), OnlineConfig.player_name().length() <= 16], ["Count Dracula th", true])
	th.check_eq("left page shows the saved name", [m.nick_editing(), m.nick_text()], [false, "Count Dracula th"])
	m.list.handle("menu_ok")
	m.edit_text("Nobody")
	m.edit_cancel()
	th.check_eq("cancel keeps the old name", [OnlineConfig.player_name(), m.nick_text()], ["Count Dracula th", "Count Dracula th"])
	# Join by IP (not listed any more: the page is entered directly)
	m._enter(OnlineMenu.Page.JOIN)
	th.check_eq("-> Join by IP", m.page, OnlineMenu.Page.JOIN)
	th.check_eq("Join rows", m.list.rows.map(func(r): return r.text), ["Address", "Port", "Join"])
	m.join_addr = ""
	var joins := []
	m.join_requested.connect(func(ip, port): joins.append([ip, port]))
	m.list.handle("menu_down")
	m.list.handle("menu_down")
	m.list.handle("menu_ok")
	th.check_eq("Join without an address: the OK popup, no request", [joins.size(), m.popup != null], [0, true])
	m.popup.press("menu_cancel", true)   # notices: B Back (type 3)
	await process_frame
	th.check_eq("popup closed", m.popup, null)
	m.list.index = 0
	m.list.handle("menu_ok")
	th.check_eq("A on Address starts typing", m.edit_row, 0)
	m.edit_text("192.168.1.20:25000")
	m.edit_commit()
	th.check_eq("pasted ip:port is split", [m.join_addr, m.join_port], ["192.168.1.20", 25000])
	m.list.index = 1
	m.list.handle("menu_ok")
	m.edit_text("24x6y8z")   # digits only
	m.edit_commit()
	th.check_eq("port takes digits only", m.join_port, 2468)
	m.list.index = 2
	m.list.handle("menu_ok")
	th.check_eq("Join request", joins, [["192.168.1.20", 2468]])
	th.check_eq("invalid pasted ports keep the previous port", [OnlineMenu.parse_address("host:65536"), OnlineMenu.parse_address("[::1]:12oops"), OnlineMenu.parse_address("host:0")], [["host", -1], ["::1", -1], ["host", -1]])
	th.check_eq("valid port bounds", [OnlineMenu.parse_address("host:1"), OnlineMenu.parse_address("[::1]:65535")], [["host", 1], ["::1", 65535]])
	th.check_eq("parse_address", [OnlineMenu.parse_address("10.0.0.1"), OnlineMenu.parse_address("10.0.0.1:99"), OnlineMenu.parse_address("[::1]:7")], [["10.0.0.1", -1], ["10.0.0.1", 99], ["::1", 7]])
	m.set_busy("Searching for the team...")
	th.check_eq("busy blocks the list", m.list.active, false)
	m.set_busy("")
	# back path
	m._on_back()
	th.check_eq("Back from Join -> Match Setup", m.page, OnlineMenu.Page.MATCH)
	# Create a Team
	m.list.index = 2
	m.list.handle("menu_ok")
	th.check_eq("-> Create a Team", m.page, OnlineMenu.Page.CREATE)
	th.check_eq("Create rows (Private Slots / Country hidden)", m.list.rows.map(func(r): return r.text), ["Player Max", "Team Type", "Port", "Difficulty", "Chapter", "Create Team"])   # ours sit in the hidden Private Slots / Country slots
	th.check_eq("hint Player Max", m.hint_label.text, "Set a maximum number of players for the team.")
	th.check_eq("Player Max default 6", m._value("max"), "6")
	m.change(1)
	th.check_eq("Player Max wraps 6 -> 2", m._value("max"), "2")
	m.change(-1)
	th.check_eq("... and back to 6", m._value("max"), "6")
	m.change(-1)
	th.check_eq("5", m._value("max"), "5")
	m.list.index = 1   # Team Type: Public <-> Invite Only (saved in the config)
	th.check_eq("Team Type default Public", m._value("vis"), "Public")
	m.change(1)
	th.check_eq("Team Type toggles", [m._value("vis"), OnlineConfig.public_lobby], ["Invite Only", false])
	m.change(1)
	th.check_eq("... and back", m._value("vis"), "Public")
	m.list.index = 3   # Difficulty: Hard is locked on a fresh save
	MenuList.record = true
	MenuList.recorded.clear()
	m.change(1)
	th.check_eq("Hard stays locked", m._value("diff"), "Normal")
	th.check_eq("... with SE kind 2 and no NG (exe 0x82403560)", MenuList.recorded, [OnlineMenu.SE_VALUE])
	MenuList.record = false
	SaveData.current().set_cleared(6, false)
	m.change(1)
	th.check_eq("Hard once chapter 6 is cleared", m._value("diff"), "Hard")
	m.change(1)
	th.check_eq("difficulty toggles back", m._value("diff"), "Normal")
	m.list.index = 4   # Chapter: only open chapters
	th.check_eq("chapter 1", m._value("chapter"), "1")
	var open: Array = m.chapters()
	m.change(1)
	th.check_eq("chapter steps to the next open one", SaveData.sel_chapter, open[1])
	m.change(-1)
	m.change(-1)
	th.check_eq("... and wraps backwards", SaveData.sel_chapter, open[open.size() - 1])
	m.change(1)
	th.check_eq("... and forwards", SaveData.sel_chapter, 1)
	th.check_eq("only open chapters are offered (2 needs chapter 1 cleared)", 2 in open, false)
	SaveData.current().set_cleared(1, false)
	th.check_eq("chapter 2 offered once chapter 1 is cleared", 2 in m.chapters(), true)
	m.change(1)
	var sel_before := SaveData.sel_chapter
	SaveData.sel_chapter = 2
	m.list.index = 2
	m.list.handle("menu_ok")
	m.edit_text("30000")
	m.edit_commit()
	var hosts := []
	m.host_requested.connect(func(s): hosts.append(s))
	m.list.index = 5
	m.list.handle("menu_ok")
	th.check_eq("Create Team opens the blank riffle page (0xb) and waits 0.56 s before the request", [m.overlay != null, hosts.size()], [true, 0])
	await th.wait_until(func() -> bool: return hosts.size() == 1, 900, "host request after the riffle page")
	th.check_eq("host request dict (online = register with the server, public by default)", hosts, [{"max": 5, "hard": false, "chapter": 2, "port": 30000, "survival": false, "online": true, "public": true}])
	m.set_busy("")
	await th.wait_until(func() -> bool: return m.overlay == null, 900, "riffle page ends")
	OnlineState.session_last = 7   # (the host request set page 0xb)
	m._on_back()
	th.check_eq("Back from Create -> Match Setup", m.page, OnlineMenu.Page.MATCH)
	th.check_eq("the cursor returns to Create a Team", m.list.index, 2)
	# Join by Code
	m._enter(OnlineMenu.Page.CODE)   # Join by Code is not listed any more
	th.check_eq("-> Join by Code", m.page, OnlineMenu.Page.CODE)
	th.check_eq("Code rows", m.list.rows.map(func(r): return r.text), ["Invite Code", "Join"])
	var codes := []
	m.join_code_requested.connect(func(c): codes.append(c))
	m.list.index = 1
	m.list.handle("menu_ok")
	th.check_eq("Join without a code: notice, no request", [codes.size(), m.popup != null], [0, true])
	m.popup.press("menu_cancel", true)   # notices: B Back (type 3)
	await process_frame
	m.list.index = 0
	m.list.handle("menu_ok")
	m.edit_text("ab0o1i-c2d3ef9")   # upper case, no 0 O 1 I, 6 characters at most
	m.edit_commit()
	th.check_eq("code typed: upper case, only the code alphabet, 6 characters", m.code_text, "ABC2D3")
	m.list.index = 1
	m.list.handle("menu_ok")
	th.check_eq("Join by Code request", codes, ["ABC2D3"])
	m._on_back()
	# Quick Match
	var quicks := []
	m.quick_requested.connect(func(s): quicks.append(s))
	m.list.index = 0
	m.list.handle("menu_ok")
	th.check_eq("Quick Match request carries the create settings", [quicks.size(), quicks[0].get("online"), quicks[0].get("public")], [1, true, true])
	# Custom Match: filter page, then the result list
	m.list.index = 1
	m.list.handle("menu_ok")
	th.check_eq("-> Custom Match filter", m.page, OnlineMenu.Page.CUSTOM)
	th.check_eq("Custom rows (Country hidden)", m.list.rows.map(func(r): return r.text), ["Difficulty", "Chapter", "Begin Search"])
	th.check_eq("filter defaults Any / Any", [m._value("diff"), m._value("chapter")], ["Any", "Any"])
	m.list.index = 0
	m.change(1)
	th.check_eq("difficulty Any -> Normal", m._value("diff"), "Normal")
	m.change(1)
	th.check_eq("Hard is offered once unlocked (set above)", m._value("diff"), "Hard")
	m.change(1)
	th.check_eq("... and wraps to Any", m._value("diff"), "Any")
	m.list.index = 1
	m.change(1)
	th.check_eq("chapter Any -> 1", m._value("chapter"), "1")
	m.change(-1)
	th.check_eq("... back to Any", m._value("chapter"), "Any")
	m.results = [{"id": "aa", "name": "Alice", "chapter": 2, "hard": false, "players": 2, "max": 4, "age_s": 12, "rtc": true}, {"id": "bb", "name": "Bob", "chapter": 1, "hard": true, "players": 1, "max": 6, "age_s": 300}]
	m._enter(OnlineMenu.Page.RESULTS)
	th.check_eq("Select a Team (page 9): the TeamSelect page, two cards, the exe hint", [m.team_select != null, m.team_select.cards.records.size(), m.hint_label.text], [true, 2, "Select a team."])
	var picks := []
	m.join_online_requested.connect(func(id, rtc): picks.append([id, rtc]))
	m.team_select.handle("menu_ok")   # A: "Join this team?"
	m.team_select.handle("menu_ok")   # A on Yes
	m.team_select.cards.step(5.0)
	m.team_select._process(1.0)
	th.check_eq("Yes requests the join with the team's transport (a web demo team is WebRTC)", picks, [["aa", true]])
	m._enter(OnlineMenu.Page.RESULTS)
	m.team_select.handle("menu_cancel")
	m.team_select.cards.step(5.0)
	m.team_select._process(0.1)
	th.check_eq("Back from the results -> filter (Custom Match, Begin Search row)", [m.page, m.team_select == null, m.list.index], [OnlineMenu.Page.CUSTOM, true, 2])
	m._on_back()
	th.check_eq("Back from the filter -> Match Setup", m.page, OnlineMenu.Page.MATCH)
	m._on_back()
	m._on_back()
	th.check_eq("Back from Online Play -> main menu", [m.page, back_main.size()], [OnlineMenu.Page.ONLINE, 1])
	# browser build (M5/33): internet play is WebRTC and works there; only Join by IP (ENet / UDP) gives the notice and stays on Match Setup
	m._enter(OnlineMenu.Page.MATCH)
	m.web_build = true
	var web_rows := {}
	for k in m.list.rows.size():
		web_rows[m.list.rows[k].id] = k
	th.check_eq("web build: no Join by IP / Join by Code rows", [web_rows.has("join"), web_rows.has("code")], [false, false])
	OnlineConfig.webrtc = false   # switched off (or no WebRTC): internet rows give the notice in a browser
	for id in ["quick", "custom", "create"]:
		m._on_confirm(web_rows[id])
		th.check_eq("web build, WebRTC off: " + id + " shows the notice", [m.popup != null, m.page], [true, OnlineMenu.Page.MATCH])
		if m.popup != null:
			m.popup.press("menu_cancel", true)   # notices: B Back (type 3)
	OnlineConfig.webrtc = true   # switched on (needs the extension in this desktop test, as the browser has it built in)
	m._on_confirm(web_rows["custom"])
	th.check_eq("web build: Custom Match opens its page", [m.popup == null, m.page], [true, OnlineMenu.Page.CUSTOM])
	m._on_back()
	m._on_confirm(web_rows["create"])
	th.check_eq("web build: Create a Team opens its page", [m.popup == null, m.page], [true, OnlineMenu.Page.CREATE])
	m._on_back()
	m.web_build = false
	OnlineConfig.webrtc = true   # back to the default
	# ---- layout from the exe widget tables (MN-online-play-1..4, MN-custom-match-create-team-1..4, -7)
	var K := OnlineLayout.K
	var tp := MenuWidgetTable.load_page("online_play")
	th.check_eq("online_play table: static-init x 816 on the title, hint rows at x 1264 / pitch 71", [tp.at(1).x, tp.at(2).x, tp.at(3).x, tp.at(4).y - tp.at(3).y], [816.0, 816.0, 1264.0, 71.0])
	th.check_eq("create_team table: value x 1520 filled in, Player Max label at y 253", [MenuWidgetTable.load_page("create_team").at(7).x, MenuWidgetTable.load_page("create_team").at(5).y], [1520.0, 253.0])
	var o := OnlineMenu.new()
	o.page = OnlineMenu.Page.ONLINE
	OnlineMenu.survival = false
	OnlineState.session_last = 3
	root.add_child(o)
	await process_frame
	th.check_near("Online Play row pitch 71 px x 2/3", o.list.row_h, 71.0 * K)
	th.check_near("pen x = label x - 17", o.list.position.x + o.list.pen_x, (1264.0 - 17.0) * K)
	th.check_near("pen y = label y - 22 (row 0)", o.list.position.y + o.list.row_h * 0.5, (446.0 - 22.0) * K)
	th.check_eq("Online Play: four pictures, the second matching2 flipped", [o.art.size(), o.art[2].flip_v, o.art[1].flip_v], [4, true, false])
	th.check_eq("Online Play legend cells (1300, 948) / (1540, 948)", [o.legend[0][2], o.legend[1][2]], [Vector2(878.67, 646.67), Vector2(1038.67, 646.67)])
	th.check_eq("Online Play cursor row 0 (Co-op stored)", o.list.index, 0)
	OnlineMenu.survival = true
	o._enter(OnlineMenu.Page.ONLINE)
	th.check_eq("... row 1 when Survival is the stored mode", o.list.index, 1)
	OnlineMenu.survival = false
	# Match Setup start row by the page we came from (0x8240cf00)
	for c in [[6, false, 1], [7, false, 2], [8, false, 1], [8, true, 0], [2, false, 0], [9, false, 0]]:
		OnlineState.session_last = c[0]
		OnlineState.quick_flag = c[1]
		o._enter(OnlineMenu.Page.MATCH)
		th.check_eq("Match Setup start row after page %d (quick flag %s)" % [c[0], c[1]], o.list.index, c[2])
	th.check_eq("Match Setup sets the last page 3", OnlineState.session_last, 3)
	th.check_near("Match Setup pen y = 446 - 19", o.list.position.y + o.list.row_h * 0.5, (446.0 - 19.0) * K)
	# Create a Team: start row after a disband (page 11 / 12), rows at the exe's y, Survival leaves Create Team at y 924
	OnlineState.session_last = 11
	o._enter(OnlineMenu.Page.CREATE)
	th.check_eq("Create a Team starts on Create Team after a disband", o.list.index, 5)
	th.check_near("row y: Chapter slot 4 = 741, Create Team 924 (gap 61 px)", o.list.position.y + o.list.row_y(5) + o.list.row_h * 0.5, (924.0 - 19.0) * K)
	th.check_eq("value markers on Player Max, Team Type, Difficulty, Chapter only", markers_of(o), ["chapter", "diff", "max", "vis"])
	var mk: Array = o.markers["max"]
	th.check("Player Max markers at x 1430 / 1578, y 258 (1080p)", mk[0].position.is_equal_approx(Vector2(1430, 258) * K) and mk[1].position.is_equal_approx(Vector2(1578, 258) * K))
	var mk2: Array = o.markers["diff"]
	th.check("Difficulty markers at x 1336 / 1672, y 630", mk2[0].position.is_equal_approx(Vector2(1336, 630) * K) and mk2[1].position.is_equal_approx(Vector2(1672, 630) * K))
	th.check_eq("only the cursor row bobs", [mk[0].animated, mk2[0].animated], [false, false])
	o.list.index = 0
	o._on_row_moved(0)
	th.check_eq("... the cursor row now bobs", [mk[0].animated, mk2[0].animated], [true, false])
	OnlineMenu.survival = true
	OnlineState.session_last = 3
	o._enter(OnlineMenu.Page.CREATE)
	th.check_near("Survival: Create Team still at y 924 (gap 183 px)", o.list.position.y + o.list.row_y(o.list.rows.size() - 1) + o.list.row_h * 0.5, (924.0 - 19.0) * K)
	th.check_eq("Survival skips the Chapter row and its markers", [o.list.rows.map(func(r): return r.id).has("chapter"), o.markers.has("chapter")], [false, false])
	OnlineMenu.survival = false
	# A on a value row: no sound, no pen check, no page change (0x82403560); A on Create Team: SE 4 (+ 1) then the check
	OnlineState.session_last = 3
	o._enter(OnlineMenu.Page.CREATE)
	o.list.check_on_confirm = true
	MenuList.record = true
	MenuList.recorded.clear()
	o.list.handle("menu_ok")
	th.check_eq("A on Player Max: silent, no pen check", [MenuList.recorded, o.list.busy()], [[], false])
	o.list.index = 5
	MenuList.recorded.clear()
	o.list.handle("menu_ok")
	th.check_eq("A on Create Team: kind 4 (kind 1 first) and the pen check", [MenuList.recorded, o.list.busy()], [[4, 1], true])
	MenuList.record = false
	# Custom Match: rows at y 497 / 619 / 802, filters persist between visits, the page we came from picks the row
	o.list._check_t = -1.0
	OnlineState.f_hard = 1
	OnlineState.f_chapter = 0
	OnlineState.session_last = 9
	o._enter(OnlineMenu.Page.CUSTOM)
	th.check_eq("Custom Match after a result list: Begin Search row", o.list.index, 2)
	th.check_near("Custom rows: Difficulty at y 497 (pen 478)", o.list.position.y + o.list.row_h * 0.5, (497.0 - 19.0) * K)
	o._enter(OnlineMenu.Page.MATCH)
	o._enter(OnlineMenu.Page.CUSTOM)
	th.check_eq("filters kept between visits", o._value("diff"), "Hard")
	OnlineState.f_hard = -1
	o.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OnlineConfig.path))
	OnlineConfig.remember("", 30000)
	OnlineConfig.remember("", 65536)
	th.check_eq("invalid port cannot replace the last valid port", OnlineConfig.last_port(), 30000)
	var bad_config := ConfigFile.new()
	bad_config.set_value("online", "port", 70000)
	th.check_eq("write invalid port fixture", bad_config.save(OnlineConfig.path), OK)
	OnlineConfig._loaded = false
	th.check_eq("invalid saved port falls back to default", OnlineConfig.last_port(), NetTransport.PORT)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OnlineConfig.path))
	th.finish()

func markers_of(m: OnlineMenu) -> Array:
	var k := m.markers.keys()
	k.sort()
	return k
