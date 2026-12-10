# Anonymous play stats for the web demo (roadmap M6/03, wire contract in docs/roadmap/M6/03-Telemetry.md / docs/NET_SERVER.md).
# Ours, not from the exe. Web build only: on every other platform each call returns at once. Fire-and-forget: nothing here waits on the network,
# every error is swallowed. No IP, no names: `pid` = random 16-hex id kept in the browser's localStorage, `sid` = random 16-hex id per page session.
# Events: `start` when a stage is built (again when char / chapter / mode / party size changed), `beat` every 45 s while a stage is up,
# `end` from the page's `pagehide` through navigator.sendBeacon (survives the tab closing; body is text/plain, the server parses JSON anyway).
# Kill switch: ENABLED below, or the project setting `telemetry/enabled = false`.
class_name Telemetry extends RefCounted

const ENABLED := true
const SETTING := "telemetry/enabled"
const SCHEMA := 1
const PATH := "/stat"                  # appended to OnlineConfig.api_base() (".../hdnet/v1")
const BEAT_SEC := 45.0
const BUILD := "web"
const PID_KEY := "cvhd_pid"

static var _pid := ""
static var _sid := ""
static var _t0 := 0                    # Time.get_ticks_msec() at this page session's first start
static var _last := {}                 # char / ch / mode / np of the last start sent
static var _beat: Timer = null
static var in_stage := false

# The game runs in a browser and telemetry is not switched off.
static func active() -> bool:
	return ENABLED and bool(ProjectSettings.get_setting(SETTING, true)) and OS.has_feature("web")

# Character slug = the character's folder name (res://characters/<slug>/): "soma", "alucard", ...; unknown id -> "".
static func char_slug(char_id: int) -> String:
	if not CharacterRegistry.KITS.has(char_id):
		return ""
	return (CharacterRegistry.KITS[char_id] as GDScript).resource_path.get_base_dir().get_file()

# The event body (Dictionary, key order as the contract). `info` (start only): char, ch, mode, np.
static func payload(ev: String, pid: String, sid: String, t: int, info := {}) -> Dictionary:
	var d := {"v": SCHEMA, "pid": pid, "sid": sid, "ev": ev, "t": maxi(t, 0)}
	if ev == "start":
		d["char"] = str(info.get("char", ""))
		d["ch"] = str(info.get("ch", ""))
		d["mode"] = str(info.get("mode", "solo"))
		d["np"] = int(info.get("np", 1))
	d["build"] = BUILD
	return d

static func to_json(d: Dictionary) -> String:
	return JSON.stringify(d, "", false)   # contract key order (the default sorts keys)

# start's info from what main.gd knows when it builds a stage. play_mode: StageSession.MODE_*; Survival sends ch "survival".
static func stage_info(char_id: int, stage_id: String, play_mode: int, players: int) -> Dictionary:
	return {
		"char": char_slug(char_id),
		"ch": "survival" if play_mode == StageSession.MODE_SURVIVAL else stage_id,
		"mode": "solo" if play_mode == StageSession.MODE_SOLO else "coop",
		"np": clampi(players, 1, 6),
	}

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()

# ---- game hooks (main.gd)

# A stage was built (main.gd _load_stage). First one of the page: new sid, `start` at t 0, the beat timer and the unload beacon.
# Later ones send `start` again only when char / ch / mode / np changed (a restart of the same chapter sends nothing).
static func stage_started(info: Dictionary) -> void:
	in_stage = true
	if not active():
		return
	if _sid == "":
		_sid = new_id()
		_pid = _web_pid()
		_t0 = Time.get_ticks_msec()
		_install()
	if info == _last:
		return
	_last = info.duplicate()
	_post(payload("start", _pid, _sid, _elapsed(), info))

# The stage node left the tree (main.gd _exit_tree): beats stop until the next stage.
static func stage_left() -> void:
	in_stage = false

static func _elapsed() -> int:
	return Time.get_ticks_msec() - _t0

static func _on_beat() -> void:
	if in_stage and active() and _sid != "":
		_post(payload("beat", _pid, _sid, _elapsed()))

# ---- browser side (JavaScriptBridge; never reached off the web)

static func _url() -> String:
	return OnlineConfig.api_base() + PATH

# The same id for the error reports (debug/error_log.gd), so a report can be matched to a play.
static func browser_id() -> String:
	return _web_pid()

# The persistent browser id: read from localStorage, or a new one stored there (no storage: a fresh id each page).
static func _web_pid() -> String:
	var fresh := new_id()
	var js := "(function(k,n){try{var v=localStorage.getItem(k);if(!/^[0-9a-f]{16}$/.test(v||'')){v=n;localStorage.setItem(k,v);}return v;}catch(e){return n;}})(%s,%s)" % [JSON.stringify(PID_KEY), JSON.stringify(fresh)]
	var v = JavaScriptBridge.eval(js, true)
	return str(v) if v is String and str(v).length() == 16 else fresh

static func _post(d: Dictionary) -> void:
	var body := to_json(d)
	var js := "try{fetch(%s,{method:'POST',headers:{'Content-Type':'application/json'},body:%s}).catch(function(){});}catch(e){}" % [JSON.stringify(_url()), JSON.stringify(body)]
	JavaScriptBridge.eval(js, true)

# Once per page: the beat timer under the tree root (runs while paused) and the pagehide beacon. The beacon's body is the `end` payload
# built here, with t filled in by the page from its own clock (ms since this call, = since the first start).
static func _install() -> void:
	var tmpl := to_json(payload("end", _pid, _sid, 0))
	var js := "(function(u,b){var t0=performance.now(),done=false;window.addEventListener('pagehide',function(){if(done)return;done=true;try{var d=JSON.parse(b);d.t=Math.round(performance.now()-t0);navigator.sendBeacon(u,JSON.stringify(d));}catch(e){}});})(%s,%s)" % [JSON.stringify(_url()), JSON.stringify(tmpl)]
	JavaScriptBridge.eval(js, true)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or is_instance_valid(_beat):
		return
	_beat = Timer.new()
	_beat.name = "TelemetryBeat"
	_beat.wait_time = BEAT_SEC
	_beat.process_mode = Node.PROCESS_MODE_ALWAYS
	_beat.timeout.connect(_on_beat)
	_beat.autostart = true
	tree.root.add_child.call_deferred(_beat)
