# Headless test: godot --headless --path godot --script res://tests/enemies/witch_test.gd   (docs/enemies/majo.md, roadmap M4/03)
extends SceneTree
var th := TestHarness.new(self)
var _check_once_floor := false
const DIR := "res://assets/enemies/majo"

func _make(tgt: Node2D, pos: Vector2) -> EnemyWitch:
	var e := EnemyWitch.new()
	e.position = pos
	e.facing = 1
	e.is_solid = func(q: Vector2) -> bool: return q.y >= 300.0
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	e.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tgt)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, 300)
	root.add_child(target)
	var e := EnemyWitch.new()
	e.position = Vector2(1000, 200)
	e.facing = -1
	e.is_solid = func(q: Vector2) -> bool: return q.y >= 300.0
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	var shots: Array = []
	e.spawn_shot = func(s) -> void:
		shots.append(s)
		root.add_child(s)
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	await physics_frame
	await physics_frame
	th.check("HP from row 26 (23)", e.max_hp >= 23.0, str(e.max_hp))
	for i in 180: await physics_frame
	th.check("player far: idles in place", e.state == EnemyWitch.S_IDLE and e.position == Vector2(1000, 200))
	# broom sparkles (0x822e9a10): one per 0.1 s behind her (facing left: x + 16..24, y - 16..-4), each frees itself within 0.6 s
	var sp: Array = shots.filter(func(x): return is_instance_valid(x) and x is EnemyWitchSparkle)
	th.check("sparkle once the 0.1 s clock is passed (> 0.1: every 7th frame at 60 fps)", e.sparkles >= 24 and e.sparkles <= 27, str(e.sparkles))
	var live: Array = sp.filter(func(x): return is_instance_valid(x))
	th.check("sparkles free themselves (life 0.2..0.6 s)", live.size() >= 1 and live.size() <= 7, str(live.size()))
	var behind := true
	for x in live:
		var d: Vector2 = x.position - e.position
		if d.x < 15.0 or d.x > 25.0 or d.y < -16.5 or d.y > -3.5: behind = false
	th.check("sparkles behind her (facing left: right side, 4..16 px up)", behind)
	# player within 320: flies beside them, sometimes casts the orb
	target.position = Vector2(1200, 280)
	var moved := false
	var first_facing := 0
	var max_v := 0.0
	for i in 2400:
		await physics_frame
		if (e.state == EnemyWitch.S_MOVE or e.state == EnemyWitch.S_CAST) and not moved:
			moved = true
			first_facing = e.facing   # picked at the left of the player: faces right (not the goal side)
		max_v = maxf(max_v, e.vel.length())
		if e.casts >= 1 and e.state == EnemyWitch.S_IDLE: break
	th.check("aware: flies toward the player (speed <= 120)", moved and max_v > 79.0 and max_v <= 120.01, str(max_v))
	th.check("faces the player's side (left of the player: faces right)", first_facing == 1, str(first_facing))
	th.check("casts an Energy Flow orb", e.casts >= 1 and shots.any(func(s): return is_instance_valid(s) and s is EnemyEnergyFlow), str(e.casts))
	th.check("ends near the player (within 130 px: the goal is up to 60 px beside, 48 above)", e.position.distance_to(target.position) < 130.0, str(e.position))
	var orb: EnemyEnergyFlow = null
	for s in shots:
		if is_instance_valid(s) and s is EnemyEnergyFlow: orb = s
	th.check("orb hurts players: harmful, atk = witch ATK", orb != null and (orb.dead or orb.harmful) and orb.atk == e.atk)
	th.check("cast cue", e.sounds.has("VX_MAJO_TAME"))
	# hurt: wants a heal; heal zone on the floor below heals a hurt enemy inside it
	e.hp = 5.0
	e._on_hit_alive()
	var healed := false
	for i in 1200:
		await physics_frame
		if e.heals == 0 and not e.want_heal: e._on_hit_alive()   # rand(-10, 10) excludes 10: < 1 drops the wish (11 / 20)
		if e.heals >= 1 and e.hp > 5.0: healed = true; break
	th.check("after a hit: drops a Heal zone on the floor and is healed", healed, "%f heals %d" % [e.hp, e.heals])
	th.check("layer 5: drawn in front of the players (Init part vt+0xb0(5))", e.z_index == DrawOrder.FRONT, str(e.z_index))
	# death 0x822e9158: falls to the floor, slides along it at 80 px/s in her facing with SE 0xaf every 0.5..1 s, a wall 8 px ahead -> state 5
	e.facing = 1
	var wall_x := e.position.x + 200.0
	e.is_solid = func(q: Vector2) -> bool: return q.y >= 300.0 or q.x >= wall_x
	e.kill()
	var gone := false
	var landed_x := 0.0
	var slide_v := 0.0
	var frames := 0
	for i in 900:
		await physics_frame
		frames += 1
		if e.state == EnemyWitch.S_DEATH and e.sub == 1:
			if landed_x == 0.0: landed_x = e.position.x
			slide_v = maxf(slide_v, e.vel.x)
			_check_once_floor = absf(e.position.y - 300.0) < 1.0
		if e.removed: gone = true; break
	th.check("death: VX_MAJO_OUT + SE 0x7c on entry", e.sounds.has("VX_MAJO_OUT") and e.sounds.has(0x7c))
	th.check("death: lands, slides forward at 80 px/s on the floor", landed_x > 0.0 and is_equal_approx(slide_v, 80.0) and _check_once_floor, "%f %f" % [slide_v, e.position.y])
	th.check("death slide: SE 0xaf", e.sounds.has(0xaf))
	var n_sp := e.sparkles
	th.check("death: the wall 8 px ahead ends it (SE 0x7c again, removed)", gone and e.sounds.count(0x7c) == 2 and e.position.x >= wall_x - 9.0 and e.position.x < wall_x, "%s %d" % [str(e.position), e.sounds.count(0x7c)])
	th.check("no sparkles in the death anim", e.sparkles == n_sp)
	# no wall: the 10 s death clock ends it
	var w := _make(target, Vector2(3000, 200))
	await physics_frame
	w.kill()
	var n := 0
	while not w.removed and n < 1000:
		await physics_frame
		n += 1
	th.check("death: 10 s clock ends an endless slide", w.removed and n > 560 and n < 640, str(n))
	# target point: the aware check and the goal use +0x60 (the body centre), not the feet
	var tps := GDScript.new()
	tps.source_code = "extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -30)
