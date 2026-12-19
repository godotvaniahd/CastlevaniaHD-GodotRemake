# Online user config (ours, not from the exe): player name (no gamertags), last joined address and port, last Player Max.
# Stored in user://online.cfg. Reads and writes are best-effort (a missing or unwritable file just gives the defaults).
class_name OnlineConfig
const PATH := "user://online.cfg"
static var path := PATH            # tests point it elsewhere
static var _loaded := false
static var name_ := ""
static var address := ""
static var port := NetTransport.PORT
static var max_players := 6

# Rendezvous server (docs/NET_SERVER.md). PLACEHOLDER: V's VPS address is not known yet, so the default points at a name that does not
# resolve; set the real URL here once V gives it. `--hdnet <url>` (command line) overrides it, `--hdnet-udp <port>` the probe port (tests).
const DEFAULT_SERVER_URL := "https://hdnet.vhascometo.online/hdnet/v1"   # V's VPS (2026-11-17); UDP probe / relay go to the same host's IPv4
const DEFAULT_PROBE_PORT := 24691
static var server_url := DEFAULT_SERVER_URL
static var probe_port := DEFAULT_PROBE_PORT
static var webrtc := true           # on since 2026-11-28 (M5/33 phase 6 live: hdnet signalling + coturn STUN / TURN on the VPS); internet play over WebRTC (docs/NET_SERVER.md "WebRTC"); false = the old ENet probe / punch / relay path (tests)
static var public_lobby := true    # Create a Team: listed for Custom / Quick Match (false = invite code only)

# Internet play uses WebRTC when wanted and the extension / browser provides it (desktop without the extension: the ENet path).
static func use_webrtc() -> bool:
	return webrtc and NetTransport.webrtc_available()

# `--hdnet <url>` / `--hdnet-udp <port>`: called once at startup (main.gd) and by tests. The URL may or may not end in /hdnet/v1.
static func apply_args(args: PackedStringArray) -> void:
	var i := args.find("--hdnet")
	if i >= 0 and i + 1 < args.size():
		server_url = args[i + 1]
	i = args.find("--hdnet-udp")
	if i >= 0 and i + 1 < args.size():
		probe_port = int(args[i + 1])

# Base URL of the API (".../hdnet/v1" appended when the given URL does not already end with it).
static var _args_done := false
static func api_base() -> String:
	if not _args_done:   # the command line is read once, lazily (nobody has to call apply_args); a test that sets server_url first keeps it
		_args_done = true
		if "--hdnet" in OS.get_cmdline_args() or "--hdnet-udp" in OS.get_cmdline_args() or "--hdnet" in OS.get_cmdline_user_args():
			apply_args(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	var u := server_url.strip_edges().rstrip("/")
	return u if u.ends_with("/hdnet/v1") else u + "/hdnet/v1"

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var c := ConfigFile.new()
	if c.load(path) == OK:
		public_lobby = bool(c.get_value("online", "public", true))
		name_ = str(c.get_value("online", "name", ""))
		address = str(c.get_value("online", "address", ""))
		port = int(c.get_value("online", "port", NetTransport.PORT))
		if not valid_port(port):
			port = NetTransport.PORT
		max_players = clampi(int(c.get_value("online", "max_players", 6)), 2, 6)
	if name_ == "":
		name_ = "Player %d" % (randi() % 90 + 10)   # "Player N" default; kept once saved

static func player_name() -> String:
	_load()
	return name_

const NAME_MAX := 16

# The nickname the player typed (V 2026-11-08: everyone chooses their own). Empty input keeps the old one; saved at once.
static func set_player_name(s: String) -> void:
	_load()
	var t := ""
	for ch in s.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127 and t.length() < NAME_MAX:
			t += ch
	if t.strip_edges() == "":
		return
	name_ = t.strip_edges()
	remember()

static func last_address() -> String:
	_load()
	return address

## Reject invalid endpoints instead of silently connecting to another port.
static func valid_port(value: int) -> bool:
	return value >= 1 and value <= 65535

static func last_port() -> int:
	_load()
	return port

static func last_max() -> int:
	_load()
	return max_players

static func remember(p_address := "", p_port := -1, p_max := -1) -> void:
	_load()
	if p_address != "":
		address = p_address
	if valid_port(p_port):
		port = p_port
	if p_max >= 2:
		max_players = p_max
	var c := ConfigFile.new()
	c.set_value("online", "name", name_)
	c.set_value("online", "address", address)
	c.set_value("online", "port", port)
	c.set_value("online", "max_players", max_players)
	c.set_value("online", "public", public_lobby)
	c.save(path)

# This console's choices into a session before host_lobby() / join_lobby(): name, character, colour, unlocked chapters of the save.
static func configure(n: NetSession) -> void:
	n.my_name = player_name()
	n.char_id = SaveData.sel_char
	n.my_color = SaveData.current().char_color(SaveData.sel_char)
	n.my_mask = NetSession.unlocked_mask(SaveData.current())
