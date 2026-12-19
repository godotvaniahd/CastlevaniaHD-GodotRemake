# Online menus before the lobby (roadmap M5/20, M5/32): Multiplayer -> Online Play -> Co-op Mode (Match Setup) -> Quick Match / Custom Match /
# Create a Team / Join by Code / Join by IP. Quick Match, Custom Match (filter page = screen 03 without Country, then a result list, layout ours)
# and Join by Code talk to the rendezvous server (NET_SERVER.md); Create a Team gets a Team Type row (Public / Invite Only).
# Page system as in the exe (MENU_REFERENCE.md "Multiplayer lobby from the exe", page factory 0x82417e48): one page id per screen, a generic
# row table per page, back goes up one page. Texts, hints and positions are the exe's (1080p x 2/3); Quick / Custom Match search the
# teams of the chosen mode (server `mode`); the exe's Xbox LIVE Party row, Private Slots and Country are not built. Join by IP and the Port
# row are ours (V 2026-11-07): rows Address / Port / Join, keyboard entry (paste allowed), the last address is remembered (OnlineConfig).
# The six cards are the frame's empty crests. Output: `host_requested(settings)`, `join_requested(ip, port)`.
class_name OnlineMenu extends MenuFrame
signal host_requested(settings: Dictionary)   # {max, hard, chapter, port}
signal join_requested(ip: String, port: int)
signal join_code_requested(code: String)       # Join by Code (internet play)
signal join_online_requested(lobby_id: String, rtc: bool) # a team picked from the Custom Match result list (rtc = a WebRTC team, e.g. hosted in the web demo)
signal quick_requested(settings: Dictionary)   # Quick Match: join the best team or create one (settings as host_requested)
signal join_cancelled
signal to_main_menu
enum Page { ONLINE, MATCH, CREATE, JOIN, CODE, CUSTOM, RESULTS }
const INK := Color(0.1, 0.07, 0.05)
const RED := Color(0.75, 0.05, 0.05)
const ART_DIR := "res://assets/ui/menu/"
const LEFT_X := 548.0          # centre of the left page text (the solo lobby banner uses 553)
const ARROW_ROW_H := 81.0      # create-a-team label pitch: the exe's 122 px x 2/3
const VALUE_X := 1013.0        # centre of the value line (right page centre)
# Texts and hints are the exe's (text ids in MENU_REFERENCE.md); the Join by IP / Port rows and their hints are project additions (M5/32).
const T_TITLE := "Multiplayer"
var page := Page.ONLINE
var left := Control.new()
var values := Control.new()
var art: Array = []
var popup: MenuPopup = null
const WEB_NOTICE := "Join by IP is not available in the browser build. Please use Join by Code."   # ours (the browser has no UDP sockets; internet play is WebRTC, M5/33)
const WEB_RTC_NOTICE := "Online play is not available in the browser build yet. Please use the desktop version."   # ours (M5/33: until WebRTC is switched on)
var web_build := OS.has_feature("web")   # a var so a test can force it
var edit_row := -1            # a text row being typed into
var edit_buf := ""
var edit_old := ""
var busy_text := ""            # "Searching for the team..." while a join is pending (B cancels)
var team_select: TeamSelect = null   # Select a Team (page 9): cards, Yes / No
var overlay: SearchOverlay = null   # the riffle page of the search / join / create work (exe pages 5, 8, 0xa, 0xb)
var join_addr := ""
var join_port := NetTransport.PORT
var code_text := ""            # Join by Code
var results: Array = []        # Custom Match result list (server rows)
var rv: NetRendezvous = null   # list queries (created on first use)
var _search_gen := 0           # a search that was cancelled (B) must not open its result list
var team_port := NetTransport.PORT
var _last := {}                # Join by IP / Code / our result list: coming back puts the cursor on the row you came from (the exe pages use `OnlineState.session_last`)
var markers := {}              # row id -> [left, right] MenuMarker (Create a Team / Custom Match value rows)
const EXE_PAGE := {Page.ONLINE: 2, Page.MATCH: 3, Page.CUSTOM: 6, Page.CREATE: 7, Page.RESULTS: 9}   # page ids of the exe
const SE_VALUE := 2            # left / right on a value row: kind 2 on every press (0x82403560)

