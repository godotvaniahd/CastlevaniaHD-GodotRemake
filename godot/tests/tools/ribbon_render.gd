# Renders the two ribbon objects (RibbonStrip users) in steps, both facings: godot --path godot --script res://tests/tools/ribbon_render.gd -- <out dir>
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	var out: String = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(640, 400)
	RenderingServer.set_default_clear_color(Color(0.35, 0.35, 0.35))
	await process_frame
	var w := Node2D.new()
	w.scale = Vector2(2, 2)
	root.add_child(w)
	var all: Array = []
	for i in 2:
		var s := 1 if i == 0 else -1
		var t := EnemyCaveTrollTongue.new()
		t.position = Vector2(20 if s > 0 else 300, 40)
		t.dir = Vector2(s, 0)
		t.max_len = 7.0
		t.build_soul_look()
		var r := MumRibbon.make_soul(s, 0, 1.0, Vector2(20 if s > 0 else 300, 140))
		for o in [t, r]:
			w.add_child(o)
			o.set_physics_process(false)   # after add_child: entering the tree turns it on
			all.append(o)
	for f in 32:
		for o in all:
			if is_instance_valid(o) and not o.dead: o._physics_process(1.0 / 60.0)
		await process_frame
		await RenderingServer.frame_post_draw
		if f >= 8 and f % 3 == 2:
			root.get_texture().get_image().save_png("%s/%02d.png" % [out, f])
	quit()
