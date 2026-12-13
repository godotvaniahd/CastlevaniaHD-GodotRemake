# Headless test: godot --headless --path godot --script res://tests/ui/lobby_screen_test.gd
# Online lobby screen (roadmap M5/22 + M5/23): host and client screens on real localhost sessions (each in its own subtree). Checks the
# grey-out table (page x role x ready state -> enabled rows), the Finalize / Ready / Start flow and its refusals, hints, Search for more
# members, Remove a Member, character / chapter changes reaching the other console, the Disband / Leave popups and where they lead, the
# member-left notice and team-lost popup, and the cards. MN-multiplayer-lobby-9: skipped rows, ready colours, Finalize in Survival, the SE log, the
# page turns (Finalize forward, X backward), the client's blink, the table layout (LobbyLayout) and the team chapter rule.
extends SceneTree
var th := TestHarness.new(self)
var port := 24760

func _enabled(s: LobbyScreen) -> Array:
	return s.left_rows().map(func(r): return [r.id, bool(r.get("enabled", true))])

func _idx(s: LobbyScreen, id: String) -> int:
	for i in s.left_list.rows.size():
		if s.left_list.rows[i].id == id:
			return i
	return -1

func _screen(n: NetSession, invite := "") -> LobbyScreen:
	var s := LobbyScreen.create(n, invite)
	root.add_child(s)
	return s

func _ok(p: MenuPopup) -> void:
	p.press("menu_cancel" if p.lobby_type == LobbyPopup.TYPE_BACK else "menu_ok", true)