func _ready() -> void:
	super()
	join_addr = OnlineConfig.last_address()
	join_port = OnlineConfig.last_port()
	team_port = OnlineConfig.last_port()
	static_max = OnlineConfig.last_max()
	left.set_anchors_preset(Control.PRESET_FULL_RECT)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.draw.connect(_draw_left)
	root.add_child(left)
	values.set_anchors_preset(Control.PRESET_FULL_RECT)
	values.mouse_filter = Control.MOUSE_FILTER_IGNORE
	values.draw.connect(_draw_values)
	root.add_child(values)
	list.confirmed.connect(_on_confirm)
	list.moved.connect(_on_row_moved)
	back.connect(_on_back)
	_enter(page)

func _on_row_moved(_i: int) -> void:
	_animate_markers()
	values.queue_redraw()

# the Create a Team value that persists between visits (the exe keeps it in the session record)
static var static_max := 6
# the Online Play choice (session record +4: 1 Co-op, 0 Survival; default Co-op); the cursor starts on Survival Mode when it is set
static var survival := false

# ---- pages
static func _h(id: int, fallback := "") -> String:   # a row hint of the exe's text table (category 16)
	return GameText.get_text(GameText.CAT_MENU, id, fallback)

func _rows(p: Page) -> Array:
	match p:
		Page.ONLINE:   # exe page 2; the Xbox LIVE Party row is not built (Q1, DECISIONS 2026-11-08)
			return [
				{"text": "Co-op Mode", "hint": _h(72), "id": "coop", "slot": 0},
				{"text": "Survival Mode", "hint": _h(71), "id": "survival", "slot": 1},   # session +4 = 0 (SURVIVAL.md "Lobby differences")
			]
		Page.MATCH:    # exe page 3 + our Join by IP
			return [
				{"text": "Quick Match", "hint": _h(63), "id": "quick", "slot": 0},        # server (NET_SERVER.md), teams of this mode only
				{"text": "Custom Match", "hint": _h(62), "id": "custom", "slot": 1},
				{"text": "Create a Team", "hint": _h(58), "id": "create", "slot": 2},
				# {"text": "Join by Code", "hint": "Join a team with its invite code.", "id": "code"},   # ours (internet play) # hidden from the list (V 2026-11-28); page and handlers kept
				# {"text": "Join by IP", "hint": "Join a team by its IP address.", "id": "join"},
				{"text": "Nickname", "hint": "Choose the name other players see.", "id": "nick", "kind": "text", "slot": 3, "no_check": true},   # ours: one place for every way in (V 2026-11-17); the name shows on the left page
			]
		Page.CREATE:   # exe page 7: Player Max, [Private Slots (Q3)], [Country (Q4)], Difficulty, Chapter, Create Team; ours: Team Type in the Private Slots slot, Port in the Country slot
			var rows := [
				{"text": "Player Max", "hint": _h(580), "id": "max", "kind": "arrow", "slot": 0, "no_check": true, "confirm_se": -1},
				# {"text": "Private Slots", "hint": "Set the number of private slots.", "id": "private"},   # stub (Q3): hidden (V 2026-11-07), no slot split in our server
				# {"text": "Country", "hint": "Set which countries you want to play with.", "id": "country"},   # stub (Q4): hidden (V 2026-11-07), no country in our server
				{"text": "Team Type", "hint": "Public teams are listed for Quick and Custom Match; invite-only teams need the code.", "id": "vis", "kind": "arrow", "slot": 1, "arrow_w": 184, "no_check": true, "confirm_se": -1},
				{"text": "Port", "hint": "Set the UDP port of the team.", "id": "port", "kind": "text", "slot": 2, "no_check": true},
				{"text": "Difficulty", "hint": _h(577), "id": "diff", "kind": "arrow", "slot": 3, "no_check": true, "confirm_se": -1},
			]
			if not survival:   # the Chapter row is skipped in Survival (SURVIVAL.md "Lobby differences": the arena is chapter 1's map)
				rows.append({"text": "Chapter", "hint": _h(519), "id": "chapter", "kind": "arrow", "slot": 4, "no_check": true, "confirm_se": -1})
			rows.append({"text": "Create Team", "hint": _h(638), "id": "create", "slot": 5})
			return rows
		Page.CODE:     # Join by Code (ours)
			return [
				{"text": "Invite Code", "hint": "Enter the 6-character code of the team.", "id": "code", "kind": "text"},
				{"text": "Join", "hint": "Join the team with this code.", "id": "joincode", "gap": 100.0},
			]
		Page.CUSTOM:   # exe page 6: Difficulty Any / Normal / Hard, Chapter Any / unlocked, Begin Search (Country: stub Q4, hidden)
			var crows := [{"text": "Difficulty", "hint": _h(577), "id": "diff", "kind": "arrow", "slot": 1, "no_check": true, "confirm_se": -1}]
			if not survival:   # Survival: no Chapter filter (the arena is chapter 1's map)
				crows.append({"text": "Chapter", "hint": _h(519), "id": "chapter", "kind": "arrow", "slot": 2, "no_check": true, "confirm_se": -1})
			crows.append({"text": "Begin Search", "hint": _h(579), "id": "search", "slot": 3})   # 16/579
			return crows
		_:             # Join by IP (ours)
			return [
				{"text": "Address", "hint": "Enter the host's IP address.", "id": "addr", "kind": "text"},
				{"text": "Port", "hint": "Enter the host's port.", "id": "port", "kind": "text"},
				{"text": "Join", "hint": "Join the team at this address.", "id": "join", "gap": 176.0},   # below the separator line of the page art
			]

