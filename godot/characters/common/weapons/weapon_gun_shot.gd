## Soma's gun bullet (weapon rows 0x42 Silver Gun, 0x46 Handgun; docs/attacks/weapon-type/firearm.md "Guns"; class ctor 0x8258c6c0, init 0x8258cac0, start 0x8258cad0,
## update 0x8258cfa0 / sweep 0x8258cb48, contacts 0x8258d070 / 0x8258d188, box 0x8258d1c8). Invisible (the init loads no sprite): 900 px/s straight, box (-9, -1)..(9, 1),
## swept wall test in 8 px steps from the previous sweep point to position + probe (dir x -12), 2 s cap, SE 109 at the start, ends on its first contact (pierces nothing).
## The shell casing child (WeaponShellCase) is built at the start point. Hits go through WeaponFirearm.hits (shared target walk of the attack node).
class_name WeaponGunShot extends Node2D

const ROWS := [0x42, 0x46]
const SPEED := 900.0
const STEP := 8.0                # 0x821f8980: sweep step
const MAX_LIFE := 2.0            # 0x821d8f38
const HALF := Vector2(9.0, 1.0)
const PROBE_X := -12.0
const SPAWN_DX := 18.0
const SPAWN_DY := -17.0
const SPAWN_DY_LOW := -10.0
const SE_SHOT := 109             # 0x6d
const SPARK_AT := 0x20           # guard / shield contact spark type (same as the Tomahawk's)

var dir := 1
var age := 0.0
var state := 0                   # +0x17c: 0 flying, 1 ended (box off, removed on the next update)
var dead := false
var done: Dictionary = {}
var is_solid: Callable = Callable()   # StageHit.point (solid / one-way test of the Sickle)
var prev := Vector2.ZERO         # +0x17c..: the previous sweep point
var spark_made := false

static func start_pos(cast: Vector2, p_dir: int, low: bool) -> Vector2:
	return cast + Vector2(SPAWN_DX * float(p_dir), SPAWN_DY_LOW if low else SPAWN_DY)

func setup(p_dir: int, cast: Vector2, low: bool) -> void:
	dir = -1 if p_dir < 0 else 1
	position = start_pos(cast, dir, low)
	prev = Vector2(cast.x, position.y)

func probe() -> Vector2:
	return position + Vector2(PROBE_X * float(dir), 0.0)

func step(dt: float) -> void:
	if dead:
		return
	if state == 1:
		dead = true
		queue_free()
		return
	position.x += float(dir) * SPEED * dt
	age += dt
	if age > MAX_LIFE:
		_end()
		return
	_sweep()

# 0x8258cb48: walk from the previous point to position + probe in 8 px steps, a solid point ends the bullet.
func _sweep() -> void:
	var target := probe()
	var d := target - prev
	var n := int(d.length() / STEP)
	if n <= 0:
		return
	var u := d.normalized()
	for i in range(1, n + 1):
		var p := prev + u * STEP * float(i)
		if is_solid.is_valid() and is_solid.call(p):
			ShotTileHit.once(self, p)
			_end()
			return
	prev = prev + u * STEP * float(n)

# vt+0x6c / vt+0x90 / vt+0x94: box off, dead flag, v = 0. `guard`: an enemy guard / shield region (flag 0x10) also shows the spark.
func _end() -> void:
	if state != 0:
		return
	state = 1

func struck(guard := false) -> void:
	if state != 0:
		return
	_end()
	if guard and not spark_made and get_parent() != null:
		spark_made = true
		AttackFx.hit_spark(get_parent(), probe(), 0)

func hit_rects() -> Array:
	if dead or state != 0:
		return []
	return [Rect2(position - HALF, HALF * 2.0)]

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

## Builds the bullet and its shell casing at the cast; SE 109 at the bullet. `atk` = the SomaAttack. Returns the bullet.
static func fire(atk: Node) -> WeaponGunShot:
	var pl: Node2D = atk.player
	var d: int = pl.facing if "facing" in pl else 1
	var low: bool = bool(atk.crouch) and not bool(atk.air)
	var s := WeaponGunShot.new()
	s.setup(d, atk._cast_point(), low)
	if atk.stage != null and atk.stage.hit != null:
		s.is_solid = atk.stage.hit.point
	WeaponFirearm.add(atk, s)
	var c := WeaponShellCase.new()
	c.setup(d, s.position)
	if atk.stage != null and atk.stage.hit != null:
		c.is_solid = atk.stage.hit.point
	var w: Node = pl.get_parent() if pl.get_parent() != null else atk
	w.add_child(s)
	w.add_child(c)
	SePlayer.play(SE_SHOT, s.position)
	AttackReplay.record_cast(atk, ReplayKinds.Cast.GUN_SHOT, s, [d, atk._cast_point(), low])
	return s
