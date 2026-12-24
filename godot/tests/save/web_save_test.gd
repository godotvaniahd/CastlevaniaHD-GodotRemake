# Headless test: web Import Save path (WebSave.import_text / SaveData.import_bytes) and the Settings rows (docs/SAVE.md, DECISIONS.md "Web save safety").
#   tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/save/web_save_test.gd
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var dir := OS.get_cache_dir().path_join("rchd_web_save_test")
	SaveData.path = dir.path_join("savedata.rchd")   # never the player's save
	DirAccess.remove_absolute(SaveData.path)
	var mine := SaveData.new_game()
	mine.set_gold(1234)
	th.check("setup: own save written", mine.write_file(SaveData.path))
	SaveData.set_current(mine)
	var before := FileAccess.get_file_as_bytes(SaveData.path)

	var other := SaveData.new_game()
	other.set_gold(777)
	th.check_eq("valid file accepted", WebSave.import_text(other.to_bytes()), "")
	th.check_eq("accepted: current save replaced", SaveData.current().gold(), 777)
	th.check_eq("accepted: written to disk", SaveData.load_file(SaveData.path).gold(), 777)
	var good := FileAccess.get_file_as_bytes(SaveData.path)
	th.check_eq("a bare original-size block is accepted", WebSave.import_text(other.block), "")

	SaveData.set_current(mine)
	mine.write_file(SaveData.path)
	before = FileAccess.get_file_as_bytes(SaveData.path)
	var wrong_ver := other.to_bytes()
	wrong_ver.encode_u32(4, SaveData.FORMAT_VERSION + 1)
	var wrong_size := other.to_bytes()
	wrong_size.encode_u32(8, SaveData.BLOCK_SIZE - 4)
	var short_file := other.to_bytes().slice(0, 100)
	var bad_magic := other.to_bytes()
	bad_magic[0] = 0x58
	for case in [["wrong version", wrong_ver], ["wrong size field", wrong_size], ["truncated", short_file], ["bad magic", bad_magic], ["empty", PackedByteArray()]]:
		var err := WebSave.import_text(case[1])
		th.check("%s: refused with a message" % case[0], err != "", err)
		th.check_eq("%s: current save untouched" % case[0], SaveData.current().gold(), 1234)
		th.check_eq("%s: file untouched" % case[0], FileAccess.get_file_as_bytes(SaveData.path), before)
	th.check("export bytes = the saved file", WebSave.export_bytes() == before)
	th.check("import of the exported bytes round-trips", WebSave.import_text(good) == "" and SaveData.current().gold() == 777)

	# Settings page: the two rows exist on web only
	MenuInput.setup()
	var h := HelpOptions.create(SaveData.current(), false, HelpOptions.Mode.SETTINGS)
	h.web_build = true
	root.add_child(h)
	await process_frame
	var texts: Array = h.list.rows.map(func(r): return r.text)
	# web: the 5 exe rows, then Export / Import Save, Export Error Logs, then our Reset Save last (all builds)
	th.check_eq("web: Full Screen, Export / Import Save follow the 5 exe rows, then Export Error Logs, Reset Save", texts.slice(5), ["Full Screen", "Export Save", "Import Save", "Export Error Logs", "Reset Save"])
	h._on_imported("Not a valid save file.")
	th.check_eq("refusal message shown on the hint line", h.hint_label.text, "Not a valid save file.")
	h.queue_free()
	var d := HelpOptions.create(SaveData.current(), false, HelpOptions.Mode.SETTINGS)
	d.web_build = false
	root.add_child(d)
	await process_frame
	# desktop: the 5 exe rows + Open Error Logs + our Reset Save (no web Export / Import)
	th.check_eq("desktop: 5 exe rows + Open Error Logs + Reset Save last, no web rows", [d.list.rows.size(), d.list.rows[5].text, d.list.rows[6].text], [7, "Open Error Logs", "Reset Save"])
	d.queue_free()
	DirAccess.remove_absolute(SaveData.path)
	th.finish()
