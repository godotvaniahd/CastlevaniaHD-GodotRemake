# The Creature's electric bolt (vtable 0x821ebee8, 0x1b8 B, base 0x82481d60; docs/enemies/frank.md "Bolt"), read whole 2026-12-25. Made at the hand when the bolt attack
# starts (driver 0x82315320 on +0xf416) and held there unseen (state 0x824ce540; the draw 0x824cde18 only knows the launched state: the ball is part of the body
# picture); the driver launches it on +0xf420 (state 0x824ce5b0): SE 0x81, the head starts on the floor 10 deg ahead of the hand (0x824cd9e8) and creeps along it
# from rest at 30 px/s^2 for up to 3 s, SE 0x7f every 0.7 s; a tile at the head, no floor 5 px ahead (0x824cf4c8) or the owner's death ends it (0x824cf3e0: gone from sight at
# once, removed after 0.2 s). Two jagged strands hand -> elbow (0.7 of the way, at the hand's height) -> head. Hurts players through stage.bones: three boxes
# along that line (0x824ce188), power = owner ATK x 1.25 (0x821c866c).
class_name EnemyCreatureBolt extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/ram/ram04"
const ACCEL := 30.0        # 0x821bfa84: +0x1a4 += side x 30 dt
const LIFE := 3.0          # 0x821be748
const RECUT := 0.05        # 0x821bfa40
const ELBOW := 0.7         # 0x82103bc8
const PER_PX := 0.02       # 0x821e0178: 1 + int(len x 0.02) pieces per leg
const JITTER := 30.0       # frand(-30, 30): y on the upper leg, x on the lower one
const DRIFT := 150.0       # frand(-150, 150) px/s: the inner points fly apart until the next cut
const PIECE_LEN := 29.0    # x scale = length x 0.0344828
const PIECES := [14, 15, 16, 17, 18]   # 0x821c73d0, picked anew for every piece in every update
const HEAD_SCALE := 1.8    # 0x82103bc4
const HALF := 15.0         # 0x821c4528
const ARM_HALF := 20.0
const END_T := 0.2         # 0x824cf3e0
const SE_RUN := 0x81
const SE_LOOP := 0x7f

var atk := 0.0
## The bolt carries lightning and strong knockback without a breakable target bit.
var flags: int = 0x40020402
var launched := false
var ending := false
var head := Vector2.ZERO     # +0x194 / +0x198, relative to the hand (the object's point)
var elbow := Vector2.ZERO    # +0x19c / +0x1a0, relative to the hand
var speed := 0.0             # +0x1a4
var t := 0.0
var _cut := 0.0              # +0x1a8
var _se_t := 0.0             # +0x170
var is_solid := Callable()
var hit: StageHit = null
var spark: Dictionary = {}
var strands: Array = []      # two PackedVector2Array from the hand to the head; the pieces come out of the points when drawn (a guest gets only these)
var _drift: Array = []       # the points' velocities
const NET_SKIP := ["_drift", "_bursts", "spark", "_cut", "_se_t"]
var _bursts: Array = []      # +0x1b0 at the head, +0x1b4 at the hand
static var _tex: Dictionary = {}

static func make(at: Vector2, d: int, p_atk: float) -> EnemyCreatureBolt:
	var b := EnemyCreatureBolt.new()
	b.dir = -1 if d < 0 else 1
	b.position = at
	b.atk = p_atk
	b.power = p_atk
	b.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88(this, 5))
	return b

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _ready() -> void:
	material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
	if _tex.is_empty():
		for f in PIECES:
			_tex[f] = OpdLoader.held(SPR + "/frames/%03d.png" % f)
	spark = make_part(SPR, 4)
	spark.spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
	spark.spr.scale = Vector2.ONE * HEAD_SCALE
	spark.spr.visible = false

## Floor probe 0x823c2d80: <= 0, the lift out of the floor at p.
func _floor_ofs(p: Vector2) -> int:
	if hit != null:
		return hit.floor_ofs(int(p.x), int(p.y), false, true)
	var n := 0
	while n < 64 and _solid(p - Vector2(0, n)):
		n += 1
	return -n

func launch() -> void:   # driver +0xf420 -> state 0x824ce5b0
	if launched:
		return
	launched = true
	t = 0.0
	_cut = RECUT
	SePlayer.enemy_play(self, SE_RUN, position)
	spark.spr.visible = true
	# 0x824cd9e8: from the hand in 10 px steps, 10 deg off the vertical, to the first floor
	var p := position
	var d := Vector2(sin(deg_to_rad(10.0)) * dir, cos(deg_to_rad(10.0))) * 10.0
	for i in 52:
		p += d
		var q := Vector2(int(p.x + 0.5), int(p.y + 0.5))
		var o := _floor_ofs(q)
		if o < 0:
			p = q + Vector2(0, o)
			break
		if i == 51:
			dead = true
	head = p - position
	elbow = Vector2(head.x * ELBOW, 0.0)
	spark.spr.position = head
	# 0x824cf658: two emitters, 25 sparks over 3 s within 15 px, one going with the head
	for at in [position + head, position]:
		_bursts.append(FxBurst.start(get_parent(), at, 15.0, 3.0, 25, _spark))

