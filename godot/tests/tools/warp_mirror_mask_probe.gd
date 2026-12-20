## Run with a graphics driver to compare the mirror's two clipped layers with dchd_mask.
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

## Separate red background and green reflection bands show which layer leaks or attenuates.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The mirror mask probe requires a graphics driver.")
		quit(1)
		return
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(GimmickWarpMirror.W, GimmickWarpMirror.H)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	black.z_index = RenderingServer.CANVAS_ITEM_Z_MIN
	black.size = Vector2(view.size)
	view.add_child(black)
	var mirror: GimmickWarpMirror = GimmickWarpMirror.new()
	mirror.process_mode = Node.PROCESS_MODE_DISABLED
	mirror.mirrors = [Vector2(view.size.x * 0.5, view.size.y + GimmickWarpMirror.LIFT)]
	view.add_child(mirror)
	mirror.build()
	mirror.sheens[0].hide()
	mirror.frames_[0].hide()
	var mask: Image = Image.create(104, 88, false, Image.FORMAT_RGBA8)
	mask.fill(Color.WHITE)
	mask.fill_rect(Rect2i(0, 0, 35, 88), Color(1, 1, 1, 0))
	mask.fill_rect(Rect2i(35, 0, 34, 88), Color(1, 1, 1, 0.5))
	mirror.masks[0].texture = ImageTexture.create_from_image(mask)
	var layer: Image = Image.create(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
	layer.fill(Color.RED)
	mirror.bgpics[0].texture = ImageTexture.create_from_image(layer)
	layer.fill(Color.GREEN)
	layer.fill_rect(Rect2i(0, 0, view.size.x, view.size.y >> 1), Color.TRANSPARENT)
	mirror.refl[0].texture = ImageTexture.create_from_image(layer)
	mirror.refl[0].show()
	await RenderingServer.frame_post_draw
	var pixels: Image = view.get_texture().get_image()
	var matches: int = 0
	for column: int in 3:
		for row: int in 2:
			var pixel: Color = pixels.get_pixel(17 + column * 34, 22 + row * 43)
			var expected: Color = Color.BLACK if column == 0 else (Color.RED if row == 0 else Color.GREEN)
			print("Mask alpha ", column * 0.5, " layer ", row, " observed ", pixel, " expected ", expected)
			if pixel.is_equal_approx(expected):
				matches += 1
	print("Mirror pixels matching dchd_mask: %d/6" % matches)
	# A barely nonzero mask must preserve the reflection's own cross-fade.
	mask.fill(Color(1, 1, 1, 1.0 / 255.0))
	mirror.masks[0].texture = ImageTexture.create_from_image(mask)
	mirror.refl[0].modulate.a = 0.5
	await RenderingServer.frame_post_draw
	var mixed: Color = view.get_texture().get_image().get_pixel(51, 65)
	var fade_ok: bool = absf(mixed.r - 0.5) <= 0.01 and absf(mixed.g - 0.5) <= 0.01 and mixed.b == 0.0
	print("Half-weight reflection at mask alpha 1/255: ", mixed)
	quit(0 if matches == 6 and fade_ok else 1)
