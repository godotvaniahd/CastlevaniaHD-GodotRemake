# Soma's Death soul holder (guardian, RB; soulset record index 2; dispatcher 0x82488ae8 case 2 -> ctor 0x824f1360, vtable 0x821ed080, name gs16;
# docs/attacks/soul/death.md "Read from the exe", fix list DS-1..4). The holder throws scythes (CharlotteDeathscythe variant 1) while it lives:
# the first 1.0 s after the summon, then one every T = (8 - type) x 0.15 + 0.8 s (type = level - 1, capped at 8). Releasing it (RB again / MP out)
# ends the holder only; the scythes live on. The scythe's damage / flags / re-hit come from soulset row 2 at the soul level (guardian walk).
# Spawn: owner body point + (+-rand(16, 30), -rand(0, 30)), heading rand(-90, 90) deg, target = the nearest enemy to the spawn point; in Survival
# (or a possessed owner) the nearest other player. INFERRED: the heading is mirrored by the owner's facing (the exe reads a facing flag).
class_name SomaSoulDeath extends Node2D

const STEP_BASE := 0.8              # 0x821c497c
const STEP_PER := 0.15              # 0x821c448c
const FIRST := 1.0                  # timer starts at T - 1.0
const DX_MIN := 16.0                # 0x821bdd38 / 0x821bfa84
const DX_MAX := 30.0
const DY_MAX := 30.0
const FLAGS := 0x8000002a            # DS-6: soulset row 2 flags with bit 3
const KNOCK := 100.0

var power := 0.0
var dead := false
var type := 0
var facing := 1
var owner_point: Callable = Callable()   # -> owner body point
var targets: Callable = Callable()       # -> Array of enemies (StageObjects.all_enemies + the test list)
var player_targets: Callable = Callable()   # -> Array of other players in Survival / possessed, else empty
var owner_node: Node = null
var world: Node2D = null
var on_scythe: Callable = Callable()     # (scythe) -> void: the guardian tracks it
var released := false
var made := 0
var _timer := 0.0
var rng := RandomNumberGenerator.new()

static func interval(type_: int) -> float:
	return float(8 - mini(type_, 8)) * STEP_PER + STEP_BASE

func setup_holder(level: int, p_facing: int, dmg: float) -> void:
	type = mini(maxi(level - 1, 0), 8)
	facing = -1 if p_facing < 0 else 1
	power = dmg
	_timer = interval(type) - FIRST
	set_meta("hit_flags", HOLDER_FLAGS)
	set_meta("knock_speed", KNOCK)
	rng.randomize()

## SO-P5-6 (death.md "Holder"): the exe's holder shows p_gs16 frame 0 (YABA_00) and registers its box (13 x 26 with the pivot) as a Death-row attack region at the STAGE ORIGIN (0, 0)
## for its whole life (it never moves). `attach()` makes the sprite in the world; the region is `hit_rects()` and the row flags / knock are the node's meta (guardian walk).
const SPR_DIR := "res://assets/fx/skill/gs/gs16"
const HOLDER_FLAGS := 0x80000022
var spr0: Sprite2D = null
var _boxes0: Array = []

func attach() -> void:
	if world == null or not FileAccess.file_exists(SPR_DIR + "/object.json"):
		return
	var sf := OpdLoader.load_object(SPR_DIR, true)
	var f = sf.get_meta("frames")[0]
	_boxes0 = f.boxes
	spr0 = Sprite2D.new()
	spr0.centered = false
	spr0.texture = OpdLoader.held(SPR_DIR + "/" + f.png) if f.png != null else null
	spr0.material = OpdLoader.make_material(SPR_DIR)
	spr0.position = Vector2(float(f.ox), float(f.oy))   # object position (0, 0) = the canvas pivot
	spr0.z_index = 4
	world.add_child(spr0)

func hit_rects() -> Array:
	if dead:
		return []
	var out := []
	for b in _boxes0:
		out.append(SpriteFlip.box(b, Vector2.ZERO, false))
	return out

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and spr0 != null and is_instance_valid(spr0):
		spr0.queue_free()

