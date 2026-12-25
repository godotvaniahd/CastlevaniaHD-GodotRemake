# Debug render (not headless): godot --path godot --script res://tests/tools/hit_feedback_render.gd -- <out.png>
# Hits on a zombie (docs/ENEMY_AI.md "Hit feedback"): columns slash from the left / slash from the right / fire / blunt, rows 0.05 / 0.12 / 0.25 s after the hit.
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1200, 780)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.25, 0.3)
	bg.size = Vector2(1200, 780)
	bg.z_index = -4000
	view.add_child(bg)
	var st := Node2D.new()
	st.scale = Vector2(2.5, 2.5)
	view.add_child(st)
	var dir := "res://assets/enemies/zombi"
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json"))
	var es := []
	for row in 3:
		for k in 4:
			var e: EnemyBase = StageObjects.CLASSES["zombi"].new()
			e.position = Vector2(60 + k * 120, 90 + row * 100)
			e.setup(dir, js)
			st.add_child(e)
			e.hp = 1e6
			e.max_hp = 1e6
			e.active = false
			es.append(e)
	await physics_frame
	var ticks := [3, 7, 15]
	for t in 16:
		for row in 3:
			if t == 15 - ticks[row]:
				for k in 4:
					var e: EnemyBase = es[row * 4 + k]
					var hb: Array = e.hurt_boxes()
					var c: Vector2 = hb[0].get_center() if not hb.is_empty() else e.position - Vector2(0, 25)
					e.hit_at = c
					HitCheck.mark_attack(e, c, 0.0, Vector2(-1.0 if k == 1 else 1.0, 0))
					e.receive_hit(20.0, [0x20, 0x20, 0x100, 0x40][k])
		await physics_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
