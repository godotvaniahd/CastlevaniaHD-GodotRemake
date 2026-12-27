# Headless: godot --headless --path godot --script res://tests/gimmicks/gimmick_child_layer_test.gd
# Effective layer of the gimmicks' parts in real stages. StageObjects gives a gimmick without its own z the band GIMMICK (-700); parts that set an absolute layer must not add it: clock
# needles, fire pillars and wall markers of layer 5 lay behind the characters, magnet hooks and the markers of background walls behind the far backdrop (2026-12-05 to 27).
extends SceneTree
var th := TestHarness.new(self)

static func abs_z(n: Node) -> int:
	var z := 0
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z

func _init() -> void:
	await th.setup()
	var found := {}   # script -> effective z of its parts
	var shifted := {}
	for id in ["00_00", "00_05", "00_07"]:
		var host := Node2D.new()
		root.add_child(host)
		var l := StageLoader.new()
		l.build(host, id, [{"char": 1, "color": 0}], 0, false)
		for i in 5: await physics_frame
		for g in l.objs.get_children():
			if g.get_script() == null or not String(g.get_script().resource_path).begins_with("res://gimmicks/") or not g is CanvasItem:
				continue
			var nm: String = String(g.get_script().resource_path).get_file().get_basename()
			var st: Array = g.get_children()
			while not st.is_empty():
				var n: Node = st.pop_back()
				st.append_array(n.get_children())
				if not n is CanvasItem or n is CanvasLayer or n is Label:   # our debug chest's text
					continue
				if not found.has(nm): found[nm] = {}
				found[nm][abs_z(n)] = true
				if g.z_index == DrawOrder.GIMMICK and n.z_as_relative and (absi(n.z_index) > 3 or n.z_index == 2):
					shifted["%s %d" % [nm, n.z_index]] = true
		host.queue_free()
		await process_frame
	th.check_eq("no part with an absolute layer adds the host's", shifted.keys(), [])
	th.check_eq("clock needles: layer 5", found.get("gimmick_rotate_needle", {}).keys(), [DrawOrder.FRONT])
	var fp: Array = found.get("gimmick_fire_pillar", {}).keys()
	fp.sort()
	th.check_eq("fire pillar: flames layer 3 depth 20000, pedestal layer 5", fp, [DrawOrder.WEAPON + 1, DrawOrder.FRONT])
	th.check_eq("magnet hooks: background layer, in front of the walls", found.get("gimmick_magnet_hook", {}).keys().all(func(z: int) -> bool: return z > DrawOrder.STAGE_FG), true)
	th.check("lamp light: layer 3 depth 5065 .. 5197, behind the characters, in front of the gimmicks", found.get("gimmick_light", {}).has(DrawOrder.layer_depth(3, 5065.536)), str(found.get("gimmick_light", {}).keys()))
	th.check("painting: its own band", found.get("gimmick_warp_frame", {}).has(DrawOrder.GIMMICK), str(found.get("gimmick_warp_frame", {}).keys()))
	th.finish()
