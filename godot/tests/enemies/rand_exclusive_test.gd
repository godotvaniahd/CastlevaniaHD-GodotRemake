# The exe's integer rand 0x825c08c8(lo, hi, stream) = lo + r % (hi - lo): hi never comes out (the DLC enemies get the same routine as callback +0x43f4).
# Godot's randi_range includes its upper bound, so rand(lo, hi) is randi_range(lo, hi - 1). Every row = [script, the exe's lo, hi, call site]; the
# arguments are the li r3 / li r4 before the call (DLL ones: from the enemy's doc).
# godot --headless --path godot --script res://tests/enemies/rand_exclusive_test.gd
extends SceneTree
const ROWS := [
	["charlotte_heal", 0, 1, "0x825073c0"], ["charlotte_raging_fire", 90, 110, "0x8249bd2c"], ["shanoa_glyph_shot", 100, 300, "0x824d5588"],
	["shanoa_glyph_shot", 0, 5, "0x824d41d4"], ["soma_soul_fleaman", -100, 100, "0x8257dcbc"], ["soma_soul_fleaman", 0, 336, "0x8257da84"],
	["soma_soul_gergoth", 0, 10, "0x824b7c7c"], ["soma_soul_death", 0, 1024, "soul/death.md"], ["fx_blob", 0, 360, "0x8249715c"],
	["brauner_shot", 0, 48, "0x824a5a08"], ["enemy_brauner", 0, 10000, "0x82270eac"], ["enemy_brauner", 0, 20, "0x8226b498"],
	["enemy_cave_troll", -50, 50, "0x823009b0"], ["enemy_cave_troll", -500, 500, "0x82300ce4"], ["enemy_harpy", 0, 5, "0x822d3614"],
	["enemy_merman", -50, 50, "0x822df544"], ["enemy_zombie", 1, 20, "0x8236e998"], ["enemy_zombie", 1, 10, "0x8236ebe0"],
	["gimmick_cloud", 70, 200, "0x8238b604"], ["gimmick_cloud", -150, -80, "0x8238b6e0"], ["gimmick_cloud", 100, 300, "0x8238b66c"],
	["enemy_sniper", 0, 60, "0x822ee1f8"], ["enemy_sniper", 0, 15, "0x822ee1f8"], ["enemy_spittle_bone", 50, 100, "0x822f7208"],
	["enemy_spray", 90, 110, "0x8249bd2c"], ["enemy_dll_fcaltair", 0, 10000, "+0x43f4"], ["enemy_dll_fcnomi", 0, 10000, "+0x43f4"],
	["enemy_dll_psbeel", 0, 10000, "0x8bf13200"], ["enemy_dll_region", 0, 10000, "+0x43f4"],
]
const VAL := "(-?(?:0x[0-9a-fA-F]+|\\d+))"

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var th := TestHarness.new(self)
	var files := {}
	_scan("res://", files)
	var re := RegEx.create_from_string("randi_range\\(%s, %s\\)" % [VAL, VAL])
	for r in ROWS:
		var bad := 0
		var good := 0
		for m in re.search_all(FileAccess.get_file_as_string(files.get(r[0], ""))):
			var lo := _int(m.get_string(1))
			var hi := _int(m.get_string(2))
			bad += int(lo == r[1] and hi == r[2])
			good += int(lo == r[1] and hi == r[2] - 1)
		th.check("%s: rand(%d, %d) (%s) never gives %d" % [r[0], r[1], r[2], r[3], r[2]], bad == 0 and (good > 0 or r[2] - r[1] == 1), "%d inclusive, %d right" % [bad, good])
	# Heal sparkles: rand(0, 1) is always 0, so only anim 0x1e is ever made
	var h := Node2D.new()
	root.add_child(h)
	var c := CharlotteHeal.new()
	h.add_child(c)
	var anims := {}
	for i in 60:
		c._sparkle()
	for n in h.get_children() + c.get_children():
		if n is CharlotteHeal.HealSparkle:
			anims[n.anim] = true
	th.check("60 heal sparkles all use anim 0x1e", anims.keys() == [0x1e], str(anims.keys()))
	th.finish()

func _int(s: String) -> int:
	return s.hex_to_int() if s.contains("0x") else s.to_int()

func _scan(dir: String, out: Dictionary) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d not in ["assets", ".godot", "bin", "addons", "tests"]:
			_scan(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out[f.get_basename()] = dir.path_join(f)
