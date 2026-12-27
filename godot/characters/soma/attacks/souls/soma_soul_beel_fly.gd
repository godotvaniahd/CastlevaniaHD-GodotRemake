# The fly of Soma's Beelzebub soul (SomaSoulBeelzebub, SO-B2-11 / 11b): see that file. Runs and frees itself (2.5 s); it outlives Soma. Hurts enemies (soul row), never co-op partners.
class_name SomaSoulBeelFly extends Node2D
const DIR := SomaSoulBeelzebub.DIR

var dir := 1
var index := 1
var t := 0.0
var vx := 0.0
var state := 0                   # 0 grow, 1 fly, 2 brake / fade
var fade_t := 0.0
var box_on := false
var dead := false
var alpha := 0.0
var base := Vector2.ZERO         # the object point (the grow offset is added for drawing and the box)
var offset := Vector2.ZERO
var is_solid := Callable()
var stage_hit: StageHit = null
var power := 0.0
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames = null
var _anim := ""
var scale_f := 1.5

func _ready() -> void:
	z_index = DrawOrder.FRONT   # layer 5, depth 25000
	base = position
	if FileAccess.file_exists(DIR + "/object.json"):
		_sf = OpdLoader.load_object(DIR, true)
		spr = StepSprite.new()
		spr.sprite_frames = _sf
		spr.material = OpdLoader.make_material(DIR)
		if spr.material is ShaderMaterial:
			(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", 1)   # palette row 1
		spr.centered = false
		spr.frame_changed.connect(_place)
		add_child(spr)
		_play("a004")
	_apply()

func _play(a: String) -> void:
	if _sf == null or _anim == a:
		return
	_anim = a
	_sf.set_animation_loop(a, true)
	spr.play(a)
	_place()

func _flip() -> bool:
	return dir < 0   # the spec: flip h facing left

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	spr.flip_h = _flip()
	spr.scale = Vector2(scale_f, scale_f)
	var w := float(spr.sprite_frames.get_frame_texture(spr.animation, spr.frame).get_width())
	spr.position = (Vector2(-(o.x + w), o.y) if _flip() else o) * scale_f

func box_rect() -> Rect2:
	var b := Rect2(SomaSoulBeelzebub.BOX.position - SomaSoulBeelzebub.PIVOT, SomaSoulBeelzebub.BOX.size)
	if _flip():
		b.position.x = -(b.position.x + b.size.x)
	return Rect2(position + b.position * scale_f, b.size * scale_f)

func hit_rects() -> Array:   # the P_BEL frame box while on (enemies take the soul row hit)
	return [box_rect()] if box_on and not dead else []

func _blocked() -> bool:
	if stage_hit != null:
		return stage_hit.solid(int(floor(position.x)), int(floor(position.y)))
	return is_solid.is_valid() and is_solid.call(position)

func _apply() -> void:
	modulate.a = clampf(alpha, 0.0, 1.0)
	if spr != null:
		_place()

func step(dt: float) -> void:
	if dead:
		return
	t += dt
	match state:
		0:
			var k := minf(4.0 * t, 1.0)
			alpha = k
			scale_f = 1.5 * (1.0 - k) + 0.5 * k
			var c := float(index) * TAU / 5.0 + PI * k + PI * 0.5
			offset = (1.0 - k) * 48.0 * Vector2(cos(c) * dir, sin(c))
			position = base + offset
			if t >= SomaSoulBeelzebub.GROW:
				state = 1
				vx = SomaSoulBeelzebub.SPEED * dir
				box_on = true
				scale_f = 0.5
				_play("a002")
		1:
			base.x += vx * dt
			position = base
			if t >= SomaSoulBeelzebub.LIFE or _blocked():
				state = 2
				fade_t = 0.0
				box_on = false
		2:
			vx = move_toward(vx, 0.0, SomaSoulBeelzebub.BRAKE * dt)
			base.x += vx * dt
			position = base
			fade_t += dt
			alpha = 1.0 - SomaSoulBeelzebub.FADE_RATE * fade_t
			if fade_t >= SomaSoulBeelzebub.FREE_AT:
				dead = true
				queue_free()
				return
	_apply()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
