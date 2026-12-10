# Error log (ours, QoL; DECISIONS.md "Error logs", docs/ERROR_LOGS.md). Not from the original game.
# An engine Logger (OS.add_logger) installed once at boot (SceneFlow._ready), every build. Three outputs:
#   user://logs/errors/<local time>_<seq>.txt   one file per distinct error (engine / script / shader error, push_error, printerr), written and
#                                                closed at once so it survives a crash; repeats of the same error rewrite its file's count at
#                                                2, 10, 100, ... (no file per frame). Folder capped at max_files, oldest deleted first.
#   user://logs/game.log (+ game.1.log)          the general log: header, game events (event()), warnings, one line per error. Buffered and
#                                                written every FLUSH_SEC by the Flusher node (no disk write per line).
#   POST <hdnet>/err                             exported builds only (not the editor), one report per distinct error, MAX_UPLOADS a run,
#                                                anonymous like the play stats (net/telemetry.gd ids; paths / IPs scrubbed). Same kill switch.
# Web: a browser-side handler (window error / unhandledrejection) catches a crash of the page itself (a WASM abort never reaches the
# Logger), posts it and keeps it in localStorage; the next boot writes it into errors/. Help & Options "Export Error Logs" downloads
# everything as one text file (export_text); desktop "Open Error Logs" opens the folder.
# Logger callbacks may come from any thread: all state is behind one (recursive) Mutex, and a re-entrant call is dropped.
class_name ErrorLog extends Logger

const MAX_UPLOADS := 20           # reports one run may post
const MAX_GENERAL_BYTES := 512 * 1024   # game.log stops growing past this in one run
const FLUSH_SEC := 2.0
const RECENT_LINES := 30          # general-log tail copied into each error file / report
const WARN_REPEATS := 3           # the same warning is written this many times, then counted only
const REPORT_V := 1
const UPLOAD_PATH := "/err"
const CRASH_KEY := "cvhd_crash"   # localStorage list of browser-side crash records
const KINDS := ["error", "warning", "script", "shader"]   # Logger.ErrorType 0..3 -> report kind

static var root := "user://logs"  # a test points this elsewhere before install()
static var max_files := 200       # errors/ folder cap (all runs), oldest deleted first
static var max_run_files := 100   # distinct error files one run may write (one bad run cannot push out older runs' reports)
static var uploads_forced := -1   # test hook: -1 = decide (exported build + kill switch), 0 off, 1 on (payload only, see _upload)
static var _inst: ErrorLog = null
static var _mutex := Mutex.new()
static var _busy := false
static var _seq := 0
static var _run_files := 0
static var _uploads := 0
static var _files: Array[String] = []      # errors/ file names, oldest first
static var _seen := {}                     # error key -> record (Dictionary), for repeats
static var _warn_seen := {}                # warning key -> count
static var _pending := PackedStringArray() # general-log lines not yet on disk
static var _recent := PackedStringArray()  # last RECENT_LINES general-log lines
static var _general_bytes := 0
static var _ctx := {}                      # scene / stage / char / mode / np / hard (set_context)
static var _info := {}                     # build, engine, plat, ua, gpu (install)
static var _pid := ""
static var _sid := ""
static var _t0 := 0
static var _scrub_res: Array = []          # [RegEx, replacement]
static var _posted: Array[String] = []     # report bodies handed to the network (tests read the last one)

# ---- install / context / events (main thread)

# Registers the logger (once). `tree_parent` gets the Flusher node; null = no timed flush (tests call flush()).
# Skipped on a headless run unless `force` (the test suite stays out of the player's log).
static func install(tree_parent: Node = null, force := false) -> void:
	if _inst != null or (DisplayServer.get_name() == "headless" and not force):
		return
	_t0 = Time.get_ticks_msec()
	_sid = Crypto.new().generate_random_bytes(8).hex_encode()
	_info = _collect_info()
	DirAccess.make_dir_recursive_absolute(errors_dir())
	_files.assign(Array(DirAccess.get_files_at(errors_dir())).filter(func(f): return str(f).ends_with(".txt")))
	_files.sort()
	_rotate_general()
	_pending.append(_header())
	_build_scrubbers()
	if OS.has_feature("web"):
		_pid = Telemetry.browser_id()
		_web_install()
		_web_take_crashes()
	else:
		_pid = _desktop_id()
	_inst = ErrorLog.new()
	OS.add_logger(_inst)
	if tree_parent != null:
		tree_parent.add_child(Flusher.new())
	event("boot")
	flush()