const LAYOUT_KEY := {Page.ONLINE: "online", Page.MATCH: "match", Page.CREATE: "create", Page.CUSTOM: "custom"}

func layout_key() -> String:   # the OnlineLayout page of the current page ("" = a page of ours: Join by IP / Code, result list)
	return str(LAYOUT_KEY.get(page, ""))

# the cursor row the exe's page ctor picks from the page we came from (session +0, +0xe5)
func start_row(p: Page, count: int) -> int:
	match p:
		Page.ONLINE: return 1 if survival else 0
		Page.MATCH:
			match OnlineState.session_last:
				6: return 1
				7: return 2
				8: return 0 if OnlineState.quick_flag else 1
		Page.CREATE:
			return count - 1 if OnlineState.session_last == 11 or OnlineState.session_last == 12 else 0
		Page.CUSTOM:
			return count - 1 if OnlineState.session_last == 8 or OnlineState.session_last == 9 or OnlineState.session_last == 13 else 0
	return 0

func _enter(p: Page) -> void:
	page = p
	if p == Page.ONLINE:
		MenuMusic.select_group(1)   # BGM_003 (Online Play, page 2)
	edit_row = -1
	_set_art(p)
	for id in markers:
		for m in markers[id]:
			m.queue_free()
	markers.clear()
	var key := layout_key()
	var arrow := p == Page.JOIN or p == Page.CODE
	var rows := _rows(p)
	if team_select != null:
		team_select.queue_free()
		team_select = null
	list.visible = true
	list.set_active(true)
	for c in static_cards:
		c.visible = true
	if p == Page.RESULTS:
		_enter_results()
	elif key != "":
		OnlineLayout.place_list(list, key, rows)
		set_buttons(OnlineLayout.legend(key), "row_left")
		markers = OnlineLayout.make_markers(root, key, rows)
		list.index = start_row(p, rows.size())
		list._place_pen()
		_on_moved(list.index)
		OnlineState.session_last = int(EXE_PAGE[p])
	else:
		list.draw_enabled = true
		list.row_h = ARROW_ROW_H if arrow else 47.0
		list.text_dy = -22.0 if arrow else 0.0
		list.pen_x = 28.0
		list.visible_rows = 5
		list.position = Vector2(798, 151) if arrow else Vector2(798, 273)
		list.size = Vector2(420, 520)
		set_buttons([["A", "OK"], ["B", "Back"]], "row_left" if arrow else "row_right")
		set_rows(rows)
		if _last.has(p) and int(_last[p]) < list.rows.size() and list.is_enabled(int(_last[p])):
			list.index = int(_last[p])
			list._place_pen()
			_on_moved(list.index)
	_fix_chapter()
	_animate_markers()
	left.queue_redraw()
	values.queue_redraw()

func _cur_id() -> String:
	return str(list.current().get("id", ""))

