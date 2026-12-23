# The Creature's electric bolt (vtable 0x821ebee8, 0x1b8 B, base 0x82481d60; docs/enemies/frank.md "Bolt"). Made at the hand when the bolt attack
# starts (driver 0x82315320 on +0xf416) and held there (state 0x824ce540, a spark ball: skill/ram/p_ram04 anim 0); the driver launches it on
# +0xf420 (state 0x824ce5b0): SE 0x81, its head drops to the floor under the hand (0x824cd9e8) and runs along the floor at 150 px/s for up to
# 3 s, two jagged strands from the hand to the head re-cut every 0.05 s; a wall or a ledge ahead (0x824cf4c8) or the owner's death ends it
# (0x824cf3e0, 0.2 s). Hurts players through stage.bones: a 30 x 30 box at the head (0x824ce188), power = owner ATK x 1.25 (0x821c866c).
class_name EnemyCreatureBolt extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/ram/ram04"
const SPEED := 150.0       # 0x821c4468
const LIFE := 3.0          # 0x821be748
const RECUT := 0.05        # 0x821bfa40
const JITTER := 30.0       # 0x821bfa84 (strand point spread, INFERRED use)
const HALF := 15.0         # 0x821c4528: box half size
const END_T := 0.2         # 0x824cf3e0
const SE_RUN := 0x81

var atk := 0.0
## The bolt carries lightning and strong knockback without a breakable target bit.
var flags: int = 0x40020401
var launched := false
var ending := false
var head := Vector2.ZERO     # +0x194 / +0x198, relative to the spawn point
var t := 0.0
var _cut := 0.0
var is_solid := Callable()
var ball: Dictionary = {}
var spark: Dictionary = {}
var strands: Array = []

static func make(at: Vector2, d: int, p_atk: float) -> EnemyCreatureBolt:
	var b := EnemyCreatureBolt.new()
	b.dir = -1 if d < 0 else 1
	b.position = at
	b.atk = p_atk
	b.power = p_atk
	b.z_index = DrawOrder.ENEMY + 1
	return b

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _ready() -> void:
	ball = make_part(SPR, 0)
	spark = make_part(SPR, 4)
	spark.spr.visible = false
	for i in 2:
		var l := Line2D.new()
		l.width = 2.0
		l.default_color = Color(0.75, 0.85, 1.0)
		l.visible = false
		add_child(l)
		strands.append(l)

func launch() -> void:   # driver +0xf420 -> state 0x824ce5b0
	if launched:
		return
	launched = true
	t = 0.0
	SePlayer.enemy_play(self, SE_RUN, position)
	ball.spr.visible = false
	spark.spr.visible = true
	head = Vector2.ZERO
	if is_solid.is_valid():   # 0x824cd9e8: the head on the floor under the hand
		head.y = BodyProbe.drop_to_floor(is_solid, position, 256) - position.y
	for l in strands:
		l.visible = true

func finish() -> void:   # 0x824cf3e0 (owner died or blocked; also a held, unlaunched bolt: the driver sets it on +0x1d2)
	if not ending:
		ending = true
		t = 0.0
		ball.spr.visible = false    # entry: the effect handles +0x1b0 / +0x1b4 are removed at once
		spark.spr.visible = false

func step(dt: float) -> void:
	t += dt
	tick_part(ball, dt)
	tick_part(spark, dt)
	if ending:   # 0x824cf3e0: alpha +0x1ac = 1 - t x 5, removed (+0x17) at 0.2 s, launched or not (was skipped for a held bolt: it stayed forever)
		for l in strands:
			l.modulate.a = clampf(1.0 - t / END_T, 0.0, 1.0)
		if t >= END_T:
			dead = true
		return
	if not launched:
		return
	var nx := head.x + float(dir) * SPEED * dt
	var p := position + Vector2(nx, head.y)
	# 0x824cf4c8: a wall at the head or no floor under it ends the run (probe heights INFERRED)
	if is_solid.is_valid() and (_solid(p + Vector2(float(dir) * 4.0, -8.0)) or not _solid(p + Vector2(float(dir) * 4.0, 2.0))):
		finish()
		return
	head.x = nx
	spark.spr.position = head
	_cut += dt
	if _cut >= RECUT:
		_cut = 0.0
		_recut()
	if t >= LIFE:
		finish()

func _recut() -> void:   # two jagged strands hand -> head (segment count from the length, 0.02 per px; spread INFERRED)
	var n := maxi(2, int(head.length() * 0.02 * 5.0))
	for l in strands:
		var pts := PackedVector2Array()
		for i in n + 1:
			var k := float(i) / float(n)
			var q := head * k
			if i > 0 and i < n:
				q += Vector2(rng_f(-JITTER, JITTER) * 0.3, rng_f(-JITTER, JITTER) * 0.3)
			pts.append(q)
		l.points = pts

func rng_f(a: float, b: float) -> float:
	return randf_range(a, b)

func hit_rects() -> Array:
	if dead or not harmful or not launched or ending:
		return []
	var c := position + head + Vector2(0.0, -HALF)
	return [Rect2(c - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]
