## Weapon art row 20, Holy Sword cross of light (docs/attacks/art/weapon-art-alucard.md row 20, ctor 0x82567768, update 0x82567f60, box 0x825683c0): at cast + (5 f, -26), following the owner;
## for 0.31 s (k = clamp(3.2258 t, 0, 1)) three p_com00 parts (part 0 anim 0x11, parts 1 / 2 anim 0x20 looped, all additive), two scaled 4 k (part 2 shifted by 3.5 k s). In front of them (depth 25000.004) the glow
## disc 0x82234c70, white to a clear 0xbbbbff rim: centre alpha 255 x 10 t below 0.1 s, then 255 x (1 - 4.7619 (t - 0.1)); the parts themselves do not fade.
## Hit region: one round region (shape kind 2, CONFIRMED 0x825683c0 / 0x823c7228) of radius 48 k centred on the object, a HitCircle (the exe's circle-vs-box pair test is
## unread: HitCircle uses the plain closest-point test). SE 0x7b.
## Part turns: 0, 0 and f x pi/4 (WA-AL20b).
class_name HolySwordArt extends AlucardCastObject

const PHASE0 := 0.31
var parts: Array = []
var k := 0.0               # of the hit circle: the time after the step (0x825683c0)
var glow: ArtGlowDisc = null
var ended := false

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -26.0))

func _ready() -> void:
	Player.attack_se(self, 0x7b, position)
	for i in 3:
		var pt := WeaponArtPart.new()
		pt.blend = OpdLoader.BLEND_ADD   # additive on all three parts (WA-AL20b)
		pt.play(self, WeaponArtPart.COM, "com00", 0x11 if i == 0 else 0x20, dir, true)   # part 0 anim 0x11, parts 1 / 2 anim 0x20 looped
		if pt.pivot != null:
			pt.pivot.rotation = -float(dir) * PI / 4.0 if i == 2 else 0.0   # only part 2 is turned (angle f x pi/4, counter-clockwise)
			pt.pivot.z_index = DrawOrder.FRONT - i   # part 0 in front, 1 and 2 behind
		parts.append(pt)
	_make_glow()

func _make_glow() -> void:
	glow = ArtGlowDisc.make(self, Color8(0xff, 0xff, 0xff), Color8(0xbb, 0xbb, 0xff, 0), z_index + DrawOrder.FRONT + 1)

func radius() -> float:
	return 48.0 * k

func _update(dt: float) -> void:
	_follow()
	if ended:
		finish()
		return
	if age - dt >= PHASE0:   # the update that ends it hides everything, the next one removes it
		ended = true
		glow.alpha = 0.0
		for pt in parts:
			if pt.pivot != null:
				pt.pivot.visible = false
		return
	k = clampf(age / PHASE0, 0.0, 1.0)
	var ks := clampf((age - dt) / PHASE0, 0.0, 1.0)   # the parts take the time before the step
	glow.alpha = 255.0 * (10.0 * age if age < 0.1 else 1.0 - (age - 0.1) / 0.21)
	for i in parts.size():
		var pt: WeaponArtPart = parts[i]
		pt.advance(dt)
		if pt.pivot == null:
			continue
		if i >= 1:
			pt.pivot.scale = Vector2.ONE * maxf(4.0 * ks, 0.01)
		if i == 2:
			pt.pivot.position = Vector2(3.5 * ks * dir, 0.0)

func hit_rects() -> Array:
	if dead or ended:
		return []
	var r := radius()
	return [HitCircle.new(position, r)] if r > 0.0 else []   # AL-I-5: shape kind 2 (0x825683c0 / 0x823c7228)

func finish() -> void:
	for pt in parts:
		pt.free_part()
	super.finish()
