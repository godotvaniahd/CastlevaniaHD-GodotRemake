# furiko (swinging pendulum platform, class 0, vtable 0x821e7080), docs/gimmicks/furiko.md.
# angle = amplitude * sin(phase), phase += 2 pi / period * dt; bob = pivot + length * (sin a, cos a); the bob is a solid square
# collider (half-size from table 0x821d5f9c) that carries riders (0x823a0640). Type table: rod frame, bob frame, length, half.
# Bob box = a square of the table half-size around the bob (0x823a0480, read). Godot draws the rod rotated at the pivot and the bob frame at the bob.
# SE 0x103 SE_GM_FURIKO_SWING (type 4 only, update 0x823a0138): at the bob when |angle| - 5 deg changes sign while shrinking (entering the +-5 deg zone around the bottom), once per half swing.
class_name GimmickPendulum extends StageMover
const TYPES := [[2, 0, 96, 12], [3, 0, 160, 12], [4, 0, 224, 12], [5, 0, 288, 12], [6, 1, 224, 25]]
const DIR := "res://assets/gimmicks/furiko"
const SE_SWING := 0x103
const SE_ZONE := deg_to_rad(5.0)
var _excess := 0.0           # |angle| - 5 deg of the previous step
var pivot := Vector2.ZERO
var type := 0
var length := 96.0
var half := 12.0
var amp := 0.0               # rad
var rate := 0.0              # rad/s
var phase := 0.0
var rod: Sprite2D = null
var bob: Sprite2D = null

func _init() -> void:
	moving_flag = true   # the bob's kind 0x20000003 (0x8239fe60)

static func add_to(so: Node, o: Dictionary) -> GimmickPendulum:
	var p: Array = o.params
	var g := GimmickPendulum.new()
	g.type = clampi(int(p[0]), 0, 4)
	var t: Array = TYPES[g.type]
	g.length = float(p[1]) if int(p[1]) != 0 else float(t[2])
	g.half = t[3]
	g.amp = deg_to_rad(_f32(p[2]))
	var period := _f32(p[3])
	g.rate = TAU / period if period != 0.0 else 0.0
	g.phase = fposmod(_f32(p[4]), TAU)
	g.pivot = Vector2(int(o.x), int(o.y))
	g.solid = true
	g.w = g.half * 2; g.h = g.half * 2
	g._place()
	g._excess = absf(g.amp * sin(g.phase)) - SE_ZONE
	so.add_child(g)
	if so.hit:
		so.hit.movers.append(g)
	so.movers.append(g)
	g.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

var started := false         # stage_start() called: the move step 0x8239ff40 returns while vt+0x50 is set

func stage_start() -> void:   # 0x8247c3b0
	started = true

static func _f32(u) -> float:   # set.dat u32 bits -> float
	var b := PackedByteArray(); b.resize(4); b.encode_u32(0, int(u) & 0xffffffff)
	return b.decode_float(0)

func rect() -> Rect2:   # bob box centred on the bob
	return Rect2(position - Vector2(half, half), Vector2(half * 2, half * 2))

func _place() -> void:
	var a := amp * sin(phase)
	position = pivot + length * Vector2(sin(a), cos(a))
	if rod:
		rod.global_position = pivot
		rod.rotation = -a

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	var t: Array = TYPES[type]
	rod = _sprite(d.frames[t[0]], mat)
	rod.top_level = true
	rod.z_index = DrawOrder.layer_depth(3, 5000.0)   # rod depth 5000 - type term (read 2026-11-16): behind enemies and players
	rod.z_as_relative = false
	bob = _sprite(d.frames[t[1]], mat)
	bob.z_index = DrawOrder.layer_depth(3, 20000.0)   # bob depth 20000 + type term: in front of the players and enemies
	bob.z_as_relative = false
	_place()

func _sprite(f, mat: Material) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture = load(DIR + "/" + f.png)
	s.material = mat
	s.offset = Vector2(f.ox, f.oy)
	add_child(s)
	return s

func _riding(p) -> bool:
	if not ("fx" in p) or not p.on_ground or p.dead:
		return false
	var r := rect()
	return absf(p.fy - r.position.y) < 2.0 and p.fx >= r.position.x - 6 and p.fx < r.end.x + 6

func step(dt: float) -> void:
	if not started:
		return
	phase = fposmod(phase + rate * dt, TAU)
	_place()
	var ex := absf(amp * sin(phase)) - SE_ZONE
	if type == 4 and _excess > 0.0 and ex <= 0.0:   # entering the +-5 deg zone while |angle| shrinks
		SePlayer.play(SE_SWING, position)
	_excess = ex
