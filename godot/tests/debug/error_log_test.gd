# Headless test: godot --headless --path godot/godot --script res://tests/debug/error_log_test.gd
# ErrorLog (ours, QoL; docs/ERROR_LOGS.md): one file per distinct error with context, repeats counted, folder / run caps, general log with
# events + warnings + rotation, export bundle bytes, report payload (scrubbed, anonymous), browser crash records read at boot.
extends SceneTree
var th := TestHarness.new(self)

const ROOT := "user://test_error_log"


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir + "/" + d)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)

func _files() -> Array:
	var a := Array(DirAccess.get_files_at(ErrorLog.errors_dir()))
	a.sort()
	return a

func _read(name: String) -> String:
	return FileAccess.get_file_as_string(ErrorLog.errors_dir() + "/" + name)

func _same_error() -> void:
	push_error("same error every frame")

func _out_of_bounds(a: Array) -> int:
	return int(a[3])

func _init() -> void:
	await th.setup()
	_wipe(ROOT)
	ErrorLog.root = ROOT
	ErrorLog.uploads_forced = 1   # build payloads, send nothing
	ErrorLog.install(null, true)
	th.check("installed on a forced headless run", ErrorLog.installed())

	# --- one file per error, with context
	ErrorLog.set_context({"scene": "stage", "stage": "00_00", "char": "soma", "mode": "solo", "np": 1, "hard": false})
	push_error("first test error")
	var f := _files()
	th.check_eq("push_error -> one error file", f.size(), 1)
	var t := _read(f[0])
	th.check("file has message, build, context", t.contains("first test error") and t.contains("Build:") and t.contains("stage=00_00") and t.contains("char=soma"), t)
	th.check("push_error's script line is the location", t.contains("error_log_test.gd"), t)

	# --- repeats: one file, count rewritten at milestones
	for i in 10:
		_same_error()
	f = _files()
	th.check_eq("10 repeats of one error -> one more file", f.size(), 2)
	th.check("its count was rewritten to 10", _read(f[1]).contains("Repeats:  10"), _read(f[1]))

	# --- script error and printerr also make files
	_out_of_bounds([])
	printerr("printerr test line")
	f = _files()
	th.check_eq("script error + printerr -> two more files", f.size(), 4)
	th.check("script error kind", _read(f[2]).contains("Kind:     script"), _read(f[2]))
	th.check("printerr kind", _read(f[3]).contains("printerr test line"), _read(f[3]))

	# --- warnings and events: general log only
	push_warning("test warning")
	ErrorLog.event("stage start", "00_00 soma solo np=1")
	th.check_eq("a warning makes no file", _files().size(), 4)
	ErrorLog.flush()
	var g := FileAccess.get_file_as_string(ErrorLog.general_path())
	th.check("general log: header, boot, event, warning, error line", g.contains("ReCastlevaniaHD log") and g.contains("EVENT boot") and g.contains("EVENT stage start 00_00") and g.contains("WARN test warning") and g.contains("ERROR [") and g.contains("first test error"), g)
	th.check("error files carry the recent log", _read(_files()[3]).contains("Recent log:"))

	# --- report payload: anonymous, scrubbed
	push_error("failed to open C:\\Users\\Bobby\\AppData\\x.txt from 192.168.1.20")
	var rep = JSON.parse_string(ErrorLog.last_posted())
	th.check("report is a JSON object", rep is Dictionary)
	if rep is Dictionary:
		th.check_eq("report fields", [int(rep.v), str(rep.pid).length(), str(rep.sid).length(), rep.ctx.stage, rep.ctx.char, int(rep.n)], [1, 16, 16, "00_00", "soma", 1])
		th.check("user name and IP scrubbed", not str(rep.msg).contains("Bobby") and not str(rep.msg).contains("192.168") and str(rep.msg).contains("<user>") and str(rep.msg).contains("<ip>"), str(rep.msg))
		th.check("no extra identifying keys", not rep.has("ip") and not rep.has("name"))
	th.check("the local file is scrubbed too", not _read(_files()[-1]).contains("Bobby"))

	# --- run cap: no more files, still logged
	ErrorLog.max_run_files = 6   # 5 written so far
	push_error("sixth distinct")
	push_error("seventh distinct: over the run cap")
	th.check_eq("run cap: the 7th distinct error writes no file", _files().size(), 6)
	ErrorLog.flush()
	th.check("over-cap error still in the general log", FileAccess.get_file_as_string(ErrorLog.general_path()).contains("seventh distinct"))

	# --- folder cap: oldest deleted first
	ErrorLog.max_run_files = 100
	ErrorLog.max_files = 6
	var oldest: String = _files()[0]
	push_error("eighth distinct")
	f = _files()
	th.check_eq("folder cap holds the count", f.size(), 6)
	th.check("the oldest file was deleted", not f.has(oldest))

	# --- browser crash records from the previous page session
	ErrorLog.max_files = 200
	ErrorLog.take_crash_records(JSON.stringify([{"msg": "RuntimeError: unreachable", "stack": "at wasm-function", "ctx": {"scene": "stage", "stage": "01_00"}, "t": 1234, "recent": "EVENT stage start 01_00"}]))
	f = _files()
	th.check("crash record -> a _browser file", f[-1].ends_with("_browser.txt"), str(f))
	th.check("crash file has message and context", _read(f[-1]).contains("RuntimeError: unreachable") and _read(f[-1]).contains("stage=01_00"))

	# --- export bundle
	var txt := ErrorLog.export_text()
	var b := ErrorLog.export_bytes()
	th.check("export has every error file and the game log", txt.count("===== errors/") == _files().size() and txt.contains("===== game.log ====="), str(txt.count("===== errors/")))
	th.check("export bytes = utf-8 of the text", b.size() > 0 and b.get_string_from_utf8() == ErrorLog.export_text())

	# --- rotation: a new run moves game.log to game.1.log
	var kept := _files().size()
	ErrorLog.uninstall()
	ErrorLog.install(null, true)
	ErrorLog.flush()
	th.check("previous run's log is game.1.log", FileAccess.get_file_as_string(ROOT + "/game.1.log").contains("first test error"))
	th.check("new game.log starts fresh", not FileAccess.get_file_as_string(ErrorLog.general_path()).contains("first test error"))
	th.check_eq("error files survive a new run", _files().size(), kept)

	# --- uploads capped per run
	ErrorLog.uploads_forced = 1
	for i in ErrorLog.MAX_UPLOADS + 5:
		push_error("upload cap %d" % i)
	th.check_eq("uploads capped per run", ErrorLog._posted.size(), ErrorLog.MAX_UPLOADS)

	ErrorLog.uninstall()
	ErrorLog.uploads_forced = -1
	_wipe(ROOT)
	th.finish()
