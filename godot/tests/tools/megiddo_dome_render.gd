## GPU regression for the dome pass. Draw the same primitive type with known vertex colours.
extends SceneTree

const TILE: int = 12
const SAMPLE: Color = Color(0.8, 0.4, 0.6)
const TINTS: Array[Color] = [Color(0.75, 0.25, 0.5, 0.5), Color(0.5, 1.0, 0.8, 0.75)]

var _textures: Array[ImageTexture] = []

func _initialize() -> void:
	_run.call_deferred()

## Texture alpha must have no effect. Full vertex green must suppress the source RGB.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Megiddo pixel checks require a graphics driver.")
		quit(1)
		return
	var view := SubViewport.new()
	view.size = Vector2i(3, TINTS.size()) * TILE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var background := ColorRect.new()
	background.color = Color.WHITE
	background.size = Vector2(view.size)
	view.add_child(background)
	var shader := Shader.new()
	shader.code = DraculaMegiddo.DM_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var patches := Node2D.new()
	patches.material = mat
	patches.draw.connect(_draw_patches.bind(patches))
	view.add_child(patches)
	await RenderingServer.frame_post_draw
	var pixels: Image = view.get_texture().get_image()
	var failures: int = 0
	for row: int in TINTS.size():
		var tint: Color = TINTS[row]
		var expected: Color = Color.WHITE.lerp(SAMPLE * tint * (1.0 - tint.g), tint.a)
		expected.a = 1.0
		for column: int in 3:
			var pixel: Color = pixels.get_pixelv(Vector2i(column, row) * TILE + Vector2i.ONE * (TILE >> 1))
			for channel: int in 3:
				if absf(pixel[channel] - expected[channel]) > 2.0 / 255.0:
					push_error("Tint %s, texture alpha %s: got %s, expected %s" % [tint, column * 0.5, pixel, expected])
					failures += 1
					break
	print("Megiddo dome pixels: %d/6 passed" % (6 - failures))
	quit(1 if failures else 0)

func _draw_patches(patches: Node2D) -> void:
	_textures.clear()
	var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	for column: int in 3:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color(SAMPLE, column * 0.5))
		var tex := ImageTexture.create_from_image(image)
		_textures.append(tex)
		for row: int in TINTS.size():
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for corner: Vector2 in uv:
				points.append((Vector2(column, row) + corner) * TILE)
				colors.append(TINTS[row])
			patches.draw_primitive(points, colors, uv, tex)
