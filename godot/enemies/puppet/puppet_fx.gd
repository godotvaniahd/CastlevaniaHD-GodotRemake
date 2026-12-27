# Puppet Master effects (docs/enemies/puppet.md "Effects"), built on the shared emitter / p_com00 classes (combat/fx_burst.gd, fx_sprite.gd):
# - puff 0x822b7aa8: burst emitter 0x82228780 (radius 8, 0.1 s, 3 objects), factory 0x822288a0 = p_com00 0x8222d4d0 type rand {1, 2, 0} (= anim 1 / 2 / 0)
# - death fire + smoke 0x822b7d40: two bursts 0x8222b568 (radius 20, 0.06 s, 8 objects); per object a = rand(-pi, pi), v = rand(20, 60) px/s,
#   velocity (sin a, -cos a) x v, rotation a; fire 0x822abd98 = 0x8222d5f8 type 1 (anim 7 ani_fire07), scale rand(2, 2.5); smoke 0x822abf28 =
#   0x8222dd18 {life 0.2 s, scale 2.5 -> 3, rise 0}
# - shard smoke 0x822b7bb0 (vt+0xa4 piece removal): 0x8222dd18 {life 0.8 s, scale s -> 1.2 s with s = rand(1.5, 2), rise rand(0, 80)}, rotation rand(-pi/2, pi/2)
# - hand sparkles 0x822b7978: ring emitter 0x8222b708 (vtable 0x821e10d8; 40 objects over 2.5 s; each placed on the arc of radius 40 at an angle
#   rand(40, 140 deg) around the emitter point, 0x8222b910: (cos a, sin a) x sqrt(+0x60)), particle 0x8222e280 -> sparkle 0x8222db70 type rand 0..7
#   (anims 0x1f 0x1b 0x23 0x1e 0x1c 0x25 0x28 0x24); the emitter point follows the hand (`move_to`). Particle scale (+0x2c of the emitter) not set: 1.0.
class_name PuppetFx extends Node2D

const SPARKLE_ANIMS := [0x1f, 0x1b, 0x23, 0x1e, 0x1c, 0x25, 0x28, 0x24]

static func puff(parent: Node, at: Vector2) -> void:
	if parent == null:
		return
	FxBurst.start(parent, at, 8.0, 0.1, 3, func(p: Vector2) -> void: FxSprite.front(FxSprite.spark(parent, [1, 2, 0][randi() % 3], p)))   # every puppet effect: layer 5 (0x822b7978 .. 0x822b7d40, 0x824bad00)

# Doll explosion 0x824bad00: burst 0x8222b568 {radius 5, 0.1 s, 10 objects}, factory 0x8222e170 = fire 0x8222d5f8 type rand(0..3) (anims 6..9 ani_fire06..09, once).
static func doll_fire(parent: Node, at: Vector2) -> void:
	if parent == null:
		return
	FxBurst.start(parent, at, 5.0, 0.1, 10, func(p: Vector2) -> void: FxSprite.front(FxSprite.spawn(parent, 6 + randi() % 4, p)))

static func _fly(s: FxSprite) -> void:
	var a := randf_range(-PI, PI)
	var v := randf_range(20.0, 60.0)
	s.vel = Vector2(sin(a), -cos(a)) * v
	s.rotation = a

static func _fire(p: Vector2, parent: Node) -> void:
	var s := FxSprite.front(FxSprite.spawn(parent, 7, p))
	if s != null:
		_fly(s)
		s.scale = Vector2.ONE * randf_range(2.0, 2.5)
		s.material = FxSprite.spark_material(0)   # 0x822abd98: additive

static func _smoke2(p: Vector2, parent: Node) -> void:
	var s := FxSprite.front(FxSprite.smoke(parent, p, 0.2, 2.5, 3.0, 0.0))
	if s != null:
		_fly(s)

static func death_burst(parent: Node, at: Vector2) -> void:
	if parent == null:
		return
	FxBurst.start(parent, at, 20.0, 0.06, 8, PuppetFx._fire.bind(parent))
	FxBurst.start(parent, at, 20.0, 0.06, 8, PuppetFx._smoke2.bind(parent))

static func shard_smoke(parent: Node, at: Vector2) -> void:
	if parent == null:
		return
	var sc := randf_range(1.5, 2.0)
	var s := FxSprite.front(FxSprite.smoke(parent, at, 0.8, sc, sc * 1.2, randf_range(0.0, 80.0)))
	if s != null:
		s.rotation = randf_range(-PI * 0.5, PI * 0.5)

# ---- ring emitter (sparkles)
var count := 40
var duration := 2.5
var radius := 40.0
var _made := 0
var _t := 0.0

static func sparkles(parent: Node, at: Vector2) -> PuppetFx:
	if parent == null:
		return null
	var e := PuppetFx.new()
	e.position = at
	parent.add_child(e)
	e._spawn_one()
	return e

func move_to(p: Vector2) -> void:   # vt+0x18 every frame of state 7 sub 1
	position = p

func _spawn_one() -> void:
	var a := deg_to_rad(randf_range(40.0, 140.0))
	FxSprite.front(FxSprite.spawn(get_parent(), SPARKLE_ANIMS[randi() % 8], position + Vector2(cos(a), sin(a)) * radius))
	_made += 1

func _physics_process(dt: float) -> void:
	_t += dt
	var due := 1 + int(_t / (duration / float(count - 1)))
	while _made < mini(due, count):
		_spawn_one()
	if _made >= count:
		queue_free()
