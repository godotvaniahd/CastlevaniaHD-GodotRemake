## Charge visuals of the weapon arts of rows 8 / 10 / 22 / 24 (docs/attacks/art/weapon-art-alucard.md, WA-AL08c / 10c / 22c / 24c): the variant-1 push at the Enter of state 0x27. A point cast + (15 f, dy)
## that follows the owner's body middle and spawns its children for the first 0.1 s (the children hurt with the art power; the charge itself has no box except Indra's).
##  AGNI    point (15, -19), life 0.3 s, a spark every 0.01 s: p_com00 anim 1 + rand % 3, palette row 0xab, additive, x offset t x 320 s, velocity rand(10, 30) x 6.667 s braked to 0 in 0.3 s,
##          angle -rand(0, pi/2) s, 16 x 16 box, SE 0x70 each.
##  INDRA   point (15, -19), life 0.5 s, hidden, SE 0x81; two Thunder-Demon arcs forward at -10..0 / 0..10 deg, length rand(44.8, 48), width 16, 0.5 s; own box 0..48 f x -8..8.
##  RAHAB   point (15, -15), life 0.3 s, a crystal every 0.0125 s: the Rahab crystal with its ctor defaults (hold 0.18, SE 0xbf each), x offset t x 320 s, speed rand(10, 45) x 5 downward
##          +-18 deg, braked x -2.5, anim 2 / 4 / 6 / 8 / 10 (random).
##  LAEVATAIN point (15, -15), life 0.3 s, a flame every 0.02 s: the Laevatain flame (SE 0x38 each), x offset t x 320 s, velocity rand(10, 35) x 3.1746 s braked x -1.5873.
## Frees itself when its owner is removed (the children live out their own life).
class_name ArtCharge extends AlucardCastObject

enum { AGNI, INDRA, RAHAB, LAEVATAIN }

var kind := AGNI
var spawn_child: Callable = Callable()   # WeaponArts.register: adds a child to the world and to the weapon walk with the art snapshot
var spawn_until := 0.1
var every := 0.01
var _age0 := 0.0   # age before the step: the exe raises +0x170 after the children
var _begun := false
var _box_on := false

func setup_art(facing: int, point: Callable, cast_point: Vector2, p_kind: int, spawner: Callable) -> void:
	kind = p_kind
	spawn_child = spawner
	var dy := -19.0 if kind == AGNI or kind == INDRA else -15.0
	setup_cast(facing, point, cast_point + Vector2(15.0 * dir, dy))
	free_with_owner = true
	match kind:
		AGNI:
			life = 0.3
			every = 0.01
		INDRA:
			life = 0.5
		RAHAB:
			life = 0.3
			every = 0.0125
		LAEVATAIN:
			life = 0.3
			every = 0.02

func _ready() -> void:
	if kind == INDRA:
		Player.attack_se(self, 0x81, position)

func _update(dt: float) -> void:
	_follow()
	if kind == INDRA:
		if not _begun:
			_begun = true
			_box_on = true
			_make_arcs()
		return
	_age0 = age - dt
	for i in spawns_due(dt, every, spawn_until):   # 0x8256c4b0, 0x8256fcb8, 0x82555428
		_spawn_one()

func _at() -> Vector2:
	return position + Vector2(_age0 * 320.0 * dir, 0.0)

func _spawn_one() -> void:
	match kind:
		AGNI:
			var s := ArtSparkle.new()
			s.setup_cast(dir, Callable(), _at())
			s.anim = 1 + randi() % 3
			s.row = 0xab
			s.additive = true
			s.vel0 = Vector2(randf_range(10.0, 30.0) * dir * 6.667, 0.0)
			s.brake = 1.0 / 0.3
			s.life = 0.3
			s.half = 8.0
			s.se = 0x70
			s.start_rot = -randf_range(0.0, PI / 2.0) * dir
			_add(s)
		RAHAB:
			var c := AlucardStreamChild.new()
			c.setup_child(0x20, dir, _at())
			var d := randf_range(10.0, 45.0) * 5.0
			var a := randf_range(-0.2, 0.2) * PI / 2.0
			c.vel = Vector2(cos(a) * dir, sin(a)) * d   # forward, +-18 degrees (0x822d2870 is a sine)
			c.brake = 2.5
			c.rises = false
			_add(c)
		LAEVATAIN:
			var c := AlucardStreamChild.new()
			c.setup_child(0x19, dir, _at())
			c.vel = Vector2(randf_range(10.0, 35.0) * dir * 3.1746, 0.0)
			c.brake = 1.5873
			c.start_rot = randf_range(0.0, PI / 2.0) * dir
			c.rises = false
			_add(c)

func _add(o: Node2D) -> void:
	if spawn_child.is_valid():
		spawn_child.call(o)
	elif get_parent() != null:
		get_parent().add_child(o)

func _make_arcs() -> void:
	for i in 2:
		var a := -0.1745 + float(i) * 0.1745 + randf_range(0.0, 0.1745)
		var l := randf_range(44.8, 48.0)
		var end := position + Vector2(cos(a) * dir, sin(a)) * l   # forward, within +-10 degrees
		if get_parent() != null:
			var arc := ThunderDemonArc.make(position, end, RandomNumberGenerator.new())
			arc.seg = 16.0
			arc.life = 0.5
			arc.z_index = DrawOrder.FRONT   # layer 5 (0x825698c0)
			get_parent().add_child(AttackFx.tag(arc))

## Indra's own box: 48 x 16 in front of the charge point for 0.5 s.
func hit_rects() -> Array:
	if dead or kind != INDRA or not _box_on:
		return []
	return [Rect2(position + Vector2(0.0 if dir > 0 else -48.0, -8.0), Vector2(48.0, 16.0))]

## Host slot-1 removal (vt+0x5c; AL-P2-1): Agni (`0x825556d0`) is freed at once (the sparks live on); Indra / Rahab / Laevatain have no reader and run to their own end.
func host_remove() -> void:
	if kind == AGNI:
		finish()
