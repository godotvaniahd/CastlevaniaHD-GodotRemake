# Headless test: godot --headless --path godot --script res://tests/ui/menu_tracking_test.gd   (docs/menus/results.md "Tracking")
# The exe's letter spacing 0x823dc5c0: a value below -50 is halved (English), then cut to a whole pixel at 1080p. Checked against V's Xenia capture of the main menu
# (docs/ref/menus/menus_main_01.jpg, row widths in picture px): one picture scale must explain every row.
extends SceneTree
var th := TestHarness.new(self)
const SHOT := {"Single Player": 91.0, "Multiplayer": 84.0, "Leaderboards": 92.0, "Achievements": 98.0, "Help & Options": 112.0, "Exit Game": 75.0}
const PITCH := 24.75   # the rows' distance in the picture = 47.33 px

func _init() -> void:
	await th.setup()
	th.check("-50, -100, -150 (24) and -100 (36) = -1 px, -120 (36) = -2 px, +100 (24) = +2 px, 0 = 0", [[-50, 24.0, -1], [-100, 24.0, -1], [-150, 24.0, -1], [-100, 36.0, -1], [-120, 36.0, -2], [100, 24.0, 2], [0, 36.0, 0]].all(
		func(c: Array) -> bool: return absf(MenuWidgetTable.track_px(c[0], c[1]) - c[2] * 2.0 / 3.0) < 1e-6))
	th.check("credits and How to Play text: -1 px", absf(CreditPage.TRACK + 2.0 / 3.0) < 1e-6 and absf(HowToPlayTopic.BODY_TRACK + 2.0 / 3.0) < 1e-6)
	var tb := MenuWidgetTable.load_page("main_menu")
	var f: Font = load("res://assets/ui/fonts/mlscv.fnt")
	var trk := tb.tracking(1)
	var scale := PITCH / 47.333
	var off := []
	for s in SHOT:
		var w := (MenuList.text_width(f, s, 38, tb.scale_of(1).x, trk) - trk) * scale
		off.append(snappedf(w / SHOT[s] - 1.0, 0.001))
	th.check("every row as wide as in the capture (4 %)", off.all(func(o: float) -> bool: return absf(o) < 0.055) and absf(off.reduce(func(a: float, b: float) -> float: return a + b) / off.size()) < 0.04, str(off))
	th.finish()
