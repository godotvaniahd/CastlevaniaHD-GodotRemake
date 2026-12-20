## Compare the flat-lit shaders to a single tinted sprite sample on the same renderer.
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The normal map tint probe requires a graphics driver.")
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i(32, 48)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var image := Image.create(32, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.5, 1.0))
	var normal := ImageTexture.create_from_image(image)
	image.fill(Color(0.75, 0.5, 0.25, 0.8))
	image.fill_rect(Rect2i(16, 0, 16, 16), Color(0.25, 0.75, 0.5, 0.6))
	var base := ImageTexture.create_from_image(image)
	for row: int in 3:
		var sprite := Sprite2D.new()
		sprite.texture = base
		sprite.centered = false
		sprite.position.y = row * 16
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.modulate = Color(0.8, 0.5, 1.0, 0.75)
		if row > 0:
			var shader := Shader.new()
			shader.code = GimmickCell.NORMAL_SHADER if row == 1 else GimmickViscera.SHADER
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("nrm", normal)
			if row == 2:
				mat.set_shader_parameter("scroll", 0.5)
			sprite.material = mat
		view.add_child(sprite)
	await RenderingServer.frame_post_draw
	var pixels := view.get_texture().get_image()
	var failed := false
	for row: int in [1, 2]:
		for x: int in [8, 24]:
			var expected := pixels.get_pixel(x if row == 1 else 32 - x, 8)
			var observed := pixels.get_pixel(x, row * 16 + 8)
			print("Row ", row, " observed ", observed, " expected ", expected)
			if expected.a == 0.0 or not observed.is_equal_approx(expected):
				failed = true
	quit(1 if failed else 0)
