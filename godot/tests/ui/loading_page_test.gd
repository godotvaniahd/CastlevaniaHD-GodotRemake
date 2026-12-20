# Headless test: godot --headless --path godot --script res://tests/ui/loading_page_test.gd
# Loading page fix list MN-loading-1..2 (docs/menus/loading.md): text, no difficulty label, 0.15 s page riffle with SE kind 6, 30 s fallback.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	SePlayer.played.clear()
	var lp: LoadingPage = LoadingPage.new()
	root.add_child(lp)
	# A slow first frame can start a leaf before the manual clock takes over.
	lp.set_process(false)
	await process_frame
	# MN-loading-1: text and frame
	th.check_near("text centre x", LoadingPage.TEXT_AT.x, 544.0, 0.005)
	th.check_near("text centre y", LoadingPage.TEXT_AT.y, 394.67, 0.005)
	th.check_eq("font px", LoadingPage.TEXT_PX, 38)
	th.check_eq("no difficulty label", lp.get("diff_label") == null, true)
	th.check_eq("book frame is a MenuFrame", lp is MenuFrame, true)
	th.check_eq("no list, legend or hint", [lp.list.visible, lp.legend.size(), lp.hint_label.text], [false, 0, ""])
	# MN-loading-2 / MN-shared-4: riffle, first leaf at the first period end
	SePlayer.played.clear()
	th.check_eq("t = 0.00: no flip yet", [lp.flip_count, SePlayer.played.count("SE_SYS_PAGE")], [0, 0])
	lp.advance(0.16)
	th.check_eq("t = 0.16: 1 flip, kind 6", [lp.flip_count, SePlayer.played.count("SE_SYS_PAGE")], [1, 1])
	lp.advance(0.15)
	th.check_eq("t = 0.31: 2 flips", [lp.flip_count, SePlayer.played.count("SE_SYS_PAGE")], [2, 2])
	th.check_eq("text hidden while the page's leaf is between t 0.2 and 0.8", lp.text_visible(), false)
	lp.advance(0.15)
	th.check_eq("t = 0.46: 3 flips", [lp.flip_count, SePlayer.played.count("SE_SYS_PAGE")], [3, 3])
	lp.advance(0.05)
	th.check_eq("no flip between periods", lp.flip_count, 3)
	th.check_eq("riffle period 0.15 s", lp.riffle.period(), 0.15)
	lp.advance(1.0)
	th.check_eq("text visible once the first-turn leaf has passed", lp.text_visible(), true)
	# 30 s fallback to page 0x24
	var got := [0]
	lp.fallback.connect(func(): got[0] += 1)
	lp.advance(28.3)
	th.check_eq("not timed out at 29.85 s", [lp.timed_out(), got[0]], [false, 0])
	lp.advance(0.6)
	th.check_eq("timed out after 30 s, once", [lp.timed_out(), got[0]], [true, 1])
	lp.advance(1.0)
	th.check_eq("fallback fires once", got[0], 1)
	th.finish()