# Select a Team (page 0x9): the exe page replaces our result list; the cards of the teams the server found, the table widgets, Yes / No (TeamSelect)
func _enter_results() -> void:
	list.draw_enabled = false
	list.set_rows([])
	list.set_active(false)
	list.visible = false
	set_buttons(OnlineLayout.legend("match"), "row_left")
	for c in static_cards:
		c.visible = false   # the six cards are the result cards here
	team_select = TeamSelect.new()
	team_select.join_picked.connect(_on_team_picked)
	team_select.back_requested.connect(_enter.bind(Page.CUSTOM))   # B: Custom Match backward (0x8240dbd8)
	root.add_child(team_select)
	team_select.setup(results, survival, mode_text())
	hint_label.text = team_select.hint_text()
	OnlineState.session_last = int(EXE_PAGE[Page.RESULTS])

func _on_team_picked(i: int) -> void:   # Yes: the join page 0xa (the owner connects)
	if i < results.size():
		join_online_requested.emit(str(results[i].get("id", "")), bool(results[i].get("rtc", false)))

func _animate_markers() -> void:
	OnlineLayout.animate_markers(markers, _cur_id())

# page pictures at the exe's positions, own size x 2/3 (online-play.md "Pictures and glyphs"); [file, 1080p top-left, flipped vertically]
func _set_art(p: Page) -> void:
	for a in art:
		a.queue_free()
	art.clear()
	var files: Array
	match p:
		Page.ONLINE:   # matching2 at (464, 368) and again flipped vertically at (464, 624) (src rect (0, h)-(w, 0), 0x823da2d0), matching2 (1168, 726), matching1 (1168, 208)
			files = [["matching1", Vector2(1168, 208)], ["matching2", Vector2(464, 368)], ["matching2", Vector2(464, 624), true], ["matching2", Vector2(1168, 726)]]
		Page.MATCH: files = [["matching_l0", Vector2(464, 144)], ["mode1_r0", Vector2(1168, 144)]]
		Page.RESULTS: files = [["matching_l0", Vector2(464, 144)], ["custom1_r0", Vector2(1168, 144)]]
		Page.CREATE: files = [["matching_l0", Vector2(464, 144)], ["create0_r0", Vector2(1168, 290)]]
		Page.CUSTOM: files = [["matching_l0", Vector2(464, 144)], ["create0_r0", Vector2(1168, 174)]]
		_: files = [["matching_l0", Vector2(464, 144)], ["create0_r0", Vector2(1168, 144)]]   # (custom1_r0 is the exe team list; its ornament would cover our Address row)
	for f in files:
		var path: String = ART_DIR + f[0] + ".png"
		if not ResourceLoader.exists(path):
			continue
		var t := TextureRect.new()
		t.texture = load(path)
		t.flip_v = f.size() > 2
		t.position = Vector2(f[1]) * OnlineLayout.K
		t.scale = Vector2(OnlineLayout.K, OnlineLayout.K)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(t)
		root.move_child(t, list.get_index())
		art.append(t)

# ---- values
func hard() -> bool:
	return SaveData.sel_hard and SaveData.current().hard_unlocked()

func chapters() -> Array:
	return LevelRegistry.open_numbers(SaveData.current(), hard())

func _fix_chapter() -> void:   # a chapter that is not open on the shown difficulty falls back to the first open one
	SaveData.sel_hard = hard()
	var c := chapters()
	if not c.is_empty() and not (SaveData.sel_chapter in c):
		SaveData.sel_chapter = int(c[0])

func settings() -> Dictionary:
	return {"max": static_max, "hard": hard(), "chapter": 1 if survival else SaveData.sel_chapter, "port": team_port, "survival": survival,
		"online": true, "public": OnlineConfig.public_lobby}   # online = register with the rendezvous server (fails quietly: direct IP still works)

static func _age_text(sec: int) -> String:
	if sec < 90:
		return "%d s ago" % sec
	return "%d min ago" % (sec / 60)

func _filter_value(id: String) -> String:
	if id == "diff":
		return "Any" if OnlineState.f_hard < 0 else GameText.difficulty(OnlineState.f_hard == 1)
	return "Any" if OnlineState.f_chapter == 0 else str(OnlineState.f_chapter)

