# gear0 (rotating gear platform, class 3, vtable 0x821e65c0), docs/gimmicks/gearobj.md. gearobj (decoration) is GimmickGearDeco.
# p0 type 0..10 (table 0x821d6920: collider radius, OPD file, frame), p1 period s (rate 2 pi / p1, sign = direction).
# Radius types: a ONE-WAY circle (room object kind 1, region slot 0x823933d8: stand on it from above, pass from below and the sides); riders are turned
# round the centre by rate * dt each move (0x82393a88 / 0x82393898). Type >= 11 -> the ctor default type 1 (Init 0x823932a8).
# Loop SE 0xf8 SE_GM_K_HAGURUMA_TOWER_LOOP at (x, y) for every type from the STAGE START (base flag vt+0x50, hook StageObjects.on_stage_start), stopped on unload (0x82393380).
# The turning starts at the same moment; the one-way collider exists from the load.
# Draw: layer 2 (BG band), depth runtime global [0x82922670] (radius types) / [0x82922664]: values read 2026-11-16: 20196.608 (radius types) / 20000.0, DrawOrder.gear_z (BG band: in front of the fg tiles, behind the candles).
# Direction CONFIRMED 2026-11-16 (rim move 0x82393898): a positive rate (p1 > 0) carries riders COUNTER-clockwise on screen, negative clockwise
# (chapter 1: p1 = -6 turns clockwise). Riders get a tangent step normalize(d.y, -d.x) x (radius x rate x dt), not a rotation. The picture sign (OPD +0x38) is
# the rim sign (CONFIRMED 2026-11-16, FACTS "Sprite angle handedness").
class_name GimmickGear extends StageMover
const TYPES := [[48, "p_gear0", 0], [0, "p_gear0", 1], [0, "p_gear0", 2], [0, "p_gear0", 3], [48, "p_gear1", 0], [0, "p_gear1", 1],
	[0, "p_gear1", 2], [0, "p_gear1", 3], [0, "p_gear2", 0], [0, "p_gear2", 1], [104, "p_lgear0", 0]]
const DIR := "res://assets/gimmicks/gear0/"
var radius := 0.0
var rate := 0.0
var angle := 0.0
var spr: Sprite2D = null
var loop: AudioStreamPlayer2D = null     # +0x124
var started := false                     # stage_start() called (base flag vt+0x50 false)
const SE_LOOP := 0xf8

static func add_to(so: Node, o: Dictionary) -> Node2D:
	var p: Array = o.params
	var typ := int(p[0]) if p.size() > 0 else 0
	if typ < 0 or typ >= 11:
		typ = 1   # Init: p0 >= 11 keeps the ctor default type 1 (p_gear0 frame 1, no collider)
	var g := GimmickGear.new()
	var t: Array = TYPES[typ]
	g.radius = t[0]
	var period := GimmickPendulum._f32(p[1]) if p.size() > 1 else 0.0
	g.rate = TAU / period if period != 0.0 else 0.0
	g.position = Vector2(int(o.x), int(o.y))
	g.solid = false   # one-way circle (kind 1)
	g.enabled = g.radius > 0.0
	g.w = g.radius * 2
	g.h = g.radius * 2
	g.z_index = DrawOrder.gear_z(20196.608 if g.radius > 0.0 else 20000.0)   # [0x82922670] / [0x82922664]
	so.add_child(g)
	if so.hit and g.enabled:
		so.hit.movers.append(g)
	so.movers.append(g)
	g.build(t[1], t[2])
	so.on_stage_start(g.stage_start)   # Update state 1 waits for the base flag vt+0x50 (stage not started)
	return g

# Stage start (0x8247c3b0): state 1 -> 2, every type: the loop SE (handle kept) and the turning / rider step begin (docs gearobj.md Pass 2, fix 10).
func stage_start() -> void:
	started = true
	loop = SePlayer.play_loop(SE_LOOP, position)

func _exit_tree() -> void:   # Unload 0x82393380: the loop SE stops
	SePlayer.stop(loop)
	loop = null

func build(file: String, frame: int) -> void:
	var dir := DIR + file
	if not FileAccess.file_exists(dir + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	var f = d.frames[frame]
	spr = Sprite2D.new()
	spr.centered = false
	spr.texture = load(dir + "/" + f.png)
	spr.material = OpdLoader.make_material(dir)
	spr.offset = Vector2(f.ox, f.oy)
	add_child(spr)

func rect() -> Rect2:
	return Rect2(position - Vector2(radius, radius), Vector2(radius * 2, radius * 2))

func contains(p: Vector2) -> bool:
	return p.distance_squared_to(position) <= radius * radius

# One-way top row of the circle at world px (StageHit.oneway_floor); -1 outside it.
func oneway_y(px: int) -> int:
	var dx := float(px) - position.x
	if radius <= 0.0 or absf(dx) > radius:
		return -1
	return int(floor(position.y - sqrt(radius * radius - dx * dx)))

func _riding(p) -> bool:   # standing on the rim: feet just above the circle
	if not ("fx" in p) or not p.on_ground or p.dead or radius <= 0.0:
		return false
	var d := Vector2(p.fx, p.fy).distance_to(position)
	return d >= radius - 2.0 and d <= radius + 3.0

func update(dt: float, players: Array) -> void:
	if started:   # angle stays 0 and riders are not carried until the stage start
		_turn(dt, players)

func _turn(dt: float, players: Array) -> void:
	var riders := players.filter(_riding)
	var da := rate * dt
	angle = fposmod(angle + da, TAU)
	if spr:
		spr.rotation = -angle   # positive rate = counter-clockwise on screen (Godot rotation is clockwise-positive)
	for p in riders:
		var step := rider_step(Vector2(p.fx, p.fy), da)
		p.fy += step.y
		StageMover.carry_x(p, step.x)
		p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))

# Rim move 0x82393898: tangent t = normalize(d.y, -d.x) (d = contact point - centre, y down), step = t x (radius x da); zero when |da| < 1e-5.
# Sent as message 0x205, a per-frame position delta.
func rider_step(pt: Vector2, da: float) -> Vector2:
	if absf(da) < 1e-5:
		return Vector2.ZERO
	var d := pt - position
	var t := Vector2(d.y, -d.x)
	if t.length() > 0.0:
		t = t.normalized()
	return t * (radius * da)
