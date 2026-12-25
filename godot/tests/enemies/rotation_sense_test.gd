# Headless test: godot --headless --path godot --script res://tests/enemies/rotation_sense_test.gd
# Part angles of the game are counter-clockwise (0x823d69e0, FACTS "Sprite angle handedness"): Godot's rotation = -angle.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(20.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _go() -> void:
	for side in [1, -1]:
		var n := "right" if side > 0 else "left"
		# Axe Knight's axe 0x82499240: thrown right angle -= 0.3 per frame = clockwise
		var ax := EnemyAxe.new()
		root.add_child(ax)
		ax.launch(side, 1)
		ax.set_physics_process(false)
		for i in 3: ax._physics_process(DT)
		th.check("axe thrown %s turns %s" % [n, "clockwise" if side > 0 else "counter-clockwise"], ax.spr != null and signf(ax.spr.rotation) == side, str(ax.spr.rotation if ax.spr else null))
		ax.queue_free()
		# Harpy's knife 0x824d7a60: +0.5 per frame flying right, the bounce -31.4 / s to the right
		var k := EnemyHarpyKnife.make(Vector2.ZERO, Vector2(side, 1), 1.0)
		root.add_child(k)
		k.set_physics_process(false)
		k._physics_process(DT)
		var r0 := k.rotation
		k._physics_process(DT)
		th.check("knife flying %s turns %s" % [n, "counter-clockwise" if side > 0 else "clockwise"], is_equal_approx(k.rotation - r0, -0.5 * side), str(k.rotation - r0))
		k._bounce(side)
		r0 = k.rotation
		k._physics_process(DT)
		th.check("knife bouncing off %s turns %s" % [n, "clockwise" if side > 0 else "counter-clockwise"], signf(k.rotation - r0) == side, str(k.rotation - r0))
		k.queue_free()
		# Harpy 0x822d3590 state 5: angle -= v d (sub 3), then + 0.3 d per frame (sub 4); death (t - 0.5) d 2
		var h := EnemyHarpy.new()
		root.add_child(h)
		h.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), null)
		h.set_physics_process(false)
		h.facing = side
		h.tilt = -0.4 * side
		if h.has_method("_show_tilt"): h.call("_show_tilt")
		else: h.rotation = h.tilt   # before the fix
		th.check("Harpy facing %s leans %s before the throw" % [n, "clockwise" if side > 0 else "counter-clockwise"], signf(h.rotation) == side, str(h.rotation))
		h.queue_free()
		_more(side, n)
	th.finish()

func _still(o: Node) -> void:
	root.add_child(o)
	o.set_physics_process(false)

func _more(side: int, n: String) -> void:
	var left := side < 0
	# Axe Knight's falling shield 0x822f53f8: angle += while it moves left, -= else
	var ak := EnemyAxeKnight.new()
	ak.shield = Sprite2D.new()
	ak.s_angle = -0.3 * side
	ak._place_shield()
	th.check("shield knocked %s turns %s" % [n, "clockwise" if side > 0 else "counter-clockwise"], signf(ak.shield.rotation) == side, str(ak.shield.rotation))
	ak.shield.free()
	ak.free()
	# Disc 0x824ae808: angle x (thrown left ? -1 : 1), spin 6 pi on the way out
	var d := DiscArmorDisc.make(Vector2.ZERO, left, 1.0, "res://assets/enemies/disk00", null)
	_still(d)
	d._physics_process(DT)
	th.check("disc thrown %s turns %s" % [n, "counter-clockwise" if side > 0 else "clockwise"], signf(d.holder.rotation) == -side, str(d.holder.rotation))
	d.queue_free()
	# Aliorumnas' triangle 0x82231b90: + unflipped
	var tri := EnemyMazeSpell.MazeSpellTriangle.spawn(root, Vector2.ZERO, left, 0)
	tri.set_physics_process(false)
	var r0: float = tri.rotation
	tri._physics_process(DT)
	th.check("triangle flip %s" % left, signf(angle_difference(r0, tri.rotation)) == -side, str(tri.rotation))
	tri.queue_free()
	# Specter lantern 0x824f4b28: thrown + pi / s to the right
	var la := SpecterLantern.make_soul(side, 1.0, Vector2.ZERO)
	_still(la)
	la._physics_process(DT)
	th.check("lantern thrown %s" % n, signf(la.rotation) == -side, str(la.rotation))
	la.queue_free()
	# Brauner's venom 0x824a77f0: - 0.01 per frame flying right; wall on the right pi / 2 = the foot of the splat (down) lies on the wall
	var v := BraunerVenom.new()
	v.is_solid = func(q: Vector2) -> bool: return q.x * side >= 40.0
	_still(v)
	v._physics_process(DT)
	v.vel = Vector2(60.0 * side, 0.0)
	r0 = v._part.rotation
	v._physics_process(DT)
	th.check("venom flying %s" % n, signf(v._part.rotation - r0) == side, str(v._part.rotation - r0))
	for i in 60:
		v.vel.y = 0.0
		if v.state == 1: v._physics_process(DT)
	th.check("venom splat on the %s wall: foot on the wall" % n, v.state == 3 and Vector2.DOWN.rotated(v._part.rotation).is_equal_approx(Vector2(side, 0)), str([v.state, v._part.rotation]))
	v.queue_free()
	var ink := BraunerInk.new()
	ink.position = Vector2(3300, 400)
	ink.heading = Vector2(side, 0)
	ink.is_solid = func(q: Vector2) -> bool: return (q.x - 3300.0) * side >= 30.0
	_still(ink)
	for i in 120:
		if ink.state != 3: ink._physics_process(DT)
	th.check("ink splash on the %s wall: foot on the wall" % n, ink.state == 3 and Vector2.DOWN.rotated(ink._part.rotation).is_equal_approx(Vector2(side, 0)), str([ink.state, ink._part.rotation]))
	ink.queue_free()
