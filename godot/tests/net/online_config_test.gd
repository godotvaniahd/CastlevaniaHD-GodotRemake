## Local parser checks. Run with -- --hdnet-udp 31415 to exercise the user argument path.
extends SceneTree

func _init() -> void:
	var th := TestHarness.new(self)
	OnlineConfig.api_base()
	if OS.get_cmdline_user_args() == PackedStringArray(["--hdnet-udp", "31415"]):
		th.check_eq("standalone probe port after --", OnlineConfig.probe_port, 31415)
	for value: String in ["1", "65535"]:
		OnlineConfig.apply_args(PackedStringArray(["--hdnet-udp", value]))
		th.check_eq("probe port " + value, OnlineConfig.probe_port, int(value))
	for invalid: String in ["0", "-1", "65536", "12oops", ""]:
		OnlineConfig.probe_port = 31415
		OnlineConfig.apply_args(PackedStringArray(["--hdnet-udp", invalid]))
		th.check_eq("ignore invalid probe port " + invalid, OnlineConfig.probe_port, 31415)
	th.finish()
