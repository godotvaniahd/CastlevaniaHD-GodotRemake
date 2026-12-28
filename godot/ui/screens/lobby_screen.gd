# The multiplayer lobby (roadmap M5/22): six player cards, host / client left page, the single-player Preparations screens reused.
# A SoloLobby whose LOBBY mode is replaced (hooks _enter_lobby, _lobby_confirm, _lobby_back, _chapter_picked, _char_picked, _draw_lobby_left);
# Select Character, Select a Chapter, Main Menu (Grimoire) and Shop are the solo screens, running inside the lobby with the cards still drawn.
# Pages (exe 0xe / 0xf waiting, 0xc / 0xd Preparations; docs/menus/multiplayer-lobby.md): `wait` while the team is WAITING, `prep` once FINALIZED; host and
# client have different left lists. Layout, texts, pictures, legend and colours come from the exe tables (LobbyLayout, assets/json/menus/lobby_*.json),
# the rows are drawn here through MenuWidgetTable (the two MenuLists keep cursor, pens, input and sounds). STUB (Q11, Q12, Q13 for V): the right page of the
# waiting pages shows the host's address / invite code (A copies it) instead of the Xbox LIVE Party / Invite a Friend console UIs; no Gamer Card (Back), no voice icon.
# Protocol and rules: net/net_session.gd (NetSession "LOBBY"); this class only shows the roster / state and sends the player's actions.
class_name LobbyScreen extends SoloLobby
signal team_left(kind: String)     # "host" (disbanded) -> Create a Team, "client" (left) / "lost" (team gone) -> Co-op Mode (Match Setup)
var net: NetSession = null
var invite_text := ""              # client: the address it joined (the host lists its own addresses)
var cards := LobbyCards.new()
var left_list := MenuList.new()
var focus_right := false
var card_mode := false             # Remove a Member (host, Y): the cursor is on the cards
var popup: MenuPopup = null
var notice := ""                   # "%s has left the team." box (mesframe), 1.5 s each
var notice_t := 0.0
var _notices: Array = []
var _kind := ""                    # page kind of the last build: wait | prep
var _right_index := 0
var _last_roster := 0
var _blink := true
var _key := "host_wait"            # LobbyLayout page key
var _starting := false             # Start the Game pressed: the rows show as not ready until the page leaves
var _blink_t := 0.0
var _left_cursor := 0
var _mesframe: Texture2D = null
var _was_ready := false
const NOTICE_TIME := 1.5           # DAT_821c67c8
const BLINK := 0.5                 # "Seeking additional members..." 0.5 s on / 0.5 s off (0x82103838)
const PAGE_ID := {"host_wait": 0xe, "client_wait": 0xf, "host_prep": 0xc, "client_prep": 0xd}   # session +0 of the page
const SUB_PAGE := {"chars": 0x1e, "chapters": 0x20, "grimoire": 0x11, "shop": 0x3b}            # sub page ids; the return rows by the page ctor
const START_RIGHT := {0x1e: 0, 0x20: 1, 0x21: 1, 0x11: 2, 0x3b: 3}                            # previous page -> right row (0xc / 0xd ctor)

static func create(p_net: NetSession, p_invite := "") -> LobbyScreen:
	var s := LobbyScreen.new()
	s.net = p_net
	s.invite_text = p_invite
	return s

func _has_solo_card() -> bool:
	return false

func _ready() -> void:
	super()
	# the frame's crests give way to LobbyCards
	for c in static_cards:
		c.visible = false
	root.add_child(cards)
	root.move_child(cards, 0)
	list.dim_when_inactive = true
	left_list.dim_when_inactive = false
	left_list.visible_rows = 4
	left_list.font = font
	left_list.check_page_se = true   # Finalize / Start turn the page; the rows that open none say "no_page_se"
	left_list.confirmed.connect(_left_confirm)
	left_list.moved.connect(_left_moved)
	left_list.cancelled.connect(_on_back)
	left_list.button.connect(_on_lobby_button)
	list.button.connect(_on_lobby_button)
	root.add_child(left_list)
	net.roster_changed.connect(_on_roster)
	net.settings_changed.connect(_refresh)
	net.state_changed.connect(func(_s: int) -> void: _refresh())
	net.member_left.connect(_on_member_left)
	net.code_changed.connect(func(_c: String) -> void: left.queue_redraw())
	net.disbanded.connect(_on_disbanded)
	net.start.connect(func(_r: Array, _s: int) -> void: start_game.emit())
	_last_roster = net.roster.size()
	cards.set_roster(net.roster, net.local_slot)
	_start_focus()
	_enter(Mode.LOBBY)   # rebuild now that every node exists