func release() -> void:
	released = true
	dead = true
	if spr0 != null and is_instance_valid(spr0):
		spr0.queue_free()
		spr0 = null   # the holder alone ends; thrown scythes are not owned by it

func step(dt: float) -> void:
	if dead:
		return
	_timer += dt
	if _timer > interval(type):
		_timer = 0.0
		_throw()

func _nearest(from: Vector2, list: Array, pt_fn: Callable) -> Node:
	var best: Node = null
	var bd := 100000.0   # 0x824f19d0 start distance
	for e in list:
		if not is_instance_valid(e):
			continue
		var d := from.distance_to(pt_fn.call(e))
		if d < bd:
			bd = d
			best = e
	return best

func _throw() -> void:
	var body: Vector2 = owner_point.call() if owner_point.is_valid() else position
	var dx := rng.randf_range(DX_MIN, DX_MAX) * (-1.0 if rng.randi_range(0, 0x3ff) > 0x200 else 1.0)
	var spawn := body + Vector2(dx, -rng.randf_range(0.0, DY_MAX))
	var players: Array = player_targets.call() if player_targets.is_valid() else []
	var target: Node = null
	if not players.is_empty():
		target = _nearest(spawn, players, func(p): return p.target_point() if p.has_method("target_point") else p.position)
	else:
		var foes: Array = (targets.call() if targets.is_valid() else []).filter(func(e): return is_instance_valid(e) and e.get("removed") != true and float(e.get("hp")) > 0.0)
		target = _nearest(spawn, foes, _enemy_point)
	var a := rng.randf_range(-PI / 2.0, PI / 2.0)   # DS-5 (death.md "Souls batch 2 re-read"): no facing mirror
	var s := CharlotteDeathscythe.new()
	s.variant = 1
	s.dir = facing
	s.power = power
	s.owner_node = owner_node
	s.set_meta("hit_flags", FLAGS)   # DS-6: row 2 flags | 8, knock 100
	s.set_meta("knock_speed", KNOCK)
	s.heading = initial_heading(spawn, target_point_of(target), a)
	s.flipped = rng.randi() % 2 == 1
	s.position = spawn
	var tgt := target
	var mid := stage_middle()
	s.target_pt = func():   # 0x824f0b68, every homing frame: his target, or the middle of the stage once there is none
		if tgt == null or not is_instance_valid(tgt) or tgt.get("dead") == true or tgt.get("removed") == true:
			return mid
		return _enemy_point(tgt)
	made += 1
	if world != null:
		world.add_child(s)
	if on_scythe.is_valid():
		on_scythe.call(s)

static func _enemy_point(e: Node) -> Vector2:
	if e.has_method("target_point"):
		return e.target_point()
	if e.has_method("hurt_boxes"):
		var bs: Array = e.hurt_boxes()
		if not bs.is_empty():
			var r: Rect2 = bs[0].bounds() if bs[0] is HitQuad else bs[0]
			return r.get_center()
	return e.position

## DS-5: h = normalize(target point - spawn), a' = a - pi (a >= 0) or a + pi (a < 0); exe angle positive = counter-clockwise on screen, so Godot `h.rotated(a')`
## (the exe rotates by -a' in its y-up angle). a is frand(-pi/2, pi/2): the first heading points mostly AWAY from the target and the scythe turns around.
static func initial_heading(spawn: Vector2, target_pt: Vector2, a: float) -> Vector2:
	var h := (target_pt - spawn).normalized()
	if h == Vector2.ZERO:
		h = Vector2.RIGHT
	var ap := a - PI if a >= 0.0 else a + PI
	return h.rotated(ap).normalized()

## The target's aim point, else the middle of the stage.
func target_point_of(t: Node) -> Vector2:
	if t != null:
		return _enemy_point(t)
	return stage_middle()

## Half the size of the stage picture (0x82592800 / 0x82592868 x 0.5).
func stage_middle() -> Vector2:
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	return (c as PlayerCamera).atlas * 0.5 if c is PlayerCamera else PlayerCamera.REF * 0.5
