# Astarte's small effect objects (docs/enemies/asyu.md Stage C). Visual only (rule 9: no boxes).
#   kira(): effect 0x82233840 with p_asyu anim 4 or 5 ("kirakira", looping): velocity 0, acceleration given, life with alpha 1 -> 0 (0x822338e0 mode 1).
#   ComSpark: the p_com00 sparkle 0x822501b0 (FRAME 86 + rand(0, 2), life 0.4 s, scale 0.1 -> frand(0.9, 1.1) linear, colour 0xdddd00dd, random
#   rotation frand(-2 pi, 2 pi), from 0.2 s alpha x (1 - (t - 0.2) / 0.2) per update, compounding as written).
class_name AsyuFx extends RefCounted

const SPR := "res://assets/enemies/boss_asyu"
const COM := "res://assets/fx/common/com00"
static var _sf: SpriteFrames = null
static var _mat: Material = null

static func frames() -> SpriteFrames:
	if _sf == null and FileAccess.file_exists(SPR + "/object.json"):
		_sf = OpdLoader.load_object(SPR)
	return _sf

static func material() -> Material:
	if _mat == null and FileAccess.file_exists(SPR + "/object.json"):
		_mat = OpdLoader.make_material(SPR)
	return _mat

# 0x82233840 kirakira: anim 4 or 5 (rand & 0xff <= 127 -> 4), looping, at `at`, acceleration `acc`, life `life` fading out
static func kira(parent: Node, at: Vector2, acc: Vector2, life: float, z: int, rng: RandomNumberGenerator = null) -> FxSprite:
	var r := rng.randi() if rng != null else randi()
	var s := FxSprite.spawn_from(parent, frames(), material(), 4 if (r & 0xff) <= 127 else 5, at, true)
	if s == null:
		return null
	s.accel = acc
	s.life = life
	s.fade_out = true
	s.z_as_relative = false
	s.z_index = z
	return s

class ComSpark extends Sprite2D:
	const LIFE := 0.4
	var t := 0.0
	var s1 := 1.0
	var a := 1.0

	static func spawn(parent: Node, at: Vector2, z: int) -> ComSpark:
		if parent == null or not FileAccess.file_exists(COM + "/object.json"):
			return null
		var n := 86 + randi_range(0, 2)
		var path := "%s/frames/%03d.png" % [COM, n]
		if not ResourceLoader.exists(path):
			return null
		var data = JsonCache.read(COM + "/object.json")
		var fr = data.frames[n]
		var sp := ComSpark.new()
		sp.texture = load(path)
		sp.material = OpdLoader.make_material(COM)
		sp.centered = false
		sp.offset = Vector2(fr.ox, fr.oy)
		sp.position = at
		sp.rotation = randf_range(-TAU, TAU)
		sp.s1 = randf_range(0.9, 1.1)
		sp.scale = Vector2.ONE * 0.1
		sp.a = float(0xdd) / 255.0
		sp.modulate = Color8(0xdd, 0xdd, 0x00, 0xdd)
		sp.z_as_relative = false
		sp.z_index = z
		parent.add_child(sp)
		return sp

	func _physics_process(dt: float) -> void:
		t += dt
		scale = Vector2.ONE * lerpf(0.1, s1, clampf(t / LIFE, 0.0, 1.0))
		if t >= 0.2:
			a *= clampf(1.0 - (t - 0.2) / 0.2, 0.0, 1.0)
			modulate.a = a
		if t >= LIFE:
			queue_free()
