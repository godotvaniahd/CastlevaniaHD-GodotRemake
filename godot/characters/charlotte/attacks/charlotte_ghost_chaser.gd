## Charlotte's Ghost Chaser (learningset local 21, global 1882). Rebuilt 2026-11-18 from the exe read of 2026-11-17 (docs/attacks/spell/ghost-chaser.md "Exe read",
## object 0x824d17b0, init 0x824d1ba8, update 0x824d2340, target 0x824d21c8, tile contact 0x824d2f38, region 0x824d3168, draw 0x824d2e30):
## a Catmull-Rom spline through four keys (t = 0, 1/3, 2/3, 1): K0 = spawn, K1 = S + (30 f, -30), K2 = (S.x + 60 f, ceiling ray y + 20, else S.y - 120),
## K3 = head + 150 x normalize(target - head) rewritten every update of leg 1 (no target: (f, 2)). Leg 1: s = 2/3 sin(pi/2 min(1.25 T, 1)), 0.8 s; leg 2: s accelerates
## (rate 1.04167 / s^2) to 1 in 0.8 s; then the head flies straight on with its last velocity. A tile after s > 2/3 or a guard contact dissolves it (0.4 s).
## Pierces enemies and breakable shots (the enemy contact slots are the empty base). Box 20 x 20 centred on the head; drawn as an 8-quad ribbon through 9 trail
## points 0.05 s apart, half-width 12. SE 0x5b once. Endpoint coefficients confirmed from 0x825fec78; the exe's 5 is the render layer, blend stays normal.
## Dissolve (GC-D2, 0x824d2340): head decays to 0 in 0.2 s, points pulled to the centre by 6.25 x distance x dt, spin, alpha 637.5 / s.
class_name CharlotteGhostChaser extends CharlotteSpellObj

const SPR := "res://assets/enemies/dula00"
const ANIM := 15
const OFFSET := Vector2(25.0, 0.0)
const LEG1 := 0.8
const RATE_ACC := 1.04167          # 0x821dfc50
const AIM := 150.0                 # 0x821f8fd0
const PICK := 250.0                # 0xfa
const BOX := Rect2(-10, -10, 20, 20)
const SE_START := 0x5b
const POINTS := 9
const TRAIL_STEP := 0.05
# 824d2044/204c sets r23=object+214 and r25=821bf80c (float12).
# 824d2144 loads12;824d21a8 stfsu writes nine widths at object+218..238.
# Draw824d2e30 passes object+218 to823d7ff0 for +/- normal offsets.
const WIDTH := 24.0   # Full span: two native half-widths of12.
const DISSOLVE := 0.4
const MAX_AGE := 60.0              # shared shot age

var state := 0
var t := 0.0
var s := 0.0
var rate := 0.0
var start := Vector2.ZERO
var keys: Array = []
var vel := Vector2.ZERO
var alpha := 1.0
const NET_SKIP := ["target", "part"]   # online replica (NetVisuals): it draws from the part its own _ready makes
var target: Node2D = null
var frozen := false
var targets := Callable()
var is_solid := Callable()
var pre_hit: StageHit = null       # SO-P6-2: ctor 0x824d17b0 sets shell +0x15e = 1 (set by CharacterSpells._add_shot / the Soma soul host)
var launch_room := -1              # shell +0x15f
var part: Dictionary = {}
var hist: Array = []               # [position, time], newest last
var pts: Array = []                # the 9 ribbon points
var spin: Array = []
var decel := 0.0
var clock := 0.0
var started := false

static func make(facing: int, dmg: float, cast_point: Vector2, targets_cb: Callable) -> CharlotteGhostChaser:
	var g := CharlotteGhostChaser.new()
	g.dir = -1 if facing < 0 else 1
	g.power = dmg
	g.targets = targets_cb
	g.position = cast_point + Vector2(OFFSET.x * g.dir, OFFSET.y)
	g.start = g.position
	g.z_index = DrawOrder.FRONT   # render layer 5 (GC-L1)
	return g

func _ready() -> void:
	part = make_part(SPR, ANIM)
	part.spr.visible = false   # no head sprite: the ribbon is the draw
	material = part.spr.material
	_init_path()

## Init 0x824d1ba8 (also callable by tests before the node is in the tree: needs is_solid set first).
func _init_path() -> void:
	if started:
		return
	started = true
	Player.attack_se(self, SE_START, position)
	var k2 := Vector2(start.x + 60.0 * dir, start.y - 120.0)
	var hy := _ceiling_y(k2.x, start.y)
	if hy != INF and hy > start.y - 120.0:
		k2.y = hy + 20.0
	keys = [start, start + Vector2(30.0 * dir, -30.0), k2, start]
	for i in POINTS:
		pts.append(start)
	hist = [[start, 0.0]]
	state = 2

