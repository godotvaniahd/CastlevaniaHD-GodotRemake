## Run with a graphics driver. Both muzzle shaders must use mask alpha as a binary gate.
extends SceneTree

const MASKS: Array[Shader] = [
	preload("res://enemies/gergoth/gergoth_beam_mask.gdshader"),
	preload("res://characters/soma/attacks/souls/gergoth_soul_mask.gdshader"),
]
const TILE: int = 8
const TINT: Color = Color(0.5, 0.8, 0.25, 0.5)
const STREAK: Color = Color(0.8, 0.5, 0.4)

func _initialize() -> void:
	_run.call_deferred()

## Flat samples isolate mask and tint from the two different streak UV transforms.
func _texture(color: Color) -> ImageTexture:
	var image: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Gergoth mask pixel checks require a graphics driver.")
		quit(1)
		return
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(3, MASKS.size()) * TILE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var background: ColorRect = ColorRect.new()
	background.color = Color.BLACK
	background.size = Vector2(view.size)
	view.add_child(background)
	for row: int in MASKS.size():
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = MASKS[row]
		material.set_shader_parameter("streaks", _texture(STREAK))
		for column: int in 3:
			var patch: TextureRect = TextureRect.new()
			patch.texture = _texture(Color(0.2, 0.6, 0.4, column * 0.5))
			patch.self_modulate = TINT
			patch.position = Vector2(column, row) * TILE
			patch.size = Vector2.ONE * TILE
			patch.material = material
			view.add_child(patch)
	await RenderingServer.frame_post_draw
	var pixels: Image = view.get_texture().get_image()
	var failures: int = 0
	for row: int in MASKS.size():
		for column: int in 3:
			var pixel: Color = pixels.get_pixelv(Vector2i(column, row) * TILE + Vector2i.ONE * (TILE >> 1))
			# Additive blend over black scales the source RGB by the tinted streak alpha.
			var expected: Color = Color.BLACK if column == 0 else STREAK * TINT * TINT.a
			expected.a = 1.0
			for channel: int in 3:
				if absf(pixel[channel] - expected[channel]) > 2.0 / 255.0:
					push_error("%s mask alpha %s: RGB %s expected %s" % [MASKS[row].resource_path, column * 0.5, pixel, expected])
					failures += 1
					break
	print("Gergoth mask pixels: %d/6 passed" % (6 - failures))
	quit(1 if failures else 0)
