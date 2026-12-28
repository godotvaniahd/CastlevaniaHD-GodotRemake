# Headless test: godot --headless --path godot --script res://tests/enemies/boss_coop_target_test.gd
# Two or more players: five bosses choose their player themselves instead of following the nearest one (vt+0x48 of the exe classes; docs/ENEMY_AI.md
# "Bosses that choose their own player"), and Dracula's second form sends a pillar row into the side room at (700, 450). Real stages, real wiring.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void: _go.call_deferred()
func _go() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	await _boss("00_00", func(e): return e is EnemyGergoth, _gergoth)
	await _boss("00_01", func(e): return e is EnemyPuppet, _puppet)
	await _boss("00_05", func(e): return e is EnemyBrauner, _brauner)
	await _boss("00_08", func(e): return e is EnemyDracula, _dracula)
	await _boss("00_07", func(e): return e is EnemyDeath, _death)
	_absorbers()
	_reach()
	th.finish()

func _boss(stage: String, is_it: Callable, body: Callable) -> void:
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, stage, [{"char": 1, "color": 0}, {"char": 2, "color": 0}, {"char": 1, "color": 1}], 0, false)
	for i in 5: await physics_frame
	var e: EnemyBase = null
	for x: Node in l.objs.all_enemies():
		if is_it.call(x): e = x
	th.check("%s: the boss is there" % stage, e != null)
	paused = true
	if e != null:
		body.call(l.objs, e)
	paused = false
	host.free()
	await process_frame

## One retarget pass of the stage with player `near` next to him and the others 300 px away; returns the target's index.
func _pass(objs: StageObjects, e: EnemyBase, near: int) -> int:
	var ps: Array = objs.session.players
	for i in ps.size():
		ps[i].position = e.position + Vector2(20.0 if i == near else 300.0 + 10.0 * i, 0.0)
	objs._retarget()
	return ps.find(e.target)

func _alone(objs: StageObjects, e: EnemyBase) -> void:
	var keep: Array = e.touch_players
	e.touch_players = [keep[0]]
	th.check_eq("  alone in the session: the nearest player, every frame", [_pass(objs, e, 1), _pass(objs, e, 2)], [1, 2])
	e.touch_players = keep

func _gergoth(objs: StageObjects, e: EnemyGergoth) -> void:
	var ps: Array = objs.session.players
	e.target = ps[0]
	th.check_eq("Gergoth keeps his player although another one is nearer", _pass(objs, e, 2), 0)
	_alone(objs, e)
	var room: int = objs._room_at(e.position)
	var away := Vector2(-1, -1)
	for y in range(100, 3000, 64):
		for x in range(100, 5000, 64):
			if objs._room_at(Vector2(x, y - 16)) != room: away = Vector2(x, y); break
		if away.x >= 0: break
	ps[0].position = e.position + Vector2(30, 0)
	ps[1].position = away
	ps[2].position = e.position - Vector2(30, 0)
	var seen := {}
	for i in 60:
		e.retarget_t = 0.0
		e.retarget(0.01)
		seen[ps.find(e.target)] = true
	th.check("his pick: any player of his room, not the one elsewhere", seen.has(0) and seen.has(2) and not seen.has(1), str(seen))
	th.check("next pick after 5 to 10 s", e.retarget_t >= 5.0 and e.retarget_t <= 10.0, str(e.retarget_t))
	ps[2].dead = true
	seen = {}
	for i in 40:
		e.retarget_t = 0.0
		e.retarget(0.01)
		seen[ps.find(e.target)] = true
	th.check_eq("a dead player is left out while a living one is there", seen.keys(), [0])
	ps[2].dead = false
	objs.session.in_session_fn = func(id: int) -> bool: return id != 3   # player 3 left: his copy stays in the list, hidden
	seen = {}
	for i in 40:
		e.retarget_t = 0.0
		e.retarget(0.01)
		seen[ps.find(e.target)] = true
	th.check_eq("a player who left is never picked", seen.keys(), [0])
	objs.session.in_session_fn = func(id: int) -> bool: return id == 1
	th.check("only one left: the game counts as solo again", not e.in_coop() and e.accepts_target())
	objs.session.in_session_fn = Callable()

