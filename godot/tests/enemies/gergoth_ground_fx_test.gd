# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_ground_fx_test.gd
# Gergoth, docs/enemies/gergoth.md: the laser follows his mouth and stays on the stored far point (0x82293218 sub 3), and the smoke, dust and rumble of the
# recoil, the floor stomp (0x82295d68 / 0x8222dd18), the fall landing (0x822951a8) and the slide (0x82297470). Run through the state steps, each call logged.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0
const DIR := "res://assets/enemies/boss_fafni_00"

class Logged extends EnemyGergoth:
	var dust_at: Array = []
	var rumbles: Array = []
	func _dust3(at: Vector2) -> void:
		dust_at.append(at)
		super(at)
	func _rumble(v: Vector2, motor: int) -> void:
		rumbles.append([v, motor])
		super(v, motor)

func _make(x := 3300.0) -> Logged:
	var t := Node2D.new()
	t.position = Vector2(x + 200.0, FLOOR)
	root.add_child(t)
	var e := Logged.new()
	e.position = Vector2(x, FLOOR)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), t)
	e.spawn_shot = func(n: Node) -> void: root.add_child(n)
	e.set_physics_process(false)
	e.jp.set_physics_process(false)
	_run(e, 2)
	e.dust_at.clear()
	e.rumbles.clear()
	return e

func _run(e: EnemyGergoth, ticks: int) -> void:
	for i in ticks:
		e._physics_process(1.0 / 60.0)
		e.jp._physics_process(1.0 / 60.0)

func _smokes() -> Array:
	return root.get_children().filter(func(n: Node) -> bool: return n is FxSprite and not n.is_queued_for_deletion())

func _init() -> void:
	SePlayer.enabled = false
	_laser()
	_stomp()
	_fall()
	_slide()
	th.finish()

func _laser() -> void:
	var e := _make()
	e._enter(EnemyGergoth.S_LASER)
	var n := 0
	while e.sub < 2 and n < 600:
		_run(e, 1)
		n += 1
	var b := e._laser_beam
	var ok := b != null
	var moved := 0.0
	var p0 := b.position if ok else Vector2.ZERO
	for i in 60:
		var want := e._mouth() + e._head_axis() * 24.0   # pose before this update, as 0x82293218 reads it
		_run(e, 1)
		if not ok:
			break
		ok = b.position.distance_to(want) < 4.0 and b.dir.dot((e._laser_far - b.position).normalized()) > 0.999999
		moved = maxf(moved, b.position.distance_to(p0))
	th.check("laser: starts 24 px before the mouth and aims at the stored far point at every update of the recoil", ok and moved > 1.0, "moved %.1f" % moved)
	th.check("laser recoil: one dust cloud (10th update), beside joint 5", e.dust_at.size() == 1 and e.rumbles.is_empty(), str(e.dust_at))
	e.queue_free()

func _stomp() -> void:   # sub 4 -> 5: landing of the leap
	var e := _make()
	e._enter(EnemyGergoth.S_SHATTER)
	e.play(EnemyGergoth.A_SHATTER[2], false)
	e.sub = 4
	e.position.y = FLOOR - 40.0
	e.vel = Vector2(0.0, 60.0)
	e.dust_at.clear()
	e.rumbles.clear()
	var s0 := _smokes().size()
	var n := 0
	while e.sub == 4 and n < 300:
		_run(e, 1)
		n += 1
	var sm := _smokes().slice(s0)
	th.check("stomp: dust at the point, rumble (stomp, right motor) once", e.sub == 5 and e.dust_at.size() == 1 and e.rumbles == [[EnemyGergoth.STOMP_SHAKE, EnemyGergoth.Rumble.RIGHT]], "%s %s" % [e.dust_at, e.rumbles])
	th.check("stomp: two smoke puffs 32 px apart", sm.size() == 2 and absf(absf(sm[1].position.x - sm[0].position.x) - 32.0) < 0.01, str(sm.map(func(s): return s.position)))
	e.queue_free()

