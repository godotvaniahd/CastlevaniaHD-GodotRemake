# Debug render (not headless): godot --path godot --script res://tests/tools/shots_tile_render.gd -- <out.png>
# The Spittle Bone soul (skull and flames) at four moments, facing right (top) and left (middle); the knives of Thousand Blades and the three bone sizes (bottom).
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1200, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.3)
	bg.size = Vector2(1200, 720)
	bg.z_index = -4000
	view.add_child(bg)
	var st := Node2D.new()
	st.scale = Vector2(2.5, 2.5)
	view.add_child(st)
	for row in 2:
		for k in 4:
			var s := SomaSoulSpittle.new()
			s.setup_soul(1, 1 if row == 0 else -1, 5.0)
			s.on_shot = func(f: Node2D) -> void:
				st.add_child(f)
				f.set_physics_process(false)
				for j in 6 * (k + 1):
					f.step(1.0 / 60.0)
			s.place(Vector2(60 + 120 * k, 70 + 100 * row))
			st.add_child(s)
			s.set_physics_process(false)
			for i in 4 + 9 * k:
				s.step(1.0 / 60.0)
	var u := UnionThousandBlades.new()
	u.position = Vector2(40, 250)
	u.sign_x = 1.0
	u.flags = 0x80200082
	st.add_child(u)
	u.set_physics_process(false)
	for i in 16:
		u.step(1.0 / 60.0) if u.owner_player != null else u._life_step(1.0 / 60.0)
	for t in 3:
		var b := EnemyBone.new()
		b.type = t
		b.facing = 1
		b.position = Vector2(300 + 50 * t, 250)
		st.add_child(b)
		b.set_physics_process(false)
	for i in 7:
		await physics_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