func _value(id: String) -> String:
	match id:
		"max": return str(static_max)
		"diff": return _filter_value("diff") if page == Page.CUSTOM else GameText.difficulty(hard())
		"chapter": return _filter_value("chapter") if page == Page.CUSTOM else str(SaveData.sel_chapter)
		"vis": return "Public" if OnlineConfig.public_lobby else "Invite Only"
		"code": return code_text
		"port": return str(join_port if page == Page.JOIN else team_port)
		"addr": return join_addr
		"nick": return OnlineConfig.player_name()
	return ""

func change(d: int) -> void:   # left / right on an arrow row (wraps)
	if (page != Page.CREATE and page != Page.CUSTOM) or list.rows.is_empty():
		return
	if page == Page.CUSTOM:
		_change_filter(d)
		return
	var id := _cur_id()
	match id:
		"vis":
			OnlineConfig.public_lobby = not OnlineConfig.public_lobby
		"max":
			static_max = 2 + posmod(static_max - 2 + d, 5)
		"diff":
			if SaveData.current().hard_unlocked():   # count 2; while Hard is locked the count is 1 and the value stays Normal (SE 2 all the same, no NG)
				SaveData.sel_hard = not hard()
				_fix_chapter()
		"chapter":
			var c := chapters()
			if c.size() >= 2:
				SaveData.sel_chapter = int(c[posmod(c.find(SaveData.sel_chapter) + d, c.size())])
		_:
			return
	_value_pressed(id, d)

func _change_filter(d: int) -> void:   # Custom Match: Difficulty Any / Normal / Hard, Chapter Any / the chapters this save has open
	match _cur_id():
		"diff":
			var opts := [-1, 0, 1] if SaveData.current().hard_unlocked() else [-1, 0]
			OnlineState.f_hard = int(opts[posmod(opts.find(OnlineState.f_hard) + d, opts.size())])
			if OnlineState.f_chapter != 0 and not (OnlineState.f_chapter in LevelRegistry.open_numbers(SaveData.current(), OnlineState.f_hard == 1)):
				OnlineState.f_chapter = 0
		"chapter":
			var c: Array = [0]
			c.append_array(LevelRegistry.open_numbers(SaveData.current(), OnlineState.f_hard == 1))
			OnlineState.f_chapter = int(c[posmod(c.find(OnlineState.f_chapter) + d, c.size())])
		_:
			return
	_value_pressed(_cur_id(), d)

# SE kind 2 on every left / right press of a value row (also when the value cannot change), the pressed marker pulses 0.5 s
func _value_pressed(id: String, d: int) -> void:
	MenuList.sfx(SE_VALUE)
	OnlineLayout.pulse(markers, id, d)
	values.queue_redraw()

# ---- input
func _unhandled_input(e: InputEvent) -> void:
	if popup != null:
		return
	var a := MenuInput.action_of(e)
	if team_select != null and overlay == null and busy_text == "":
		if team_select.handle(a, not MenuInput.is_repeat(e)):
			get_viewport().set_input_as_handled()
		return
	if busy_text != "":
		if a == "menu_cancel" and overlay == null:
			_cancel_work()
			get_viewport().set_input_as_handled()
		return
	if a == "menu_left" or a == "menu_right":
		change(-1 if a == "menu_left" else 1)
		get_viewport().set_input_as_handled()

func _input(e: InputEvent) -> void:   # typing into an Address / Port row (before the menu actions see the keys)
	if edit_row < 0 or not (e is InputEventKey) or not e.pressed:
		super(e)   # MenuFrame._input pushes the event into the book page (the list lives there); without it the menu ignores every key / pad button
		return
	var k := e as InputEventKey
	match k.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			edit_commit()
		KEY_ESCAPE:
			edit_cancel()
		KEY_BACKSPACE:
			edit_buf = edit_buf.substr(0, edit_buf.length() - 1)
		KEY_V:
			if k.ctrl_pressed or k.meta_pressed:
				edit_text(DisplayServer.clipboard_get())
			elif k.unicode >= 32:
				edit_text(char(k.unicode))
		_:
			if k.unicode >= 32:
				edit_text(char(k.unicode))
	get_viewport().set_input_as_handled()
	values.queue_redraw()
	_refresh_nick()