func _puppet(objs: StageObjects, e: EnemyPuppet) -> void:
	var ps: Array = objs.session.players
	e.target = ps[0]
	th.check_eq("Puppet Master keeps his player although another one is nearer", _pass(objs, e, 2), 0)
	_alone(objs, e)
	ps[0].hp = 90
	ps[1].hp = 15
	ps[2].hp = 80
	var n := [0, 0, 0]
	for i in 3000:
		e._pick_coop()
		n[ps.find(e.target)] += 1
	th.check("the one with the least HP in two of three picks, the others alike", n[1] > 1850 and n[1] < 2150 and n[0] > 400 and n[2] > 400, str(n))
	ps[1].dead = true
	n = [0, 0, 0]
	for i in 300:
		e._pick_coop()
		n[ps.find(e.target)] += 1
	th.check_eq("never a dead one", n[1], 0)
	ps[1].dead = false
	th.check_eq("pause between attacks: 1 to 2 s with several players, 2 to 3 s alone", [_pause(e), _alone_pause(e)], [[true, true], [true, true]])

func _pause(e: EnemyPuppet, add := 0.0) -> Array:   # [never below, never above]
	var lo := 99.0
	var hi := 0.0
	e.dying = false
	e.awake_fight = true
	for i in 200:
		e.state = EnemyPuppet.S_WAIT
		e.rdy = true
		e.pick = -1
		e.low_hp = false
		e.armed = true
		e.atk_iv = 0.0
		e.atk_t = 0.0
		e._chooser(0.01)
		lo = minf(lo, e.atk_iv)
		hi = maxf(hi, e.atk_iv)
	return [lo >= 1.0 + add and lo < 1.1 + add, hi <= 2.0 + add and hi > 1.9 + add]

func _alone_pause(e: EnemyPuppet) -> Array:
	var keep: Array = e.touch_players
	e.touch_players = [keep[0]]
	var r := _pause(e, 1.0)
	e.touch_players = keep
	return r

func _brauner(objs: StageObjects, e: EnemyBrauner) -> void:
	e.state = EnemyBrauner.S_WAIT
	th.check_eq("Brauner waiting: the nearest player", [_pass(objs, e, 1), _pass(objs, e, 2)], [1, 2])
	e.state = EnemyBrauner.S_HOVER
	th.check_eq("Brauner fighting: keeps him", [_pass(objs, e, 1), _pass(objs, e, 0)], [2, 2])
	_alone(objs, e)

func _dracula(objs: StageObjects, e: EnemyDracula) -> void:
	var f: DraculaForm2 = e.forms[1]
	var ps: Array = objs.session.players
	var made: Array = []
	f.spawn_shot = func(s: Node) -> void: made.append(s)
	var arena := Vector2(320, 440)
	for p: Node2D in ps: p.position = arena
	th.check("the point (700, 450) is a room of its own", objs._room_at(DraculaForm2.ROW_ROOM) != objs._room_at(arena), str(objs._room_at(DraculaForm2.ROW_ROOM), " ", objs._room_at(DraculaForm2.ROW_AT), " ", objs._room_at(arena)))
	f.row_t = 5.0
	for i in 320: f._row_clock(1.0 / 60.0)
	th.check("everybody in the arena: no pillar row", not f.latch_row)
	ps[2].position = Vector2(700, 460)
	f.row_t = 5.0
	var at := -1
	for i in 320:
		f._row_clock(1.0 / 60.0)
		if f.latch_row and at < 0: at = i
	th.check("a player in the side room: the row after 5 s", at >= 298 and at <= 301, str(at))
	f._aux()
	var c: Node = made[0] if not made.is_empty() else null
	th.check("one controller of type 3 at (620, 450), ATK x 1.25", made.size() == 1 and c is DraculaPillarCtl and c.type == 3 and c.base == Vector2(620, 450) and is_equal_approx(c.atk, f.atk * 1.25))
	if c == null:
		return
	made.clear()
	objs.add_child(c)
	for i in 70: c._physics_process(1.0 / 60.0)
	var xs := made.map(func(p: Node) -> float: return p.base_pt.x)
	th.check("pillars 40.5 px apart in there", xs.size() >= 2 and is_equal_approx(xs[1] - xs[0], 40.5), str(xs))
	for p: Node in made: p.free()
	f.latch_row = false
	f.players = [ps[2]]
	f.row_t = 5.0
	for i in 700: f._row_clock(1.0 / 60.0)
	th.check("alone: never", not f.latch_row)
	_dracula1(objs, e.forms[0], ps)