static func uninstall() -> void:   # tests
	if _inst != null:
		OS.remove_logger(_inst)
	_inst = null
	_seen.clear()
	_warn_seen.clear()
	_files.clear()
	_pending.clear()
	_recent.clear()
	_posted.clear()
	_ctx.clear()
	_run_files = 0
	_uploads = 0
	_busy = false
	_general_bytes = 0
	_seq = 0

static func installed() -> bool:
	return _inst != null

static func errors_dir() -> String:
	return root + "/errors"

static func general_path() -> String:
	return root + "/game.log"

# Context copied into every error: scene (SceneFlow.go), stage / char / mode / np / hard (main.gd at stage build). Empty value clears.
static func set_context(values: Dictionary) -> void:
	_mutex.lock()
	for k in values:
		if str(values[k]) == "":
			_ctx.erase(k)
		else:
			_ctx[k] = values[k]
	_mutex.unlock()
	if OS.has_feature("web") and _inst != null:
		_web_sync()

# One general-log line for a game event (boot, stage start / end, death, net). No names, addresses or per-frame events.
static func event(what: String, detail := "") -> void:
	if _inst == null:
		return
	_line("EVENT " + what + ("" if detail == "" else " " + detail))
	if OS.has_feature("web"):
		_web_sync()

# The build: "<date> <commit>" from res://build_info.txt (tools/upload_web.sh) and res://build_commit.txt (addons/build_stamp), else "dev".
static func build_id() -> String:
	var parts := PackedStringArray()
	for f in ["res://build_info.txt", "res://build_commit.txt"]:
		if FileAccess.file_exists(f):
			var s := FileAccess.get_file_as_string(f).strip_edges()
			if s != "":
				parts.append(s)
	return " ".join(parts) if parts.size() > 0 else "dev"

# ---- Logger callbacks (any thread)

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var msg := rationale if rationale != "" else code
	var where := "%s:%d %s" % [file, line, function] if file != "" else function
	var stack := ""
	for bt in script_backtraces:
		if bt != null and not bt.is_empty():
			stack += bt.format() + "\n"
			if not file.begins_with("res://") and bt.get_frame_count() > 0:   # push_error / engine call: the script line that made it
				where = "%s:%d %s" % [bt.get_frame_file(0), bt.get_frame_line(0), bt.get_frame_function(0)]
	ErrorLog.record(KINDS[clampi(error_type, 0, 3)], msg, where, stack)

func _log_message(message: String, error: bool) -> void:
	if error:   # printerr; plain print() is not logged (net prints carry addresses)
		ErrorLog.record("printerr", message.strip_edges(), "", "")

# One error or warning. Warnings go to the general log only; errors get a file (first time) or a repeat count, and a report.
static func record(kind: String, msg: String, where: String, stack: String) -> void:
	_mutex.lock()
	if _busy:   # an error raised by our own file / network code: dropped
		_mutex.unlock()
		return
	_busy = true
	if kind == "warning":
		_warning(msg, where)
	else:
		_error(kind, msg, where, stack)
	_busy = false
	_mutex.unlock()

static func _warning(msg: String, where: String) -> void:
	var key := msg + "|" + where
	var n: int = _warn_seen.get(key, 0) + 1
	_warn_seen[key] = n
	if n <= WARN_REPEATS:
		_line("WARN %s%s%s" % [msg, "" if where == "" else "  at " + where, "  (further repeats not logged)" if n == WARN_REPEATS else ""])