func edit_text(s: String) -> void:   # typed or pasted characters (also used by the tests)
	var id := str(list.rows[edit_row].get("id", ""))
	if id == "code":
		for ch in s.strip_edges().to_upper():
			if ch in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" and edit_buf.length() < 6:
				edit_buf += ch
		values.queue_redraw()
		return
	for ch in (s if id == "nick" else s.strip_edges()):   # a nickname may contain spaces
		if id == "port":
			if ch >= "0" and ch <= "9" and edit_buf.length() < 5:
				edit_buf += ch
		elif id == "nick":
			if ch.unicode_at(0) >= 32 and edit_buf.length() < OnlineConfig.NAME_MAX:
				edit_buf += ch
		elif edit_buf.length() < 64 and (ch.unicode_at(0) > 32 and ch.unicode_at(0) < 127):
			edit_buf += ch
	values.queue_redraw()
	_refresh_nick()

func _edit_start(row: int) -> void:
	edit_row = row
	edit_old = _value(str(list.rows[row].id))
	edit_buf = ""
	list.set_active(false)
	values.queue_redraw()
	_refresh_nick()

# Match Setup's Nickname row is a one-line row; the name (or the text being typed) is drawn on the left page under "Match Setup".
func nick_editing() -> bool:
	return page == Page.MATCH and edit_row >= 0 and edit_row < list.rows.size() and str(list.rows[edit_row].get("id", "")) == "nick"

func nick_text() -> String:
	return edit_buf + "_" if nick_editing() else OnlineConfig.player_name()

func _refresh_nick() -> void:
	if page == Page.MATCH:
		left.queue_redraw()

func edit_commit() -> void:
	if edit_row < 0:
		return
	var id := str(list.rows[edit_row].id)
	var txt := edit_buf
	edit_row = -1
	list.set_active(true)
	if id == "port":
		if txt != "":
			if page == Page.JOIN:
				join_port = clampi(int(txt), 1, 65535)
			else:
				team_port = clampi(int(txt), 1, 65535)
	elif id == "nick":
		OnlineConfig.set_player_name(txt)
	elif id == "code":
		if txt != "":
			code_text = txt
	elif txt != "":
		var pa := parse_address(txt)   # "host:port" pasted in one go
		join_addr = pa[0]
		if int(pa[1]) > 0:
			join_port = int(pa[1])
	values.queue_redraw()
	_refresh_nick()

func edit_cancel() -> void:
	edit_row = -1
	list.set_active(true)
	values.queue_redraw()
	_refresh_nick()

## An absent or invalid pasted port keeps the previously selected port.
static func _pasted_port(value: String) -> int:
	if value.length() > 5 or not value.is_valid_int() or value.begins_with("+"):
		return -1
	var port := int(value)
	return port if OnlineConfig.valid_port(port) else -1

static func parse_address(text: String) -> Array:   # "ip", "ip:port", "[::1]:port" -> [host, port or -1]
	var t := text.strip_edges()
	if t.begins_with("["):
		var close := t.find("]")
		if close > 0:
			var rest := t.substr(close + 1)
			return [t.substr(1, close - 1), _pasted_port(rest.substr(1)) if rest.begins_with(":") else -1]
	if t.count(":") == 1:
		var parts := t.split(":")
		return [parts[0], _pasted_port(parts[1])]
	return [t, -1]