"
	tps.reload()
	var tn: Node2D = tps.new()
	root.add_child(tn)
	var a := _make(tn, Vector2(6000, 200))
	await physics_frame
	tn.position = Vector2(6000, 200 - 300)   # feet 300 px away (inside 320), body centre 330 px (outside)
	a._update_aware()
	th.check("aware by the target point: body centre 330 px away -> not aware", not a.aware)
	tn.position = Vector2(6100, 200 + 315)   # feet 335 px away, body centre within 320
	a._update_aware()
	th.check("aware by the target point: body centre in range -> aware", a.aware)
	a._enter(EnemyWitch.S_MOVE)
	var gy: float = tn.position.y - 30.0 - a.goal.y
	th.check("goal 12..48 px above the target point (not the feet)", gy >= 12.0 and gy <= 48.0, str(gy))
	# stage path: add_child first (_ready), then setup (resets z_index), Init after: layer 5 kept
	var z := _make(target, Vector2(7000, 200))
	await physics_frame
	th.check("layer 5 kept in the stage path (add_child, then setup)", z.z_index == DrawOrder.FRONT, str(z.z_index))
	# heal zone lift (0x823c2d80): floor tile row 20 (y 320..335, floor bit 1); probes at y 200 + 7k; the first inside the tile is y 326 (row 6): lift -7 -> zone y 326 + 7 - 7
	var sh := StageHit.new()
	sh.w = 100
	sh.h = 40
	sh.data.resize(100 * 40 * 2)
	for tx in 100:
		sh.set_type(tx, 20, 1)
	var hw := _make(target, Vector2(100, 200))
	hw.hit = sh
	hw.sub = 0
	var before := root.get_child_count()
	hw._heal(0.0)
	var hz: CharlotteHeal = null
	for c in root.get_children():
		if c is CharlotteHeal: hz = c
	th.check("heal zone lifted to the floor surface (probe row + 7 + lift)", hz != null and hz.position == Vector2(100, 326), str(hz.position if hz else null))
	_check_heal_zone(target)
	th.finish()

class Hurt extends EnemyBase:
	func boxes() -> Array:
		return [Rect2(position - Vector2(2, 2), Vector2(4, 4))]

# MAJO-HEAL-1: 48 x 192 zone, tested on every frame of the hold (0.5..2.0 s), 30 HP flat once per target, the player too, x 2 on a petrified enemy.
func _check_heal_zone(target: Node2D) -> void:
	var w := _make(target, Vector2(100, 200))
	w.is_solid = func(q: Vector2) -> bool: return q.y >= 300.0
	var foes := []
	for at in [Vector2(20, -10), Vector2(0, -150), Vector2(-20, -60), Vector2(200, -10), Vector2(30, -10)]:
		var f := Hurt.new()
		root.add_child(f)
		f.set_physics_process(false)
		f.visible = true
		f.max_hp = 100.0
		f.hp = 10.0
		f.def = 40.0
		foes.append(f)
		f.set_meta("at", at)
	foes[1].petrified = true
	foes[2].hp = 90.0
	w.enemies_fn = func() -> Array: return foes
	var p := Player.new()
	p.use_script = true
	p.hit = StageHit.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.max_hp = 300.0
	p.hp = 250.0
	w.target = p
	w.sub = 0
	var z: CharlotteHeal = null
	w.spawn_shot = func(s: Node) -> void: root.add_child(s)
	var had: Array = root.get_children()
	w._heal(0.0)
	for c in root.get_children():
		if c is CharlotteHeal and not had.has(c): z = c
	z.set_physics_process(false)
	for f in foes:
		f.position = z.position + f.get_meta("at")
	p.position = z.position + Vector2(0, -20)
	for i in 28:
		z._physics_process(1.0 / 60.0)
	th.check("nothing before the hold", foes[0].hp == 10.0 and p.hp == 250.0, str(foes[0].hp))
	for i in 32:   # 1.0 s after the cast
		z._physics_process(1.0 / 60.0)
	th.check_eq("20 px beside +30, 150 px above +60 petrified, at the cap 100, outside 0", foes.map(func(f) -> float: return f.hp), [40.0, 70.0, 100.0, 10.0, 10.0])
	th.check_eq("the player in it gains 30", p.hp, 280.0)
	foes[4].position = z.position + Vector2(0, -10)
	for i in 100:
		if is_instance_valid(z) and not z.dead:
			z._physics_process(1.0 / 60.0)
	th.check_eq("one that enters late is healed once, the others not again", [foes[4].hp, foes[0].hp, p.hp], [40.0, 40.0, 280.0])
	for f in foes: f.queue_free()
	p.queue_free()
	w.queue_free()
