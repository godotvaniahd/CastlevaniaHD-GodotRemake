## Element tile-hit effect of the shell's tile contact (`0x82482d38`, DLC_ENEMIES.md "Tile-hit effect byte", SO-P6-3). Called when a shot with the tile-hit byte (+0x15b)
## has a passed tile contact: element group from the flags (fire 0x100 wins over ice 0x200, lightning 0x400, physical 0x20 / 0x40 / 0x80); once-only / done bytes
## (+0x15c / +0x15d) are the shot's `once` / `done` arguments (a Dictionary with keys once, done; missing keys = false).
## Fire: SE 0x17b + a burst emitter (radius 7, 0.3 s, 2 p_com00 anim-0 objects, v (0, -rand(1, 5)), accel (0, -rand(100, 300)), layer 5).
## Ice: SE 0x17c + p_com00 anim 0x0e; lightning: SE 0x17a + anim 0x0f; physical only: SE 0x2a + anim 0x3f. Hit object: rotation rand(0, pi/2), scale 0.5 with any physical bit.
class_name ShotTileHit extends RefCounted

const FIRE := 0x100
const ICE := 0x200
const LIGHTNING := 0x400
const PHYSICAL := 0xe0

## The effect plan for `flags`: {group, se, anim} or an empty dict (no element group).
static func plan(flags: int) -> Dictionary:
	if flags & FIRE:
		return {"group": "fire", "se": 0x17b, "anim": 0}
	if flags & ICE:
		return {"group": "ice", "se": 0x17c, "anim": 0x0e}
	if flags & LIGHTNING:
		return {"group": "lightning", "se": 0x17a, "anim": 0x0f}
	if flags & PHYSICAL:
		return {"group": "physical", "se": 0x2a, "anim": 0x3f}
	return {}

## One p_com00 effect object (hit spark or fire puff): plays its anim once, frees itself at the end; `accel` is added to the velocity every frame.
class Puff extends ArtSparkle:
	var accel := Vector2.ZERO
	var scl := 1.0
	var vel := Vector2.ZERO
	func _ready() -> void:
		super._ready()
		if part.pivot != null:
			part.pivot.scale = Vector2(scl, scl)
	func _update(dt: float) -> void:
		vel += accel * dt
		position += vel * dt
		super._update(dt)

## The burst emitter: first object at once, the next every duration / (count - 1), positions uniform in a disc of `radius`.
class Emitter extends Node2D:
	var radius := 7.0
	var duration := 0.3
	var count := 2
	var made := 0
	var t := 0.0
	var dead := false
	func _ready() -> void:
		_spawn.call_deferred()   # the first object at once (the parent is still busy adding this node)
	func _spawn() -> void:
		made += 1
		var a := randf() * TAU
		var p := Puff.new()
		p.setup_cast(1, Callable(), Vector2(cos(a), sin(a)) * sqrt(randf() * radius * radius))
		p.anim = 0
		p.vel = Vector2(0.0, -randf_range(1.0, 5.0))
		p.accel = Vector2(0.0, -randf_range(100.0, 300.0))
		p.position += position
		get_parent().add_child(p)
	func _physics_process(dt: float) -> void:
		t += dt
		while made < count and t >= duration / float(maxi(count - 1, 1)) * float(made):
			_spawn()
		if made >= count:
			dead = true
			queue_free()

## The tile contact of a shot on the exe base class (0x82482ac0 -> 0x82482d38, before its own slot vt+0x6c), for player and enemy shots alike: the ctor 0x82481d60 sets
## +0x15b = 1 (effect on) and +0x15c = 1 (once per shot). Not for classes that write +0x15b = 0: Axe, Holy Water, Bible, Grenade ... (docs/attacks/shared/subweapon-shot.md).
static func once(shot: Node2D, at: Vector2) -> void:
	if shot.has_meta(&"wall_fx") or shot.get_parent() == null:
		return
	var flags: int = shot.flags if "flags" in shot else int(shot.get_meta("hit_flags", shot.get_meta("snap", {}).get("flags", 0)))
	if not spawn(shot.get_parent(), at, flags, {}, shot).is_empty():
		shot.set_meta(&"wall_fx", true)

## The base contact test 0x824823a0 / 0x82482ac0 at `p` for a shot that holds the stage's point query: the tile byte, 0 = no contact. `thin` false: the class's own slot lets
## the types 1 (jump-through floor) and 8 pass. A query that is not the stage's own (tests) answers 3 / 0.
static func touch(is_solid: Callable, p: Vector2, thin := true) -> int:
	if not is_solid.is_valid():
		return 0
	var h := is_solid.get_object() as StageHit
	if h == null or is_solid.get_method() != &"point":
		return 3 if bool(is_solid.call(p)) else 0
	var t := h.shot_type(int(floor(p.x)), int(floor(p.y)))
	return t if thin or (t != 1 and t != 8) else 0

## The forward room trace of a class with +0x15e = 1 (ShotTilePrecheck) for a shot that holds the stage's point query; true without a stage (tests).
static func trace(is_solid: Callable, p: Vector2, vel: Vector2, launch_room: int) -> bool:
	var h := is_solid.get_object() as StageHit
	return h == null or ShotTilePrecheck.passes(h, p, vel, launch_room)

## A shot whose tile slot vt+0x6c is empty (it flies through walls): the base still shows the wall effect, once, when its probe point first enters a wall.
static func through(shot: Node2D, is_solid: Callable, p: Vector2) -> void:
	if not shot.has_meta(&"wall_fx") and touch(is_solid, p) != 0:
		once(shot, p)

## Spawns the effect at `pos` under `parent`. `state` = {once: bool, done: bool} of the shot (updated: done = true after an effect). Returns the plan used ({} = nothing).
static func spawn(parent: Node, pos: Vector2, flags: int, state: Dictionary = {}, who: Node = null) -> Dictionary:
	if state.get("once", false) and state.get("done", false):
		return {}
	var pl := plan(flags)
	if pl.is_empty() or parent == null:
		return {}
	state["done"] = true
	if who == null:
		SePlayer.play(pl.se, pos)
	elif flags < 0 or flags & 0x80000000:
		Player.attack_se(who, pl.se, pos)
	else:
		SePlayer.enemy_play(who, pl.se, pos)
	if pl.group == "fire":
		var e := Emitter.new()
		e.position = pos
		parent.add_child(e)
	else:
		var p := Puff.new()
		p.setup_cast(1, Callable(), pos)
		p.anim = pl.anim
		if flags & PHYSICAL:
			p.scl = 0.5
		p.start_rot = -randf_range(0.0, PI / 2.0)
		parent.add_child(p)
	return pl
