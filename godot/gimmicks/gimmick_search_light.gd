# SearchLight (00_07, two lamps; create 0x823bf7a0, vtable 0x821e8178, update 0x823c00b0, beam region 0x823bfce8, crossing 0x823c01c0, angle stepper 0x823c1728, draw 0x823c0870;
# docs/gimmicks/SearchLight.md "RE pass 2"). Built from the pass 2 read:
# - Init: mirror = float(p1) (+0x110), master = p1 > 0 (+0xe8), base = (x, snapFloor), lamp point L = base - (0, 64).
# - Angle +0xf4 (radians): index 0..6 ping-pong, a press of the parent footSwitch (0x20a byte != 0) steps at once, then every 3.0 s while it is held;
#   target = index x 10 deg, the angle turns at 10 deg/s. Beam from L along (-sin(m a), -cos(m a)), 1280 long, 30 wide (neutral region, flags 8, power 0).
# - The master lamp alone queries the crossing (own beam vs the other beam), makes the effects (5 sparks / 0.02 s, a ring / 0.2 s), the glow records (0.3 s) and the one
#   circle (r 48, flags 0x80080804, power 500, re-hit 5 s) that wakes Death (flag 0x80000). No sounds. Draw: frame 0 behind, frame 1 in front, additive beam, glow records.
# Contact test = neutral-list query (docs Pass 3): same as the two-quad overlap except the Final Guard case (fix 11); stage start gate: the stepper and the crossing wait for it (fix 12). The effect anim ids / palette row 8 / lives are CONFIRMED (docs "Crossing effects re-read").
class_name GimmickSearchLight extends Node2D

const DIR := "res://assets/gimmicks/search00"
const FLAGS := 0x80080804
const POWER := 500.0
const RADIUS := 48.0
const REHIT := 5.0
const LENGTH := 1280.0
const HALF_W := 15.0
const DRAW_HALF_W := 16.0
const LAMP_UP := 64.0
const SPARK_EVERY := 0.02
const RING_EVERY := 0.2
const POINT_EVERY := 0.3
const STEP_EVERY := 3.0
const STEP_ANGLE := 0.17453292     # 10 deg
const TURN_RATE := 0.17453292      # 10 deg/s
const BEAM_ALPHA := 127.0 / 255.0

var dir := 1.0                     # +0x110 mirror sign = float(p1)
var master := false                # +0xe8 = (p1 > 0)
var ang := 0.0                     # +0xf4, radians
var target := 0.0                  # +0xf8
var index := 0                     # +0xfc
var step_dir := 1                  # +0x104
var clock := 0.0                   # +0xec
var held := false                  # +0x184
var just_pressed := false          # +0x185
var turning := false               # +0xe9
var manual := false                # tests only: set_angle() freezes the stepper
var other: GimmickSearchLight = null
var started := true                # base flag vt+0x50 false: the stepper and the crossing run only after the stage start (state 1 -> 2); no stage = started
var so: StageObjects = null
var crossing := false              # +0x186
var was_crossing := false          # +0x187
var cross_pt := Vector2.ZERO       # +0x1a4 / +0x1a8 (global; exe: uninitialised heap bytes until the first 0.3 s tick; (0, 0) kept, docs Pass 3)
var c_spark := 0.0                 # +0x190
var c_ring := 0.0                  # +0x18c
var c_point := 0.0                 # +0x188
var records: Array = []            # +0x140 glow records {pt, alpha, scale, dead}
var rehit := {}                    # enemy -> seconds left
var enemies_fn: Callable = Callable()
var sparks := 0
var rings := 0
var hits := 0
var beam_node: Node2D = null
static var _tex_beam: Texture2D = null
static var _tex_glow: Texture2D = null
static var _fx_material: Material = null
const FX_PALETTE_ROW := 8

static func add_to(so: Node, o: Dictionary) -> GimmickSearchLight:
	var g := GimmickSearchLight.new()
	var p: Array = o.params
	var raw := int(p[0]) if p.size() > 0 else 1
	g.dir = float(raw if raw < 0x80000000 else raw - 0x100000000)
	g.master = g.dir > 0.0
	var x := int(o.x)
	var y := int(o.y)
	var h = so.get("hit")
	g.position = Vector2(x, so.snap_floor(x, y) if h != null else y)
	for c in so.get_children():   # the other lamp of the room (the crossing query finds the other light's beam)
		if c is GimmickSearchLight and c.other == null:
			c.other = g
			g.other = c
			break
	g.so = so as StageObjects
	so.add_child(g)
	g.build()
	if g.so != null:
		g.started = false
		g.so.on_stage_start(g.stage_start)
	return g

func stage_start() -> void:   # 0x8247c3b0: Update state 1 -> 2 (beam region and draw run from the load)
	started = true