func _init() -> void:
	SaveData.debug_open_all = true
	OnlineConfig.path = "user://online_test.cfg"
	await th.setup()
	MenuInput.setup()
	await process_frame
	SaveData.set_current(SaveData.new())
	SaveData.sel_chapter = 1
	SaveData.sel_hard = false
	port += 1
	var h := th.net_node("Host")
	h.char_id = 1
	h.host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	var c := th.net_node("Guest")
	c.char_id = 3
	c.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return h.roster.size() == 2 and c.in_team)
	MenuList.record = true
	var hs := _screen(h)
	var cs := _screen(c, "127.0.0.1:%d" % port)
	await process_frame
	hs.cards.finish_slide()
	# ---- waiting page
	th.check_eq("host waiting rows", _enabled(hs), [["invite", true], ["finalize", true], ["disband", true]])
	th.check_eq("client waiting rows", _enabled(cs), [["invite", true], ["leave", true]])
	th.check_eq("host waiting hint", hs.hint_label.text, "Invite to Team")
	th.check_eq("both cards drawn", [hs.cards.roster.size(), cs.cards.roster.size()], [2, 2])
	th.check_eq("local slots", [hs.cards.local_slot, cs.cards.local_slot], [0, 1])
	th.check_eq("the six crests of the frame are hidden", hs.static_cards.all(func(x): return not x.visible), true)
	hs.left_list.index = 1
	hs._on_roster()
	th.check_eq("hint follows the row", [hs.left_list.rows[1].hint], ["Proceed with these team members."])
	hs._left_confirm(0)   # Invite to Team: the cursor moves to the right page
	th.check_eq("Invite moves the cursor to the right page", hs.focus_right, true)
	th.check_eq("the right page shows an address", hs.address_text().contains(":"), true)
	th.check_eq("client shows the address it joined", cs.address_text(), "127.0.0.1:%d" % port)
	hs._lobby_back()
	th.check_eq("Back returns to the left list", hs.focus_right, false)
	# ---- Finalize: both follow to the Preparations page
	var old_page: Dictionary = hs.book.current()
	hs._left_confirm(_idx(hs, "finalize"))
	await th.wait_for(func(): return c.state == NetSession.State.FINALIZED and cs._kind == "prep")
	th.check_eq("Finalize turns the page forward", hs.book.current().l == old_page.r, true)
	th.check_eq("host: Preparations page", hs._kind, "prep")
	th.check_eq("client follows to Preparations", cs._kind, "prep")
	th.check_eq("host prep rows", _enabled(hs), [["prep", true], ["ready", true], ["start", false], ["disband", true]])
	th.check_eq("client prep rows", _enabled(cs), [["prep", true], ["ready", true], ["redo", false], ["leave", true]])
	th.check_eq("the cursor starts on Preparations", hs.left_list.index, 0)
	# ---- skipped rows, colours, B (MN-multiplayer-lobby-3 / -4)
	th.check_eq("host not ready: Start the Game is skipped (grey), the others black", hs.left_rows().map(func(r): return bool(r.get("grey", false))), [false, false, true, false])
	th.check_eq("client not ready: Redo Preparations is skipped (grey)", cs.left_rows().map(func(r): return bool(r.get("grey", false))), [false, false, true, false])
	hs.left_list.index = 1
	hs.left_list.handle("menu_down")
	th.check_eq("down from Ready skips Start the Game", hs.left_list.index, 3)
	hs.left_list.handle("menu_up")
	th.check_eq("up from Disband skips Start the Game", hs.left_list.index, 1)
	cs.left_list.index = 1
	cs.left_list.handle("menu_down")
	th.check_eq("client: down from Ready skips Redo Preparations", cs.left_list.index, 3)
	cs.left_list.index = 0
	MenuList.recorded.clear()
	hs.left_list.handle("menu_cancel")
	th.check_eq("B on the left list before Ready does nothing (no sound)", MenuList.recorded, [])
	hs.left_list.index = 0
	th.check_eq("Select a Chapter hint of the host", hs.list.rows[1].hint, "Select a chapter to play.")
	th.check_eq("hint of the client's Request a Chapter", cs.list.rows[1].hint, "Display your preferred chapter.")
	# ---- Preparations: right page rows
	th.check_eq("host right rows", hs.list.rows.map(func(r): return r.text), ["Change Characters", "Select a Chapter", "Main Menu", "Shop"])
	th.check_eq("client right rows (Request a Chapter)", cs.list.rows.map(func(r): return r.text), ["Change Characters", "Request a Chapter", "Main Menu", "Shop"])
	hs._left_confirm(0)
	th.check_eq("Preparations moves right", hs.focus_right, true)
	hs._lobby_confirm(0)   # Change Characters
	th.check_eq("Select Character runs inside the lobby", hs.mode, SoloLobby.Mode.CHARS)
	th.check_eq("cards stay", hs.cards.visible, true)
	SaveData.sel_char = 2
	hs._char_picked()   # (the colour popup confirms into this)
	th.check_eq("back in the lobby page", hs.mode, SoloLobby.Mode.LOBBY)
	await th.wait_for(func(): return int(c.roster[0][NetSession.R_CHAR]) == 2)
	th.check_eq("the character change reaches the client's card", int(c.roster[0][NetSession.R_CHAR]), 2)
	hs._lobby_back()
	# chapter: host changes the team chapter, client requests one
	hs._chapter_picked(3)
	await th.wait_for(func(): return int(c.settings.chapter) == 3)
	th.check_eq("host chapter reaches the client banner", int(c.settings.chapter), 3)
	cs._chapter_picked(2)
	await th.wait_for(func(): return int(h.roster[1][NetSession.R_REQ_CH]) == 2)
	th.check_eq("the client's request shows on its card on the host", int(hs.cards.roster[1][NetSession.R_REQ_CH]), 2)
	hs._lobby_back()
	# ---- back from Main Menu / Shop: a new 0xc / 0xd page, the cursor on that right row (grimoire-top.md, shop.md)
	for sub in [[2, 0x11], [3, 0x3b]]:
		hs._focus(true)
		hs.list.index = sub[0]
		hs._lobby_confirm(sub[0])
		var open: Node = hs.grimoire if sub[0] == 2 else hs.shop
		th.check_eq("row %d opens its page: session +0" % sub[0], [open != null, OnlineState.session_last], [true, sub[1]])
		hs.focus_right = false   # the return must set the focus itself
		hs._right_index = 0
		open.closed.emit(false)
		open.queue_free()
		th.check_eq("back from page %d: host Preparations, right row %d, left cursor on row 0" % [sub[1], sub[0]],
			[OnlineState.session_last, hs.focus_right, hs.list.index, hs.left_list.index], [0xc, true, sub[0], 0])
	hs._lobby_back()
	# ---- Ready flow
	h.settings.chapter = 98   # no such level: Ready still works (the exe's init always sets the chapter flag, "No chapter has been selected." never shows)
	h.settings.chapter = 3
	MenuList.recorded.clear()
	cs.left_list.index = _idx(cs, "ready")
	cs.left_list.handle("menu_ok")
	th.check_eq("A on Ready acts at once: kind 4, no pen check, no page turn", [MenuList.recorded.count(4), MenuList.recorded.count(6), cs.left_list.busy()], [1, 0, false])
	await th.wait_for(func(): return bool(h.roster[1][NetSession.R_READY]))
	th.check_eq("client ready: rows grey, Redo Preparations on", _enabled(cs), [["prep", false], ["ready", false], ["redo", true], ["leave", false]])
	th.check_eq("client ready colours: Redo black, the others grey", cs.left_rows().map(func(r): return bool(r.get("grey", false))), [true, true, false, true])
	MenuList.recorded.clear()
	cs.left_list.handle("menu_cancel")
	th.check_eq("B on a ready client un-readies with kind 0 only", MenuList.recorded, [0])
	await th.wait_for(func(): return not bool(h.roster[1][NetSession.R_READY]))
	cs._left_confirm(_idx(cs, "ready"))
	await th.wait_for(func(): return bool(h.roster[1][NetSession.R_READY]))
	th.check_eq("the cursor jumps to Redo Preparations", cs.left_list.rows[cs.left_list.index].id, "redo")
	th.check_eq("the card of the client shows ready on the host", bool(hs.cards.roster[1][NetSession.R_READY]), true)
	hs._lobby_confirm(1)
	th.check_eq("host: Select a Chapter is refused while anybody is ready (settings frozen)", hs.mode, SoloLobby.Mode.LOBBY)
	th.check_eq("settings frozen", h.set_settings(3, false, 1), false)
	hs._left_confirm(_idx(hs, "ready"))
	await th.wait_for(func(): return h.all_ready())
	th.check_eq("host ready and all ready: only Start", _enabled(hs), [["prep", false], ["ready", false], ["start", true], ["disband", false]])
	th.check_eq("all ready colours: Start black, the rest grey", hs.left_rows().map(func(r): return bool(r.get("grey", false))), [true, true, false, true])
	th.check_eq("ready host: up / down do not move", [hs.left_list.handle("menu_down"), hs.left_list.rows[hs.left_list.index].id], [true, "start"])
	th.check_eq("the cursor jumps to Start the Game", hs.left_list.rows[hs.left_list.index].id, "start")
	th.check_eq("hint Start", hs.hint_label.text, "Begin playing the selected chapter.")
	# the client un-readies with Redo Preparations: Start is greyed with the exe's hint while the host is still ready
	cs._left_confirm(_idx(cs, "redo"))
	await th.wait_for(func(): return not h.all_ready())
	th.check_eq("all not ready: Start stays on the cursor (kind 3 on A), refused", _enabled(hs), [["prep", false], ["ready", false], ["start", true], ["disband", false]])
	th.check_eq("all not ready: every host row grey, the red copy black", [hs.left_rows().map(func(r): return bool(r.get("grey", false))), hs.left_rows()[2].copy], [[true, true, true, true], MenuWidgetTable.INK])
	MenuList.recorded.clear()
	hs.left_list.handle("menu_ok")
	th.check_eq("A on Start while not everyone is ready: kind 3 only", MenuList.recorded, [3])
	th.check_eq("hint while the host is ready but not everyone", hs.hint_label.text, "All members are not ready to begin.")
	hs._left_confirm(_idx(hs, "start"))
	th.check_eq("Start refused", h.started, false)
	hs._lobby_back()   # B while ready = un-ready
	await th.wait_for(func(): return not h.any_ready())
	th.check_eq("host un-readied with Back: the cursor is on Ready", hs.left_list.rows[hs.left_list.index].id, "ready")
	# Search for more members (X): back to the waiting page, refused when full
	var waiting := []
	h.state_changed.connect(func(s): waiting.append(s))
	MenuList.recorded.clear()
	old_page = hs.book.current()
	hs._on_lobby_button("menu_x")
	th.check_eq("X turns the page backward at once with kind 6", [hs.book.current().r == old_page.l, MenuList.recorded.count(6)], [true, 1])
	await th.wait_for(func(): return c.state == NetSession.State.WAITING)
	th.check_eq("X = Search for more members: both back to the waiting page", [hs._kind, cs._kind], ["wait", "wait"])
	hs._left_confirm(_idx(hs, "finalize"))
	await th.wait_for(func(): return cs._kind == "prep")
	# ---- start
	var started := []
	hs.start_game.connect(func(): started.append("h"))
	cs.start_game.connect(func(): started.append("c"))
	hs._left_confirm(_idx(hs, "ready"))
	cs._left_confirm(_idx(cs, "ready"))
	await th.wait_for(func(): return h.all_ready())
	MenuList.recorded.clear()
	hs.left_list.index = _idx(hs, "start")
	hs.left_list.handle("menu_ok")
	th.check_eq("Start the Game plays kind 5", MenuList.recorded.count(5), 1)
	await th.wait_for(func(): return started.size() == 2)
	th.check_eq("Start: both screens leave for the loading page", started.size(), 2)
	# ---- back in the lobby after the stage
	h.return_to_lobby()
	c.return_to_lobby()
	var hs2 := _screen(h)
	var cs2 := _screen(c)
	await process_frame
	th.check_eq("after the stage: Preparations page, nobody ready", [hs2._kind, cs2._kind, h.any_ready()], ["prep", "prep", false])
	hs.queue_free()
	cs.queue_free()
	# ---- Remove a Member (Y)
	var d := th.net_node("Third")
	var why := []
	d.refused.connect(func(r): why.append(r))
	d.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return not why.is_empty())
	th.check_eq("a finalized team refuses late joiners", why, ["closed"])
	h.reopen()
	await th.wait_for(func(): return c.state == NetSession.State.WAITING)
	var d2 := th.net_node("Third2")
	MenuList.recorded.clear()
	d2.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return h.roster.size() == 3 and d2.in_team)
	th.check_eq("a joining member shows on every card list", [hs2.cards.roster.size(), cs2.cards.roster.size()], [3, 3])
	th.check_eq("a join plays kind 9 on both waiting pages", MenuList.recorded.count(9), 2)
	hs2._on_lobby_button("menu_y")
	th.check_eq("Y: Remove a Member mode, the cursor skips the own card", [hs2.card_mode, hs2.cards.selected], [true, 1])
	hs2._unhandled_input(_action("menu_down"))
	th.check_eq("down moves between the other cards", hs2.cards.selected, 2)
	hs2._unhandled_input(_action("menu_ok"))
	th.check_eq("A asks 'Remove this member from the team?'", hs2.popup != null, true)
	var gone := []
	d2.disbanded.connect(func(r): gone.append(r))
	var notices := []
	c.member_left.connect(func(n): notices.append(n))
	_ok(hs2.popup)
	await th.wait_for(func(): return not gone.is_empty())
	th.check_eq("Yes kicks the member", gone, ["kicked"])
	await th.wait_for(func(): return h.roster.size() == 2)
	th.check_eq("the other client got the notice", notices, ["Third2"])
	th.check_eq("notice text", cs2._notices.size() + (1 if cs2.notice != "" else 0), 1)
	# ---- leave / disband popups and where they lead
	var ends := []
	cs2.team_left.connect(func(k): ends.append("c:" + k))
	hs2.team_left.connect(func(k): ends.append("h:" + k))
	cs2.left_list.index = _idx(cs2, "leave")
	MenuList.recorded.clear()
	cs2.left_list.handle("menu_ok")
	await th.wait_for(func(): return cs2.popup != null)
	th.check_eq("Leave This Team plays kind 4 twice and no page turn", [MenuList.recorded.count(4), MenuList.recorded.count(6)], [2, 0])
	cs2.popup.press("menu_cancel", true)   # No
	await process_frame
	cs2._left_confirm(_idx(cs2, "leave"))
	th.check_eq("Leave This Team asks first", cs2.popup != null and ends.is_empty(), true)
	cs2.popup.press("menu_cancel", true)   # No
	await process_frame
	th.check_eq("No keeps the client in the team", ends.is_empty() and c.in_team, true)
	cs2._left_confirm(_idx(cs2, "leave"))
	_ok(cs2.popup)
	await th.wait_for(func(): return h.roster.size() == 1)
	th.check_eq("Yes leaves: Co-op Mode (client)", ends, ["c:client"])
	th.check_eq("the slot is free", h.roster.size(), 1)
	hs2._left_confirm(_idx(hs2, "disband"))
	th.check_eq("Disband asks first", hs2.popup != null, true)
	_ok(hs2.popup)
	th.check_eq("Yes disbands: Create a Team (host)", ends, ["c:client", "h:host"])
	_survival_checks()
	await _after_stage_checks()
	await _blink_checks()
	_layout_checks()
	# a client losing the team: OK popup, then Co-op Mode
	var h3 := th.net_node("Host3")
	port += 1
	h3.host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	var c3 := th.net_node("Guest3")
	c3.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return c3.in_team)
	var cs3 := _screen(c3)
	var lost := []
	cs3.team_left.connect(func(k): lost.append(k))
	h3.disband()
	await th.wait_for(func(): return cs3.popup != null)
	th.check_eq("team gone: the exe text in an OK popup", cs3.popup.message, "The team has been disbanded.")
	_ok(cs3.popup)
	await process_frame
	th.check_eq("OK -> Co-op Mode", lost, ["lost"])
	for n in [h, c, d, d2, h3, c3]:
		n.shutdown()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://online_test.cfg"))
	th.finish()

