# A generic effect object of the p_com00 set (class vtable 0x821e08c8: ctors 0x8222d4d0 (anims 0 1 2 3 4 5 10 11), 0x8222d6d0 (hit anims), 0x8222de38 (anims
# 0x34..0x36), 0x8222dd18 (smoke 0x21)). Base update 0x822285a8: pos += vel x dt, vel += accel x dt (px/s, px/s^2). Plays its anim once (or loops for `life`), then is
# removed. Runs itself and frees itself.
class_name FxSprite extends StepSprite

const DIR := "res://assets/fx/common/com00"
static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null

var vel := Vector2.ZERO
var accel := Vector2.ZERO
var spin := 0.0                  # rad/s
var spin_accumulates := false    # p_com00 tween mode bit 8 (class 0x8222df60): the draw 0x82233bd8 adds spin x age to the angle every frame (y-up rate), so it grows quadratically (sluice.md "Reads 2026-12-05")
var grow := 0.0                  # scale per second
var life := -1.0                 # < 0: until the anim ends
var fade_out := false            # alpha 1 -> 0 over `life`
var alpha := 1.0                 # start alpha (colour alpha byte / 255): with fade_out, alpha -> 0 over `life` (mode bit 1 of 0x822338e0)
var fade_hold := 0.0             # with fade_out: full alpha until this age, then linear to 0 at `life` (0x822339d8 mode 1: the zombie puff holds 0.333 s, fades 0.1 s)
var _age := 0.0
var flip_x := false              # effect object +0x5a bit 1 (the draw's flip argument; DLL effect record [6]): mirrored about the frame pivot
var flip_y := false              # +0x5a bit 0

static func spawn(parent: Node, anim: int, at: Vector2, loop := false) -> FxSprite:
	if parent == null or not FileAccess.file_exists(DIR + "/object.json"):
		return null
	if _sf == null:
		_sf = OpdLoader.load_object(DIR, true)
		_mat = OpdLoader.make_material(DIR)
	return spawn_from(parent, _sf, _mat, anim, at, loop)

# The same effect object with another OPD's anim (an enemy's own sprite set, e.g. Astarte's kirakira anims 4 / 5: 0x82233840 with p_asyu).
static func spawn_from(parent: Node, frames: SpriteFrames, mat: Material, anim: int, at: Vector2, loop := false, start_s := 0.0) -> FxSprite:
	if parent == null or frames == null:
		return null
	var s := FxSprite.new()
	s.sprite_frames = frames
	s.material = mat
	s.centered = false
	s.position = at
	s.z_index = DrawOrder.EFFECT_ORTHO   # the class starts on layer 3 (0x822334d0) and nearly every maker passes depth 25000 or 65535; layer-5 makers call front()
	var n := "a%03d" % anim
	frames.set_animation_loop(n, loop)
	parent.add_child(s)
	s.animation = n
	if start_s > 0.0:   # anim start time (the heart's end sparkles start at frand(0, 0.13) s)
		var ticks := int(start_s * 60.0)
		var fc := frames.get_frame_count(n)
		var k := 0
		while fc > 0 and ticks > 0:
			var d := int(round(frames.get_frame_duration(n, k) * 60.0 / maxf(frames.get_animation_speed(n), 0.001)))
			if ticks < maxi(d, 1):
				break
			ticks -= maxi(d, 1)
			k = (k + 1) % fc
		s.frame = k
	s.frame_changed.connect(s._place)
	s.animation_finished.connect(s.queue_free)
	s.play(n)
	s._place()
	return s

# The p_com00 effect made by ctor 0x8222d4d0 (anim by the type table, `+0x5b` = 1 and sprite `+0x8c` = 1 = ADDITIVE blend, palette row 0; PS3-ent-1, EFFECTS.md).
# Every spawn the exe makes with that ctor goes through here; the 0x8222de38 chunks and 0x8222dd18 smoke stay normal blend (`spawn` / `smoke`).
# `layer` >= 0 = the vt+0x38 render layer call some users make (default: none = layer 3).
const SPARK_ANIMS := [0, 1, 2, 3, 4, 5, 10, 11]

static func spark(parent: Node, type: int, at: Vector2, layer := -1, palette_row := 0) -> FxSprite:
	var s := spawn(parent, SPARK_ANIMS[type], at, false)
	if s == null:
		return null
	s.material = _spark_material(palette_row)
	if layer >= 0:
		s.z_index = DrawOrder.layer_depth(layer, 25000.0)
	return s

# The same with depth 1.0 on layer 3: behind every character (bone, seed ball, scythe, skull and summon bursts, docs/EFFECTS.md "Layers of the shared effects").
static func spark_back(parent: Node, type: int, at: Vector2) -> FxSprite:
	var s := spark(parent, type, at)
	if s != null:
		s.z_index = DrawOrder.ENEMY_BACK
	return s

