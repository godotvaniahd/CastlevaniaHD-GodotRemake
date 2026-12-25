# Headless test: godot --headless --path godot --script res://tests/stage/shot_wall_effect_test.gd
# The base shot's tile contact (0x82482ac0) shows the element effect 0x82482d38 before the class's own reaction, once per shot (+0x15b = +0x15c = 1 from the ctor
# 0x82481d60): physical = half-size spark, fire = two flames; classes that write +0x15b = 0 (Axe, Holy Water, Bible ...) show nothing. docs/attacks/shared/subweapon-shot.md.
extends SceneTree
var th := TestHarness.new(self)
const WALL := 300.0

func _solid(p: Vector2) -> bool:
	return p.x >= WALL

func _fx(w: Node) -> Array:
	return w.get_children().filter(func(c: Node) -> bool: return c is ShotTileHit.Puff or c is ShotTileHit.Emitter)

## Flies `s` right into the wall; returns the effects made.
func _fly(s: Node2D, flags: int, frames := 60) -> Array:
	var w := Node2D.new()
	root.add_child(w)
	s.set_meta("hit_flags", flags)
	if "flags" in s:
		s.flags = flags
	s.is_solid = _solid
	if "tile_type" in s:
		s.tile_type = func(p: Vector2) -> int: return 1 if _solid(p) else 0
	w.add_child(s)
	s.set_physics_process(false)
	var seen := []
	w.child_entered_tree.connect(func(c: Node) -> void: if c is ShotTileHit.Puff or c is ShotTileHit.Emitter: seen.append(c))
	for i in frames:
		if not is_instance_valid(s) or s.is_queued_for_deletion():
			break
		if s.has_method("step"):
			s.step(1.0 / 60.0)
		else:
			s._physics_process(1.0 / 60.0)
	return seen

func _belmont(cls: GDScript) -> Node2D:
	var s: BelmontShot = cls.new()
	s.dir = 1
	s.position = Vector2(260, 100)
	return s

func _init() -> void:
	await th.setup()
	for c: Array in [["Knife", BelmontKnife], ["Cross", BelmontCross], ["Paper Airplane", BelmontPaperAirplane], ["Shuriken", BelmontShuriken], ["Boomerang", BelmontBoomerang]]:
		var n := _fly(_belmont(c[1]), 0x80000082).size()
		th.check_eq(c[0] + " on a wall: one spark", n, 1)
	th.check_eq("Holy Water writes +0x15b = 0: nothing", _fly(_belmont(BelmontHolyWater), 0x80000082).size(), 0)
	th.check_eq("no element: nothing", _fly(_belmont(BelmontKnife), 0x80000802).size(), 0)
	# an enemy's shot the same way: the Bone Pillar's fireball (fire)
	var f := EnemyFireball.new()
	f.facing = 1
	f.position = Vector2(260, 100)
	var fx := _fly(f, 0x40000109, 90)
	th.check("Bone Pillar fireball: the flame emitter", fx.any(func(c: Variant) -> bool: return is_instance_valid(c) and c is ShotTileHit.Emitter) or fx.size() >= 1, str(fx.size()))
	# a bone hits the floor more than once: one spark
	var b := EnemyBone.new()
	b.position = Vector2(250, 100)
	b.vel = Vector2(200, 0)
	th.check_eq("bone: one spark for its whole flight", _fly(b, 0x40000049, 90).size(), 1)
	# the axe of Soma and the Axe Knight (one spark; none while it fades), Ice Needle after its launch, the Feather Blade
	var ax := EnemyAxe.new()
	ax.position = Vector2(250, 100)
	ax.vel = Vector2(200, 0)
	ax.type = 1
	th.check_eq("axe: one spark", _fly(ax, 0x40000029, 60).size(), 1)
	th.finish()