# ---- the page
func _page_kind() -> String:
	return "wait" if net.state == NetSession.State.WAITING else "prep"

func _me_ready() -> bool:
	return net.local_slot >= 0 and net.local_slot < net.roster.size() and bool(net.roster[net.local_slot][NetSession.R_READY])

func _enter(m: Mode) -> void:
	list.draw_enabled = true         # the solo screens' modes draw their own rows; the Preparations lobby page turns it off
	list.cancel_page_se = m != Mode.LOBBY   # B on the lobby page only moves the cursor back (kind 0)
	super(m)
	if left_list != null:
		left_list.visible = m == Mode.LOBBY
	if m != Mode.LOBBY:
		left_list.set_active(false)

# The page ctor's start focus (0xc / 0xd): back from Change Characters / Select a Chapter / Main Menu / Shop the cursor is on that right row
func _start_focus() -> void:
	if _page_kind() == "prep" and START_RIGHT.has(OnlineState.session_last):
		focus_right = true
		_right_index = int(START_RIGHT[OnlineState.session_last])

func _enter_lobby() -> void:
	if net == null or not is_instance_valid(left_list):
		return
	_kind = _page_kind()
	_key = LobbyLayout.key_of(net.is_host(), _kind == "prep")
	OnlineState.session_last = int(PAGE_ID[_key])
	if _kind == "prep":
		MenuMusic.select_group(1)   # BGM_003 (host / client Preparations 0xc / 0xd)
		net.apply_team_chapter()    # every 0xc init: the team chapter rule (MN-multiplayer-lobby-6)
	var pics := LobbyLayout.pictures(_key)
	_set_art(pics[0], pics[1], LobbyLayout.K)
	_place_lists()
	list.set_rows(_right_rows())
	list.index = clampi(_right_index, 0, maxi(list.rows.size() - 1, 0))
	list._place_pen()
	_update_rows(true)
	_focus(focus_right if _kind == "prep" or focus_right else false)

# Pens at the black row - (20, 19), both lists draw through LobbyLayout. STUB (Q11): the waiting pages' right list is our single "Invite a Friend" row.
func _place_lists() -> void:
	var left_n := left_rows().size()
	LobbyLayout.place_list(left_list, _key, "left", left_n)
	left_list.cancel_page_se = false
	if _kind == "prep":
		LobbyLayout.place_list(list, _key, "right", 4)
		return
	list.draw_enabled = true
	list.row_h = 47.0
	list.text_dy = 0.0
	list.font_size = 38
	list.visible_rows = 4
	list.position = Vector2(798, 273)   # PS3 capture 07: Invite a Friend is the first right-page row (the exe lists the Xbox LIVE Party row above it)
	list.size = Vector2(420, 4 * 47.0)

func _right_rows() -> Array:
	if _kind == "wait":
		return [{"text": LobbyLayout.row_text(_key, "right", 1), "hint": "Invite a Friend.", "id": "invite"}]   # STUB (Q11)
	var host := net.is_host()
	var hints := ["Select a character to play as.", "Select a chapter to play." if host else "Display your preferred chapter.",   # 16/518, 16/519 / 16/92
		"Change equipment and game options.", "Purchase weapons, armor, and items."]   # 16/521, 16/417
	var ids := ["chars", "chapters", "grimoire", "shop"]
	var rows: Array = []
	for i in 4:
		rows.append({"text": LobbyLayout.row_text(_key, "right", i), "hint": hints[i], "id": ids[i], "grey": false, "copy": MenuWidgetTable.RED})
	return rows

