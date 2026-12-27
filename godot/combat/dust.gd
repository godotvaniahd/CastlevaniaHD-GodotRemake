# Shared p_com00 sprites: the Gergoth sleep bubbles, the debris frames and the palette-shift materials (docs/enemies/gergoth.md "Dust and bubbles"; his dust is GergothDust).
# Bubble: the exe uses sprite ids 0x197..0x19a = frames 407..410 of p_com00 (CONFIRMED by eye, 2026-10-27: the four "z" glyphs growing from a small z to a big Z;
# frame ids are the OPD frame indices, no anim uses them). Placement above the head stays INFERRED.
class_name Dust extends RefCounted
const DIR := "res://assets/fx/common/com00"
const ANIM := 0x21
const ZZ_FIRST := 0x197   # sleep bubble frames 0x197..0x19a (p_com00)
static var _zz_offs := {}
static var _sf: SpriteFrames
static var _mat: ShaderMaterial

static func _load() -> bool:
	if _sf != null:
		return true
	if not FileAccess.file_exists(DIR + "/object.json"):
		return false
	_sf = OpdLoader.load_object(DIR)
	_mat = OpdLoader.make_material(DIR)
	return true

# p_com00 material with a palette shift on every pixel (sprite +0x54, set by the holder's vt+0x6c; maze.md / frdm.md, `shift_all`).
static var _shift_mats := {}
static func shift_material(shift: int) -> ShaderMaterial:
	if not _load():
		return null
	if not _shift_mats.has(shift):
		var m := OpdLoader.make_material(DIR)
		if m != null:
			m.set_shader_parameter("palette_offset", shift)
			m.set_shader_parameter("shift_all", true)
		_shift_mats[shift] = m
	return _shift_mats[shift]

# One p_com00 frame by its number (the exe's sprite id), centred on its own offset; the caller owns the node (Gergoth's vacuum particles: frames 5..10 "brock").
static func frame_sprite(parent: Node, n: int, pos: Vector2) -> Sprite2D:
	if parent == null or not _load():
		return null
	var path := "%s/frames/%03d.png" % [DIR, n]
	if not ResourceLoader.exists(path):
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var fr = data.frames[n]
	var sp := Sprite2D.new()
	sp.texture = load(path)
	sp.material = _mat
	sp.centered = false
	sp.offset = Vector2(fr.ox, fr.oy)
	sp.position = pos
	sp.z_index = DrawOrder.EFFECT_ORTHO   # Gergoth's holder +0xf42c: layer 3, depth 25000 (0x8228ed28)
	parent.add_child(sp)
	return sp

# Sleep bubble k (0..3) at pos: stays until the owner frees it (Gergoth clears the four together).
static func bubble(parent: Node, pos: Vector2, k: int) -> Node2D:
	if parent == null or not _load():
		return null
	var n := ZZ_FIRST + clampi(k, 0, 3)
	var path := "%s/frames/%03d.png" % [DIR, n]
	if not ResourceLoader.exists(path):
		return null
	if _zz_offs.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
		for i in 4:
			var fr = data.frames[ZZ_FIRST + i]
			_zz_offs[ZZ_FIRST + i] = Vector2(fr.ox, fr.oy)
	var s := Sprite2D.new()
	s.texture = load(path)
	s.material = _mat
	s.centered = false
	s.offset = _zz_offs[n]
	s.position = pos
	s.z_index = DrawOrder.EFFECT
	parent.add_child(s)
	return s
