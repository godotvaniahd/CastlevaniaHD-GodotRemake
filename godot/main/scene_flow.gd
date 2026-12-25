# Root scene switcher (exe 0x8247f3d8, factory 0x8247f528): 1 title (logos, PRESS START), 2 main menu, 3 solo lobby + stage.
# (4 = online, M5.) Solo Exit Game returns to scene 1 (title, whose load job reads the last save back). Exit Game on the main menu
# quits to the desktop (DECISIONS.md). `go(name)` swaps the one active scene; `--stage <id>` / `--selftest` boot straight into the stage.
# Stage = main/main.tscn (Main). The Loading page shows while the stage is built.
class_name SceneFlow extends Node
signal scene_changed(name: String)
const MAIN_SCENE := "res://main/main.tscn"
var current_name := ""
var current: Node = null
var stage: Node = null
var quit_requested := false
var net: NetSession = null   # the online session: lives from Create a Team / Join by IP until the team is left (online_lobby, loading, stage keep it)
const ONLINE_KEEP := ["online_lobby", "loading", "chapter", "stage"]
const MUSIC_STOP_MS := 200
var menu_music := MenuMusic.new()   # the book's menu music manager (select per page, shared-widgets.md section 9)

func _ready() -> void:
	ErrorLog.install(self)   # error files + general log (ours, QoL; debug/error_log.gd); skipped on headless runs
	add_child(menu_music)
	GameInput.setup()
	MenuInput.setup()
	ButtonPrompts.load_settings()   # manual layout override (M3/15)
	add_child(ButtonPrompts.Watcher.new())   # the last device used picks the Auto layout
	add_child(WebPadFallback.Poller.new())   # web pads with no known mapping: generic W3C-order map + POV hat (M6/01)
	add_child(Fullscreen.new())   # F11 / Alt + Enter, and the web build's options row (ours, M6/01)
	add_child(MenuInput.MenuRepeat.new())    # menu hold repeat (exe timing, keyboard and pad)
	var a := OS.get_cmdline_user_args()
	if DebugTools.start_flags() and ("--selftest" in a or "--stage" in a):   # not in a player's release build (debug/debug_tools.gd)
		go("stage")
	else:
		go("title")   # logos disabled for now (V, 2026-10-24); re-enable with go("logos")

func go(scene: String, args := {}) -> void:
	GameInput.stage_lock = false
	GameInput.menu_mode = 0
	_stop_menu_music(scene)
	if net != null and not (scene in ONLINE_KEEP):
		drop_net(bool(args.get("graceful", false)))
	if current:
		current.queue_free()
		current = null
	if stage:
		stage.queue_free()
		stage = null
	current_name = scene
	ErrorLog.set_context({"scene": scene})
	if scene != "loading" and scene != "chapter":
		ErrorLog.set_context({"stage": "", "char": "", "mode": "", "np": "", "hard": ""})   # stage context only while a stage is up
	ErrorLog.event("scene", scene)
	match scene:
		"logos":
			var l := LogoScene.new()
			l.finished.connect(func(): go("title"))
			current = l
		"title":
			var t := TitleScreen.new()
			t.started.connect(func(): go("main_menu", {"fade_in": true}))   # the main menu fades in over 0.5 s from the title's black
			current = t
		"main_menu":
			var m := MainMenu.new()
			m.fade_in = bool(args.get("fade_in", false))
			m.from = str(args.get("from", ""))   # start row = the page we came from (MN-main-menu-3)
			m.turn_back = args.has("back")   # reached by a backward turn (the network notice's leave page 0x10)
			m.to_title.connect(func(): go("title"))
			m.single_player.connect(func(): go("lobby"))
			m.online_play.connect(func(): go("online"))
			m.help_options.connect(func(): go("help"))
			m.exit_game.connect(quit_game)
			current = m
		"online":
			current = _online_menu(args)
		"network_error":
			current = _network_error(args)
		"ending":
			current = _ending(args)
		"online_lobby":
			var ls := LobbyScreen.create(net, str(args.get("invite", "")))
			ls.start_game.connect(func(): go("loading"))
			ls.team_left.connect(_team_left)
			current = ls
		"help":   # Help & Options (page 0x34, minimal, M3/17); B returns to the main menu on its row
			var h := HelpOptions.new()
			h.closed.connect(func(): go("main_menu", {"from": "help"}))
			current = h
		"lobby":
			var s := SoloLobby.new()
			s.start_game.connect(func(): go("loading"))
			s.to_main_menu.connect(func(): go("main_menu", {"from": "lobby"}))
			current = s
		"loading":
			var lp := LoadingPage.new()
			lp.hard = net.stage_hard() if net != null else SaveData.sel_hard   # as main.gd builds the stage
			current = lp
			add_child(current)
			scene_changed.emit(scene)
			await get_tree().process_frame
			await get_tree().process_frame
			if current_name == "loading":
				go("chapter")   # Loading's next page 0x24 (the chapter page, 2.0 s), then the stage
			return
		"chapter":
			current = _chapter_page()
		"stage":
			stage = load(MAIN_SCENE).instantiate()
			add_child(stage)
	if current:
		add_child(current)
	scene_changed.emit(scene)

