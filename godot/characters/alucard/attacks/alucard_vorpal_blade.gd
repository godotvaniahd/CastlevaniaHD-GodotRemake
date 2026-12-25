## Vorpal Blade (weapon cast row 0x22; docs/attacks/cast-object/vorpal-blade.md, ctor 0x8258da50, update 0x8258e1f0, box 0x8258e378): a P_ARSW01 anim 0 crescent starting 24 px behind the
## cast point, flying forward at 640 px/s for 0.1 s while its y-scale falls from 1.0 (variants 0 / 3) or 0.6 (1 / 2) to 0.3 and it fades; odd variants are drawn flipped vertically.
## Two boxes live for 0.09 s: A x pos + 72 f .. 38 f, y +-25 v; B x 38 f .. 8 f, y -38 v .. -18 v (v = y-scale x -1 when flipped). SE 0x1d. Passes through everything.
## Drawn additive (0x8258dfa0), alpha 200 at the start, 255 (1 - 10 t) from the first update on (0x8258e1f0); the squash is about the object point.
class_name AlucardVorpalBlade extends AlucardCastObject

const LIFE := 0.1
const BOX_UNTIL := 0.09
const SPEED := 640.0

var variant := 0
var y_start := 1.0
var vel := Vector2.ZERO
var part := AlucardArPart.new()
var flip_v := false

func setup_blade(facing: int, point: Callable, cast_point: Vector2, p_variant: int) -> void:
	variant = p_variant & 3
	y_start = 1.0 if variant == 0 or variant == 3 else 0.6
	flip_v = (variant & 1) == 1
	setup_cast(facing, point, cast_point + Vector2(-24.0 * (-1 if facing < 0 else 1), 0.0))
	vel = Vector2(SPEED * dir, 0.0)
	life = LIFE

func _ready() -> void:
	Player.attack_se(self, 0x1d, position)
	part.play(self, "arsw01", 0, dir, flip_v)
	if part.sprite != null:
		part.sprite.material = OpdLoader.make_material(AlucardArPart.AR + "arsw01", OpdLoader.BLEND_ADD)
		part.sprite.modulate.a = 200.0 / 255.0
		part.sprite.scale.y = yscale()

func yscale() -> float:
	return lerpf(y_start, 0.3, clampf(10.0 * age, 0.0, 1.0))

func hit_rects() -> Array:
	if dead or age >= BOX_UNTIL:
		return []
	var v := yscale() * (-1.0 if flip_v else 1.0)
	var a0 := position + Vector2(38.0 * dir, -25.0 * v)
	var a1 := position + Vector2(72.0 * dir, 25.0 * v)
	var b0 := position + Vector2(8.0 * dir, -38.0 * v)
	var b1 := position + Vector2(38.0 * dir, -18.0 * v)
	return [_rect(a0, a1), _rect(b0, b1)]

static func _rect(p: Vector2, q: Vector2) -> Rect2:
	var lo := Vector2(minf(p.x, q.x), minf(p.y, q.y))
	return Rect2(lo, Vector2(absf(q.x - p.x), absf(q.y - p.y)))

func _update(dt: float) -> void:
	position += vel * dt
	var k := clampf(10.0 * age, 0.0, 1.0)
	part.advance(dt)
	if part.sprite != null:
		part.sprite.scale.y = yscale()
		part.sprite.modulate.a = 1.0 - k