## Ceiling ray (0x823c37d0 mode 2) from (x, y) up 0x400 px: the y of the first solid point, INF without one.
func _ceiling_y(x: float, y: float) -> float:
	if pre_hit != null:
		var point := pre_hit.ray_cast(Vector2(x, y), Vector2(x, y - 1024.0), 2, true)
		return INF if point == Vector2.INF else point.y
	if not is_solid.is_valid():
		return INF
	var h := 0.0
	while h < 1024.0:
		if is_solid.call(Vector2(x, y - h)):
			return y - h
		h += 4.0
	return INF

func _clear_line(a: Vector2, b: Vector2) -> bool:
	if pre_hit != null:   # 0x824d3a40: same room is accepted without a ray
		return pre_hit.room_px(a) == pre_hit.room_px(b) or not pre_hit.ray_hit(a, b, 3)
	if not is_solid.is_valid():
		return true
	var n := int(a.distance_to(b) / 8.0)
	for i in range(1, n + 1):
		if is_solid.call(a.lerp(b, float(i) / float(n + 1))):
			return false
	return true

func _tpoint(e: Node2D) -> Vector2:
	return e.target_point() if e.has_method("target_point") else e.global_position

func _valid(e) -> bool:
	if not is_instance_valid(e) or not e is Node2D:
		return false
	if "removed" in e and e.removed:
		return false
	if "hp" in e and e.hp <= 0.0:
		return false
	return true

## 0x824d21c8: a held target stays while alive and in a clear line; with none, the nearest enemy within 250 px (GC-T1). Frozen from leg 2 on.
func _upkeep() -> void:
	if frozen:
		return
	if target != null and not (_valid(target) and _clear_line(position, _tpoint(target))):
		target = null
	if target == null and targets.is_valid():
		var bd := PICK
		for e in targets.call():
			if not _valid(e) or not e.visible:
				continue
			var d := _tpoint(e).distance_to(position)
			if d <= bd and _clear_line(position, _tpoint(e)):
				bd = d
				target = e

## 0x825fe538 / 0x825fec78: non-loop endpoints use quadratic coefficients.
func spline(sv: float) -> Vector2:
	sv = clampf(sv, 0.0, 1.0)
	var seg := clampi(int(sv * 3.0), 0, 2)
	var u := sv * 3.0 - float(seg)
	if seg == 0:
		return 0.5 * ((keys[0] - 2.0 * keys[1] + keys[2]) * u * u + (-3.0 * keys[0] + 4.0 * keys[1] - keys[2]) * u + 2.0 * keys[0])
	if seg == 2:
		return 0.5 * ((keys[1] - 2.0 * keys[2] + keys[3]) * u * u + (keys[3] - keys[1]) * u + 2.0 * keys[2])
	var a: Vector2
	var b: Vector2
	var c: Vector2
	var d: Vector2
	a = keys[0]; b = keys[1]; c = keys[2]; d = keys[3]
	return 0.5 * (2.0 * b + (-a + c) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (-a + 3.0 * b - 3.0 * c + d) * u * u * u)

func hit_rects() -> Array:
	if dead or not harmful or state >= 6:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

## Guard region contact (vt+0x90 0x824d3060): dissolves in any state below 6.
func _on_solid() -> void:
	if state < 6:
		_dissolve()

func on_hit(_e: Node2D) -> void:
	pass   # the enemy contact slots are the empty base: it passes enemies and breakable shots

func _dissolve() -> void:
	state = 6
	harmful = false
	alpha = 1.0
	t = 0.0
	decel = vel.length() / 0.2   # +0x24c (GC-D2)
	spin.clear()
	for i in POINTS:
		spin.append(TAU * 4.0 - float(i) * TAU * 0.4)

func _push_history() -> void:
	hist.append([position, clock])
	while hist.size() > 60:
		hist.pop_front()
	for i in POINTS:
		var at := clock - float(i) * TRAIL_STEP
		var p: Vector2 = hist[0][0]
		for j in range(hist.size() - 1, -1, -1):
			if hist[j][1] <= at:
				p = hist[j][0]
				if j + 1 < hist.size():
					var span: float = hist[j + 1][1] - hist[j][1]
					if span > 0.0:
						p = hist[j][0].lerp(hist[j + 1][0], (at - hist[j][1]) / span)
				break
		pts[i] = p

