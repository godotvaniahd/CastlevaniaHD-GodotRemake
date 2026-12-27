# Dracula form 2 cast fireball (ctor 0x824baec8, vtable 0x821eb290, update 0x824bb1a0, tile hit 0x824bb568; docs/enemies/x1dr01.md "Shots"; also form 3 S9) and its flame
# chain (Final Guard's flame pillar chain 0x824c99b0 = FinalGuardShot). At P + (30 d, 0), direction (+-1, 1) (not normalized; (0, 1) from form 3), speed 200, +100 px/s^2,
# SE_EN_EVIL_MAHO_1SHOT, a flame blob every update; a tile contact bursts it, snaps the point to the floor (64 px ray) and starts the chain there (type 0 left / 2 right).
# Power ATK x 1.25. Rule 9: NOT breakable (flags 0xd-row | 0x100, no bit 8). Sprite: p_x1dr01 anim 13 looped, additive (CONFIRMED, pass 4). INFERRED: the burst objects
# 0x824bbae8: pass 7 B read them = 5 p_com00 smoke puffs (smoke_puff).
class_name DraculaCastFireball extends EnemyProjectile

const ANIM := 13   # pass 4: Load 0x824baff8 adds p_x1dr01 anim 13 (frames 71..78, 2 ticks) looped, additive (layer 5)
const SPEED0 := 200.0
const ACCEL := 100.0
const SE_SHOT := "SE_EN_EVIL_MAHO_1SHOT"

var boss: Node = null
var kind := 2                      # 2 right / 0 left (the chain type)
var dirv := Vector2(1, 1)
var flags := 0x40000102
var speed := SPEED0
var start := Vector2.ZERO          # +0x164
var spawn_shot: Callable = Callable()
var spr: AnimatedSprite2D = null

func _ready() -> void:
	start = position
	z_index = DrawOrder.FRONT
	spr = StepSprite.new()
	spr.sprite_frames = DraculaFx.frames2()
	spr.material = DraculaFx.mat2_add()
	spr.centered = false
	spr.frame_changed.connect(_place)
	add_child(spr)
	var an := "a%03d" % ANIM
	if spr.sprite_frames.has_animation(an):
		spr.sprite_frames.set_animation_loop(an, true)
		spr.play(an)
	_place()
	SePlayer.play_cue(SE_SHOT, position)

func _place() -> void:
	if spr != null and spr.sprite_frames.has_animation(spr.animation):
		var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
		SpriteFlip.place(spr, o, kind == 2)

func hit_rects() -> Array:
	return [] if dead else [Rect2(position - Vector2(6, 6), Vector2(12, 12))]

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	position += dirv * speed * dt
	speed += ACCEL * dt
	var p := get_parent()
	if p != null:   # flame blob trail every update (radius 10, 0.1 s, 1 blob)
		var a := randf() * TAU
		var r := sqrt(randf()) * 10.0
		FxBlob.spawn(p, position + Vector2(cos(a), sin(a)) * r, Vector2(randf_range(-1.0, 1.0), -randf_range(0.5, 2.0)), Vector2.ONE * randf_range(0.85, 0.95), Color(1.0, 0.8, 127.0 / 255.0), 0.4, 127.0)
	var tile := ShotTileHit.touch(is_solid, position)
	if tile != 0:
		ShotTileHit.once(self, position)
		_hit_tile(tile)

## Tile slot 0x824bb568. The flame chain starts on the floor: a contact up to 15 px inside a floor is lifted to its surface, a contact without a floor probe
## looks 64 px down (nothing there: the launch point). A tall wall (probe -16 or more) or a type 8 cell only gives the smoke.
func _hit_tile(tile := 3) -> void:
	dead = true
	_smoke()
	var at: Variant = null if tile & 8 != 0 else _chain_point()
	if at == null:
		if tile & 8 == 0:
			_smoke()   # the wall branch makes a second emitter
	else:
		var s := FinalGuardShot.make(at, kind, atk)
		s.is_solid = is_solid
		s.spawn_shot = spawn_shot
		if spawn_shot.is_valid():
			spawn_shot.call(s)
		elif get_parent() != null:
			get_parent().add_child(s)
	queue_free()

func _smoke() -> void:
	var p := get_parent()
	if p != null:
		FxBurst.start(p, position, 15.0, 0.3, 5, func(q: Vector2) -> void: DraculaCastFireball.smoke_puff(p, q))

func _chain_point() -> Variant:
	var h := is_solid.get_object() as StageHit
	if h == null:   # a query that is not the stage's own (tests): the first solid row below
		for i in 64:
			if is_solid.call(position + Vector2(0, i)):
				return position + Vector2(0, i)
		return start
	var x := int(position.x)
	var y := int(position.y)
	var o := h.floor_ofs(x, y, false, true)
	if o != 0:
		return Vector2(x, y + o) if o > -16 else null
	for i in range(0, 65):
		o = h.floor_ofs(x, y + i, false, true)
		if o != 0:
			return Vector2(x, y + i + o)
	return start

# Burst object 0x8222dd18 via the emitter 0x824bb9e8 (RE pass 7 B): p_com00 ani_smoke02 (anim 0x21), life 0.5 s, scale s = frand(1.6, 2.0) -> s x 1.2, colour 0xccccccff
# (grey 0.8, alpha fading over the life), velocity (sin a, -cos a) x frand(30, 70), a = frand(-pi/4, pi/4), rotation a.
static func smoke_puff(parent: Node, at: Vector2) -> FxSprite:
	var sc := randf_range(1.6, 2.0)
	var n := FxSprite.front(FxSprite.smoke(parent, at, 0.5, sc, sc * 1.2, 0.0, 255))   # emitter 0x824bb9e8: layer 5
	if n == null:
		return null
	var a := randf_range(-PI / 4.0, PI / 4.0)
	n.vel = Vector2(sin(a), -cos(a)) * randf_range(30.0, 70.0)
	n.rotation = a
	n.modulate = Color(0.8, 0.8, 0.8, 1.0)
	return n
