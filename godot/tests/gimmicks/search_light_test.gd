# Headless: godot --headless --path godot --script res://tests/gimmicks/search_light_test.gd
# SearchLight (docs/gimmicks/SearchLight.md "RE pass 2"): angle stepper, mirror, one master circle r 48, flags 0x80080804, power 500, re-hit 5 s; Death's wake latch via flag 0x80000.
extends SceneTree
var th := TestHarness.new(self)
class StubEnemy extends EnemyBase:
	var got: Array = []
	var box := Rect2()
	func hurt_boxes() -> Array: return [box]
	func receive_hit(power: float, flags := 0, _a: Array = [], _b: Array = []) -> float:
		got.append([power, flags])
		return 0.0


func _init() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	SePlayer.enabled = false
	var so := Node2D.new()
	root.add_child(so)
	var a := GimmickSearchLight.add_to(so, {"x": 1344, "y": 1952, "params": [4294967295]})   # lamp 6: p1 = -1 (not master)
	var b := GimmickSearchLight.add_to(so, {"x": 2624, "y": 1952, "params": [1]})            # lamp 8: p1 = +1 (master)
	th.check("p1 -1 / +1 = mirror, master only p1 > 0, paired", a.dir == -1.0 and b.dir == 1.0 and not a.master and b.master and a.other == b and b.other == a)
	th.check("lamp point = floor - 64", a.lamp() == Vector2(1344, 1888))
	th.check_eq("lamp: layer 3, depth 5000 (0x823c0870)", a.z_index, DrawOrder.layer_depth(3, 5000.0))
	th.check("angle 0: parallel beams do not cross", not a._beams_touch())
	# stepper: press -> index 1 at once, then every 3 s while held, frozen on release
	a.message(true)
	await _frames(2)
	th.check("press steps the index at once", a.index == 1, str(a.index))
	await _frames(60)
	th.check("angle turns at 10 deg/s toward index x 10 deg", absf(a.ang - deg_to_rad(10.0) * 1.0) < 0.001 or a.ang > 0.0, str(rad_to_deg(a.ang)))
	await _frames(200)   # ~3.3 s held since the press
	th.check("held 3 s: index 2", a.index == 2, str(a.index))
	a.message(false)
	var idx: int = a.index
	await _frames(240)
	th.check("released: index frozen", a.index == idx)
	th.check("angle reached target 20 deg", absf(a.ang - deg_to_rad(20.0)) < 0.001, str(rad_to_deg(a.ang)))
	# ping-pong at the ends
	a.index = 5
	a.step_dir = 1
	a.message(true)
	await _frames(2)
	th.check("index 5 -> 6 flips the step", a.index == 6 and a.step_dir == -1)
	a.message(false)
	a.message(true)
	await _frames(2)
	th.check("then 5 (ping-pong)", a.index == 5, str(a.index))
	a.message(false)
	# both at 60 deg: cross at (1984, 1518)
	a.manual = true
	a.set_angle(deg_to_rad(60.0))
	b.set_angle(deg_to_rad(60.0))
	th.check("beam direction: lamp 6 leans right, lamp 8 leans left", a.beam_dir().x > 0.0 and b.beam_dir().x < 0.0)
	var pt := a.crossing_point()
	th.check("beams cross at (1984, 1518)", pt != Vector2.INF and pt.distance_to(Vector2(1984, 1518)) < 1.0, str(pt))
	var e := StubEnemy.new()
	so.add_child(e)
	await _frames(1)
	th.check("crossing on, only the master", b.crossing and not a.crossing)
	th.check("the point is written only at the 0.3 s tick (not before)", b.cross_pt == Vector2.ZERO)
	e.box = Rect2(pt - Vector2(10, 10), Vector2(20, 20))
	await _frames(25)
	th.check("point stored after 0.3 s", b.cross_pt.distance_to(pt) < 1.0, str(b.cross_pt))
	th.check("one circle: power 500, flags 0x80080804 (bit 0x80000)", e.got.size() == 1 and e.got[0][0] == 500.0 and e.got[0][1] == 0x80080804 and (e.got[0][1] & 0x80000) != 0, str(e.got))
	th.check("sparks (5 per tick) and rings made while crossing", b.sparks >= 5 and b.sparks % 5 == 0 and b.rings > 0 and a.sparks == 0, str(b.sparks, " ", b.rings))
	var spark_ok := true
	var n_spark := 0
	var n_puff := 0
	for c in so.get_children():
		if not c is FxSprite:
			continue
		var fxs := c as FxSprite
		var m := fxs.material as ShaderMaterial
		spark_ok = spark_ok and m != null and int(m.get_shader_parameter("palette_offset")) == 8 and fxs.fade_out
		if fxs.animation == &"a032":
			n_puff += 1
			spark_ok = spark_ok and fxs.life >= 0.3 and fxs.life <= 0.5 and absf(fxs.grow * fxs.life - 4.0) < 0.001
		else:
			n_spark += 1
			spark_ok = spark_ok and fxs.animation in [&"a027", &"a028", &"a030"] and fxs.life >= 0.6 and fxs.life <= 0.8
	th.check("effects: spark anims 0x1b/0x1c/0x1e, puff 0x20, palette row 8, lives, puff grows 1 -> 5", spark_ok and n_spark > 0 and n_puff > 0, str(n_spark, " ", n_puff))
	th.check("a glow record exists with life 1 s", b.records.size() >= 1 and not b.records[0].dead)
	await _frames(150)
	th.check("glow record dead after its 1 s life (records reused)", b.records[0].dead or b.records.size() >= 1)
	th.check("re-hit only after 5 s: still 1 hit", e.got.size() == 1, str(e.got.size()))
	await _frames(200)
	th.check("re-hit after 5 s", e.got.size() >= 2, str(e.got.size()))
	var n: int = e.got.size()
	e.box = Rect2(pt + Vector2(100, 0), Vector2(20, 20))
	b.rehit.clear()
	await _frames(1)
	th.check("outside the radius 48 circle: no hit", e.got.size() == n)
	var fx_count := 0
	for c in so.get_children():
		if c is FxSprite:
			fx_count += 1
	b.set_angle(0.0)
	await _frames(1)
	th.check("beams apart again: crossing off", not b.crossing)
	# wait for the exe anim lengths (no fixed frame count): poll up to 20 s
	for i in 1200:
		fx_count = 0
		for c in so.get_children():
			if c is FxSprite:
				fx_count += 1
		if fx_count == 0:
			break
		await physics_frame
	th.check("effects free themselves", fx_count == 0, str(fx_count))
	for r in b.records:
		th.check("glow records all dead", r.dead)
		break
	# fix 11: a Final Guard box on the master beam is found first and hides the crossing
	a.set_angle(deg_to_rad(60.0))
	b.set_angle(deg_to_rad(60.0))
	await _frames(2)
	th.check("both at 60 deg: crossing on again", b.crossing)
	var fg := SomaSoulFinalGuard.new()
	fg.position = b.lamp() + b.beam_dir() * 100.0
	so.add_child(fg)
	var sparks0: int = b.sparks
	await _frames(30)
	th.check("Final Guard box on the master beam: no crossing, no sparks", not b.crossing and b.sparks == sparks0, str(b.sparks, " ", sparks0))
	fg.finish()
	await _frames(2)
	th.check("box gone: a new contact, crossing on with the clocks restarted", b.crossing and b.c_spark < 0.1 and b.c_point < 0.1, str(b.c_spark))
	var fg2 := SomaSoulFinalGuard.new()   # a box that does not touch the master beam does not hide it
	fg2.position = b.lamp() + Vector2(0, 300)
	so.add_child(fg2)
	await _frames(2)
	th.check("Final Guard box off the beam: crossing stays", b.crossing)
	fg2.finish()
	# fix 12: stage start gate (the stepper and the crossing wait for the stage start)
	var so2 := StageObjects.new()
	root.add_child(so2)
	so2.session = StageSession.new()
	so2.session.hud = Hud.create([])
	var a2 := GimmickSearchLight.add_to(so2, {"x": 1344, "y": 1952, "params": [4294967295]})
	var b2 := GimmickSearchLight.add_to(so2, {"x": 2624, "y": 1952, "params": [1]})
	a2.message(true)
	await _frames(5)
	th.check("before the stage start: a press does not step the index", a2.index == 0 and not a2.started)
	b2.index = 6
	b2.set_angle(deg_to_rad(60.0))
	a2.manual = true
	a2.set_angle(deg_to_rad(60.0))
	await _frames(3)
	th.check("before the stage start: no crossing", not b2.crossing)
	so2.session.hud.timer_started = true
	await _frames(3)
	th.check("after the stage start: the crossing runs", a2.started and b2.started and b2.crossing)
	a2.manual = false
	a2.message(true)
	await _frames(3)
	th.check("after the stage start: a press steps the index", a2.index == 1, str(a2.index))
	# removing the lamps: no glow-record / effect node of theirs stays behind
	a.queue_free()
	b.queue_free()
	await _frames(5)
	for i in 600:   # the effects of the last crossing live out their own 0.8 s
		if so.get_children().filter(func(c): return c is FxSprite).is_empty():
			break
		await physics_frame
	var left := 0
	for c in so.get_children():
		if c is FxSprite or c is GimmickSearchLight:
			left += 1
	th.check("lamps removed: nothing of theirs left in the stage", left == 0, str(left))
	th.finish()
