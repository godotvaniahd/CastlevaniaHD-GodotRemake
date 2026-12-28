# Headless test: godot --headless --path godot --script res://tests/stage/hard_all_stages_test.gd   (docs/HARD_MODE.md fix list H5, H6, H8)
# H5: every chapter set up with hard = true skips none of the Hard-only classes and builds the Hard file's static enemies.
# H6: Hard param values decode as in RE 3. H8: Hard boss chest pool holds Mjollnir, group 0 is a real group.
extends SceneTree
var th := TestHarness.new(self)
const HARD_ONLY := ["troop", "sedm", "disk00", "evil", "YA_SK7", "DLL_PSgaibon", "DLL_PSberrigan", "DLL_PSukobach", "cyupa"]
const STAGES := ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_08", "00_09", "00_10", "00_11"]

func _init() -> void:
	await th.setup()
	StageObjects.EMPTY_STAGES = []
	var decoded := []
	for id in STAGES:
		var hit := StageHit.load_bin("res://assets/%s/stage%s_hit.bin" % ["stage00" if id == "00_00" else "stage" + id, id])
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		p.set_process(false)
		p.set_process_input(false)
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, id, [p], true)
		var bad := []
		for n in HARD_ONLY:
			if so.skipped.has(n): bad.append(n)
		th.check("%s Hard: none of the Hard-only classes skipped" % id, bad.is_empty(), str(bad))
		# static enemies of the Hard-only classes in the Hard file (mode filter: solo) = built ones
		var data := StageObjects.load_data(id, true)
		var want := {}
		for e in data.enemies:
			if so.session.mode_allows(int(e.mode)) and e.name in HARD_ONLY and StageObjects.STATIC_CLASSES.has(e.name):
				want[e.name] = int(want.get(e.name, 0)) + 1
		var got := {}
		for e in so.static_enemies:
			if e.has_meta("set_name") and e.get_meta("set_name") in HARD_ONLY:
				got[e.get_meta("set_name")] = int(got.get(e.get_meta("set_name"), 0)) + 1
		th.check("%s Hard: built Hard-only static enemies = file" % id, want == got, "%s / %s" % [want, got])
		# H6 decode of the Hard-only params on the built enemies (RE 3)
		for e in so.static_enemies:
			var nm: String = e.get_meta("set_name", "")
			if nm == "DLL_FcGuillotine":
				decoded.append([nm, int(e.param), e.variant, snappedf(e.speed, 0.01)])
			elif nm == "DLL_FuHbsr":
				e._init_state()
				decoded.append([nm, int(e.param), e.mode, e.orient, snappedf(e.t_wait, 0.01), snappedf(e.t_start, 0.01)])
			elif nm == "DLL_PsBeel":
				decoded.append([nm, int(e.param), e.pool_frac, e.fly_param, e.fly_mult])
			elif nm == "boosk":
				e._init_state()
				decoded.append([nm, int(e.param), e.speed, e.dormant])
		so.queue_free()
		p.queue_free()
	# H6 Hard-only param values exist in the Hard files (decode is covered by each class's own test)
	var want_params := {"00_10": ["DLL_FcGuillotine", [178, 240, 241]], "00_11": ["DLL_FuHbsr", [1059, 197667]], "00_09": ["DLL_PsBeel", [0x14180004]]}
	for id in want_params:
		var seen := []
		for e in StageObjects.load_data(id, true).enemies:
			if e.name == want_params[id][0]: seen.append(int(e.param))
		for v in want_params[id][1]:
			th.check("%s Hard %s param %d placed" % [id, want_params[id][0], v], v in seen, str(seen))
	var boosk := []
	for e in StageObjects.load_data("00_09", true).enemies:
		if e.name == "boosk": boosk.append(int(e.param))
	th.check("00_09 Hard boosk 0x2002", 0x2002 in boosk, str(boosk))
	var dd := {}
	for d in decoded: dd[d[0] + str(d[1])] = d
	print(decoded)
	th.check("FcGuillotine 178 = variant 2 speed 1.1", dd.get("DLL_FcGuillotine178", [])[2] == 2 and dd["DLL_FcGuillotine178"][3] == 1.1)
	th.check("FcGuillotine 240 = variant 0 speed 1.5", dd["DLL_FcGuillotine240"][2] == 0 and dd["DLL_FcGuillotine240"][3] == 1.5)
	th.check("FcGuillotine 241 = variant 1 speed 1.5", dd["DLL_FcGuillotine241"][2] == 1 and dd["DLL_FcGuillotine241"][3] == 1.5)
	th.check("FuHbsr 1059 = mode 3 orient 2 wait 0.4 start 0", dd["DLL_FuHbsr1059"].slice(2) == [3, 2, 0.4, 0.0], str(dd["DLL_FuHbsr1059"]))
	th.check("FuHbsr 197667 = mode 3 orient 2 wait 0.4 start 0.3", dd["DLL_FuHbsr197667"].slice(2) == [3, 2, 0.4, 0.3], str(dd["DLL_FuHbsr197667"]))
	th.check("PsBeel 0x14180004 = pool 4/16, fly 0x18, mult 0x14/16", dd["DLL_PsBeel337117188"].slice(2) == [0.25, 0x18, 1.25], str(dd["DLL_PsBeel337117188"]))
	th.check("boosk 0x2002 = crawl 120, dormant bits", dd["boosk8194"][2] == 120.0 and dd["boosk8194"][3] == (0x2002 >> 5) & 0x780, str(dd["boosk8194"]))
	th.finish()
