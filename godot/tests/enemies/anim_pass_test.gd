# Headless test: godot --headless --path godot --script res://tests/enemies/anim_pass_test.gd
# Animations the original starts looped keep moving while a state waits for a timer, and the state goes on at a wrap (0x8225c688 bytes +0x49 / +0x4a): Brauner (0x8226e780, 0x82270168)
# and the Moldy Corpse's stand after the rise (0x8232f154).
extends SceneTree
var th := TestHarness.new(self)

class Target extends Node2D:
	var dead := false
	func target_point() -> Vector2: return position + Vector2(0, -20.5)
	func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))

func _init() -> void:
	create_timer(100.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _still(e: EnemyBase, cond: Callable, n: int) -> Array:   # [frames seen in the state, longest standstill]
	var last := ""
	var run := 0
	var most := 0
	var seen := 0
	for i in n:
		await physics_frame
		if not cond.call():
			if seen > 0: break
			continue
		seen += 1
		var now := "%s %d" % [e.spr.animation, e.spr.frame]
		run = run + 1 if now == last else 0
		last = now
		most = maxi(most, run)
	return [seen, most]

func _go() -> void:
	seed(3)
	var tg := Target.new()
	tg.position = Vector2(3400, 594)
	root.add_child(tg)
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [tg]
	m.setup("res://assets/enemies/brau00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/brau00/enemy.json")), tg, false)
	m._ensure_init()
	await physics_frame
	m._go(4)
	var r: Array = await _still(m, func(): return m.state == 4 and m.sub == 2, 200)
	th.check("ink (anim 9, two frames x 2 ticks) trembles for the whole second", r[0] > 50 and r[1] <= 4, str(r))
	r = await _still(m, func(): return m.state == 4 and m.sub == 3 and m.cur_anim() == 11, 200)
	th.check("anim 11 trembles while he waits 1.1 s", r[0] > 50 and r[1] <= 6, str(r))
	r = await _still(m, func(): return m.state == 4 and m.sub == 5 and m.cur_anim() == 17, 600)
	th.check("anim 17 goes on until the shot is over", r[0] > 20 and r[1] <= 7, str(r))
	m.hp = 0.0
	m._go(7)
	r = await _still(m, func(): return m.state == 7 and m.cur_anim() == 0x29, 600)
	th.check("the remains keep moving (anim 0x29, 112 ticks)", r[0] > 200 and r[1] <= 66, str(r))
	m.queue_free()
	var k := EnemyMoldyCorpse.new()
	k.position = Vector2(400, 100)
	root.add_child(k)
	tg.position = Vector2(560, 100)
	k.setup("res://assets/enemies/matan0", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/matan0/enemy.json")), tg)
	for i in 900:
		await physics_frame
		if k.state == EnemyMoldyCorpse.S_STAND: break
	tg.position = Vector2(2000, 100)
	var steps := {}
	for i in 240:
		await physics_frame
		if i > 90: steps[k.spr.frame] = true
	th.check("Moldy Corpse: the stand (anim 5) goes on while nobody is near", k.state == EnemyMoldyCorpse.S_STAND and steps.size() > 1, "%d %s" % [k.state, steps])
	k.queue_free()
	await _sniper(tg)
	await _succubus(tg)
	await _aliorumnas(tg)
	tg.queue_free()
	await physics_frame
	th.finish()

func _make(e: EnemyBase, id: String, at: Vector2, tg: Node2D) -> void:
	e.position = at
	root.add_child(e)
	e.setup("res://assets/enemies/" + id, JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/%s/enemy.json" % id)), tg)

func _sniper(tg: Node2D) -> void:   # Think 0x822ee1f8 / driver 0x822ed590: every start has loop = 1
	var e := EnemySniper.new()
	var ids := []
	e.on_sound = func(id: int, _p: Vector2) -> void: ids.append(id)
	e.spawn_shot = func(a) -> void: root.add_child(a)
	_make(e, "amala", tg.position + Vector2(-150, -120), tg)
	for i in 400:
		await physics_frame
		if e.state >= EnemySniper.S_MATERIALISE: break
	var y0 := e.position.y
	var r: Array = await _still(e, func(): return e.state == EnemySniper.S_MATERIALISE, 200)
	th.check("  and moves 2 - 0.03 px per frame, back to 2 at the pass end (about 104 px)", absf(absf(e.position.y - y0) - 103.0) < 5.0, str(e.position.y - y0))
	th.check("Sniper materialises for two passes of anim 3 (70 ticks)", r[0] >= 66 and r[0] <= 74, str(r))
	e._go(EnemySniper.S_SHOOT); e.bow_played = false; e.shot_fired = false
	e.play(2, true)
	r = await _still(e, func(): return e.state == EnemySniper.S_SHOOT and e.sub == 1, 200)
	th.check("Sniper moves in the second after the shot", r[0] > 50 and r[1] <= 4, str(r))
	e._go(EnemySniper.S_SPIN)
	r = await _still(e, func(): return e.state == EnemySniper.S_SPIN and e.sub == 2, 300)
	th.check("Sniper's burst pose (anim 5) keeps alternating", r[0] > 110 and r[1] <= 10, str(r))
	# exe angles are counter-clockwise (FACTS "Sprite angle handedness"): unmirrored he tilts +5 deg per frame (0x822efb50), so Godot's rotation is negative
	for mirrored in [false, true]:
		e.facing = -e.art_dir if mirrored else e.art_dir
		e._go(EnemySniper.S_AIM)
		for i in 7: await physics_frame
		th.check("Sniper turn, %s: tilts %s" % ["mirrored" if mirrored else "unmirrored", "clockwise" if mirrored else "counter-clockwise"], (e.spr.rotation > 0.2) if mirrored else (e.spr.rotation < -0.2), str(e.spr.rotation))
	e.spr.rotation = 0.0
	e.vel = Vector2.ZERO
	e.receive_hit(99999.0)
	await physics_frame
	await physics_frame
	var f0 := e.spr.frame
	for i in 12: await physics_frame
	th.check("Sniper's death spin is counter-clockwise unless he drifted left (0x822f0900)", e.spr.rotation < -0.5, str(e.spr.rotation))
	for i in 28: await physics_frame
	th.check("Sniper dies on the held first picture of anim 3", e.spr.animation == &"a003" and f0 == 0 and e.spr.frame == 0, "%s %d" % [e.spr.animation, e.spr.frame])
	e.queue_free()

func _succubus(tg: Node2D) -> void:   # 0x8234a314: anim 6 looped
	var e := EnemySuccubus.new()
	_make(e, "sakyu", tg.position + Vector2(-400, -20), tg)
	await physics_frame
	e._go(EnemySuccubus.KISS, 6)
	e.sub = 1
	e.held = null
	e.kisses = 99
	var r: Array = await _still(e, func(): return e.state == EnemySuccubus.KISS and e.sub == 1, 60)
	th.check("Succubus bites on for the whole hold", r[0] > 40 and r[1] <= 10, str(r))
	e.queue_free()

func _aliorumnas(tg: Node2D) -> void:   # state 4 sub 1 (0x82333194..0x82333230) lasts one frame; the spell object comes at anim tick > 25
	var e := EnemyAliorumnas.new()
	_make(e, "maze", tg.position + Vector2(-900, -400), tg)
	await physics_frame
	e.state = EnemyAliorumnas.S_CAST
	e.sub = 0
	e.spell = 0
	var n := 0
	while e.sigil == null and n < 200:
		await physics_frame
		n += 1
	th.check("Aliorumnas: the spell object comes about 26 ticks after the cast starts, wherever the player is", n >= 24 and n <= 32, str(n))
	e.queue_free()