func step(dt: float) -> void:
	_init_path()
	if pre_hit != null and launch_room < 0:
		launch_room = pre_hit.room_px(position)   # first update 0x82482128, before the move
	age += dt
	clock += dt
	if not part.is_empty():
		tick_part(part, dt)
	if age >= MAX_AGE:
		dead = true
		return
	if state == 6:
		t += dt
		alpha = maxf(alpha - 637.5 / 255.0 * dt, 0.0)
		var sp := vel.length() - decel * dt
		if sp > 0.00001:
			vel = vel.normalized() * sp
			for i in POINTS:
				pts[i] += vel * dt
		var c: Vector2 = (pts[0] + pts[POINTS - 1]) * 0.5
		for i in POINTS:
			pts[i] += (c - pts[i]) * 6.25 * dt
			spin[i] += TAU * dt
			pts[i] = c + (pts[i] - c).rotated(spin[i] * dt * (1.0 if dir > 0 else -1.0))
		queue_redraw()
		if t >= DISSOLVE:
			dead = true
		return
	var prev := position
	match state:
		2:
			_upkeep()
			var dvec := (_tpoint(target) - position) if target != null else Vector2(dir, 2.0)
			keys[3] = position + AIM * dvec.normalized()
			t += dt
			s = (2.0 / 3.0) * sin(PI * 0.5 * minf(1.25 * t, 1.0))
			if t >= LEG1:
				s = 2.0 / 3.0
				t = 0.0
				frozen = true
				state = 4
			position = spline(s)
		4:
			t += dt
			rate += RATE_ACC * dt
			s = clampf(s + rate * dt, 0.0, 1.0)
			position = spline(s)
			if s >= 1.0:
				state = 5
		5:
			position += vel * dt
	if dt > 0.0 and state != 5:
		vel = (position - prev) / dt
	_push_history()
	# tile contact 0x824d2f38: only after s > 2/3 (leg 1 passes walls)
	# the base test 0x824823a0 runs in every state (the wall effect shows once); its probe is 2 px ahead (+0x34 = unit(v) x 2)
	var tip := position + vel.normalized() * 2.0
	if state < 6 and ShotTileHit.touch(is_solid, tip) != 0 and (pre_hit == null or ShotTilePrecheck.passes(pre_hit, tip, vel, launch_room)):
		ShotTileHit.once(self, tip)
		if state == 4 or state == 5:
			_dissolve()
	queue_redraw()

## GC-W2 (PS3 audit): the unrenormalised half sum of the two segment directions, 0.5 (n(P_i - P_i-1) + n(P_i+1 - P_i)), so a bend is narrower;
## the first / last point use their single segment.
static func ribbon_normal(p: Array, i: int) -> Vector2:
	var last := p.size() - 1
	var d0: Vector2 = (p[i] - p[i - 1]).normalized() if i > 0 else Vector2.ZERO
	var d1: Vector2 = (p[i + 1] - p[i]).normalized() if i < last else Vector2.ZERO
	var d := d0 + d1 if (i > 0 and i < last) else (d0 + d1) * 2.0
	return (d * 0.5).orthogonal()

func _ribbon_edges() -> Array:
	var left: Array = []
	var right: Array = []
	for i in POINTS:
		var n := ribbon_normal(pts, i) * WIDTH * 0.5
		if n == Vector2.ZERO:
			n = Vector2(0.0, WIDTH * 0.5)
		left.append(pts[i] - position + n)
		right.append(pts[i] - position - n)
	return [left, right]

func _ribbon_uv(i: int) -> PackedVector2Array:
	# 0x824d2e30 requests a 1 x 8 mesh (0x8225c920 -> 0x823d46c8):
	# slice the 32 x 128 frame vertically, head at V=0, tail at V=1.
	var v0 := float(i) / float(POINTS - 1)
	var v1 := float(i + 1) / float(POINTS - 1)
	var u0 := 1.0 if dir > 0 else 0.0   # native sprite flip 2
	var u1 := 1.0 - u0
	return PackedVector2Array([Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0)])

func _draw() -> void:
	if pts.size() < POINTS or part.is_empty() or part.spr.texture == null:
		return
	var tex: Texture2D = part.spr.texture
	var col := Color(1, 1, 1, alpha)
	var edges := _ribbon_edges()
	var left: Array = edges[0]
	var right: Array = edges[1]
	for i in POINTS - 1:
		# two triangles per slice (a quad turns into a bow tie on a sharp bend and draw_polygon cannot triangulate it); a zero-area triangle (history points still on top of
		# each other at the spawn) is skipped
		var c := PackedColorArray([col, col, col])
		var q := [left[i], left[i + 1], right[i + 1], right[i]]
		var uv := _ribbon_uv(i)
		for tri in [[0, 1, 2], [0, 2, 3]]:
			var p0: Vector2 = q[tri[0]]
			var p1: Vector2 = q[tri[1]]
			var p2: Vector2 = q[tri[2]]
			if absf((p1 - p0).cross(p2 - p0)) < 0.001:
				continue
			draw_polygon(PackedVector2Array([p0, p1, p2]), c, PackedVector2Array([uv[tri[0]], uv[tri[1]], uv[tri[2]]]), tex)