func _on_confirm(i: int) -> void:
	var row: Dictionary = list.rows[i]
	_last[page] = i
	match page:
		Page.ONLINE:
			if row.id == "coop" or row.id == "survival":
				survival = row.id == "survival"   # A sets session +4 and opens Match Setup
				_enter(Page.MATCH)
		Page.MATCH:
			if web_build and row.id == "join":   # direct IP is ENet (UDP): not possible in a browser
				show_notice(WEB_NOTICE)
				return
			if web_build and not OnlineConfig.use_webrtc() and row.id in ["quick", "custom", "create", "code"]:   # internet play needs WebRTC in a browser (off until M5/33 phase 6)
				show_notice(WEB_RTC_NOTICE)
				return
			match row.id:
				"quick":
					OnlineState.quick_flag = true   # session +0xe5 = 1 (factory 5); the search pages set session +0 = 8
					OnlineState.session_last = 8
					OnlineConfig.remember()
					quick_requested.emit(settings())
				"custom": _enter(Page.CUSTOM)
				"create": _enter(Page.CREATE)
				"code": _enter(Page.CODE)
				"join": _enter(Page.JOIN)
				"nick": _edit_start(i)
		Page.CREATE:
			if row.get("kind", "") == "text":
				_edit_start(i)
			elif row.id == "create":
				OnlineConfig.remember("", team_port, static_max)
				OnlineState.session_last = 11   # page 0xb (create); a disband returns to Create a Team on the Create Team row
				_begin_create()
		Page.JOIN:
			if row.get("kind", "") == "text":
				_edit_start(i)
			elif row.id == "join":
				_try_join()
		Page.CODE:
			if row.get("kind", "") == "text":
				_edit_start(i)
			elif row.id == "joincode":
				if code_text.length() != 6:
					show_notice(NetSession.reason_text("nocode"))
				else:
					join_code_requested.emit(code_text)
		Page.CUSTOM:
			if row.id == "search":
				_begin_search()

func _begin_search() -> void:   # Custom Match: ask the server for the waiting teams that match the filter
	if rv == null:
		rv = NetRendezvous.new(NetSession.PROTOCOL)
		add_child(rv)
	_search_gen += 1
	var gen := _search_gen
	OnlineState.quick_flag = false   # Custom Match's ctor clears session +0xe5
	OnlineState.session_last = 8
	set_busy("Searching for a team...")
	var r := await rv.list_lobbies(0 if survival else OnlineState.f_chapter, OnlineState.f_hard, 20, "survival" if survival else "coop")
	if gen != _search_gen or not is_inside_tree():
		return
	if not rv.ok(r) or not (r.data is Array):
		show_notice(NetSession.reason_text(NetRendezvous.error_reason(r)))
		return
	results = r.data
	if results.is_empty():
		show_notice(GameText.get_text(GameText.CAT_MENU, 70, "Unable to find any teams."))   # 16/70 on the search page (state 5), B back to Match Setup
		return
	set_busy("")
	_enter(Page.RESULTS)   # the riffle stops (>= 0.56 s) and the list shows

# Create Team (page 0xb): a blank riffle page while the team is registered, the lobby after >= 0.56 s (0x8240fa38); the request goes out at once, the owner builds the session
func _begin_create() -> void:
	set_busy("Creating your team...", SearchOverlay.Kind.CREATE)   # 16/59 is never drawn
	await get_tree().create_timer(SearchOverlay.LEAVE_MIN).timeout
	if is_inside_tree() and overlay != null:
		host_requested.emit(settings())

func _try_join() -> void:
	if join_addr == "":
		show_notice("Unable to join the team.")   # exe 16/582; no address typed
		return
	OnlineConfig.remember(join_addr, join_port)
	join_requested.emit(join_addr, join_port)

# The work is pending: a riffle page (`SearchOverlay`) shows over this one. "Connecting ..." / the create text = no popup (pages 0xa / 0xb), anything else = the
# "Searching for teams..." popup with B to cancel. "" = the work is over: the riffle stops once it is 0.56 s old and the page below shows.
func set_busy(text: String, kind := -1) -> void:
	busy_text = text
	list.set_active(text == "")
	left.queue_redraw()
	if text == "":
		if overlay != null and is_instance_valid(overlay):
			overlay.stop()
		return
	if overlay != null and is_instance_valid(overlay):
		return
	overlay = SearchOverlay.new()
	overlay.kind = kind if kind >= 0 else (SearchOverlay.Kind.JOIN if text.begins_with("Connecting") else SearchOverlay.Kind.SEARCH)
	overlay.cancelled.connect(_cancel_work)
	overlay.closed.connect(_notice_closed)
	overlay.finished.connect(func() -> void: overlay = null)
	add_child(overlay)

# B on the "Searching for teams..." popup: the work is dropped (SE 8 played by the page), Match Setup after the riffle stops (state 5 -> 7 -> page 3)
func _cancel_work() -> void:
	busy_text = ""
	_search_gen += 1
	list.set_active(true)
	left.queue_redraw()
	join_cancelled.emit()
	if overlay != null and is_instance_valid(overlay):
		overlay.stop()
	if page == Page.CUSTOM or page == Page.MATCH:
		_enter(Page.MATCH)