## Form 1's pillars: the points of all players of his room, and at least 1 s of wind-up.
func _dracula1(objs: StageObjects, f: DraculaForm1, ps: Array) -> void:
	f.players = ps
	ps[0].position = f.position + Vector2(40, 0)
	ps[1].position = f.position + Vector2(-60, 0)
	ps[2].position = Vector2(700, 460)
	f.state = DraculaForm1.S_PILLAR
	f.sub = 0
	f.busy = false
	f._s_pillar(1.0 / 60.0)
	f.busy = false
	var n := 0
	while not f.latch_pillar and n < 200:
		f._s_pillar(1.0 / 60.0)
		n += 1
	th.check("form 1 with three players: the pillars wait 1 s", n >= 59 and n <= 61, str(n))
	th.check_eq("and aim at both players of his room", f.pillar_stored, [ps[0].position, ps[1].position])
	f.latch_pillar = false
	f.players = [ps[0]]
	f.target = ps[0]
	f.sub = 0
	f._s_pillar(1.0 / 60.0)
	f.busy = false
	f._s_pillar(1.0 / 60.0)
	th.check("alone: at once, at the body middle", f.latch_pillar and f.pillar_stored == [ps[0].target_point()], str(f.pillar_stored))

func _death(objs: StageObjects, e: EnemyDeath) -> void:
	var ps: Array = objs.session.players
	e.home_room = objs._room_at(e.position)
	var away := Vector2(-1, -1)
	for x in range(100, 5000, 64):
		if objs._room_at(Vector2(x, e.position.y)) != e.home_room: away = Vector2(x, e.position.y); break
	for p: Node2D in ps: p.position = away
	e.tgt = ps[0]
	th.check("Death: nobody in his area", not e._target_in_room())
	ps[2].position = e.position
	th.check("any player there keeps him going, not only his target", e._target_in_room())
	e.players = [ps[0]]
	th.check("alone: his target decides", not e._target_in_room())
	e.players = ps

class A extends Node2D:
	var on := true
	func absorbs_glyphs() -> bool: return on

func _absorbers() -> void:
	var e := EnemyBase.new()
	var a := A.new()
	var b := A.new()
	a.position = Vector2(900, 0)
	b.position = Vector2(500, 0)
	e.target = a
	e.touch_players = [a]
	th.check("glyph alone: only within 400 px", e.glyph_absorber(Vector2.ZERO, null, 400.0) == null and e.glyph_absorber(Vector2(600, 0), null, 400.0) == a)
	e.touch_players = [a, b]
	th.check("with two: the nearest at any distance", e.glyph_absorber(Vector2.ZERO, null, 400.0) == b)
	th.check("who has it already keeps it", e.glyph_absorber(Vector2.ZERO, a, 400.0) == a)
	a.on = false
	th.check("until he lets go", e.glyph_absorber(Vector2.ZERO, a, 400.0) == b)
	a.free()
	b.free()
	e.free()

## Nova Skeleton / Persephone see a player only within 500 px, Aliorumnas notices within 250 x 200 and keeps within 500 x 200 (only with 2+ players).
func _reach() -> void:
	var a := A.new()
	var b := A.new()
	var e := EnemyBase.new()
	e.touch_players = [a, b]
	var got := []
	for x in [499.0, 501.0]:
		a.position = Vector2(x, 0)
		e.target = a
		e.drop_far_target(Vector2.ZERO)
		got.append(e.target == a)
	e.touch_players = [a]
	e.target = a
	e.drop_far_target(Vector2.ZERO)
	got.append(e.target == a)
	th.check_eq("target at 499 / 501 px with two players, 501 px alone", got, [true, false, true])
	e.free()
	var m := EnemyAliorumnas.new()
	m.touch_players = [a, b]
	got = []
	for q: Vector2 in [Vector2(260, 0), Vector2(240, 0), Vector2(490, 0), Vector2(490, 210), Vector2(490, 0)]:
		a.position = q
		m.target = a   # what the nearest-player pick writes before every update
		m._notice()
		got.append(m.target == a)
	th.check_eq("Aliorumnas: not at 260, at 240, still at 490, lost 210 px below, not again at 490", got, [false, true, true, false, false])
	m.free()
	a.free()
	b.free()