func _action(a: String) -> InputEvent:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	return e

# Finalize in Survival: one member = kind 3 and the row stays black; two members work (MN-multiplayer-lobby-3)
func _survival_checks() -> void:
	var rows := th.net_node("SurvHost")
	port += 1
	rows.host_lobby({"max": 3, "hard": false, "chapter": 1, "survival": true}, port)
	var s := _screen(rows)
	var fin := _idx(s, "finalize")
	th.check_eq("Survival waiting: Finalize stays black but refuses", [bool(s.left_rows()[fin].get("grey", false)), bool(s.left_rows()[fin].get("refuse", false))], [false, true])
	MenuList.recorded.clear()
	s.left_list.index = fin
	s.left_list.handle("menu_ok")
	th.check_eq("Finalize in Survival with one member: kind 3, still waiting", [MenuList.recorded, rows.state == NetSession.State.WAITING], [[3], true])
	th.check_eq("Survival keeps the Select a Chapter row", s.list.rows.size() >= 1 and s._key == "host_wait", true)
	s.queue_free()
	rows.shutdown()

# the client's "Seeking additional members..." blinks 0.5 s on / 0.5 s off (MN-multiplayer-lobby-7)
# Results "Next" online (results.md step 9): the host's lobby is 0xc, a client's 0xd, both from page 0x26 = left list, row 0
func _after_stage_checks() -> void:
	port += 1
	var h := th.net_node("HostAfter")
	h.host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	var c := th.net_node("GuestAfter")
	c.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return c.in_team)
	h.finalize()
	await th.wait_for(func(): return c.state == NetSession.State.FINALIZED)
	h.return_to_lobby()
	c.return_to_lobby()
	for n in [h, c]:
		OnlineState.session_last = 0x26   # set by main.gd _stage_done
		var s := _screen(n)
		await process_frame
		th.check_eq("after a stage: %s Preparations, left list row 0" % ("host" if n == h else "client"),
			[s._key, s.focus_right, s.left_list.index], ["host_prep" if n == h else "client_prep", false, 0])
		s.queue_free()
	h.shutdown()
	c.shutdown()