# Back to the title from a stage (pause Exit Game, M3/04): the title flow reloads the last save after PRESS START.
func to_title() -> void:
	go("title")

func quit_game() -> void:
	quit_requested = true
	get_tree().quit()

# ---- online (M5/20-23): Online Play -> Co-op Mode -> Create a Team / Join by IP -> the lobby -> the stage -> back to the lobby
func _online_menu(args: Dictionary) -> OnlineMenu:
	var m := OnlineMenu.new()
	m.page = int(args.get("page", OnlineMenu.Page.ONLINE)) as OnlineMenu.Page
	m.turn_back = args.has("back")   # reached by a backward turn (the lobby pages' lost / disband exits)
	m.to_main_menu.connect(func(): go("network_error", {"leave_only": true}))   # Online Play B: the leave page 0x10, then the main menu (MN-online-play-4)
	m.host_requested.connect(_online_host.bind(m))
	m.join_requested.connect(_online_join.bind(m))
	m.join_code_requested.connect(_online_by_code.bind(m))      # internet play (NET_SERVER.md, M5/32)
	m.join_online_requested.connect(_online_by_id.bind(m))
	m.quick_requested.connect(_online_quick.bind(m))
	m.join_cancelled.connect(drop_net.bind(false))
	if args.has("notice"):
		m.ready.connect(m.show_notice.bind(str(args.notice)), CONNECT_ONE_SHOT)
	return m

func _online_host(settings: Dictionary, m: OnlineMenu) -> void:
	var n := _new_net()
	if n.host_lobby(settings, int(settings.port)) != OK:
		n.queue_free()
		m.show_notice("Unable to create the team.")   # ours: the port is in use / cannot be opened (INFERRED text)
		return
	net = n
	ErrorLog.event("net", "host team")
	go("online_lobby")

func _online_join(ip: String, port: int, m: OnlineMenu) -> void:
	var n := _new_net()
	if n.join_lobby(ip, port) != OK:
		n.queue_free()
		m.show_notice(NetSession.reason_text("unreachable"))
		return
	net = n
	ErrorLog.event("net", "join by address")
	m.set_busy("Searching for the team...")
	n.refused.connect(_join_refused.bind(m), CONNECT_ONE_SHOT)
	n.roster_changed.connect(_join_welcomed.bind(n, m, ip, port))

# Internet play: the session resolves the host through the rendezvous server (hole punch -> relay); the screens are the same as for a direct join.
func _online_wait(n: NetSession, m: OnlineMenu, text: String) -> void:
	net = n
	m.set_busy(text)
	n.refused.connect(_join_refused.bind(m), CONNECT_ONE_SHOT)
	n.roster_changed.connect(_join_welcomed.bind(n, m, "", 0))

func _online_by_code(code: String, m: OnlineMenu) -> void:
	var n := _new_net()
	_online_wait(n, m, "Searching for the team...")
	n.join_code(code)

func _online_by_id(lobby_id: String, rtc: bool, m: OnlineMenu) -> void:
	var n := _new_net()
	_online_wait(n, m, "Connecting to the team...")
	n.join_online(lobby_id, rtc)   # the server refuses an ENet join of a WebRTC team and the other way round (409 transport)

