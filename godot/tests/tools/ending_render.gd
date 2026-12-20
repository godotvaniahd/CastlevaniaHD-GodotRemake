# Debug render (not headless): godot --path godot/godot --script res://tests/tools/ending_render.gd -- <out_dir>
# Staff roll entries 0 (title_m_e + "Staff"), 1, 21 (many lines), 23 (with the DLC 06 record), 34 (credits35 left / right), the end fade (first clear), and the network error notice
# (MN-ending-6, MN-network-error-3). Every page is stepped to rest before its capture; PNGs <out>/ending_*.png and <out>/network_error_*.png.
extends SceneTree
var steps: Array = []
var frame := 0
var out := "user://"
var entries: Array = []
var page: Node = null
var roll: EndingRoll = null
var notice: NetworkNotice = null

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0] + "/"
	entries = CreditList.build(CreditList.load_records())
	for i in [0, 1, 21, 23, 34]:
		steps.append(_entry.bind(i))
		steps.append(_shot.bind("ending_entry%02d" % i))
	steps.append_array([_end_fade, _shot.bind("ending_end_fade"), _notice, _shot.bind("network_error_notice"), _done])

func _shot(n: String) -> void:
	root.get_texture().get_image().save_png(out + n + ".png")
	print("saved ", out + n + ".png")

func _process(_d: float) -> bool:
	frame += 1
	if frame % 6 == 0 and not steps.is_empty():
		steps.pop_front().call()
	return false

func _entry(i: int) -> void:
	if page != null:
		page.queue_free()
	var c := CreditPage.new()
	c.entry = entries[i]
	c.index = i
	c.count = entries.size()
	root.add_child(c)
	c.book.step(2.0)
	page = c

func _end_fade() -> void:
	page.queue_free()
	roll = EndingRoll.new()
	roll.first_clear = true
	root.add_child(roll)
	roll.entries = entries
	roll._to_end()
	roll.advance(2.0)
	roll.fade.color.a = 2.0 / EndingRoll.END_WAIT
	(roll.page as RifflePage).book.step(2.0)

func _notice() -> void:
	roll.queue_free()
	notice = NetworkNotice.new()
	notice.text = NetSession.reason_text("disbanded")
	root.add_child(notice)
	notice._open_notice()
	notice.popup.lobby.age = 1.0
	(notice.page as MenuFrame).book.step(2.0)

func _done() -> void:
	notice.queue_free()
	await process_frame
	await RenderingServer.frame_post_draw
	quit()
