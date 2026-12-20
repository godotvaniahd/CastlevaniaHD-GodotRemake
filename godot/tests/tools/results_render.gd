# Debug render (not headless): godot --path godot --script res://tests/tools/results_render.gd -- <out_prefix>
# Draws the Results page with sample values (solo, then the online variant with a team ranking) and saves the viewport to PNGs.
extends SceneTree

func _make(online: bool) -> ResultsScreen:
	var x := ResultsScreen.new()
	x.values = [1234, 560, 300, 4500, 1000, 7594]
	x.clear_time = 75.239
	if online:
		x.online = true
		x.members = [{"name": "Soma", "total": 7594}, {"name": "Alucard", "total": 7594}, {"name": "Jonathan", "total": 3000}]
	return x

## Wait for the book to settle even when the GPU renders faster than the page turn.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var pre: String = args[0] if args.size() > 0 else "user://results"
	await process_frame
	for online: bool in [false, true]:
		var r := _make(online)
		root.add_child(r)
		await r.riffle.finished
		while r.riffle.active_count() > 0:
			await process_frame
		await RenderingServer.frame_post_draw
		var suffix := "_online.png" if online else "_solo.png"
		root.get_texture().get_image().save_png(pre + suffix)
		r.queue_free()
		await process_frame
	quit()