func build() -> void:
	z_index = DrawOrder.layer_depth(3, 5000.0)   # 0x823c0870: ball 5000, stand 65.536 behind it
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	for k in 2:   # frame 0 = stand (behind), frame 1 = "ball" (in front); both at (x, floor)
		var fr: Dictionary = data.frames[k]
		var s := Sprite2D.new()
		s.centered = false
		s.material = mat
		s.texture = load(DIR + "/" + fr.png)
		s.position = Vector2(fr.ox, fr.oy)
		s.z_index = -1 if k == 0 else 0
		add_child(s)
	if _tex_beam == null:
		_tex_beam = load(DIR + "/hd_search00_00.png")
		_tex_glow = load(DIR + "/hd_search00_01.png")
	beam_node = BeamLayer.new()
	beam_node.owner_light = self
	beam_node.z_index = DrawOrder.FRONT
	beam_node.z_as_relative = false
	beam_node.material = OpdLoader.blend_material(OpdLoader.BLEND_ADD)
	add_child(beam_node)

class BeamLayer extends Node2D:
	var owner_light: GimmickSearchLight
	func _draw() -> void:
		var g := owner_light
		if GimmickSearchLight._tex_beam != null:
			var a := g.dir * g.ang
			var d := Vector2(-sin(a), -cos(a))
			var pr := Vector2(cos(a), -sin(a))
			var l := Vector2(0, -GimmickSearchLight.LAMP_UP)
			var rows := [[0.0, 1.0, 0.0], [32.0, 0.975, GimmickSearchLight.BEAM_ALPHA], [1184.0, 0.075, GimmickSearchLight.BEAM_ALPHA], [1280.0, 0.0, 0.0]]
			for i in 3:
				var r0: Array = rows[i]
				var r1: Array = rows[i + 1]
				var pts := PackedVector2Array([l + d * r0[0] - pr * 16.0, l + d * r0[0] + pr * 16.0, l + d * r1[0] + pr * 16.0, l + d * r1[0] - pr * 16.0])
				var cols := PackedColorArray([Color(1, 1, 1, r0[2]), Color(1, 1, 1, r0[2]), Color(1, 1, 1, r1[2]), Color(1, 1, 1, r1[2])])
				var uvs := PackedVector2Array([Vector2(0, r0[1]), Vector2(1, r0[1]), Vector2(1, r1[1]), Vector2(0, r1[1])])
				draw_polygon(pts, cols, uvs, GimmickSearchLight._tex_beam)
		if GimmickSearchLight._tex_glow != null:
			for r in g.records:
				if r.dead:
					continue
				var sz: float = 128.0 * r.scale
				draw_texture_rect(GimmickSearchLight._tex_glow, Rect2(g.to_local(r.pt) - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, clampf(r.alpha, 0.0, 1.0)))

func message(b = null) -> void:   # 0x20a(byte) from the parent footSwitch (handler 0x823c15b0)
	if so != null and so.online() and not so.is_host():
		return   # online only the host steps; the guests follow its 0x219
	held = bool(b) if b != null else false
	if held:
		just_pressed = true

## Peers apply 0x219 (slot +0x74 0x823c1640): index = value, step = +1 at <= 0, -1 at >= 6. The host's own echo is ignored (it stepped itself).
func net_recv(word: int, _slot: int) -> void:
	if so != null and so.is_host():
		return
	index = clampi(word, 0, 6)
	if index <= 0:
		step_dir = 1
	elif index >= 6:
		step_dir = -1

func set_angle(a: float) -> void:   # tests only
	manual = true
	ang = a
	target = a

func lamp() -> Vector2:
	return position + Vector2(0, -LAMP_UP)

func beam_dir() -> Vector2:
	var a := dir * ang
	return Vector2(-sin(a), -cos(a))

func beam_end() -> Vector2:
	return lamp() + beam_dir() * LENGTH

func _quad() -> PackedVector2Array:
	var d := beam_dir()
	var pr := Vector2(d.y, -d.x) * -1.0   # perpendicular (cos th, sin th) with th = -p1 a
	var l := lamp()
	var f := beam_end()
	return PackedVector2Array([l - pr * HALF_W, l + pr * HALF_W, f + pr * HALF_W, f - pr * HALF_W])

# the crossing point of the two beam segments, or INF
func crossing_point() -> Vector2:
	if other == null:
		return Vector2.INF
	var r = Geometry2D.segment_intersects_segment(lamp(), beam_end(), other.lamp(), other.beam_end())
	return r if r != null else Vector2.INF

# Contact test 0x823c4e00 (docs Pass 3): a Final Guard box on the master beam, in the room R at the beam centre or a neighbour of R, is found before room 0 (the other
# beam), fails the owner check and ends the test: no crossing that update. Without room data every overlap counts.
func _guard_hides_beam() -> bool:
	var q := _quad()
	var centre := (q[0] + q[1] + q[2] + q[3]) * 0.25
	for n in get_tree().get_nodes_in_group(SomaSoulFinalGuard.GROUP):
		var g := n as SomaSoulFinalGuard
		var r := g.guard_rect()
		if g.dead or Geometry2D.intersect_polygons(q, _rect_poly(r)).is_empty():
			continue
		if so == null or so.hit == null or so.hit.scope_sees_px(centre, r.get_center()):
			return true
	return false