# Left list per page; the rows follow the exe's skip / refuse rules: a skipped row ("enabled" false) is never on the cursor, a refused row ("refuse") plays kind 3.
func left_rows() -> Array:
	var host := net.is_host()
	var rdy := _me_ready()
	var hints: Array
	var ids: Array
	if _kind == "wait":
		hints = ["Invite to Team", "Proceed with these team members.", "Disband this team."] if host else ["Invite to Team", "Leave this team."]   # 16/642, 641, 525 / 524
		ids = ["invite", "finalize", "disband"] if host else ["invite", "leave"]
	else:
		var start_hint := "Begin playing the selected chapter." if (not rdy or net.all_ready()) else "All members are not ready to begin."   # 16/526 / 16/560
		hints = ["Make preparations before you go.", "Choose this when you're ready to begin.", start_hint, "Disband this team."] if host \
			else ["Make preparations before you go.", "Choose this when you're ready to begin.", "", "Leave this team."]   # 16/82, 544, 524 (Redo: 15/0 empty)
		ids = ["prep", "ready", "start", "disband"] if host else ["prep", "ready", "redo", "leave"]
	var rows: Array = []
	for i in ids.size():
		rows.append({"text": LobbyLayout.row_text(_key, "left", i), "hint": hints[i], "id": ids[i], "grey": false, "copy": MenuWidgetTable.RED})
	_left_flags(rows, rdy)
	return rows

# skip / refuse / sound / colour flags of the left rows (docs/menus/multiplayer-lobby.md "Input", "Row colours")
func _left_flags(rows: Array, rdy: bool) -> void:
	var host := net.is_host()
	for r in rows:
		match str(r.id):
			"invite", "prep", "disband", "leave":
				r["no_page_se"] = true   # moves the cursor right or opens a popup: no page turn
			"finalize":
				r["refuse"] = net.roster.size() < net.min_members()   # Survival with one member: the row stays black, kind 3
			"ready", "redo":
				r["no_check"] = true   # acts at once (kind 4)
				r["no_page_se"] = true
			"start":
				r["confirm_se"] = MenuList.SE_START
				r["refuse"] = not (net.all_ready() and net.roster.size() >= net.min_members())
	if _kind != "prep":
		return
	var out := rdy and not _starting   # the rows look out of play (0x82408fd0 / 0x82406e28); while starting they look as not ready
	for r in rows:
		var live := str(r.id) == ("start" if host else "redo")
		r["enabled"] = live == rdy   # ready: only Start / Redo; not ready: the others (Start / Redo are skipped)
		r["grey"] = (not live) if out else live
	if host and out and not net.all_ready():
		rows[2]["grey"] = true   # ready, not everyone: all four grey and the red copy black (the cursor row on Start)
		rows[2]["copy"] = MenuWidgetTable.INK

func _update_rows(rebuild := false) -> void:
	var keep := left_list.index if not rebuild else clampi(_left_cursor, 0, 3)
	var rows := left_rows()
	left_list.set_rows(rows, true)
	left_list.index = clampi(keep, 0, rows.size() - 1)
	if _kind == "prep":   # the cursor follows the ready flow: ready -> Start (host) / Redo (client); un-ready -> Ready
		var want := ""
		if _me_ready():
			want = "start" if net.is_host() else "redo"
		elif _was_ready:
			want = "ready"
		if want != "":
			for i in rows.size():
				if rows[i].id == want and rows[i].get("enabled", true):
					left_list.index = i
	_was_ready = _me_ready()
	if not left_list.is_enabled(left_list.index):
		left_list.index = left_list._step(left_list.index, 1, true)
	left_list.cancel_se = _kind == "prep" and _me_ready()   # B un-readies (kind 0); on the other left lists it does nothing
	left_list._scroll()
	left_list._place_pen()
	left_list.queue_redraw()
	_hint_of(left_list if not focus_right else list, (left_list if not focus_right else list).index)
	cards.set_roster(net.roster, net.local_slot)
	left.queue_redraw()
	_set_legend()

func _left_moved(i: int) -> void:
	_hint_of(left_list, i)

func _hint_of(l: MenuList, i: int) -> void:
	if i >= 0 and i < l.rows.size():
		hint_label.text = str(l.rows[i].get("hint", ""))
	if l == left_list and l.index >= 0:
		_left_cursor = l.index
	left.queue_redraw()

func _focus(right: bool) -> void:
	focus_right = right
	list.set_active(right)
	left_list.inactive_check = right and not card_mode   # the left pen stays as the check mark while the right list is used
	left_list.set_active(not right and not card_mode)
	list._place_pen()
	left_list._place_pen()
	_hint_of(list if right else left_list, (list if right else left_list).index)
	_set_legend()
	left.queue_redraw()