# An effect whose maker (or burst emitter) asks for render layer 5 (vt+0x38): in front of everything in the stage.
static func front(s: FxSprite) -> FxSprite:
	if s != null:
		s.z_index = DrawOrder.EFFECT
	return s

# The same additive material for effect classes that write sprite +0x8c = 1 and the palette row themselves (the Minotaur death flame, 0x8233b6c8).
static func spark_material(palette_row: int) -> ShaderMaterial:
	if _sf == null:
		_sf = OpdLoader.load_object(DIR, true)
		_mat = OpdLoader.make_material(DIR)
	return _spark_material(palette_row)

# One additive material per palette row (the row is +0x58 mirrored to the sprite +0x54), cached on the frames.
static func _spark_material(palette_row: int) -> ShaderMaterial:
	var key := "spark_mat%d" % palette_row
	if not _sf.has_meta(key):
		var m := OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
		if m != null and palette_row != 0:
			m.set_shader_parameter("palette_offset", palette_row)
			m.set_shader_parameter("shift_all", true)
		_sf.set_meta(key, m)
	return _sf.get_meta(key)

# The normal-blend material with the palette shift `palette_row`, one per row, cached on the frames.
static func _shifted_material(palette_row: int) -> ShaderMaterial:
	var key := "shift_mat%d" % palette_row
	if not _sf.has_meta(key):
		var m := OpdLoader.make_material(DIR)
		if m != null:
			m.set_shader_parameter("palette_offset", palette_row)
			m.set_shader_parameter("shift_all", true)
		_sf.set_meta(key, m)
	return _sf.get_meta(key)

# The contact puff of effect 0x82233840 with p_com00 (zombie part-contact hook 0x82370490): anim 8, render layer 5, additive, palette row 5, played once, full alpha
# until 0.1 s before the anim ends, then linear to 0 (docs/enemies/zombi.md "Part-contact puff").
static func contact_puff(parent: Node, at: Vector2, anim := 8, palette_row := 5) -> FxSprite:
	var s := spawn(parent, anim, at, false)
	if s == null:
		return null
	var m := OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
	if m != null:
		m.set_shader_parameter("palette_offset", palette_row)
		m.set_shader_parameter("shift_all", palette_row != 0)
		s.material = m
	s.z_index = DrawOrder.layer_depth(5, 0.0)
	var len_s := 0.0
	for i in _sf.get_frame_count(s.animation):
		len_s += _sf.get_frame_duration(s.animation, i) / maxf(_sf.get_animation_speed(s.animation), 0.001)
	s.life = len_s
	s.fade_hold = maxf(len_s - 0.1, 0.0)
	s.fade_out = true
	return s

# p_com00 smoke 0x8222dd18 (anim 0x21 ani_smoke02, looping) from its argument block {pos, life, start scale, end scale, colour 0xffffff80,
# rise, type 2} (grasha.md): scale start -> end linear over the life, alpha 0x80 -> 0, velocity (0, -rise); depth 65535 (layer 3).
static func smoke(parent: Node, at: Vector2, life_s: float, s0: float, s1: float, rise: float, alpha_byte := 128, rgb := Color(1, 1, 1), palette_row := 0) -> FxSprite:
	var s := spawn(parent, 0x21, at, true)
	if s == null:
		return null
	if palette_row != 0:   # effect +0x58 / sprite +0x54
		s.material = _shifted_material(palette_row)
	s.life = life_s
	s.scale = Vector2.ONE * s0
	s.grow = (s1 - s0) / life_s
	s.alpha = float(alpha_byte) / 255.0   # the colour's alpha byte: 0x80, the Treant adds rand(-60, 60) (0x8230d0b8)
	s.fade_out = true
	s.modulate = Color(rgb.r, rgb.g, rgb.b, s.alpha)
	s.vel = Vector2(0.0, -rise)
	s.z_index = DrawOrder.EFFECT_ORTHO + 1
	return s

func _place() -> void:
	var o: Vector2 = sprite_frames.get_meta("offsets")[animation][frame]
	if flip_x or flip_y:
		var tex := sprite_frames.get_frame_texture(animation, frame)
		if flip_x and tex != null:
			o.x = -(o.x + float(tex.get_width()))
		if flip_y and tex != null:
			o.y = -(o.y + float(tex.get_height()))
		flip_h = flip_x
		flip_v = flip_y
	offset = o

func _spin_delta(dt: float) -> float:
	if spin_accumulates:
		return -spin * _age   # angle += w x age (y-up), Godot's rotation is y-down
	return spin * dt

func _physics_process(dt: float) -> void:
	super(dt)
	position += vel * dt
	vel += accel * dt
	_age += dt
	rotation += _spin_delta(dt)
	if grow != 0.0:
		scale += Vector2.ONE * grow * dt
	if life > 0.0:
		if fade_out:
			modulate.a = alpha * clampf((life - _age) / (life - fade_hold), 0.0, 1.0)
		if _age >= life:
			queue_free()