static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

func _beams_touch() -> bool:
	if other == null:
		return false
	return not Geometry2D.intersect_polygons(_quad(), other._quad()).is_empty()

# angle stepper 0x823c1728
func _step_angle(dt: float) -> void:
	if manual:
		return
	if held:
		clock += dt
		if just_pressed or clock >= STEP_EVERY:
			index += step_dir
			if index <= 0 or index >= 6:
				step_dir = -step_dir
			if so != null and so.online():   # 0x823c1678: the host sends message 0x219 {index}
				so.net_send(self, index)
			if just_pressed:
				clock = 0.0
			else:
				clock -= STEP_EVERY
			just_pressed = false
	target = index * STEP_ANGLE
	var diff := target - ang
	if diff > 0.0:
		ang = minf(ang + TURN_RATE * dt, target)
		turning = ang != target
	elif diff < 0.0:
		ang = maxf(ang - TURN_RATE * dt, target)
		turning = ang != target
	else:
		turning = false

func _enemies() -> Array:
	if enemies_fn.is_valid():
		return enemies_fn.call()
	var out := []
	if get_parent() != null:
		for c in get_parent().get_children():
			if c is EnemyBase:
				out.append(c)
	return out

func circle_hits(e: Node) -> bool:
	for b in e.hurt_boxes():
		if b is Rect2 and DraculaGeo.circle_hits_rect(cross_pt, RADIUS, b):
			return true
	return false

static func _fx_mat() -> Material:   # both effect kinds: palette row 8 (sprite +0x54), additive
	if _fx_material == null:
		_fx_material = OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
		if _fx_material != null:
			_fx_material.set_shader_parameter("palette_offset", FX_PALETTE_ROW)
			_fx_material.set_shader_parameter("shift_all", true)
	return _fx_material

# One p_com00 effect (0x82233840): anim id, looped at normal speed, linear fade 1 -> 0 over `life`, freed at age >= life, layer 5, roll frand(0, pi).
func _fx(anim: int, at: Vector2, life_s: float) -> FxSprite:
	if FxSprite._sf == null:
		FxSprite._sf = OpdLoader.load_object(FxSprite.DIR)
	var fx := FxSprite.spawn_from(get_parent(), FxSprite._sf, _fx_mat(), anim, at, true)
	if fx != null:
		fx.life = life_s
		fx.fade_out = true
		fx.rotation = randf_range(0.0, PI)
		fx.z_index = DrawOrder.layer_depth(5, 0.0)
	return fx

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if started:
		_step_angle(dt)
	for r in records:   # glow records: life 1 s, scale 0.1 -> 1.1
		if not r.dead:
			r.alpha -= dt
			r.scale += dt
			if r.alpha <= 0.0:
				r.dead = true
	for e in rehit.keys():
		rehit[e] -= dt
		if rehit[e] <= 0.0 or not is_instance_valid(e):
			rehit.erase(e)
	if master and started:
		_crossing(dt)
	was_crossing = crossing
	if beam_node != null:
		beam_node.queue_redraw()

func _crossing(dt: float) -> void:
	crossing = not _guard_hides_beam() and _beams_touch()
	if not crossing:
		return
	if not was_crossing:
		c_spark = 0.0
		c_ring = 0.0
		c_point = 0.0
	c_spark += dt
	c_ring += dt
	c_point += dt
	if c_spark > SPARK_EVERY:
		c_spark = 0.0
		for i in 5:
			sparks += 1
			var r := randi() % 4
			var anim := 0x1b if r == 0 or r == 2 else (0x1c if r == 1 else 0x1e)
			var fx := _fx(anim, cross_pt + Vector2(randf_range(-48, 48), randf_range(-48, 48)), 0.6 + randf_range(0.0, 0.2))
			if fx != null:
				fx.scale = Vector2.ONE * randf_range(0.4, 0.7)
	if c_ring > RING_EVERY:
		c_ring = 0.0
		rings += 1
		var life_s := 0.3 + randf_range(0.0, 0.2)
		var rf := _fx(0x20, cross_pt, life_s)
		if rf != null:
			rf.grow = 4.0 / life_s   # scale 1 + 4 x age / life (mode 5, +0x74 = 5.0)
	if c_point > POINT_EVERY:
		c_point = 0.0
		var p := crossing_point()
		if p != Vector2.INF:
			cross_pt = p
			var rec := {"pt": p, "alpha": 1.0, "scale": 0.1, "dead": false}
			var placed := false
			for i in records.size():
				if records[i].dead:
					records[i] = rec
					placed = true
					break
			if not placed:
				records.append(rec)
	for e in _enemies():
		if not is_instance_valid(e) or rehit.has(e) or not circle_hits(e):
			continue
		rehit[e] = REHIT
		hits += 1
		e.receive_hit(POWER, FLAGS)
