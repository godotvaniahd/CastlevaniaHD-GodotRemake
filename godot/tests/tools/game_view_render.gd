# Debug render (not headless): godot --path godot --script res://tests/tools/game_view_render.gd -- <out png> <width> <height> <old 0/1> [camera mode] [stage]
# The stage start as a player sees it in a window of that size, through main/game_view.tscn (old = 1: the flow straight on the root as before 2026-12-25). Prints the
# mean CPU / GPU render time of every viewport over 1200 frames and the uncapped frame time.
extends SceneTree
var ticks := 0
var a: Array
var top: Node
var flow: Node
var sum := {}
var n := 0

func _init() -> void:
	a = OS.get_cmdline_user_args()
	root.size = Vector2i(int(a[1]), int(a[2]))
	call_deferred("_start")

func _start() -> void:
	SaveData.boot()
	await process_frame
	DisplayServer.window_set_size(Vector2i(int(a[1]), int(a[2])))
	for i in 5:
		await process_frame
	top = load("res://main/flow.tscn" if a[3] == "1" else "res://main/game_view.tscn").instantiate()
	root.add_child(top)
	flow = top if a[3] == "1" else top.view.get_child(0)
	await process_frame
	flow.go("stage")
	for vp in _views():
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)

func _views() -> Array:
	return [root] if a[3] == "1" else [root, top.view]

func _process(_d: float) -> bool:
	if flow == null or flow.stage == null or flow.stage.cam == null:
		return false
	var cam: PlayerCamera = flow.stage.cam
	if cam.intro_state != 6:
		return false
	ticks += 1
	if ticks == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		cam._switch(int(a[4]) if a.size() > 4 else 0, 0.0)
	if ticks == 60:
		set_meta("t", Time.get_ticks_usec())
	if ticks == 1260:
		print("frame time uncapped, mean of 1200: %.3f ms" % ((Time.get_ticks_usec() - int(get_meta("t"))) / 1200000.0))
	if ticks > 60 and ticks <= 1260:
		n += 1
		for vp in _views():
			var r: RID = vp.get_viewport_rid()
			var v: Vector2 = sum.get(vp, Vector2.ZERO)
			sum[vp] = v + Vector2(RenderingServer.viewport_get_measured_render_time_cpu(r), RenderingServer.viewport_get_measured_render_time_gpu(r))
	if ticks < 1261:
		return false
	for vp in sum:
		print("viewport %s: cpu %.2f ms, gpu %.2f ms" % [vp.size, sum[vp].x / n, sum[vp].y / n])
	root.get_texture().get_image().save_png(a[0])
	quit()
	return true
