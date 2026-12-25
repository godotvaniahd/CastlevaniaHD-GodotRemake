class_name StoneLook
## The look of a petrified enemy (0x82246df0: every shown part gets +0x4c = 0, its anim holds the frame, and vt+0x94(1) = sprite +0x5c = 1, dchd_opd_grayscale).
## 0x82247990 (death, reset) puts both back.
const SHADERS := {false: preload("res://formats/palette_sprite_grayscale.gdshader"), true: preload("res://formats/palette_sprite_grayscale_add.gdshader")}

static var _twins := {}   # source material -> its grey twin

static func twin(src: ShaderMaterial) -> ShaderMaterial:
	var id := src.get_instance_id()
	var hit: Variant = _twins.get(id)
	if hit != null and hit[0].get_ref() == src:
		return hit[1]
	var m := ShaderMaterial.new()
	m.shader = SHADERS[src.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]]
	for k: StringName in [&"palette", &"palette_offset", &"shift_all"]:
		var v: Variant = src.get_shader_parameter(k)
		if v != null:
			m.set_shader_parameter(k, v)
	if _twins.size() > 256:
		_twins.clear()
	_twins[id] = [weakref(src), m]
	return m

## Turns every part under `root` to stone; the result goes to `off`.
static func on(root: Node) -> Array:
	var out := []
	for c: Node in root.find_children("*", "", true, false):
		if not (c is Sprite2D or c is AnimatedSprite2D):
			continue
		var held := c is AnimatedSprite2D and (c as AnimatedSprite2D).is_playing()
		if held:
			(c as AnimatedSprite2D).pause()
		var mat := c.material as ShaderMaterial
		if mat != null and mat.shader != null and not mat.shader in SHADERS.values() and mat.get_shader_parameter(&"palette") != null:
			c.material = twin(mat)
		out.append([weakref(c), mat, held])
	return out

static func off(parts: Array) -> void:
	for p: Array in parts:
		var c: Node = p[0].get_ref()
		if c == null:
			continue
		if p[1] != null and c.material is ShaderMaterial and (c.material as ShaderMaterial).shader in SHADERS.values():
			c.material = p[1]
		if p[2] and not c.is_playing():
			c.play()
