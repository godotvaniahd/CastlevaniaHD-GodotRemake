# moveFloor / moveFloor2 (set.dat class 11/12, ctor 0x8239bce0, vtable 0x821e6a80), docs/gimmicks/moveFloor.md.
# Path at constant |p3| px/s with carry-over of the leftover distance (0x8239c2d0); p1 loop / ping-pong; p2 one-way vs solid;
# p4 != 0 stopped until message 0x209 (toggle) / 0x20a (byte). Type table 0x821d64e8 (anim, stopped frame, w, h).
# Next target 0x8239ca60: past the last point a loop heads for point 0 by MOVING (the wrap segment is a real move; backward: point 0 -> the last point), ping-pong reverses.
# Start (Init 0x8239beb8): reverse and not loop -> the last point going backward; a reverse loop starts at point 0 heading for the last point.
# Draw: layer 3, depth runtime global [0x82922ae8] = 5065.536 (read 2026-11-16): behind enemies and players.
# Gaps: collider room scope (moveFloor: the room at its position, moveFloor2: room 0 = everywhere) is not modelled (StageHit movers are not room-scoped, roadmap M4/09);
# no parent switch exists in chapter 1, so the message link is a method only.
class_name GimmickMoveFloor extends StageMover
const TYPES := [[0, 3, 32, 16], [1, -1, 48, 16], [2, 12, 32, 16], [3, 16, 48, 16], [4, 16, 48, 16], [5, -1, 32, 8]]
const DIR := "res://assets/gimmicks/movef00"
var type := 0
var loop := false
var speed := 0.0
var moving := true
var path: Array = []        # Vector2
var seg := 0                # target point index
var dir := 1                # +1 forward, -1 backward (+0x109)
var spr: AnimatedSprite2D = null
var started := false        # stage_start() called: the anim play flag (vt+0x50 == 0) and the path step (update 0x8239c708 sets flag +0xc bit 2) are on

func _init() -> void:
	moving_flag = true   # kind 0x20000001 / 0x20000003 (0x8239c178)

static func add_to(so: Node, o: Dictionary) -> GimmickMoveFloor:
	var f: Dictionary = o.fields
	var m := GimmickMoveFloor.new()
	m.type = int(f.type) if int(f.type) < 6 else 0
	m.loop = bool(f.p1)
	m.solid = not bool(f.p2)
	m.speed = absf(float(f.speed))
	m.moving = bool(f.p4zero)
	for p in f.path:
		m.path.append(Vector2(int(p[0]), int(p[1])))
	m.setup(Vector2(int(o.x), int(o.y)), bool(f.reverse))
	so.add_child(m)
	if so.hit:
		so.hit.movers.append(m)
	so.movers.append(m)
	if so.has_method("on_stage_start"):
		so.on_stage_start(m.stage_start)   # Draw 0x8239c7e8: anim play flag = vt+0x50 == 0
	else:
		m.stage_start()                     # a test parent without the hook: started at once
	return m

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50: the type's anim advances from now on
	started = true
	_draw_state()

func setup(at: Vector2, reverse: bool) -> void:
	var t: Array = TYPES[type]
	w = t[2]; h = t[3]
	z_index = DrawOrder.layer_depth(3, 5065.536)   # layer 3, depth [0x82922ae8] = 5065.536 (read 2026-11-16): behind enemies (10000) and players
	if path.is_empty():
		position = at
	elif reverse and loop:   # a reverse loop starts at point 0 and heads backward for the last point (wrap by moving)
		position = path[0]
		seg = path.size() - 1 if path.size() > 1 else 0
		dir = -1
	elif reverse:
		position = path[path.size() - 1]
		seg = maxi(path.size() - 2, 0)
		dir = -1
	else:
		position = path[0]
		seg = 1 if path.size() > 1 else 0
	if FileAccess.file_exists(DIR + "/object.json"):
		var sf := OpdLoader.load_object(DIR)
		spr = StepSprite.new()
		spr.sprite_frames = sf
		spr.material = OpdLoader.make_material(DIR)
		spr.centered = false
		add_child(spr)
		_draw_state()

func _draw_state() -> void:
	if spr == null:
		return
	var t: Array = TYPES[type]
	var n := "a%03d" % t[0]
	if moving or t[1] < 0:
		spr.play(n)
		if not started:
			spr.pause()   # play flag = vt+0x50 == 0: hold before the stage start
	else:   # stopped frame: index of that OPD frame inside the type's anim
		spr.animation = n
		spr.frame = maxi(0, spr.sprite_frames.get_meta("steps")[n].find(t[1]))
		spr.stop()
	spr.position = spr.sprite_frames.get_meta("offsets")[n][0]

func message(on) -> void:   # 0x209 toggle (on == null) / 0x20a set
	moving = (not moving) if on == null else bool(on)
	_draw_state()

func step(dt: float) -> void:
	if not started or not moving or path.size() < 2 or speed <= 0.0:
		return
	var left := speed * dt
	var guard := 0
	while left > 0.0 and guard < 64:
		guard += 1
		var tgt: Vector2 = path[seg]
		var d := position.distance_to(tgt)
		if d > left:
			position = position.move_toward(tgt, left)
			return
		position = tgt
		left -= d
		_next_point()

func _next_point() -> void:   # 0x8239ca60
	var n := path.size()
	if loop:
		seg += dir
		if seg >= n:
			seg = 0       # forward past the end: point 0, reached by moving
		elif seg < 0:
			seg = n - 1   # backward below 0: the last point, by moving
	else:
		if seg + dir >= n or seg + dir < 0:
			dir = -dir
		seg += dir