func _online_quick(settings: Dictionary, m: OnlineMenu) -> void:
	var n := _new_net()
	_online_wait(n, m, "Searching for a team...")
	n.quick_done.connect(func(hosting: bool) -> void:
		if hosting and is_instance_valid(m) and current == m:
			go("online_lobby"))   # nobody to join: this console created a public team and waits for members
	n.quick_match(settings, int(settings.port))

func _join_refused(reason: String, m: OnlineMenu) -> void:
	drop_net(false)
	if is_instance_valid(m):
		m.show_notice(NetSession.reason_text(reason))

func _join_welcomed(n: NetSession, m: OnlineMenu, ip: String, port: int) -> void:
	if is_instance_valid(m) and n.in_team and current == m:
		go("online_lobby", {"invite": "%s:%d" % [ip, port] if ip != "" else "Internet play"})

func _team_left(kind: String) -> void:   # host disband -> Create a Team; client leave / team lost -> Co-op Mode (Match Setup) (exe 0xe / 0xf)
	ErrorLog.event("net", "team left: " + kind)
	match kind:
		"host": go("online", {"page": OnlineMenu.Page.CREATE, "graceful": true, "back": true})
		"client": go("online", {"page": OnlineMenu.Page.MATCH, "graceful": true, "back": true})
		_: go("online", {"page": OnlineMenu.Page.MATCH, "back": true})

# the scene code 0x8247e680 stops the menu music (200 ms) when the title or a stage starts
func _stop_menu_music(scene: String) -> void:
	if scene == "title" or scene == "logos" or scene == "stage":
		MenuMusic.stop_all(MUSIC_STOP_MS)

# pages 0x2b / 0x2c / 0x10 (MN-network-error-1): the notice, then back to the main menu by a backward turn
func _network_error(args: Dictionary) -> NetworkNotice:
	var ne := NetworkNotice.new()
	ne.text = str(args.text) if args.has("text") else ""
	ne.leave_only = args.has("leave_only")
	ne.finished.connect(func(): go("main_menu", {"from": "online", "back": true}))
	return ne

# staff roll after the chapter 6 clear (pages 0x3e / 0x3f, MN-ending-3..5): the first Normal clear ends on the title, later ones in the solo lobby
func _ending(args: Dictionary) -> EndingRoll:
	var er := EndingRoll.new()
	er.first_clear = args.has("first_clear") and bool(args.first_clear)
	er.to_title.connect(func(): go("title"))
	er.to_lobby.connect(func(): go("lobby"))
	return er

# page 0x24 (docs/menus/online-results-extras.md): difficulty, "Chapter N", title and the chapter map for 2.0 s, then the stage; online a member leaving shows its notice
func _chapter_page() -> ChapterPage:
	var cp := ChapterPage.new()
	cp.hard = net.stage_hard() if net != null else SaveData.sel_hard   # as main.gd builds the stage
	cp.chapter = SaveData.sel_chapter
	if net != null:
		cp.chapter = 1 if net.play_mode() == StageSession.MODE_SURVIVAL else int(net.settings.chapter)
		net.member_left.connect(cp.member_left)
	cp.finished.connect(func(): go("stage"))
	return cp

# the session is lost while a book page other than the lobby pages is open (Loading here; Results in main.gd): the exe task opens page 0x2b (MN-network-error-1)
func _net_lost(reason: String) -> void:
	ErrorLog.event("net", "lost: " + reason)
	if current_name == "loading" or current_name == "chapter":
		go("network_error", {"text": NetSession.reason_text(reason)})

func _new_net() -> NetSession:
	var n := NetSession.new()
	n.name = "NetSession"
	n.lost.connect(_net_lost.bind("disconnected"))   # the host is gone: 16/75
	n.disbanded.connect(_net_lost)
	add_child(n)
	OnlineConfig.configure(n)
	return n

# Drops the online session: now, or (graceful) after the DISBAND / LEAVE message had time to leave (NetSession closes itself 0.25 s later).
func drop_net(graceful := false) -> void:
	if net == null:
		return
	var n := net
	net = null
	if graceful:
		get_tree().create_timer(0.6).timeout.connect(n.queue_free)
	else:
		n.shutdown()
		n.queue_free()