func _fall() -> void:   # state 13 sub 0 -> 1 at y 1968
	var e := _make()
	e.is_solid = func(_p: Vector2) -> bool: return false
	e._enter(EnemyGergoth.S_FALL)
	e.vel = Vector2(0.0, 300.0)   # the speed he carries out of the floor break
	e.position.y = EnemyGergoth.FALL_Y - 120.0
	e.dust_at.clear()
	e.rumbles.clear()
	var s0 := _smokes().size()
	var n := 0
	while e.sub == 0 and n < 300:
		_run(e, 1)
		n += 1
	var sm := _smokes().slice(s0)
	th.check("fall landing: one smoke puff, three dust clouds within (+-128, -64..0), one rumble", e.sub == 1 and sm.size() == 1 and e.dust_at.size() == 3
		and e.dust_at.all(func(d: Vector2) -> bool: return absf(d.x - e.position.x) <= 128.0 and d.y <= e.position.y and d.y >= e.position.y - 64.0)
		and e.rumbles == [[EnemyGergoth.STOMP_SHAKE, EnemyGergoth.Rumble.RIGHT]], "%d %s %s" % [sm.size(), e.dust_at, e.rumbles])
	e.queue_free()

func _slide() -> void:   # the back jump lands, crouch, slide
	var e := _make(3200.0)
	e._enter(EnemyGergoth.S_SLIDE)
	e.play(EnemyGergoth.A_RISE, false)
	e.sub = 1
	e._risen = true
	e.position.y = FLOOR - 40.0
	e.vel = Vector2(0.0, 60.0)
	e.dust_at.clear()
	e.rumbles.clear()
	var n := 0
	while e.sub == 1 and n < 300:
		_run(e, 1)
		n += 1
	th.check("slide: the landing of the back jump gives one dust cloud and the landing rumble", e.sub == 4 and e.dust_at.size() == 1 and e.rumbles == [[EnemyGergoth.LAND_SHAKE, EnemyGergoth.Rumble.RIGHT]], "%s %s" % [e.dust_at, e.rumbles])
	n = 0
	while e.sub == 4 and n < 300:
		_run(e, 1)
		n += 1
	th.check("slide: rumble at its start", e.rumbles.size() == 2 and e.rumbles[1] == [EnemyGergoth.SLIDE_SHAKE, EnemyGergoth.Rumble.RIGHT], str(e.rumbles))
	e.dust_at.clear()
	var anchored := 0
	var first_pass := 0
	var held := true
	while e.sub in [2, 5] and n < 900:
		if e.sub == 2: first_pass += 1
		elif e.jp.anim != EnemyGergoth.A_SLIDE[1] or not e.jp.finished: held = false
		if int(e.jp.sk.poses[e.jp.from_pose].anchor) == 2:
			anchored += 1
		_run(e, 1)
		n += 1
	# 0x82297470 cases 5 / 6: the slide anim runs once (request flags 0x40, no loop bit); at its end (53 ticks) the rumble (1.0, 1.0) and the last pose is held
	th.check("slide: rumble (1.0, 1.0) once, when the slide anim's only pass is over, then the last pose is held", e.rumbles.size() == 3 and e.rumbles[2] == [Vector2(1.0, 1.0), EnemyGergoth.Rumble.RIGHT] and absi(first_pass - 53) <= 2 and held, "%s after %d updates, held %s" % [e.rumbles, first_pass, held])
	th.check("slide: three dust clouds at every 10th update with joint 2 as anchor", anchored >= 10 and e.dust_at.size() == 3 * (anchored / 10), "%d updates, %d clouds" % [anchored, e.dust_at.size()])
	# stopped at the arena edge before that pass is over: +0xf3f4 is 0 again, so case 5 starts the slide anew every update; he stands up only after the pass
	e._enter(EnemyGergoth.S_SLIDE)
	e.position.x = 3520.0
	e.facing = 1
	e.play(EnemyGergoth.A_SLIDE[1], false)
	e.sub = 2
	var x0 := e.position.x
	_run(e, 20)
	th.check("slide against the edge: he stays in the slide until its pass is over", e.sub == 2 and absf(e.position.x - x0) < 0.5, "sub %d, x %.1f" % [e.sub, e.position.x])
	n = 0
	while e.sub == 2 and n < 60:
		_run(e, 1)
		n += 1
	_run(e, 1)
	th.check("  then stands up", e.sub == 3 and e.jp.anim == EnemyGergoth.A_SLIDE[2] and absi(n + 20 - 53) <= 3, "sub %d after %d" % [e.sub, n + 20])
	e.queue_free()