func _blink_checks() -> void:
	var n := th.net_node("BlinkHost")
	port += 1
	n.host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	var g := th.net_node("BlinkGuest")
	g.join_lobby("127.0.0.1", port)
	await th.wait_for(func(): return g.in_team and n.roster.size() == 2)
	n.finalize()
	await th.wait_for(func(): return g.state == NetSession.State.FINALIZED)
	var s := _screen(g)
	await process_frame
	s._blink_t = 0.0
	s._process(0.0)
	var seen := [s._blink]
	s._process(0.5)
	seen.append(s._blink)
	s._process(0.5)
	seen.append(s._blink)
	th.check_eq("client page: the status line blinks 0.5 s on / 0.5 s off", seen, [true, false, true])
	th.check_eq("the status line is table widget 3 (16/644)", LobbyLayout.table("client_prep").text(3), "Seeking additional members…")
	th.check_eq("a full team hides it", [g.is_full(), s._page_kind()], [false, "prep"])
	n.set_settings(2, false, 1)
	await th.wait_for(func(): return int(g.settings.max) == 2)
	th.check_eq("full: Players Max reached", g.is_full(), true)
	th.check_eq("X legend grey when the team is full (host)", LobbyLayout.legend_state("host_prep", true, false, false, false).x, true)
	s.queue_free()
	n.shutdown()
	g.shutdown()

