# Export-time build stamp (ours; docs/ERROR_LOGS.md): every export gets res://build_commit.txt = the game repo's `git rev-parse --short HEAD`
# (+ "-dirty" with uncommitted changes). ErrorLog.build_id() reads it beside build_info.txt (date, tools/upload_web.sh). Nothing is written
# into the project folder; without git the export just has no commit line ("dev" in the editor).
@tool
extends EditorPlugin

var _export: BuildStampExport = null

func _enter_tree() -> void:
	_export = BuildStampExport.new()
	add_export_plugin(_export)

func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class BuildStampExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "BuildStamp"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		var stamp := commit()
		if stamp != "":
			add_file("res://build_commit.txt", stamp.to_utf8_buffer(), false)

	static func commit() -> String:
		var dir := ProjectSettings.globalize_path("res://")
		var out := []
		if OS.execute("git", ["-C", dir, "rev-parse", "--short", "HEAD"], out) != 0 or out.is_empty():
			return ""
		var hash := str(out[0]).strip_edges()
		if not hash.is_valid_hex_number():
			return ""
		out.clear()
		if OS.execute("git", ["-C", dir, "status", "--porcelain", "--untracked-files=no"], out) == 0 and not out.is_empty() and str(out[0]).strip_edges() != "":
			hash += "-dirty"
		return hash
