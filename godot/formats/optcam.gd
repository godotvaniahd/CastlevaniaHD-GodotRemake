# Shared helpers for the exe's sprite shader index 5 = "dchd_opd_optcam" (palette_sprite_optcam*.gdshader; docs/enemies/imp.md "Optcam").
# The sprite draw 0x823d1938 sets for index 5: c5 = (quad centre x, y, half width, half height) in screen pixels, c6 = (1 / W, 1 / H, sprite +0x4c, +0x50).
# Users: the Imp (amount = appear / death lens) and the glow object 0x821eb500 (Bone Pillar fireball glow: amount 1, power 1, additive).
class_name Optcam

const SHADER := preload("res://formats/palette_sprite_optcam.gdshader")
const SHADER_ADD := preload("res://formats/palette_sprite_optcam_add.gdshader")

# A ShaderMaterial for an indexed sprite whose plain material is `plain` (its palette is reused). blend = OpdLoader.BLEND_NORMAL / BLEND_ADD (sprite +0x8c).
static func material(plain: Material, amount: float, power: float, blend: int = OpdLoader.BLEND_NORMAL) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_ADD if blend == OpdLoader.BLEND_ADD else SHADER
	if plain is ShaderMaterial:
		m.set_shader_parameter("palette", (plain as ShaderMaterial).get_shader_parameter("palette"))
	m.set_shader_parameter("amount", amount)
	m.set_shader_parameter("power", power)
	return m

# A lens with amount 0 shows no screen, so it needs no copy.
static func _capture(s: Node, m: ShaderMaterial) -> void:
	if float(m.get_shader_parameter("amount")) > 0.0:
		StageCapture.request(s)

# c5 per draw: the quad of the drawn frame in screen pixels (Godot: the sprite rect through the canvas and final transforms). Call from _process.
static func update_quad(s: AnimatedSprite2D, m: ShaderMaterial) -> void:
	if s == null or m == null or not s.visible or not s.is_inside_tree() or s.sprite_frames == null:
		return
	var tex := s.sprite_frames.get_frame_texture(s.animation, s.frame)
	if tex == null:
		return
	_capture(s, m)
	var xf := s.get_viewport().get_final_transform() * s.get_global_transform_with_canvas()
	var r := Rect2(s.offset, tex.get_size())
	m.set_shader_parameter("quad_center", xf * r.get_center())
	m.set_shader_parameter("quad_half", Vector2(xf.basis_xform(Vector2(r.size.x * 0.5, 0.0)).length(), xf.basis_xform(Vector2(0.0, r.size.y * 0.5)).length()))

# The same c5 quad for a plain Sprite2D (WeaponArtPart copies; Tulkas heat lens).
static func update_quad_sprite(s: Sprite2D, m: ShaderMaterial) -> void:
	if s == null or m == null or s.texture == null or not s.visible or not s.is_inside_tree():
		return
	_capture(s, m)
	var xf := s.get_viewport().get_final_transform() * s.get_global_transform_with_canvas()
	var r := Rect2(s.offset if s.centered == false else Vector2.ZERO, s.texture.get_size())
	m.set_shader_parameter("quad_center", xf * r.get_center())
	m.set_shader_parameter("quad_half", Vector2(xf.basis_xform(Vector2(r.size.x * 0.5, 0.0)).length(), xf.basis_xform(Vector2(0.0, r.size.y * 0.5)).length()))
