# Debug render (not headless): godot --path godot --script res://tests/tools/ailment_look_render.gd -- <out.png>
# Rows of enemies: plain, poisoned, cursed (glow at full strength), petrified; the second half faces the other way (docs/ENEMY_AI.md "Ailment looks").
extends SceneTree
const NAMES := ["axe_am", "minoHD", "fm68", "frank", "halfh", "cyupa", "buer", "imp"]

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1600, 900)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.25, 0.3)
	bg.size = Vector2(1600, 900)
	bg.z_index = -4000
	view.add_child(bg)
	var st := Node2D.new()
	st.scale = Vector2(1.5, 1.5)
	view.add_child(st)
	for i in NAMES.size():
		for k in 4:
			var n: String = NAMES[i]
			var cls: Dictionary = StageObjects.CLASSES if StageObjects.CLASSES.has(n) else StageObjects.STATIC_CLASSES
			var e: EnemyBase = cls[n].new()
			var dir := "res://assets/enemies/" + str({"minoHD": "mino_hd"}.get(n, n))
			e.position = Vector2(65 + i * 130, 130 + k * 145)
			e.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")))
			st.add_child(e)
			e.facing = 1 if i % 2 == 0 else -1
			if k in [1, 2]:
				e._show_look(k, 30.0)
				for j in 200:
					e.status_look.step(0.05)
			e.petrified = k == 3
			e.set_physics_process(false)
			if e.status_look != null:
				e.status_look.set_physics_process(false)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
