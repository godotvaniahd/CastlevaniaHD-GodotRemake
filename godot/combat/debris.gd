# Afterimage: a copy of a sprite's current frame that fades out over `life` s (the White Dragon's dropped head).
class_name Debris extends Sprite2D

var vel := Vector2.ZERO
var gravity := 0.0
var life := 0.5
var age := 0.0
var alpha0 := 1.0
var spin := 0.0                  # rad/s (a shield falling off)
var floor_solid: Callable = Callable()   # optional (Vector2 -> bool): the piece rests on the first solid point below it

# Fading copy of src's current frame (texture, offset, flip, material, global position).
static func afterimage(parent: Node, src: AnimatedSprite2D, life_s: float, alpha: float) -> Debris:
	if parent == null or src == null or src.sprite_frames == null or src.animation == "":
		return null
	var d := Debris.new()
	d.texture = src.sprite_frames.get_frame_texture(src.animation, src.frame)
	d.material = src.material
	d.centered = false
	d.offset = src.offset
	d.flip_h = src.flip_h
	d.scale = src.scale
	d.life = life_s
	d.alpha0 = alpha
	d.modulate.a = alpha
	d.z_index = src.z_index - 1
	parent.add_child(d)
	d.global_position = src.global_position
	return d

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	age += dt
	vel.y += gravity * dt
	position += vel * dt
	rotation += spin * dt
	if floor_solid.is_valid() and vel.y > 0.0 and floor_solid.call(position + Vector2(0.0, 6.0)):
		vel = Vector2.ZERO
		gravity = 0.0
		spin = 0.0
	modulate.a = alpha0 * clampf(1.0 - age / life, 0.0, 1.0)
	if age >= life:
		queue_free()