func _notice_closed() -> void:   # B on a notice of the search page: back to Match Setup
	if overlay != null and is_instance_valid(overlay):
		overlay.stop()
	if page != Page.ONLINE:
		_enter(Page.MATCH)

func show_notice(text: String) -> void:   # parchment OK popup (the lobby popups of the exe; err_card0 look: MenuPopup)
	if overlay != null and is_instance_valid(overlay):   # the search / create page shows it in place of its popup (types 3)
		busy_text = ""
		list.set_active(true)
		overlay.show_notice(text)
		return
	set_busy("")
	popup = MenuPopup.ask(root, text, list, true, LobbyPopup.TYPE_BACK)   # every lobby notice of the exe is type 3 (B Back): 16/70, reasons, 16/97, 16/288
	popup.answered.connect(func(_yes: bool) -> void: popup = null)

func _on_back() -> void:
	if popup != null or busy_text != "" or edit_row >= 0:
		return
	_last[page] = list.index
	match page:
		Page.ONLINE: to_main_menu.emit()
		Page.MATCH: _enter(Page.ONLINE)
		_: _enter(Page.MATCH)

# ---- drawing
func mode_text() -> String:   # the mode line (16/138 / 16/133 from session +4)
	return GameText.get_text(GameText.CAT_MENU, 138 if survival else 133, "Survival Mode" if survival else "Co-op Mode")

func _draw_left() -> void:
	var f: Font = font if font else ThemeDB.fallback_font
	var key := layout_key()
	if key != "":
		OnlineLayout.draw_head(left, key, mode_text())
	elif page != Page.RESULTS:   # (Select a Team draws its own head, TeamSelect)
		left.draw_string(f, Vector2(LEFT_X - 200, 175), T_TITLE, HORIZONTAL_ALIGNMENT_CENTER, 400, 46, INK)
		left.draw_string(f, Vector2(LEFT_X - 200, 226), mode_text(), HORIZONTAL_ALIGNMENT_CENTER, 400, 34, INK)
		var sub := "Join by Code" if page == Page.CODE else "Join by IP"
		left.draw_string(f, Vector2(LEFT_X - 200, 412), sub, HORIZONTAL_ALIGNMENT_CENTER, 400, 30, INK)
	if page == Page.MATCH and busy_text == "":   # the player's name (ours, V 2026-11-17), red while it is being typed
		left.draw_string(f, Vector2(LEFT_X - 200, 545), "Nickname", HORIZONTAL_ALIGNMENT_CENTER, 400, 24, INK)
		left.draw_string(f, Vector2(LEFT_X - 200, 585), nick_text(), HORIZONTAL_ALIGNMENT_CENTER, 400, 30, RED if nick_editing() else INK)
	if busy_text != "":
		left.draw_string(f, Vector2(LEFT_X - 200, 470), busy_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 26, RED)

func _table_values() -> Array:   # the value text of each row on a table page ("" = none)
	var vals := []
	for i in list.rows.size():
		var r: Dictionary = list.rows[i]
		var v := ""
		var kind := str(r.get("kind", ""))
		if kind != "":
			v = edit_buf + "_" if edit_row == i else _value(str(r.id))
			if v == "" and kind == "text":
				v = "-"
		vals.append(v)
	return vals

func _draw_values() -> void:   # table pages: rows + values; our pages: the value line under each label, between two triangle arrows
	if layout_key() != "":
		OnlineLayout.draw_rows(values, layout_key(), list.rows, list.index, _table_values(), list.active)
		return
	if page != Page.JOIN and page != Page.CODE:
		return
	var f: Font = font if font else ThemeDB.fallback_font
	for k in list.visible_rows:
		var i := list.top + k
		if i >= list.rows.size():
			break
		var row: Dictionary = list.rows[i]
		var kind := str(row.get("kind", ""))
		if kind == "":
			continue
		var y := list.position.y + list.row_y(i) + 58.0
		var txt := _value(str(row.id))
		if edit_row == i:
			txt = edit_buf + "_"
		var col := RED if i == list.index else INK
		if kind == "text" and txt == "" and edit_row != i:
			txt = "-"
		values.draw_string(f, Vector2(VALUE_X - 160, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 320, 30, col)
