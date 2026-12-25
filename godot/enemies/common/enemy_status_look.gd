class_name EnemyStatusLook extends StatusLook
## The status look on an enemy (handle +0x224; made by the hit handler 0x82246df0 at the ailment, by the Witch's heal 0x822bb528): the copy of its first body part
## (0x8222cfa0: animated part 0 while shown, else still part 0) at that part's place, scale and angle, just in front of it. EnemyBase ends it at the death (0x82247990).
var enemy: EnemyBase

static func spawn(e: EnemyBase, look_type: int, seconds: float) -> EnemyStatusLook:
	var l := EnemyStatusLook.new()
	l.enemy = e
	l.type = look_type
	l.life = seconds
	e.add_child(l)
	return l

func _ready() -> void:
	material = flat_material(enemy.spr.material)

func _physics_process(dt: float) -> void:
	advance(minf(dt, Player.DT_MAX))

func advance(dt: float) -> bool:
	if not step(dt):
		queue_free()
		return false
	queue_redraw()
	return true

func _process(_dt: float) -> void:
	queue_redraw()   # the part may have moved or changed its frame since the last update

func _draw() -> void:
	var s := enemy.look_sprite()
	if s == null or not s.is_visible_in_tree() or s.sprite_frames == null:
		return
	var tex := s.sprite_frames.get_frame_texture(s.animation, s.frame)
	if tex == null:
		return
	z_index = s.z_index
	draw_set_transform_matrix(get_global_transform().affine_inverse() * s.get_global_transform())
	draw_copy(tex, s.offset - (tex.get_size() * 0.5 if s.centered else Vector2.ZERO), s.flip_h)
