class_name JsonCache extends RefCounted
## Parsed JSON files of the game data, kept for the whole run (all object.json files together are under 3 MB of text). The data is shared by every caller and therefore READ-ONLY, down to the
## last list: whoever wants to change something takes `duplicate(true)`; a write reports an engine error. Before 2026-12-28 every enemy, shot and effect parsed its file again (M6/01).
static var _files := {}

static func read(path: String) -> Variant:
	if not _files.has(path):
		_files[path] = _lock(JSON.parse_string(FileAccess.get_file_as_string(path)))
	return _files[path]

static func _lock(v: Variant) -> Variant:
	if v is Dictionary:
		for k in v:
			_lock(v[k])
		(v as Dictionary).make_read_only()
	elif v is Array:
		for x in v:
			_lock(x)
		(v as Array).make_read_only()
	return v
