## Compare indexed additive silhouettes with a flat vertex-colour reference.
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The constcolor probe needs a graphics driver.")
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i(40, 8)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var black := ColorRect.new()
	black.size = Vector2(view.size)
	black.color = Color.BLACK
	view.add_child(black)
	var palette := Image.create(4096, 1, false, Image.FORMAT_RGBA8)
	palette.fill(Color.TRANSPARENT)
	palette.set_pixel(321, 0, Color(0, 1, 0, 0.25))
	palette.set_pixel(322, 0, Color.BLUE)
	var source := ShaderMaterial.new()
	source.shader = preload("res://formats/palette_sprite.gdshader")
	source.set_shader_parameter("palette", ImageTexture.create_from_image(palette))
	var material := DraculaFx.const_material(source)
	for column: int in 5:
		var patch := TextureRect.new()
		patch.position.x = column * 8
		patch.size = Vector2(8, 8)
		patch.modulate = Color(0.75, 0.5, 0.25, 0.5)
		var tex := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		# Transparent index, transparent palette, fractional alpha, opaque, reference.
		tex.fill([Color8(65, 1, 0, 0), Color8(64, 1, 0), Color8(65, 1, 0, 64), Color8(66, 1, 0), Color.WHITE][column])
		patch.texture = ImageTexture.create_from_image(tex)
		if column < 4:
			patch.material = material
		view.add_child(patch)
	await RenderingServer.frame_post_draw
	var pixels := view.get_texture().get_image()
	var reference := pixels.get_pixel(36, 4)
	var matches: int = 0
	for column: int in 4:
		var expected: Color = Color.BLACK if column < 2 else reference
		var seen := pixels.get_pixel(column * 8 + 4, 4)
		print(column, " observed ", seen, " expected ", expected)
		if seen.is_equal_approx(expected):
			matches += 1
	print("Constcolor matches: ", matches, "/4")
	quit(0 if matches == 4 and reference.r > 0.0 else 1)
