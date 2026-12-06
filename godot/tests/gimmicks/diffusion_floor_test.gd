# Headless: godot --headless --path godot --script res://tests/gimmicks/diffusion_floor_test.gd
# diffusionFloor (docs/gimmicks/diffusionFloor.md): zones from the five-word records, strength table, burst counts, 0.5 s cooldown / 20 px re-arm, particle life,
# bounce kinds, slope surface angles, objects free with their node.
extends SceneTree
var th := TestHarness.new(self)
class StubSo extends Node2D:
	var hit: StageHit = null
	var players: Array = []
class StubPlayer2 extends Node2D:
	var dead := false
	var exe_state := 1
	var exe_prev_state := 0
	var exe_req_state := 0
class StubPlayer extends Node2D:
	var dead := false
	var st := 1


func _init() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	SePlayer.enabled = false
	var so := StubSo.new()
	root.add_child(so)
	var pl := StubPlayer.new()
	so.add_child(pl)
	so.players = [pl]
	var o := {"params": [0, 576, 1953, 648, 2048, 1, 3260, 1820, 3325, 1856, 2, 1000, 1000, 1100, 1100, 3, 2000, 1000, 2100, 1100]}
	var g := GimmickDiffusionFloor.add_to(so, o)
	g.state_fn = func(p): return p.st
	th.check("four zones, kind 3 kept", g.zones.size() == 4 and g.zones[3].kind == 3)
	th.check("zone rect from the corners", g.zones[0].rect == Rect2(576, 1953, 72, 95))
	th.check("layer 3 depth 5000: behind enemies and players", g.z_index == DrawOrder.layer_depth(3, 5000.0) and g.z_index < DrawOrder.ENEMY)
	th.check("groups: kind 0 maobj0, 1 bijou0, 2 / 3 laaob", GimmickDiffusionFloor.group_of(0) == 0 and GimmickDiffusionFloor.group_of(1) == 2 and GimmickDiffusionFloor.group_of(2) == 1 and GimmickDiffusionFloor.group_of(3) == 1)
	th.check("140 sprites per used group", g.pools[0].size() == 140 and g.pools[1].size() == 140 and g.pools[2].size() == 140)
	var S := GimmickDiffusionFloor
	th.check("strength table", S.strength_of(2) == 1 and S.strength_of(0x15) == 1 and S.strength_of(3) == 2 and S.strength_of(5) == 2 and S.strength_of(6) == 3 and S.strength_of(10) == 3 and S.strength_of(0x11) == 3 and S.strength_of(0x12) == 4 and S.strength_of(0x13) == 5 and S.strength_of(0x14) == 5 and S.strength_of(1) == 0 and S.strength_of(0xb) == 0)
	pl.position = Vector2(100, 100)
	pl.st = 0x13
	await _frames(3)
	th.check("outside every zone: no burst", g.bursts == 0)
	pl.position = Vector2(600, 2000)
	pl.st = 1
	await _frames(3)
	th.check("idle (strength 0) in a zone: no burst", g.bursts == 0)
	var lo := {1: 99, 2: 99, 3: 99, 5: 99}
	var hi := {1: 0, 2: 0, 3: 0, 5: 0}
	for s in [1, 2, 3, 5]:
		for i in 300:
			var c: int = g._count(0, s)
			lo[s] = mini(lo[s], c)
			hi[s] = maxi(hi[s], c)
	th.check("kind 0 counts: s1 0..1, s2 1..2, s3 2..4, s5 13..20", lo[1] == 0 and hi[1] == 1 and lo[2] == 1 and hi[2] == 2 and lo[3] == 2 and hi[3] == 4 and lo[5] == 13 and hi[5] == 20, str([lo, hi]))
	pl.st = 0x13
	await _frames(1)
	th.check("landing 0x13 in the kind 0 zone: 13..20 particles in group 0 only", g.bursts == 1 and g.spawned >= 13 and g.spawned <= 20 and g.pools[1].filter(func(p): return p.active).is_empty(), str(g.spawned))
	await _frames(10)
	th.check("same state, cooldown: no second burst", g.bursts == 1)
	pl.st = 1
	await _frames(3)
	pl.st = 0x13
	await _frames(1)
	th.check("state cleared but cooldown running and player near: still one burst", g.bursts == 1)
	pl.position = Vector2(625, 2000)
	await _frames(2)
	th.check("player > 20 px away: cooldown zeroed, burst again", g.bursts == 2, str(g.bursts))
	var lives := 0.0
	for p in g.pools[0]:
		if p.active:
			lives = maxf(lives, p.life)
	th.check("kind 0 life 0.8..1.5 s", lives >= 0.8 and lives <= 1.51, str(lives))
	pl.st = 1
	await _frames(130)
	th.check("particles free themselves", g.live_count() == 0, str(g.live_count()))
	var p: Dictionary = g.pools[1][0]
	g._start(p, 2, 5, 2050, 1050)
	th.check("kind 2 s5: bounce 0.4, v 29..39, life 0.7..1.3", p.bounce == 0.4 and p.v >= 29.0 and p.v <= 39.01 and p.life >= 0.7 and p.life <= 1.31, str([p.v, p.life]))
	g._start(p, 3, 5, 2050, 1050)
	th.check("kind 3 s5: bounce 0.6, v 31..51", p.bounce == 0.6 and p.v >= 31.0 and p.v <= 51.01, str(p.v))
	p.active = false
	th.check("slope 0x45: 135 under the surface, none above", S._slope_surface(0x45, 10, 5) == 135.0 and S._slope_surface(0x45, 5, 10) == -1.0)
	th.check("slope 0x41 = 45", S._slope_surface(0x41, 4, 8) == 45.0 and S._slope_surface(0x41, 10, 8) == -1.0)
	th.check("slopes 0xa5 / 0x85 112.5, 0xf5 caught by the 0x45 test first (exe order 0x8238e930, 135), 0xa1 / 0x81 67.5, 0xf1 / 0xc1 end in the 0x41 test = 45 (the 78.75 branch is unreachable in the exe order)", S._slope_surface(0xa5, 10, 2) == 112.5 and S._slope_surface(0x85, 4, 9) == 112.5 and S._slope_surface(0xf5, 12, 2) == 135.0 and S._slope_surface(0xa1, 4, 5) == 67.5 and S._slope_surface(0x81, 4, 5) == 67.5 and S._slope_surface(0xf1, 0, 3) == 45.0 and S._slope_surface(0xc1, 0, 3) == 45.0)
	var h := StageHit.new()
	h.w = 200
	h.h = 200
	h.data.resize(200 * 200 * 2)
	for tx in 200:
		h.data[(125 * 200 + tx) * 2 + 1] = 3
	g.hit = h
	var bp: Dictionary = g.pools[1][1]
	g._start(bp, 2, 3, 2050, 1995)
	bp.a = 270.0
	bp.v = 20.0
	bp.k = 6.0
	bp.life = 5.0
	bp.bounce = 0.4
	var bounced := false
	for i in 60:
		g._step_bounce(bp, 1.0 / 60.0)
		if bp.v < 20.0:
			bounced = true
			break
	th.check("a particle falling onto the solid row bounces: v x 0.4, t reset", bounced and absf(bp.v - 8.0) < 0.01 and bp.t == 0.0, str([bp.v, bp.a]))
	bp.active = false
	var n_before := so.get_child_count()
	g.queue_free()
	await _frames(2)
	th.check("object removed with its layers", so.get_child_count() == n_before - 1)
	# pass 2: Player.exe_state / exe_prev_state (vt+0x3c0 / vt+0x3c4) and strength 3 for idle straight from the jump state 0xb
	th.check("strength: s 1 with request 0xb = 3, s 1 otherwise 0", S.strength_of(1, 0xb) == 3 and S.strength_of(1, 0) == 0 and S.strength_of(1, 3) == 0)
	var pp := Player.new()
	pp.process_mode = Node.PROCESS_MODE_DISABLED
	pp.use_script = true
	root.add_child(pp)
	pp.on_ground = true
	pp.facing = 1
	var dt := 1.0 / 60.0
	pp._track_exe_state(dt)
	th.check("idle = state 1", pp.exe_state == 1)
	pp.moving = true
	pp.walk_dir = 1
	pp.script_in = Vector3(1, 0, 0)
	pp._track_exe_state(dt)
	th.check("walk input queues a transition without entering inline", pp.exe_state == 1 and pp._turn_request == 2)
	pp._track_exe_state(dt)
	th.check("walk pressed from idle = walk start 2 (prev 1)", pp.exe_state == 2 and pp.exe_prev_state == 1, str([pp.exe_state, pp.exe_prev_state]))
	for i in 20:
		pp._body.begin_frame(); pp._track_exe_state(dt); pp._body.end_frame(dt); pp._turn_animation_end()
	th.check("walk start lasts the OPD 2 length, still 2 after 0.33 s", pp.exe_state == 2)
	for i in 20:
		pp._body.begin_frame(); pp._track_exe_state(dt); pp._body.end_frame(dt); pp._turn_animation_end()
	th.check("then walk 3", pp.exe_state == 3 and pp.exe_prev_state == 2)
	pp.moving = false
	pp.walk_dir = 0
	pp.script_in = Vector3.ZERO
	pp.on_ground = false
	pp.air = Player.Air.RISE
	pp._track_exe_state(dt)
	th.check("rising = 0xb", pp.exe_state == 0xb)
	pp.on_ground = true
	pp.air = Player.Air.NONE
	pp._track_exe_state(dt)
	th.check("idle straight from 0xb: state 1 with previous 0xb, no request = strength 0", pp.exe_state == 1 and pp.exe_prev_state == 0xb and S.strength_of(pp.exe_state, pp.exe_req_state) == 0)
	pp.land = 0x11
	pp._track_exe_state(dt)
	pp.land = 0
	pp.moving = true
	pp.walk_dir = 1
	pp.script_in = Vector3(1, 0, 0)
	pp._track_exe_state(dt)
	th.check("walk out of a light landing 0x11 toward the facing = 0x15", pp.exe_state == 0x15 and pp.exe_prev_state == 0x11, str([pp.exe_state, pp.exe_prev_state]))
	th.check("0x15 gives strength 1", S.strength_of(pp.exe_state, pp.exe_prev_state) == 1)
	# The floor reads the requested state, not the previous jump state.
	var so2 := StubSo.new()
	root.add_child(so2)
	var q := StubPlayer2.new()
	so2.add_child(q)
	so2.players = [q]
	var g2 := GimmickDiffusionFloor.add_to(so2, o)
	g2.hit = h
	q.position = Vector2(600, 2000)
	q.exe_state = 1
	q.exe_prev_state = 0xb
	await _frames(2)
	th.check("idle straight from a jump state in a zone: no burst", g2.bursts == 0, str(g2.bursts))
	q.exe_req_state = 0xb
	await _frames(2)
	th.check("take-off from standing (request 0xb) in a zone: strength 3 burst", g2.bursts == 1 and g2.spawned >= 2 and g2.spawned <= 4, str([g2.bursts, g2.spawned]))
	# Reset the manually driven transition fixture to idle before checking its request.
	pp._ground_anim_state = 0
	pp._turn_request = 0
	pp.script_in = Vector3.ZERO
	pp.moving = false
	pp.walk_dir = 0
	pp.land = 0
	pp._track_exe_state(dt)
	th.check("request starts clear", pp.exe_state == 1 and pp.exe_req_state == 0)
	# fix 10: burst raise loop (first free row of 16, none free keeps y)
	var sh := StageHit.new()
	sh.w = 10
	sh.h = 10
	sh.data.resize(10 * 10 * 2)
	sh.data[(5 * 10 + 2) * 2 + 1] = 3   # one solid tile row: pixel rows 80..95 at x 32..47
	var so4 := StubSo.new()
	root.add_child(so4)
	var g4 := GimmickDiffusionFloor.add_to(so4, o)
	g4.hit = sh
	g4.burst(Vector2(40, 90), 0, 5)
	var ys: Array = g4.pools[0].filter(func(p): return p.active).map(func(p): return float(p.y0))
	th.check("burst point inside a solid band rises to the first free row (79), minus 0..4", ys.size() > 0 and ys.all(func(v): return v <= 79.0 and v >= 75.0), str(ys))
	var g5 := GimmickDiffusionFloor.add_to(so4, o)
	g5.hit = sh
	g5.burst(Vector2(40, 95), 0, 5)
	ys = g5.pools[0].filter(func(p): return p.active).map(func(p): return float(p.y0))
	th.check("16 solid rows above: y unchanged (95 minus 0..4)", ys.size() > 0 and ys.all(func(v): return v <= 95.0 and v >= 91.0), str(ys))
	pp.queue_free()
	th.finish()
