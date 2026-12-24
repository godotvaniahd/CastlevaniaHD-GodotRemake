class_name DullahanMotion extends RefCounted
# Native skeleton placement: 0x823cef60 (translate), 0x823d0e48
# (old-pose anchor, tick, root placement, new-anchor reference),
# and 0x823023f8 (copy skeleton origin only while the anchor joint is unchanged).
var own: EnemyDullahan
var origin := Vector2.ZERO
var reference := Vector2i.ZERO
var flags := 0x62
var initialized := false
var previous_anchor := -1
var copied_anchor := -1
var pending_anim := -1
var pending_loop := false

func _init(actor: EnemyDullahan) -> void:
	own = actor

func translate(delta: Vector2) -> void:
	origin += delta
	# The original truncates EACH translation before adding to integer +18/+1c.
	reference += Vector2i(int(delta.x), int(delta.y))

func place(point: Vector2) -> void:
	reference = Vector2i(int(point.x), int(point.y))
	origin = Vector2(reference)
	_show_origin()

func align() -> void:
	translate(own.position - origin)
	_show_origin()

func request(anim: int, loop: bool) -> void:
	pending_anim = anim
	pending_loop = loop

func apply_request() -> void:
	if pending_anim < 0:
		return
	flags = 0x62 if pending_loop else 0x60
	own.jp.play(pending_anim, pending_loop, 0, false)
	pending_anim = -1

func anchor_point() -> Vector2:
	var p: Dictionary = own.jp.sk.poses[own.jp.from_pose]
	var a := int(p.anchor)
	if a < 0:
		return Vector2.INF
	var point := origin + own.jp.joint_pos(a) + Vector2(0, float(p.anchorY) * own.jp.body_scale)
	return Vector2(int(point.x), int(point.y))

func anchor_index() -> int:   # 0x823cf6f8 returns the planted JOINT, not an animation id
	return int(own.jp.sk.poses[own.jp.from_pose].anchor)

func tick(dt: float) -> void:
	var jp := own.jp
	if jp.finished:
		jp._solve()
		_show_origin()
		return
	# Capture the anchor of the OLD pose, before the clock can change it.
	var p: Dictionary = jp.sk.poses[jp.from_pose]
	var a := int(p.anchor)
	var pin_x := a >= 0 and ((flags & 0x20) != 0 or (flags & 0x64) == 0)
	var pin_y := a >= 0 and (flags & 0x40) != 0
	var target := Vector2(reference) - Vector2(0, float(p.anchorY) * jp.body_scale)
	jp._tick(dt)
	if pin_x: origin.x = float(reference.x) - jp.joint_pos(a).x
	if pin_y: origin.y = target.y - jp.joint_pos(a).y
	var next_anchor := anchor_index()
	if (pin_x or pin_y) and next_anchor >= 0 and previous_anchor >= 0 and previous_anchor != next_anchor:
		var contact := anchor_point()
		if contact != Vector2.INF:
			if pin_x: reference.x = int(contact.x)
			if pin_y: reference.y = int(contact.y)
		jp._solve()
	previous_anchor = next_anchor
	_show_origin()

func advance(dt: float) -> void:
	apply_request()
	tick(dt)
	var anchor := anchor_index()
	if copied_anchor < 0 or copied_anchor == anchor:
		own.position = origin
	copied_anchor = anchor
	_show_origin()

func initialize() -> void:
	var jp := own.jp
	jp.set_physics_process(false)
	jp.ground_anchor = false
	jp.pin_x = false
	jp.anchor_off = Vector2.ZERO
	jp.play(own.A_LOAD, true)
	flags = 0x62; pending_anim = -1; previous_anchor = -1; copied_anchor = -1
	place(own.spawn_pos)
	tick(1.0) # 82301838 advances twice using DAT82102fdc=1, not frame dt.
	var contact := anchor_point()
	var offset := contact.y - origin.y if contact != Vector2.INF else 0.0
	own.position = own.spawn_pos
	if own.hit != null:
		var ray := own.hit.ray_cast(own.spawn_pos, own.spawn_pos + Vector2(0, own.PLACE_RAY), 3, true)
		if ray != Vector2.INF:
			var x := int(ray.x)
			var y := int(ray.y)
			own.position = Vector2(x, y + own.hit.floor_ofs(x, y, false, true) - offset)
	align()
	tick(1.0)
	own.position = origin
	initialized = true
	_show_origin()

func _show_origin() -> void:
	if own.jp != null:
		own.jp.position = origin - own.position
