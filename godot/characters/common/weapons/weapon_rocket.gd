## Soma's RPG rocket (weapon row 0x44; firearm.md "RPG"; ctor 0x82589518, init 0x82589898, start 0x82589910, update 0x82589d48, tile 0x8258a170, contacts 0x8258a188 -> 0x8258a1a8,
## explosion spawn 0x82589cc0, box 0x8258a218). Starts at the cast point + (dir x 30, -16) (low -9), v = 0, accel 400 px/s^2 to 500 px/s, probe dir x 3, box (-6, -3)..(6, 3),
## SE 0x84 at the start with 5 back-blast puffs, a trail puff every 0.05 s, 60 s cap. Ends on a tile or any contact (SE 0x1a, v = 0, box off); the next update builds the main
## WeaponRocketBurst (which builds 4 more) and the rocket is removed. Sprite: wp66 frame 0 (CONFIRMED: 0x82483918(p_wp66, 0)).
## Region bit 8 (the rocket is a hittable shot, matters for Survival PvP): no consumer in Godot yet (the PvP target walk has no shot list), see the doc.
## Puff scale: the back-blast start scale is 0.7 (0x82103bc8), growing to 1.0; rgb 0x808080 tint (puff record 0x8222dd18 read).
class_name WeaponRocket extends Node2D

const ROW := 0x44
const SPR_DIR := "res://assets/fx/weapon/wp/wp66"
const ACCEL := 400.0
const MAX_SPEED := 500.0
const MAX_LIFE := 60.0
const PROBE_X := 3.0
const HALF := Vector2(6.0, 3.0)
const SPAWN_DX := 30.0
const SPAWN_DY := -16.0
const SPAWN_DY_LOW := -9.0
const SE_START := 0x84
const SE_HIT := 0x1a
const BLAST_PUFFS := 5
const BLAST_BACK := 48.0
const TRAIL_EVERY := 0.05
const PUFF_ALPHA := 0xdd         # colour 0x808080dd
const PUFF_RGB := Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0)

var dir := 1
var vx := 0.0
var age := 0.0
var state := 0                   # 0 flying, 1 ended with the explosion pending, 2 removed
var dead := false
var done: Dictionary = {}
var is_solid: Callable = Callable()
var spawner: Callable = Callable()    # (Node2D) -> void: registers a burst with the attack node
var trail_t := 0.0
var bursts: Array = []
var silent := false              # a replayed copy (AttackReplay Cast.ROCKET): its explosion is the owner's BURST records, so it makes none

static func start_pos(cast: Vector2, p_dir: int, low: bool) -> Vector2:
	return cast + Vector2(SPAWN_DX * float(p_dir), SPAWN_DY_LOW if low else SPAWN_DY)

func setup(p_dir: int, cast: Vector2, low: bool) -> void:
	dir = -1 if p_dir < 0 else 1
	position = start_pos(cast, dir, low)
	z_index = DrawOrder.EFFECT

func _ready() -> void:
	if FileAccess.file_exists(SPR_DIR + "/object.json"):
		var data = JsonCache.read(SPR_DIR + "/object.json")
		var f: Dictionary = data.frames[0]
		var s := Sprite2D.new()
		s.material = OpdLoader.make_material(SPR_DIR)
		s.texture = OpdLoader.held(SPR_DIR + "/" + f.png)
		s.centered = false
		s.flip_h = dir < 0
		s.offset = Vector2(f.ox, f.oy) if dir > 0 else Vector2(-(f.ox + f.w), f.oy)
		add_child(s)
	_blast.call_deferred()

# vt+0x60: the 5 back-blast puffs, SE 0x84 at the rocket.
func _blast() -> void:
	SePlayer.play(SE_START, position)
	for i in BLAST_PUFFS:
		var p := _puff(position + Vector2(-float(dir) * BLAST_BACK, 0.0), 1.5, 0.7, 1.0, 0.0)
		if p != null:
			p.vel = Vector2(-float(dir) * randf_range(0.0, 80.0), randf_range(-24.0, 24.0))

func _puff(at: Vector2, life: float, s0: float, s1: float, rise: float) -> FxSprite:
	return FxSprite.front(FxSprite.smoke(get_parent(), at, life, s0, s1, rise, PUFF_ALPHA, PUFF_RGB))   # layer 5 (0x82589910)

func step(dt: float) -> void:
	if dead:
		return
	if state == 1:   # vt+0x64: the explosion, then removed
		_explode()
		dead = true
		queue_free()
		return
	age += dt
	if age > MAX_LIFE:
		state = 2
		dead = true
		queue_free()
		return
	position.x += vx * dt   # base 0x824823a0 moves first, the update accelerates after it
	vx = clampf(vx + float(dir) * ACCEL * dt, -MAX_SPEED, MAX_SPEED)
	trail_t += dt
	while trail_t >= TRAIL_EVERY:
		trail_t -= TRAIL_EVERY
		_puff(position + Vector2(randf_range(-5.0, 5.0) - float(dir) * 8.0, randf_range(-2.0, 2.0)), 1.5, 0.5, 1.0, 12.0)
	if ShotTileHit.touch(is_solid, position + Vector2(PROBE_X * float(dir), 0.0)) != 0:
		struck()

# vt+0x6c / vt+0x90 / vt+0x94 -> 0x8258a1a8, once: box off, v = 0, SE 0x1a, explosion pending.
func struck(_guard := false) -> void:
	if state != 0:
		return
	state = 1
	vx = 0.0
	SePlayer.play(SE_HIT, position)

func _explode() -> void:
	var w: Node = get_parent()
	if w == null or silent:
		return
	for i in 1 +WeaponRocketBurst.EXTRA:   # the main burst (delay 0) builds 4 more around the same point
		var b := WeaponRocketBurst.new()
		if i == 0:
			b.setup(dir, position, 0.0)
		else:
			b.setup(dir, position + Vector2(randf_range(-WeaponRocketBurst.SPREAD, WeaponRocketBurst.SPREAD), randf_range(-WeaponRocketBurst.SPREAD, WeaponRocketBurst.SPREAD)), randf_range(0.0, WeaponRocketBurst.DELAY_MAX))
		bursts.append(b)
		w.add_child(b)
		if spawner.is_valid():
			spawner.call(b)

func hit_rects() -> Array:
	if dead or state != 0:
		return []
	return [Rect2(position - HALF, HALF * 2.0)]

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

## Builds the rocket at the cast (state 0x44 push). Returns it.
static func fire(atk: Node) -> WeaponRocket:
	var pl: Node2D = atk.player
	var d: int = pl.facing if "facing" in pl else 1
	var low: bool = bool(atk.crouch) and not bool(atk.air)
	var r := WeaponRocket.new()
	r.setup(d, atk._cast_point(), low)
	if atk.stage != null and atk.stage.hit != null:
		r.is_solid = atk.stage.hit.point
	r.spawner = func(o: Node2D) -> void:
		WeaponFirearm.add(atk, o)
		if r.has_meta(AttackReplay.OWNED):   # Survival online: the explosion bursts are records of their own (the copies' rockets make none)
			AttackReplay.record_cast(atk, ReplayKinds.Cast.BURST, o, [o.dir, o.position, o.delay])
	WeaponFirearm.add(atk, r)
	AttackReplay.record_cast(atk, ReplayKinds.Cast.ROCKET, r, [d, atk._cast_point(), low])
	var w: Node = pl.get_parent() if pl.get_parent() != null else atk
	w.add_child(r)
	return r