func _legend_state() -> Dictionary:
	return LobbyLayout.legend_state(_key, net.is_host(), popup != null, focus_right, _me_ready())

func _set_legend() -> void:
	if mode != Mode.LOBBY:
		return
	set_buttons(LobbyLayout.legend_cells(_key, _legend_state()), "row_left")   # the glyph cells; the labels are table widgets (_draw_lobby_left)
	left.queue_redraw()

func _set_popup(p: MenuPopup) -> void:
	popup = p
	_set_legend()

func _refresh() -> void:
	if not is_inside_tree() or net == null:
		return
	if _page_kind() != _kind:   # waiting <-> Preparations (Finalize Team, Search for more members, the host's state)
		var backward := _page_kind() == "wait"   # forward to Preparations, backward to the waiting page
		focus_right = false
		_left_cursor = 0   # a new page starts on its first row (Invite to Team / Preparations)
		_was_ready = false
		_starting = false
		if mode == Mode.LOBBY:
			if not net.is_host():
				MenuList.sfx(MenuList.SE_PAGE)   # the client follows the host's page change (the host's own SE comes from its pen check / X)
			var snap := begin_turn()
			_enter(Mode.LOBBY)
			end_turn(snap, backward)
		return   # inside a sub screen the page is rebuilt when it returns to the lobby
	_update_rows()

func _on_roster() -> void:
	if net.roster.size() > _last_roster and _kind == "wait":
		MenuList.sfx(MenuList.SE_KINDS.size() - 1)   # a member joining plays kind 9 (NET_LOGON), on the waiting pages only
	_last_roster = net.roster.size()
	if card_mode and net.roster.size() < 2:
		_card_mode_off()
	_refresh()

func _on_member_left(nm: String) -> void:
	_notices.append("%s has left the team." % nm)   # 16/372
	left.queue_redraw()

func _on_disbanded(reason: String) -> void:
	_set_popup(MenuPopup.ask(root, NetSession.reason_text(reason), _active_list(), true, LobbyPopup.TYPE_BACK))   # reason notices: type 3 (0x8240a758 / 0x824061e0 -> helper (text, 3))
	popup.answered.connect(_lost_answered)

func _lost_answered(_y: bool) -> void:   # OK: the host goes back to Create a Team, a client to Match Setup (backward turn, kind 6)
	_set_popup(null)
	MenuList.sfx(MenuList.SE_PAGE)
	team_left.emit("lost")

func _active_list() -> MenuList:
	return list if focus_right else left_list

# ---- input
func _left_confirm(i: int) -> void:
	var id := str(left_list.rows[i].id)
	match id:
		"invite":
			_focus(true)
		"finalize":
			if not net.finalize():
				MenuList.sfx(MenuList.SE_NG)
		"disband":
			_ask("Break up this team?", _disband_yes)   # 16/83
		"leave":
			MenuList.sfx(MenuList.SE_OK)   # the exe plays kind 4 twice (same frame) before the popup
			_ask("Leave this team?", _leave_yes)   # 16/530
		"prep":
			_right_index = 0
			list.index = 0
			list._place_pen()
			_focus(true)
		"ready":
			net.set_ready(true)   # the chapter flag is always set by the init (the "No chapter has been selected." popup never shows)
		"start":
			_starting = true
			if not net.try_start():
				_starting = false
				MenuList.sfx(MenuList.SE_NG)
		"redo":
			net.set_ready(false)

func _disband_yes() -> void:
	MenuList.sfx(MenuList.SE_PAGE)
	net.disband()
	team_left.emit("host")

func _leave_yes() -> void:
	MenuList.sfx(MenuList.SE_PAGE)
	net.leave()
	team_left.emit("client")

func _ask(text: String, yes: Callable) -> void:   # Yes / No popup (exe lobby popups: err_card0, A Yes B No)
	left_list.inactive_check = not card_mode   # the left pen shows the check under the popup (not under the Remove a Member popup)
	_set_popup(MenuPopup.ask(root, text, _active_list(), false, LobbyPopup.TYPE_YES_NO))
	popup.answered.connect(_asked.bind(yes))

func _asked(y: bool, yes: Callable) -> void:
	_set_popup(null)
	if y:
		yes.call()

