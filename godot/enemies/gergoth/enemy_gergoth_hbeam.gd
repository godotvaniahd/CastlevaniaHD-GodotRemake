# Gergoth's state 6 beam (docs/enemies/gergoth.md "State 6"): the 0x1050-byte object ctor 0x824b0cf8 that Soma's Gergoth soul also uses, made by
# vt+0x6c 0x8228f3b8 when state 6 sets +0xf424, in boss mode (+0x1b4 = 1): power ATK x 1.5 (+0x110), width cap 1.0 (+0x180 = 1), start flag
# +0x1b5 (state 6 sub 2 -> 3, after the 1 s hold), stop flag +0x1b6 (anim 0x33 step 1). Its origin +0x184 = mouth (joint 16) + (32 s, 0), written
# every frame by vt+0x6c. The geometry, the states (0 start SE_BS_GEGOS_VACUUM, 1 charge, 2 SE_BS_GEGOS_NORMALBEAM, 3 grow, 4 fire, 5 shrink, 6 linger)
# and the tracer are SomaSoulGergoth's (SOULS.md "Per soul" Gergoth); this node is the enemy-shot face of it (harmful, dead, atk, flags, hit_rects()).
# Passes through the player's attacks (no hit response); not breakable (no HP, the soul class registers only its traced quads).
class_name EnemyGergothHBeam extends EnemyProjectile
const OFFSET := Vector2(32.0, 0.0)   # 0x821bf808 x facing, lane 1 = 0 (0x821f8ad0)

var soul := SomaSoulGergoth.new()
var flags := 0x40000001
var facing := 1
var follow: Callable = Callable()    # -> the mouth point (world)

func _init() -> void:
	harmful = false   # until its own code switches it on

func setup(p_facing: int, p_atk: float, p_solid: Callable, p_row: Callable) -> void:
	facing = p_facing
	atk = p_atk
	soul.boss = true
	soul.facing = p_facing
	soul.power = floorf(p_atk)         # registered as int (0x824b2020)
	soul.width_max = 1.0               # +0x180 = 1.0
	soul.is_solid = p_solid
	soul.beam_row = p_row
	soul.z_index = DrawOrder.SHOT
	add_child(soul)

## Disable automatic stepping after tree entry so only this wrapper advances the beam.
func _ready() -> void:
	soul.set_physics_process(false)

func start() -> void:                  # +0x1b5
	soul.start_flag = true

func stop() -> void:                   # +0x1b6
	soul.stop_flag = true

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if follow.is_valid():
		var m: Vector2 = follow.call()
		soul.position = m + Vector2(OFFSET.x * facing, OFFSET.y)   # this node stays at the world origin: the soul's boxes are world rects
	soul.step(dt)
	harmful = soul.harmful()
	if soul.dead:
		_end()

## Destroy the held companion when its owner leaves the tree.
func cancel() -> void:
	_end()

func _end() -> void:
	harmful = false
	dead = true
	visible = false
	queue_free()

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return soul.hit_rects()