static func _error(kind: String, msg: String, where: String, stack: String) -> void:
	var key := kind + "|" + where + "|" + msg.left(300)
	var rec: Dictionary = _seen.get(key, {})
	if not rec.is_empty():
		rec.n += 1
		if rec.file != "" and _is_milestone(rec.n):
			_write_file(rec)
		return
	rec = {
		"kind": kind, "msg": _scrub(msg), "where": _scrub(where), "stack": _scrub(stack.strip_edges()), "n": 1,
		"t": Time.get_ticks_msec() - _t0, "time": Time.get_datetime_string_from_system(false, true), "ctx": _ctx.duplicate(),
		"recent": "\n".join(_recent), "file": "",
	}
	_seen[key] = rec
	if _run_files < max_run_files:
		_run_files += 1
		_seq += 1
		rec.file = "%s_%03d.txt" % [rec.time.replace(":", "-").replace(" ", "_"), _seq]
		_write_file(rec)
		_files.append(rec.file)
		_prune()
	_line("ERROR [%s] %s%s" % [kind, rec.msg.get_slice("\n", 0), "  -> errors/" + rec.file if rec.file != "" else ""])
	_upload(rec)

# Repeat counts at which an error's file is rewritten: 2, 10, 100, 1000, ...
static func _is_milestone(n: int) -> bool:
	if n == 2:
		return true
	while n >= 10 and n % 10 == 0:
		n /= 10
	return n == 1

# ---- files

static func render(rec: Dictionary) -> String:
	var t := PackedStringArray()
	t.append("ReCastlevaniaHD error report")
	t.append("Time:     %s (%d ms after start)" % [rec.time, rec.t])
	t.append("Build:    %s   Godot %s   %s" % [_info.get("build", ""), _info.get("engine", ""), _info.get("plat", "")])
	if _info.get("ua", "") != "":
		t.append("Browser:  " + str(_info.ua))
	if _info.get("gpu", "") != "":
		t.append("GPU:      " + str(_info.gpu))
	t.append("Kind:     " + str(rec.kind))
	t.append("Repeats:  %d%s" % [rec.n, " (so far)" if rec.n > 1 else ""])
	t.append("Context:  " + _ctx_text(rec.ctx))
	t.append("")
	t.append(str(rec.msg))
	if str(rec.where) != "":
		t.append("  at " + str(rec.where))
	if str(rec.stack) != "":
		t.append("")
		t.append("Script stack:")
		t.append(str(rec.stack))
	if str(rec.recent) != "":
		t.append("")
		t.append("Recent log:")
		t.append(str(rec.recent))
	return "\n".join(t) + "\n"

