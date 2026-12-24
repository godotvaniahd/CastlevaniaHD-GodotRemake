# Headless test: godot --headless --path godot --script res://tests/enemies/chapter1_spawn_drop_test.gd
# First-frame floor drop (base update 0x82240cb0, docs/ENEMY_AI.md) for the classes whose Init calls 0x82243b90 / 0x82243b08 without writing +0x11d = 0:
# - Peeping Eye (Init 0x822cc198, rect -7..7): param 0 / 1 = dropped (probe = box bottom 7), param 2 = no probes, hangs at the set.dat point.
# - every other implemented class with such an Init (ya_skl, fm68, cyupa, frank, matan0, minoHD, pros, grasha) already ends on the ground at every real
#   spawn of all stages (own drop in the class or set.dat y on the floor; water mermen excepted: they spawn in the water, Init 0x822df398 water branch).
extends SceneTree
var th := TestHarness.new(self)

func _gap(hit: StageHit, x: int, y: int) -> int:   # px from y down to the first ground cell of the column
	for d in 400:
		if (hit.type_at(x >> 4, (y + d) >> 4) & 3) != 0:
			return d
	return -1

func _name_of(e) -> String:
	for k in StageObjects.STATIC_CLASSES:
		if e.get_script() == StageObjects.STATIC_CLASSES[k]: return k
	return ""

func _init() -> void:
	SePlayer.enabled = false
	StageObjects.EMPTY_STAGES = []   # 00_07 holds eyes; its set.dat is only spawned here
	var counts := {}
	for sid in ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_09"]:
		var dir: String = "stage00" if sid == "00_00" else "stage" + sid
		var hit := StageHit.load_bin("res://assets/%s/stage%s_hit.bin" % [dir, sid])
		var set_json = StageObjects.load_data(sid)
		var raw_eyes := []
		for en in set_json.get("enemies", []):
			if en.name == "eye": raw_eyes.append(en)
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		p.set_process(false)
		p.set_process_input(false)
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, sid, [p])
		var eyes := []
		for e in so.static_enemies:
			var nm := _name_of(e)
			if nm == "eye":
				eyes.append(e)
				continue
			if not nm in ["ya_skl", "cyupa", "frank", "matan0", "minoHD", "pros", "grasha", "fm68", "axe_am"]:
				continue
			if nm == "fm68" and e.has_method("_water") and e._water(e.position):
				continue
			e._ensure_init()   # Init (minotaur, merman, ...) drops itself
			var g := _gap(hit, int(e.position.x), int(e.position.y))
			if (nm == "axe_am" or nm == "ya_skl" or nm == "cyupa") and g > 0:   # the 100 px first-frame ray missed (exe: y + 100 - P): he falls the rest under gravity
				for i in 240:
					e._physics_process(1.0 / 60.0)
				g = _gap(hit, int(e.position.x), int(e.position.y))
			counts[nm] = counts.get(nm, 0) + 1
			th.check("%s %s at %s stands on the ground" % [sid, nm, e.position], g == 0, "gap=%d" % g)
		th.check("%s: every set.dat eye spawned" % sid, eyes.size() == raw_eyes.size(), "%d/%d" % [eyes.size(), raw_eyes.size()])
		for i in mini(eyes.size(), raw_eyes.size()):
			var raw = raw_eyes[i]
			var e = eyes[i]
			var y0 := float(raw.y)
			if int(raw.param) == 2:
				th.check("%s eye param 2 at (%d, %d) keeps the set.dat point (no probes, no drop)" % [sid, raw.x, raw.y], e.position.y == y0)
			elif sid == "00_02" and int(raw.x) == 1488 and int(raw.y) == 960:   # hidden inside a flesh block (cellController tile 3): the floor probe 0x823c2d80 lifts 1 + 16 px and stops (sum < -16)
				th.check("00_02 eye inside the flesh block: y = 960 - 6 - 17", e.position.y == 937.0, "y=%f" % e.position.y)
			else:
				var rhit := hit.ray_cast(Vector2(raw.x, y0), Vector2(raw.x, y0 + 100.0), 3)
				if rhit == Vector2.INF:
					th.check("%s eye param %d at (%d, %d): floor beyond 100 px -> y += 100 - 7" % [sid, raw.param, raw.x, raw.y], absf(e.position.y - (y0 + 93.0)) < 0.01, "y=%f" % e.position.y)
				else:
					th.check("%s eye param %d at (%d, %d): box bottom (y + 7) on the floor" % [sid, raw.param, raw.x, raw.y], _gap(hit, int(e.position.x), int(e.position.y + 7.0)) == 0 and e.position.y >= y0 - 7.0, "y=%f gap=%d" % [e.position.y, _gap(hit, int(e.position.x), int(e.position.y + 7.0))])
		so.queue_free()
		p.queue_free()
	for k in ["ya_skl", "cyupa", "frank", "matan0", "minoHD", "pros", "grasha", "fm68"]:
		th.check(k + " spawns somewhere", counts.get(k, 0) > 0)
	th.finish()