func _lobby_confirm(i: int) -> void:   # right list
	_right_index = i
	OnlineState.session_last = int(SUB_PAGE.get(str(list.rows[i].id), OnlineState.session_last))   # session +0 for the sub page's return row
	match str(list.rows[i].id):
		"invite":
			DisplayServer.clipboard_set(net.invite_code if net.is_host() and net.invite_code != "" else address_text())   # copy the invite code (internet play) or the address
		"chapters":
			if net.is_host() and net.any_ready():   # the team settings are frozen while anybody is ready
				MenuList.sfx(MenuList.SE_NG)
			else:
				_enter(Mode.CHAPTERS)
		_:
			super(i)   # Main Menu / Shop open over the lobby
			if grimoire != null:
				grimoire.closed.connect(_sub_page_closed)
			elif shop != null:
				shop.closed.connect(_sub_page_closed)

# Back from Main Menu (0x11) / Shop (0x3b): the exe builds a new 0xc (host) / 0xd (client) page: start row = the right row of the page left, the left list on its
# first row, the team chapter rule again (grimoire-top.md "Page graph", shop.md exit, multiplayer-lobby.md ctor).
func _sub_page_closed(_changed: bool) -> void:
	_left_cursor = 0
	_was_ready = false
	_start_focus()
	_enter(Mode.LOBBY)

func _lobby_back() -> void:
	if card_mode:
		_card_mode_off()
	elif focus_right:
		_focus(false)
	elif _kind == "prep" and _me_ready():
		net.set_ready(false)   # B while ready = un-ready (host: back to Ready; client: Redo Preparations does the same)
	# the waiting page and an un-ready Preparations page: B does nothing on the left list

func _on_back() -> void:
	if popup != null:
		return
	super()

func _chapter_picked(ch: int) -> void:
	if net.is_host():
		net.set_settings(int(net.settings.max), SaveData.sel_hard, ch)
	else:
		net.request_chapter(ch, SaveData.sel_hard)
	SaveData.sel_chapter = ch
	_enter(Mode.LOBBY)

func _char_picked() -> void:
	net.set_character(SaveData.sel_char, SaveData.current().char_color(SaveData.sel_char))
	_enter(Mode.LOBBY)

func _on_lobby_button(action: String) -> void:
	if mode != Mode.LOBBY or popup != null:
		return
	if action == "menu_x" and net.is_host() and _kind == "prep" and not focus_right and not _me_ready():
		if net.reopen():   # Search for more members: the waiting page by a backward turn at once, kind 6 (the turn itself: _refresh)
			MenuList.sfx(MenuList.SE_PAGE)
		else:
			MenuList.sfx(MenuList.SE_NG)   # the team is full
	elif action == "menu_y" and net.is_host() and not _me_ready() and net.roster.size() > 1 and not card_mode:
		card_mode = true   # Remove a Member
		left_list.inactive_check = false
		left_list.set_active(false)
		list.set_active(false)
		cards.selected = 1
		MenuList.sfx(MenuList.SE_MOVE)

func _card_mode_off() -> void:
	card_mode = false
	cards.selected = -1
	_focus(focus_right)

func _unhandled_input(e: InputEvent) -> void:
	if card_mode and popup == null:
		var a := MenuInput.action_of(e)
		var n := net.roster.size()
		match a:
			"menu_up", "menu_down":
				cards.selected = 1 + posmod(cards.selected - 1 + (1 if a == "menu_down" else -1), maxi(n - 1, 1))   # skips the own card (slot 0)
				MenuList.sfx(MenuList.SE_MOVE)
			"menu_ok":
				var slot := cards.selected
				if slot > 0 and slot < n:
					_ask("Remove this member from the team?", func() -> void:   # 16/531
						net.kick_member(slot)
						_card_mode_off())
			"menu_cancel":
				MenuList.sfx(MenuList.SE_CANCEL)
				_card_mode_off()
		if a != "":
			get_viewport().set_input_as_handled()
		return
	super(e)

func _process(dt: float) -> void:
	super(dt)
	if notice == "" and not _notices.is_empty():
		notice = _notices.pop_front()
		notice_t = NOTICE_TIME
		left.queue_redraw()
	elif notice != "":
		notice_t -= dt
		if notice_t <= 0.0:
			notice = ""
			left.queue_redraw()
	_blink_t = fmod(_blink_t + dt, 2.0 * BLINK)   # "Seeking additional members..." blinks 0.5 s on / 0.5 s off
	var b := _blink_t < BLINK
	if b != _blink:
		_blink = b
		left.queue_redraw()