static func _write_file(rec: Dictionary) -> void:
	var f := FileAccess.open(errors_dir() + "/" + str(rec.file), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(render(rec))
	f.close()   # flushed now (web: the close also syncs user:// to IndexedDB)

static func _prune() -> void:
	while _files.size() > max_files:
		DirAccess.remove_absolute(errors_dir() + "/" + _files[0])
		_files.remove_at(0)

static func _line(s: String) -> void:
	_mutex.lock()
	var l := "[%s] %s" % [Time.get_time_string_from_system(), s]
	_pending.append(l)
	_recent.append(l)
	if _recent.size() > RECENT_LINES:
		_recent.remove_at(0)
	_mutex.unlock()

# Writes the buffered general-log lines (Flusher every FLUSH_SEC, at quit, and at install).
static func flush() -> void:
	_mutex.lock()
	if _pending.is_empty() or _busy:
		_mutex.unlock()
		return
	_busy = true
	var text := "\n".join(_pending) + "\n"
	_pending.clear()
	if _general_bytes < MAX_GENERAL_BYTES:
		_general_bytes += text.length()
		if _general_bytes >= MAX_GENERAL_BYTES:
			text += "[log size limit reached: further lines are not written this run]\n"
		var f := FileAccess.open(general_path(), FileAccess.READ_WRITE if FileAccess.file_exists(general_path()) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_string(text)
			f.close()
	_busy = false
	_mutex.unlock()

static func _rotate_general() -> void:
	var p := general_path()
	var old := root + "/game.1.log"
	if FileAccess.file_exists(p):
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
		DirAccess.rename_absolute(p, old)

static func _header() -> String:
	return "ReCastlevaniaHD log, %s\nBuild %s   Godot %s   %s   %s\n%s%s" % [
		Time.get_datetime_string_from_system(false, true), _info.get("build", ""), _info.get("engine", ""), _info.get("plat", ""),
		_info.get("screen", ""), "" if _info.get("ua", "") == "" else "Browser " + str(_info.ua) + "\n",
		"" if _info.get("gpu", "") == "" else "GPU " + str(_info.gpu) + "\n"]

# Every error file (oldest first) and the general logs as one text: what Export Error Logs downloads.
static func export_text() -> String:
	flush()
	var out := PackedStringArray()
	out.append("ReCastlevaniaHD error logs, exported %s, build %s, Godot %s, %s\n" % [Time.get_datetime_string_from_system(false, true), build_id(), _engine(), _plat()])
	var names := Array(DirAccess.get_files_at(errors_dir())).filter(func(f): return str(f).ends_with(".txt"))
	names.sort()
	if names.is_empty():
		out.append("(no error files)\n")
	for n in names:
		out.append("===== errors/%s =====" % n)
		out.append(FileAccess.get_file_as_string(errors_dir() + "/" + str(n)))
	for p in [general_path(), root + "/game.1.log"]:
		if FileAccess.file_exists(p):
			out.append("===== %s =====" % p.get_file())
			out.append(FileAccess.get_file_as_string(p))
	return "\n".join(out)

static func export_bytes() -> PackedByteArray:
	return export_text().to_utf8_buffer()

# Help & Options row: web downloads the bundle, desktop opens the logs folder.
static func export_logs() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(export_bytes(), "cvhd_error_logs.txt", "text/plain")
	else:
		flush()
		OS.shell_open(ProjectSettings.globalize_path(root))

static func file_count() -> int:
	return Array(DirAccess.get_files_at(errors_dir())).filter(func(f): return str(f).ends_with(".txt")).size()

# ---- report upload

static func uploads_on() -> bool:
	if uploads_forced >= 0:
		return uploads_forced == 1
	return OS.has_feature("template") and Telemetry.ENABLED and bool(ProjectSettings.get_setting(Telemetry.SETTING, true))

static func report(rec: Dictionary) -> Dictionary:
	var c := {}
	for k in ["scene", "stage", "char", "mode"]:
		if rec.ctx.has(k):
			c[k] = str(rec.ctx[k])
	if rec.ctx.has("np"):
		c["np"] = int(rec.ctx.np)
	if rec.ctx.has("hard"):
		c["hard"] = bool(rec.ctx.hard)
	var d := {"v": REPORT_V, "pid": _pid, "sid": _sid, "kind": rec.kind, "msg": str(rec.msg).left(2000), "where": str(rec.where).left(300),
		"stack": str(rec.stack).left(6000), "build": str(_info.get("build", "")).left(64), "plat": _info.get("plat", ""),
		"engine": _info.get("engine", ""), "ctx": c, "t": rec.t, "n": rec.n, "recent": str(rec.recent).right(4000)}
	if _info.get("ua", "") != "":
		d["ua"] = str(_info.ua).left(200)
	if _info.get("gpu", "") != "":
		d["gpu"] = str(_info.gpu).left(120)
	return d

static func last_posted() -> String:   # tests
	return _posted[-1] if _posted.size() > 0 else ""

static func _upload(rec: Dictionary) -> void:
	if not uploads_on() or _uploads >= MAX_UPLOADS or _pid == "":
		return
	_uploads += 1
	var body := JSON.stringify(report(rec), "", false)
	_posted.append(body)
	if uploads_forced == 1:   # test: payload only, nothing sent
		return
	if OS.has_feature("web"):
		if OS.get_thread_caller_id() == OS.get_main_thread_id():
			_post_web(body)
		else:
			_post_web.call_deferred(body)
	elif Flusher.current != null:
		Flusher.current.post.call_deferred(OnlineConfig.api_base() + UPLOAD_PATH, body)

static func _post_web(body: String) -> void:
	var js := "try{fetch(%s,{method:'POST',headers:{'Content-Type':'application/json'},body:%s,keepalive:true}).catch(function(){});}catch(e){}" % [JSON.stringify(OnlineConfig.api_base() + UPLOAD_PATH), JSON.stringify(body)]
	JavaScriptBridge.eval(js, true)

# ---- privacy

static func _build_scrubbers() -> void:
	_scrub_res.clear()
	for pair in [["(?i)([A-Z]:[\\\\/](?:Users|Documents and Settings)[\\\\/])[^\\\\/\\s]+", "$1<user>"], ["/(home|Users)/[^/\\s]+", "/$1/<user>"],
			["\\b\\d{1,3}(\\.\\d{1,3}){3}\\b", "<ip>"]]:
		var re := RegEx.new()
		if re.compile(pair[0]) == OK:
			_scrub_res.append([re, pair[1]])

# Personal bits out of a message: the user-data folder, user names in absolute paths, IPv4 addresses.
static func _scrub(s: String) -> String:
	if s == "":
		return s
	var ud := OS.get_user_data_dir()
	if ud != "":
		s = s.replace(ud, "user:/")
	for p in _scrub_res:
		s = (p[0] as RegEx).sub(s, p[1], true)
	return s

static func _desktop_id() -> String:   # random per install, kept beside the logs (no hardware or account id)
	var p := root + "/id"
	if FileAccess.file_exists(p):
		var s := FileAccess.get_file_as_string(p).strip_edges()
		if s.length() == 16 and s.is_valid_hex_number():
			return s
	var id := Crypto.new().generate_random_bytes(8).hex_encode()
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f != null:
		f.store_string(id)
		f.close()
	return id

# ---- platform info

static func _engine() -> String:
	var v := Engine.get_version_info()
	return "%d.%d.%d-%s" % [v.major, v.minor, v.patch, v.status]

static func _plat() -> String:
	return "web" if OS.has_feature("web") else OS.get_name().to_lower()

static func _collect_info() -> Dictionary:
	var d := {"build": build_id(), "engine": _engine(), "plat": _plat(), "ua": "", "gpu": "", "screen": ""}
	if DisplayServer.get_name() != "headless":
		d.gpu = "%s (%s)" % [RenderingServer.get_video_adapter_name(), ProjectSettings.get_setting("rendering/renderer/rendering_method", "")]
		d.screen = "screen %s" % str(DisplayServer.screen_get_size())
	if OS.has_feature("web"):
		var ua = JavaScriptBridge.eval("navigator.userAgent", true)
		d.ua = str(ua) if ua is String else ""
	return d

static func _ctx_text(c: Dictionary) -> String:
	if c.is_empty():
		return "-"
	var parts := PackedStringArray()
	for k in c:
		parts.append("%s=%s" % [k, c[k]])
	return " ".join(parts)

# ---- browser side (JavaScriptBridge; web only)

# Once per page: window error / unhandledrejection -> a record in localStorage (read back next boot) and, if uploads are on, a report.
static func _web_install() -> void:
	var base := {"v": REPORT_V, "pid": _pid, "sid": _sid, "build": str(_info.get("build", "")).left(64), "plat": "web", "engine": _info.get("engine", ""), "ua": str(_info.get("ua", "")).left(200)}
	var js := "(function(u,base,up,key){var C=window.cvhd_err=window.cvhd_err||{};if(C.on)return;C.on=1;C.ctx=C.ctx||{};C.recent=C.recent||'';C.n=0;" \
		+ "function rec(msg,stack){try{if(C.n>=5)return;C.n++;var d=Object.assign({},base,{kind:'browser',msg:String(msg||'error').slice(0,2000),stack:String(stack||'').slice(0,6000),ctx:C.ctx,t:Math.round(performance.now()),n:1,recent:String(C.recent).slice(-4000)});" \
		+ "try{var a=JSON.parse(localStorage.getItem(key)||'[]');a.push(d);while(a.length>5)a.shift();localStorage.setItem(key,JSON.stringify(a));}catch(e){}" \
		+ "if(up){try{fetch(u,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d),keepalive:true}).catch(function(){});}catch(e){}}}catch(e){}}" \
		+ "window.addEventListener('error',function(e){rec(e.message,(e.error&&e.error.stack)||((e.filename||'')+':'+(e.lineno||0)));});" \
		+ "window.addEventListener('unhandledrejection',function(e){var r=e.reason;rec('Unhandled promise rejection: '+((r&&r.message)||r),r&&r.stack);});" \
		+ "})(%s,%s,%s,%s)"
	JavaScriptBridge.eval(js % [JSON.stringify(OnlineConfig.api_base() + UPLOAD_PATH), JSON.stringify(base), "true" if uploads_on() else "false", JSON.stringify(CRASH_KEY)], true)

# Context and recent lines mirrored into the page, so a browser-side crash record carries them.
static func _web_sync() -> void:
	_mutex.lock()
	var c := _ctx.duplicate()
	var r := "\n".join(_recent)
	_mutex.unlock()
	JavaScriptBridge.eval("try{var C=window.cvhd_err;if(C){C.ctx=%s;C.recent=%s;}}catch(e){}" % [JSON.stringify(c), JSON.stringify(r)], true)

# The previous page's browser-side crash records -> error files (already reported at the time; not posted again).
static func _web_take_crashes() -> void:
	var v = JavaScriptBridge.eval("(function(k){try{var s=localStorage.getItem(k)||'';localStorage.removeItem(k);return s;}catch(e){return '';}})(%s)" % JSON.stringify(CRASH_KEY), true)
	take_crash_records(str(v) if v is String else "")

# `json` = the localStorage list. Public for the test.
static func take_crash_records(json: String) -> void:
	var a = JSON.parse_string(json) if json != "" else null
	if not (a is Array):
		return
	for d in a:
		if not (d is Dictionary):
			continue
		_seq += 1
		var rec := {"kind": "browser (previous page session)", "msg": _scrub(str(d.get("msg", ""))), "where": "", "stack": _scrub(str(d.get("stack", ""))),
			"n": 1, "t": int(d.get("t", 0)), "time": Time.get_datetime_string_from_system(false, true) + " (read at boot)",
			"ctx": d.get("ctx", {}) if d.get("ctx", {}) is Dictionary else {}, "recent": str(d.get("recent", "")),
			"file": "%s_%03d_browser.txt" % [Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_"), _seq]}
		_write_file(rec)
		_files.append(rec.file)
		_prune()

# ---- the node: timed flush, flush at quit, desktop report posts

class Flusher extends Node:
	static var current: Flusher = null
	var _t := 0.0
	var _http: HTTPRequest = null
	var _queue: Array = []
	var _sending := false

	func _ready() -> void:
		name = "ErrorLogFlusher"
		process_mode = Node.PROCESS_MODE_ALWAYS
		current = self

	func _process(dt: float) -> void:
		_t += dt
		if _t >= ErrorLog.FLUSH_SEC:
			_t = 0.0
			ErrorLog.flush()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
			ErrorLog.flush()
			if what != NOTIFICATION_WM_CLOSE_REQUEST and current == self:
				current = null

	func post(url: String, body: String) -> void:   # desktop: one request at a time, fire-and-forget
		_queue.append([url, body])
		_next()

	func _next() -> void:
		if _queue.is_empty() or _sending:
			return
		if _http == null:
			_http = HTTPRequest.new()
			_http.timeout = 10.0
			add_child(_http)
			_http.request_completed.connect(_on_done)
		var q: Array = _queue.pop_front()
		_sending = _http.request(q[0], ["Content-Type: application/json"], HTTPClient.METHOD_POST, q[1]) == OK
		if not _sending:
			_next.call_deferred()

	func _on_done(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		_sending = false
		_next()
