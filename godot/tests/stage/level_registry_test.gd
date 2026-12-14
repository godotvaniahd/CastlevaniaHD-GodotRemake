# Headless test: godot --headless --path godot --script res://tests/stage/level_registry_test.gd
# Lobby level registry (stage/level_registry.gd, resources in stage/levels/): every resource loads, order is by number, chapters 1-11 unchanged.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var files := Array(DirAccess.get_files_at(LevelRegistry.DIR)).filter(func(f): return f.ends_with(".tres"))
	var all := LevelRegistry.all()
	th.check("every .tres in stage/levels loads as a LevelDef", all.size() == files.size() and files.size() >= 11, "%d / %d" % [all.size(), files.size()])
	var nums := all.map(func(d): return d.number)
	var sorted := nums.duplicate()
	sorted.sort()
	th.check("ordered by number, unique", nums == sorted and nums.size() == nums.duplicate().size() and sorted.size() == _uniq(sorted).size(), str(nums))
	var stages := ["00_00", "00_01", "00_02", "00_05", "00_07", "00_08", "00_04", "00_03", "00_09", "00_10", "00_11"]
	var ok := true
	for i in 11:
		ok = ok and LevelRegistry.stage_of(i + 1) == stages[i] and LevelRegistry.title_of(i + 1) != "" and LevelRegistry.has_records(i + 1)
	th.check("chapters 1-11: stage ids, titles, records", ok)
	th.check("chapter 1 title", LevelRegistry.title_of(1).replace("\n", " ") == "Caught in the Cradle of Decay")
	th.check("unknown number -> no stage", LevelRegistry.stage_of(12) == "" and LevelRegistry.get_def(12) == null)
	var s := SaveData.new()
	th.check("fresh save lists chapter 1 (+ always-open levels)", LevelRegistry.open_numbers(s, false).slice(0, 1) == [1])
	if LevelRegistry.get_def(999) != null:
		var d := LevelRegistry.get_def(999)
		th.check("level 999 is last, always listed, no records, stage test_mp", nums[nums.size() - 1] == 999 and d.unlock == LevelDef.Unlock.ALWAYS and not d.records and d.stage_id == TestLevel.ID)
		th.check("level 999 listed on Normal and Hard, last", LevelRegistry.open_numbers(s, false).back() == 999 and LevelRegistry.open_numbers(s, true).back() == 999)
	# The resource keys preserve line breaks and the leading space in chapter 8.
	var titles: Array[String] = ["Beauty, Desire,\nSituation Dire", "The One Who Is\n Many",
			"Lord of Flies", "Origins", "The Legend of Fuma"]
	for i: int in titles.size():
		th.check_eq("chapter %d English title" % (i + 7), LevelRegistry.title_of(i + 7), titles[i])
	th.finish()

func _uniq(a: Array) -> Array:
	var out := []
	for x in a:
		if x not in out:
			out.append(x)
	return out