func _spark(at: Vector2) -> void:   # factory 0x824cf868
	var s := FxSprite.front(FxSprite.spawn(get_parent(), 0xf, at, true))   # emitters 0x824cf658: layer 5
	if s == null:
		return
	var a := randf_range(-PI, PI)
	s.material = FxSprite.spark_material(0)
	s.vel = Vector2(sin(a), -cos(a)) * randf_range(0.0, 30.0)
	s.rotation = -a
	s.scale = Vector2.ONE * 0.75
	s.life = 0.8
	s.fade_out = true
	var r := randi_range(0, 254)
	s.modulate = Color8(255 - r, 255 - r / 5, 255)
	s.z_index = DrawOrder.FRONT

func finish() -> void:   # 0x824cf3e0 (owner died or blocked; also a held, unlaunched bolt: the driver sets it on +0x1d2)
	if not ending:
		ending = true
		t = 0.0
		_drop_bursts()
		if not spark.is_empty():
			spark.spr.visible = false
		strands = []
		queue_redraw()

func _drop_bursts() -> void:
	for b in _bursts:
		if b != null and is_instance_valid(b):
			b.queue_free()
	_bursts = []

func _exit_tree() -> void:
	_drop_bursts()

func step(dt: float) -> void:
	t += dt
	if ending:
		if t >= END_T:
			dead = true
		return
	if not launched:
		return
	tick_part(spark, dt)
	_cut += dt
	speed += float(dir) * ACCEL * dt
	head.x += speed * dt
	if _cut > RECUT:
		_cut = 0.0
		_recut()
	_move_points(dt)
	spark.spr.position = head
	if not _bursts.is_empty() and _bursts[0] != null and is_instance_valid(_bursts[0]):
		_bursts[0].position = position + head
	var over := _blocked()
	head.y += 4.0
	head.y += float(_floor_ofs(position + head))
	if over or t > LIFE:
		finish()
		return
	_se_t += dt
	if _se_t > ELBOW:
		_se_t = 0.0
		SePlayer.enemy_play(self, SE_LOOP, position)
	queue_redraw()

## 0x824cf4c8: no floor within 5 px under the point 5 px ahead (the ray ignores room objects), or a tile that is not a slope at the head.
func _blocked() -> bool:
	var a := position + head + Vector2(0.0, -1.0)
	var b := a + Vector2(5.0 * dir, 0.0)
	if hit != null:
		if hit.ray_cast(b, b + Vector2(0, 5), 0x103, true) == Vector2.INF:
			return true
		var ty := hit.tile_px(int(a.x), int(a.y))
		return ty != 0 and (ty & 0xc0) == 0
	if not is_solid.is_valid():
		return false
	if _solid(a):
		return true
	for i in 6:
		if _solid(b + Vector2(0, i)):
			return false
	return true

func _recut() -> void:   # both strands anew: the hand, the upper leg to the elbow, the lower leg to the head
	elbow = Vector2(head.x * ELBOW, 0.0)
	var low := head - elbow
	var n1 := 1 + int(elbow.length() * PER_PX)
	var n2 := 1 + int(low.length() * PER_PX)
	strands = []
	_drift = []
	for k in 2:
		var pts := PackedVector2Array([Vector2.ZERO])
		for i in range(1, n1 + 1):
			pts.append(elbow * (float(i) / n1) + Vector2(0.0, randf_range(-JITTER, JITTER)))
		for i in range(1, n2 + 1):
			pts.append(elbow + low * (float(i) / n2) + Vector2(randf_range(-JITTER, JITTER), 0.0))
		pts[pts.size() - 1] = head
		var v := PackedVector2Array()
		for i in pts.size():
			var inner := i > 0 and i < pts.size() - 1
			v.append(Vector2(randf_range(-DRIFT, DRIFT), randf_range(-DRIFT, DRIFT)) if inner else Vector2.ZERO)
		strands.append(pts)
		_drift.append(v)

func _move_points(dt: float) -> void:   # stretched with the running head, then their own drift
	for k in strands.size():
		var pts: PackedVector2Array = strands[k]
		for i in pts.size():
			var q := pts[i]
			if head.x != 0.0:
				q.x += q.x / head.x * speed * dt
			pts[i] = q + _drift[k][i] * dt
		strands[k] = pts

func _draw() -> void:   # 0x824cde18: every piece twice, white and twice as high in (0x80, 0x80, 0xff) at alpha 153; a new picture per piece and update
	if not spark.is_empty():
		spark.spr.visible = launched and not ending
		spark.spr.position = head
		if not is_physics_processing():   # a guest's copy: the host's variables arrive, nothing steps here
			tick_part(spark, 1.0 / 60.0)
	for pts: PackedVector2Array in strands:
		for i in range(1, pts.size()):
			var d := pts[i - 1] - pts[i]   # the piece lies from its point back to the one before
			var f: int = PIECES[randi() % PIECES.size()]
			for pass_i in 2:
				draw_set_transform(pts[i], d.angle(), Vector2(d.length() / PIECE_LEN, 1.0 + pass_i))
				draw_texture(_tex[f], Vector2(-1, -8), Color.WHITE if pass_i == 0 else Color8(0x80, 0x80, 0xff, 153))
	draw_set_transform(Vector2.ZERO)

func hit_rects() -> Array:   # 0x824ce188: corners (elbow, hand) +-20, (elbow, middle + 15 ahead), (middle, head + 15 ahead)
	if dead or not harmful or not launched or ending:
		return []
	var mid := (head + elbow) * 0.5
	var on := Vector2(HALF * dir, 0.0)
	return [_box(elbow + Vector2(0, -ARM_HALF), Vector2(0, ARM_HALF)), _box(elbow, mid + on), _box(mid, head + on)]

func _box(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(position + a, Vector2.ZERO).expand(position + b)
