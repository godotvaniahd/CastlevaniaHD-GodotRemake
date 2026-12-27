# Headless test: godot --headless --path godot --script res://tests/enemies/buer_exe_test.gd   (docs/enemies/buer.md, roadmap M4/04)
# Exe values of Buer ("buer"): roll 30 px/s, trigger (player ahead < 128), accelerate to 120, fast 3 s, brake to 30, wall reversal + sparks, flames, hit halves
# speed / spin, death roll + flames out one by one + fade, and the effects freeing themselves when the owner is removed.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 400.0
const FEET := 22.0
const DT := 1.0 / 60.0

var wall_x := 1e9
func _solid(p: Vector2) -> bool:
	return p.y >= FLOOR or p.x >= wall_x

const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
"""

func _make(target: Node2D, x: float, face := 1, par: Node = null) -> EnemyBuer:
	var m := EnemyBuer.new()
	m.position = Vector2(x, FLOOR - FEET)
	m.facing = face
	m.is_solid = _solid
	m.staged = true
	(par if par != null else root).add_child(m)
	m.setup("res://assets/enemies/buer", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/buer/enemy.json")), target)
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(3000, FLOOR)
	root.add_child(p)

	var m := _make(p, 1000, 1)
	await _frames(2)
	th.check("flag 1: rolls right (dir +1), state 0 waits 1..4 s", m.dir == 1.0 and m.state == EnemyBuer.S_WAIT and m.wait > 0.0 and m.wait <= 4.0, str(m.dir, " ", m.state, " ", m.wait))
	th.check("hp 23 from EnemyParam", is_equal_approx(m.max_hp, m.max_hp) and m.stats.record.o06 == 23, str(m.stats.record.o06))
	th.check("one 36 x 36 box = hurt + contact", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 1 and m.hurt_boxes()[0].size == Vector2(36, 36) and is_equal_approx(m.hurt_boxes()[0].get_center().y, m.position.y), str(m.hurt_boxes()))
	var fr: Array = m.sf.get_meta("frames")
	var nb := 0
	for i in range(1, fr.size()):
		nb += fr[i].boxes.size()
	th.check("rule 9: no other frame has a box (flames, sparks, death part cannot be hit): nothing breakable", nb == 0, str(nb))
	th.check("centre 22 above the floor (first-frame drop probe)", is_equal_approx(m.position.y + FEET, FLOOR), str(m.position))
	var l := _make(p, 1400, -1)
	await _frames(2)
	th.check("flag 0: dir -1", l.dir == -1.0)
	l.queue_free()
	var go := await _until(func(): return m.state == EnemyBuer.S_ROLL, 300)
	th.check("after the wait: state 1, vel.x 30, speed 30", go and is_equal_approx(m.vel.x, 30.0) and m.speed == 30.0 and m.roll_on, str(m.vel))
	var a0 := m.angle
	await _frames(30)
	th.check("spin -2 rad/s x dir: angle decreases by about 1 per 30 updates", absf((m.angle - a0) - (-1.0)) < 0.06, str(m.angle - a0))
	th.check("five flames on a 16 px circle", m.rec.size() == 5 and absf(m.rec[0].pos.distance_to(m.position) - 16.0) < 1.0 and absf(m.rec[3].pos.distance_to(m.position) - 16.0) < 1.0)
	th.check("flame tilt = pi x 0.25 x 30 / 120 at speed 30", is_equal_approx(m.rec[0].rot, PI * 0.0625), str(m.rec[0].rot))

	# trigger: ahead and < 128 px
	p.position = m.position + Vector2(-100, 20.5)   # behind: no trigger
	await _frames(3)
	th.check("player behind: no trigger", m.state == EnemyBuer.S_ROLL)
	p.position = m.position + Vector2(200, 20.5)    # ahead but far
	await _frames(3)
	th.check("player ahead 200 px: no trigger", m.state == EnemyBuer.S_ROLL)
	p.position = m.position + Vector2(100, 20.5)
	await _frames(2)
	th.check("player ahead 100 px: state 2, spark part shown mirrored, roll SE", m.state == EnemyBuer.S_ACCEL and m.hib.visible and m.hib_mirror and "SE_EN_BUEL_KOROGARU" in SePlayer.played, str(m.state, " ", SePlayer.played))
	p.position = Vector2(3000, FLOOR)
	var fast := await _until(func(): return m.state == EnemyBuer.S_FAST, 120)
	th.check("accelerates 30 -> 120, spin 6, vel.x 120", fast and is_equal_approx(m.speed, 120.0) and is_equal_approx(m.spin, 6.0) and is_equal_approx(m.vel.x, 120.0), str(m.speed, " ", m.spin))
	var n := 0
	while m.state == EnemyBuer.S_FAST and n < 400:
		await physics_frame
		n += 1
	th.check("fast roll lasts 3 s then brakes", n >= 178 and n <= 184 and m.state == EnemyBuer.S_BRAKE and not m.hib.visible, str(n))
	var back := await _until(func(): return m.state == EnemyBuer.S_ROLL, 400)
	th.check("brakes back to state 1: speed 30, spin 2", back and m.speed == 30.0 and m.spin == 2.0, str(m.speed, " ", m.spin))

	# hit while fast: speed / spin halved, timer 0
	m.state = EnemyBuer.S_FAST
	m.speed = 120.0
	m.spin = 6.0
	m.t = 0.7
	m.receive_hit(1.0)
	th.check("damaged but alive: speed, spin x 0.5, timer 0", is_equal_approx(m.speed, 60.0) and is_equal_approx(m.spin, 3.0) and m.t == 0.0 and m.hp > 0.0, str(m.speed, " ", m.spin, " ", m.hp))
	m.state = EnemyBuer.S_ROLL
	m.speed = 30.0
	m.spin = 2.0

	# wall: reverses, ten sparks, SE_HIT_NN
	var par := Node2D.new()
	root.add_child(par)
	var w := _make(p, 1000, 1, par)
	await _frames(3)
	w.state = EnemyBuer.S_ROLL
	w.roll_on = true
	w.vel.x = 30.0
	wall_x = w.position.x + 20.0
	var rev := await _until(func(): return w.dir == -1.0, 120)
	th.check("wall ahead: dir flips and vel.x negates", rev and w.vel.x < 0.0, str(w.dir, " ", w.vel))
	th.check("10 sparks + SE_HIT_NN", "SE_HIT_NN" in SePlayer.played and par.get_children().filter(func(c): return c is BuerSpark).size() >= 10, str(par.get_child_count()))
	# PS3-buer-2: one layer roll per emitter call (rand(0, 10) = 0..9, > 4 -> layer 2 else 5): both strips of a call share it, both layers occur (about half)
	for c in par.get_children():
		if c is BuerSpark: c.free()
	var lay_front := DrawOrder.layer_depth(5, 65535.0)
	var lay_back := DrawOrder.layer_depth(2, 65535.0)
	var n_back := 0
	var shared := true
	for i in 200:
		w._spark(Vector2.ZERO, Vector2(1, -1))
		var ss: Array = par.get_children().filter(func(c): return c is BuerSpark)
		shared = shared and ss.size() == 2 and ss[0].z_index == ss[1].z_index and (ss[0].z_index == lay_front or ss[0].z_index == lay_back)
		n_back += 1 if ss[0].z_index == lay_back else 0
		for s in ss: s.free()
	th.check("spark layers: the two strips of a call share one layer", shared)
	th.check("spark layers: about half the calls are in layer 2 (behind), the rest layer 5", n_back > 70 and n_back < 130, str(n_back))
	# PS3-buer-1: the flame puff = p_com00 anim 4, palette row 2, additive, layer 5
	w._puff(Vector2(5, 5))
	var pf: Array = par.get_children().filter(func(c): return c is FxSprite)
	var pm: ShaderMaterial = pf[0].material if pf.size() == 1 else null
	th.check("flame puff: anim 4, additive shader, palette row 2, layer 5", pm != null and pf[0].animation == &"a004" and pm.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD] and int(pm.get_shader_parameter("palette_offset")) == 2 and pf[0].z_index == DrawOrder.layer_depth(5, 0.0), str(pf.size()))
	for f in pf: f.free()
	wall_x = 1e9
	w.queue_free()
	await _frames(1)

	# death: roll to a stop, flames out at 0.1 / 0.3 / 0.6 / 1.0 / 1.5 s (timer reset each time), fade 45 / s, removed once alpha 0
	var d := _make(p, 1000, 1, par)
	await _frames(3)
	d.state = EnemyBuer.S_ROLL
	d.roll_on = true
	d.speed = 30.0
	d.vel.x = 30.0
	d.kill()
	th.check("death: state 5, body hidden, die anim shown, no boxes", d.state == EnemyBuer.S_DEATH and not d.body.visible and d.die.visible and d.hurt_boxes().is_empty())
	var outs := []
	var gone := false
	var x0 := d.position.x
	for i in 600:
		await physics_frame
		var k := 0
		for r in d.rec:
			if not r.on: k += 1
		if k > outs.size(): outs.append(i + 1)
		if d.removed:
			gone = true
			n = i + 1
			break
	th.check("flames out one by one", outs.size() == 5, str(outs))
	th.check("first flame about 0.1 s, last about 1.5 s after the start", outs.size() == 5 and outs[0] >= 6 and outs[0] <= 8 and outs[4] >= 88 and outs[4] <= 96, str(outs))
	th.check("rolled on and stopped", d.stopped and d.position.x > x0 + 5.0 and d.vel == Vector2.ZERO, str(d.position.x - x0))
	th.check("removed after alpha reaches 0 (about 5.7 s)", gone and n >= 330 and n <= 350, str(n))
	th.check("fire puffs + SE_EN_FIRE_OUT x5", SePlayer.played.count("SE_EN_FIRE_OUT") >= 5, str(SePlayer.played.count("SE_EN_FIRE_OUT")))

	# effects belong to the stage: freeing the owner mid-effect must not leave anything behind
	var d2 := _make(p, 1200, -1, par)
	await _frames(3)
	d2.roll_on = true
	d2.state = EnemyBuer.S_ROLL
	d2.vel.x = -30.0
	d2.kill()
	await _frames(25)
	d2.queue_free()
	await _frames(1)
	var left := par.get_children().filter(func(c): return not (c is EnemyBuer))
	var guard := 0
	while left.size() > 0 and guard < 200:
		await physics_frame
		guard += 1
		left = par.get_children().filter(func(c): return not (c is EnemyBuer) and is_instance_valid(c))
	th.check("5 s after the owner left nothing remains on the stage", left.size() == 0, str(left.map(func(c): return c.get_class())))
	# Draw 0x822cb098: ball, spark flare, wreck, then the five flames on top (equal depths: the later draw wins)
	var bo := EnemyBuer.new()
	root.add_child(bo)
	bo.set_physics_process(false)
	bo.setup("res://assets/enemies/buer", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/buer/enemy.json")), null)
	th.check("the flames are drawn over the wreck and the spark flare", bo.flame_nodes.all(func(f: Dictionary) -> bool: return f.node.get_index() > bo.die.get_index() and f.node.get_index() > bo.hib.get_index()) and bo.die.get_index() > bo.body.get_index())
	bo.free()
	th.finish()
