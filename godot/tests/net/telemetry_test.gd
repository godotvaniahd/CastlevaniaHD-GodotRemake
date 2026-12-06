# Headless test: godot --headless --path godot/godot --script res://tests/net/telemetry_test.gd
# Web demo play stats (roadmap M6/03, net/telemetry.gd): the payload builder gives the contract's JSON, the slugs come from the game's ids,
# and off the web (this run) every hook is a no-op (no ids, no timer, nothing sent).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var pid := "0123456789abcdef"
	var sid := "fedcba9876543210"
	var info := Telemetry.stage_info(CharacterRegistry.SOMA, "00_00", StageSession.MODE_SOLO, 1)
	th.check_eq("solo info", info, {"char": "soma", "ch": "00_00", "mode": "solo", "np": 1})
	th.check_eq("start json", Telemetry.to_json(Telemetry.payload("start", pid, sid, 0, info)),
		'{"v":1,"pid":"0123456789abcdef","sid":"fedcba9876543210","ev":"start","t":0,"char":"soma","ch":"00_00","mode":"solo","np":1,"build":"web"}')
	th.check_eq("beat json", Telemetry.to_json(Telemetry.payload("beat", pid, sid, 45000)),
		'{"v":1,"pid":"0123456789abcdef","sid":"fedcba9876543210","ev":"beat","t":45000,"build":"web"}')
	th.check_eq("end json ignores start info", Telemetry.to_json(Telemetry.payload("end", pid, sid, 123456, info)),
		'{"v":1,"pid":"0123456789abcdef","sid":"fedcba9876543210","ev":"end","t":123456,"build":"web"}')
	th.check_eq("negative t clamps to 0", Telemetry.payload("beat", pid, sid, -5).t, 0)
	th.check("start body under 1 KB", Telemetry.to_json(Telemetry.payload("start", pid, sid, 99999999, info)).to_utf8_buffer().size() <= 1024)

	var coop := Telemetry.stage_info(CharacterRegistry.ALUCARD, "01_00", StageSession.MODE_COOP, 4)
	th.check_eq("coop info", coop, {"char": "alucard", "ch": "01_00", "mode": "coop", "np": 4})
	var surv := Telemetry.stage_info(CharacterRegistry.FUMA, "00_00", StageSession.MODE_SURVIVAL, 9)
	th.check_eq("survival info (np clamped to 6)", surv, {"char": "fuma", "ch": "survival", "mode": "coop", "np": 6})
	for id in CharacterRegistry.KITS:   # every playable character has a non-empty lowercase slug
		var s := Telemetry.char_slug(id)
		th.check("slug of %d" % id, s != "" and s == s.to_lower(), s)
	th.check_eq("unknown char slug", Telemetry.char_slug(999), "")
	var a := Telemetry.new_id()
	th.check("new_id is 16 hex", a.length() == 16 and a.is_valid_hex_number(), a)
	th.check("new_id is random", a != Telemetry.new_id())

	# native: inactive, the hooks do nothing
	th.check("inactive off the web", not Telemetry.active())
	Telemetry.stage_started(info)
	await process_frame
	th.check("no sid / pid off the web", Telemetry._sid == "" and Telemetry._pid == "")
	th.check("no start recorded off the web", Telemetry._last.is_empty())
	th.check("no beat timer off the web", not is_instance_valid(Telemetry._beat) and root.get_node_or_null("TelemetryBeat") == null)
	Telemetry.stage_left()
	th.check("stage_left clears in_stage", not Telemetry.in_stage)
	th.finish()
