# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/frame_cost_ab.gd [-- 00_00]
# Real cost per class: wall time per frame with the _physics_process / _process of one class switched off and on in turn (short blocks, medians: slow drifts cancel)
# (frame_cost.gd's per-class column calls the nodes outside an engine frame, where per-frame caches do not apply). Needs --fixed-fps 60. M6/01.
extends SceneTree
const BLOCK := 8     # frames per block (the first one is not counted)
const ROUNDS := 14

func _block() -> float:
	await process_frame
	var t0 := Time.get_ticks_usec()
	for i in BLOCK:
		await process_frame
	return float(Time.get_ticks_usec() - t0) / BLOCK

func _median(a: Array) -> float:
	a.sort()
	return a[a.size() / 2]

func _init() -> void:
	GameInput.setup()
	await process_frame
	var ids := OS.get_cmdline_user_args()
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, ids[0] if not ids.is_empty() else "00_00", [{"char": 0, "color": 0}], 0)
	for i in 180:
		await physics_frame
	var by := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.get_script() != null and (n.is_physics_processing() or n.is_processing()):
			var p: String = n.get_script().resource_path.get_file()
			by.get_or_add(p if p != "" else "(inner class)", []).append(n)
	var rows := []
	var all := []
	for k in by:
		var on := []
		for n in by[k]:
			if is_instance_valid(n):
				on.append([n, n.is_physics_processing(), n.is_processing()])
		var d := []
		for r in ROUNDS:
			var a: float = await _block()
			for o in on:
				if is_instance_valid(o[0]):
					o[0].set_physics_process(false)
					o[0].set_process(false)
			var b: float = await _block()
			for o in on:
				if is_instance_valid(o[0]):
					o[0].set_physics_process(o[1])
					o[0].set_process(o[2])
			d.append(a - b)
			all.append(a)
		rows.append([_median(d), k, by[k].size()])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("baseline %.0f us per frame" % _median(all))
	for r in rows.slice(0, 26):
		print("  %-34s n=%-4d %6.0f us" % [r[1], r[2], r[0]])
	quit(0)