# ---- drawing
static func local_addresses() -> Array:   # IPv4 addresses worth sharing: private ranges first
	var priv := []
	var other := []
	for a in IP.get_local_addresses():
		var s := str(a)
		if s.count(".") != 3 or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			priv.append(s)
		else:
			other.append(s)
	return priv + other

func address_text() -> String:
	if invite_text != "":
		return invite_text
	var a := local_addresses()
	return "%s:%d" % [a[0] if not a.is_empty() else "127.0.0.1", OnlineConfig.last_port()]

func _draw_lobby_left(c: Control, f: Font) -> void:
	var host := net.is_host()
	var surv := bool(net.settings.get("survival", false))
	var status := ""
	if _kind == "wait" and host:
		status = LobbyLayout.table(_key).text(3)   # 16/303 "Looking for members..." (always shown)
	elif _kind == "prep" and not host and not net.is_full() and _blink:
		status = LobbyLayout.table(_key).text(3)   # 16/644 "Seeking additional members..." (blinks while the team has free slots)
	LobbyLayout.draw_head(c, _key, GameText.get_text(GameText.CAT_MENU, 138 if surv else 133, "Survival Mode" if surv else "Co-op Mode"), status)   # 16/138 / 16/133 from session +4
	if host or _kind == "prep":   # banner: the host's difficulty / chapter (0xe from the session, 0xc / 0xd from the save and the host's pick: net.settings); Survival shows chapter 1
		var ch := int(net.settings.chapter)
		LobbyLayout.draw_banner(c, _key, GameText.difficulty(bool(net.settings.hard)), "%s %d" % [GameText.get_text(12, 179, "Chapter"), ch], LevelRegistry.title_of(ch))
	LobbyLayout.draw_rows(c, _key, "left", left_list.rows, left_list.index, not card_mode)
	if _kind == "prep":
		LobbyLayout.draw_rows(c, _key, "right", list.rows, list.index, focus_right)   # the right red copy shows only while the right list is in use
	LobbyLayout.draw_legend_text(c, _key, _legend_state(), net.is_full())
	if _kind == "wait":   # right page: where to join (ours; the exe lists friends here)
		var y0 := 360.0
		if host and net.invite_code != "":   # internet play: the 6-character invite code (NET_SERVER.md), the addresses move down
			c.draw_string(f, Vector2(800, y0), "Invite Code", HORIZONTAL_ALIGNMENT_CENTER, 440, 26, INK)
			c.draw_string(f, Vector2(800, y0 + 44), net.invite_code, HORIZONTAL_ALIGNMENT_CENTER, 440, 44, Color(0.75, 0.05, 0.05))
			y0 += 92.0
		c.draw_string(f, Vector2(800, y0), "Address", HORIZONTAL_ALIGNMENT_CENTER, 440, 26, INK)
		c.draw_string(f, Vector2(800, y0 + 36), address_text(), HORIZONTAL_ALIGNMENT_CENTER, 440, 30, Color(0.75, 0.05, 0.05))
		if host and net.invite_code == "":
			var more := local_addresses().slice(1, 3)
			for k in more.size():
				c.draw_string(f, Vector2(800, y0 + 68 + 28 * k), "%s:%d" % [more[k], OnlineConfig.last_port()], HORIZONTAL_ALIGNMENT_CENTER, 440, 24, INK)
	if notice != "":   # mesframe box (608 x 144 x 2/3) at (1216, 808) x 2/3
		var r := Rect2(811 - 203, 539 - 48, 405, 96)
		if _mesframe == null and ResourceLoader.exists(ART_DIR + "mesframe.png"):
			_mesframe = load(ART_DIR + "mesframe.png")   # kept referenced (a texture loaded inside a draw callback is freed after it)
		if _mesframe != null:
			c.draw_texture_rect(_mesframe, r, false)
		c.draw_string(f, Vector2(r.position.x, r.position.y + 58), notice, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, INK)
	if card_mode:
		c.draw_string(f, Vector2(100, 86), "Remove a Member", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.9, 0.8))
	elif host and not _me_ready() and net.roster.size() > 1:
		c.draw_string(f, Vector2(100, 86), "Remove a Member", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.9, 0.8, 0.8))   # legend of Y (exe: legend text at (150, 129))