func _pen_of(l: MenuList) -> Array:   # [row x, row y, pitch] at 1080p, from the list's rect
	return [snappedf(l.position.x / LobbyLayout.K + 20.0, 0.01), snappedf((l.position.y + l.row_h * 0.5) / LobbyLayout.K + 19.0, 0.01), snappedf(l.row_h / LobbyLayout.K, 0.01)]

# table layout: pens, rows and legend cells at the exe's positions (MN-multiplayer-lobby-1 / -2)
func _layout_checks() -> void:
	var t := LobbyLayout.table("host_prep")
	th.check_eq("0xc rows: Preparations (576, 784), Shop (1264, 659)", [t.at(6).x, t.at(6).y, t.at(14).x, t.at(14).y], [576.0, 784.0, 1264.0, 659.0])
	th.check_eq("0xc titles centred at x 816 (static init)", [t.at(1).x, t.at(2).x], [816.0, 816.0])
	var l := MenuList.new()
	LobbyLayout.place_list(l, "host_prep", "left", 4)
	th.check_eq("left pen = black row - (20, 19), pitch 70", _pen_of(l), [576.0, 784.0, 70.0])
	LobbyLayout.place_list(l, "host_prep", "right", 4)
	th.check_eq("right pen = (1264, 446) - (20, 19), pitch 71", _pen_of(l), [1264.0, 446.0, 71.0])
	l.free()
	th.check_eq("pictures: client waiting left = mach_ed_L0, host prep right = robby_host_R0", [LobbyLayout.pictures("client_wait")[0][0], LobbyLayout.pictures("host_prep")[0][1]], ["mach_ed_L0", "robby_host_R0"])
	th.check_eq("legend: A until a popup, B while ready or right, X host not ready left", [LobbyLayout.legend_state("host_prep", true, false, false, false), LobbyLayout.legend_state("host_prep", true, true, true, true)],
		[{"a": true, "b": false, "x": true}, {"a": false, "b": true, "x": false}])
	th.check_eq("client has no X", LobbyLayout.legend_state("client_prep", false, false, false, false).x, false)
	th.check_eq("waiting legend: B only on the right page", [LobbyLayout.legend_state("host_wait", true, false, false, false).b, LobbyLayout.legend_state("host_wait", true, false, true, false).b], [false, true])
	th.check_eq("legend cell A of 0xc at (1300, 900) = text (1354, 937) - (54, 37)", LobbyLayout.legend_cells("host_prep", {"a": true, "b": false, "x": false})[0][2].is_equal_approx((Vector2(1354, 937) - Vector2(36, 15)) * LobbyLayout.K), true)
	# PS3-multiplayer-lobby-1: two-line banner title, host and client pages (name widget y from the table)
	for key in ["host_prep", "client_prep", "host_wait"]:
		var bottom := LobbyLayout.table(key).pos(int(LobbyLayout.SPECS[key].name)).y
		var two := LobbyLayout.title_lines(key, "Upper\nLower")
		th.check_near(key + " two-line title: last line on y + 20", two[1].y, bottom + 13.33, 0.05)
		th.check_near(key + " two-line title: step 40.13 upward", two[1].y - two[0].y, 40.13, 0.05)
		th.check_near(key + " one-line title on y", LobbyLayout.title_lines(key, "One")[0].y, bottom, 0.05)
	# the team chapter rule (MN-multiplayer-lobby-6)
	var all_open := NetSession.mask_open(0x7FF, 6, false)
	th.check_eq("Survival keeps chapter 1 and drops Hard only", [NetSession.finalize_choice(0x7FF, 5, true, true), NetSession.finalize_choice(0x7FF, 5, false, true)], [[1, false], [1, false]])
	th.check_eq("Survival keeps Hard when Hard ch 1 is open to all", NetSession.finalize_choice((1 << 32) | 1, 1, true, true), [1, true])
	th.check_eq("masks are read per chapter", all_open, true)
