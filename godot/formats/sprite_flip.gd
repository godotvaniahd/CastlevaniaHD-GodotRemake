# Shared horizontal mirror of OPD art and its boxes (task 65; the only copy). Art-space x is mirrored about the line x = pivot
# (relative to the owner position): x' = 2*pivot - (x + w). Players, weapons, shots and enemies all mirror about their
# origin, the frame pivot (pivot 0).
class_name SpriteFlip

static func mirror_x(x: float, w: float, mirror: bool, pivot := 0.0) -> float:
	return 2.0 * pivot - (x + w) if mirror else x

# Place an uncentred AnimatedSprite2D at OPD offset o (current frame), flipped when `mirror`.
static func place(spr: AnimatedSprite2D, o: Vector2, mirror: bool, pivot := 0.0) -> void:
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	var w := tex.get_width() if tex else 0
	spr.flip_h = mirror
	spr.position = Vector2(mirror_x(o.x, w, mirror, pivot), o.y)

# OPD box dict {x, y, w, h} (+ art shift) as a world Rect2 for an owner at `at`.
static func box(b, at: Vector2, mirror: bool, pivot := 0.0, shift := Vector2.ZERO) -> Rect2:
	return Rect2(at + Vector2(mirror_x(float(b.x) + shift.x, float(b.w), mirror, pivot), float(b.y) + shift.y), Vector2(b.w, b.h))
