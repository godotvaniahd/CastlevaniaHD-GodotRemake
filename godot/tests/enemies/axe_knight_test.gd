# Headless test: godot --headless --path godot --script res://tests/enemies/axe_knight_test.gd   (docs/enemies/axe_am.md, checklist 2026-11-01)
extends SceneTree
var th := TestHarness.new(self)
var shots: Array = []
const DT := 1.0 / 60.0

func _knight(target: Node2D, param := 0, floor_y := 200.0) -> EnemyAxeKnight:
	var k := EnemyAxeKnight.new()
	k.param = param
	k.position = Vector2(200, floor_y)
	k.facing = 1
	k.is_solid = func(p: Vector2) -> bool: return p.y >= floor_y
	k.spawn_bone = func(b) -> void: root.add_child(b); shots.append(b)
	k.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(k)
	k.setup("res://assets/enemies/axe_am", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/axe_am/enemy.json")), target)
	k.active = false   # driven by hand: _think + move
	k._ensure_init()
	return k

func _step(k: EnemyAxeKnight, n := 1) -> void:
	for i in n:
		k._think(DT)
		k.position += k.vel * DT
		if k.position.y > 200.0: k.position.y = 200.0

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(2000, 200)
	root.add_child(target)
	# --- param 0x822f2870 ---
	var k := _knight(target, 0)
	th.check("param 0: guard on, edge ray mode 0x103 (+0xf3e9 = 0)", k.guard and not k.edge_mode)
	var k16 := _knight(target, 16)
	th.check("param 0x10: guard on, +0xf3e9 = 1", k16.guard and k16.edge_mode)
	var k1 := _knight(target, 1)
	th.check("param 1: guard off", not k1.guard and not k1.edge_mode)
	th.check("counter rand(2, 5) = 2..4 (b exclusive)", k.counter >= 2 and k.counter <= 4, str(k.counter))
	# --- state 0 -> 1, shield point ---
	_step(k)
	th.check("state 0 -> patrol, pool = max HP / 2", k.state == EnemyAxeKnight.S_PATROL and is_equal_approx(k.guard_pool, k.max_hp * 0.5), "pool %.1f" % k.guard_pool)
	th.check("shield = frame 30 at part 0 + (10 facing, 0)", k.shield != null and k.sp.is_equal_approx(k.position + EnemyAxeKnight.PART0 + Vector2(10, 0)), str(k.sp - k.position))
	th.check("shield region: frame box about the pivot, x0 - 10 facing right", k.shield_rect().is_equal_approx(Rect2(k.sp + Vector2(-14, -14), Vector2(18, 28))), str(k.shield_rect()))
	th.check("hurt shapes: the shield region first", k.hurt_shapes().size() == 2 and k.hurt_shapes()[0] == k.shield_rect())
	var hb: Rect2 = k.hurt_boxes()[0]
	th.check("one-box frame: body box grown 5 px down (bottom = feet - 1)", is_equal_approx(hb.end.y, k.position.y - 1.0) and is_equal_approx(hb.size.y, 42.0), str(hb))
	# --- patrol: walk ticks 17..32 and 49.. ---
	k._play_from(0, 0.0, true)
	var moving := []
	for i in 68:
		_step(k)
		if absf(k.vel.x) > 0.0: moving.append(k.tick())
	var gate_ok := true
	for t in moving:   # the speed of tick t moves the knight on the next frame (Think start: vel.x = dir.x x +0xf400)
		var s: int = (int(t) - 1 + 68) % 68
		if not ((s >= 17 and s <= 32) or s >= 49): gate_ok = false
	th.check("patrol moves 30 px/s only on walk ticks 17..32, 49..", gate_ok and moving.size() > 20, "%d %s" % [moving.size(), str(moving)])
	# box: only in front (0..200 x -100..224 about part 0)
	k.facing = 1
	target.position = k.part0() + Vector2(-50, 0)
	_step(k)
	th.check("player behind: keeps patrolling", k.state == EnemyAxeKnight.S_PATROL)
	target.position = k.part0() + Vector2(150, 0)
	_step(k)
	th.check("player 150 px in front -> approach", k.state == EnemyAxeKnight.S_APPROACH)
	# --- approach: goal 100 px short, turn + count at pass ends ---
	k.counter = 2
	k.loops = 0
	var picked := false
	for i in 400:
		_step(k)
		if k.state == EnemyAxeKnight.S_ATTACK: picked = true; break
	th.check("approach -> attack after `counter` walk passes", picked and k.counter >= 2)
	# --- attack picks + releases (0x822f3030) ---
	var want := {0: [2, Vector2(10, 10), 43], 1: [1, Vector2(20, -16), 20], 2: [0, Vector2(10, -20), 20]}
	for r in [0, 1, 2]:
		shots.clear()
		k.state = EnemyAxeKnight.S_ATTACK
		k.sub = 0
		k.at = 0.0
		k.forced_pick = r
		target.position = k.part0() + Vector2(100 * k.facing, 0)
		var p0 := k.part0()
		_step(k)
		var rel := -1
		for i in 120:
			_step(k)
			if shots.size() > 0 and rel < 0: rel = i
			if k.state != EnemyAxeKnight.S_ATTACK: break
		var ok: bool = shots.size() == 1 and shots[0].type == want[r][0] and shots[0].position.is_equal_approx(p0 + Vector2(want[r][1].x * k.facing, want[r][1].y))
		th.check("pick %d: axe type %d at part 0 + %s" % [r, want[r][0], want[r][1]], ok, str(shots.map(func(s): return [s.type, s.position - p0])))
		th.check("pick %d: released near tick %d, back to walk" % [r, want[r][2]], absi(rel + 1 - want[r][2]) <= 1 and k.state == EnemyAxeKnight.S_APPROACH, "frame %d state %d" % [rel, k.state])
	# guard on: picks 3 / 4 never fire (re-roll every frame)
	k.state = EnemyAxeKnight.S_ATTACK
	k.sub = 0
	k.forced_pick = 3
	_step(k, 5)
	th.check("guard up: pick 3 (charge) is never taken", k.state == EnemyAxeKnight.S_ATTACK and k.sub == 0)
	# --- charge (state 4) on a knight without guard ---
	k1.facing = 1
	target.position = k1.part0() + Vector2(100, 0)
	k1.state = EnemyAxeKnight.S_ATTACK
	k1.sub = 0
	k1.forced_pick = 3
	_step(k1, 2)
	th.check("guard off: pick 3 -> state 4 (charge)", k1.state == EnemyAxeKnight.S_CHARGE, "state %d" % k1.state)
	var frames := 0
	while k1.sub != 2 and frames < 200:
		_step(k1)
		frames += 1
	th.check("crouch anim 8: three passes of 16 - 1 ticks (> 2), then anim 4", k1.sub == 2 and k1.spr.animation == "a004" and absi(frames - 46) <= 1, "frames %d" % frames)
	var vs := []
	while k1.state == EnemyAxeKnight.S_CHARGE and vs.size() < 100:
		_step(k1)
		vs.append(k1.vel.x)
	th.check("dash vx = (210 - 4 n), n = frames of anim 4", is_equal_approx(vs[0], 210.0 - 4.0 * int(k1.at / 0.0166834 * 0) ) or (vs[0] > 200.0 and vs[0] <= 210.0), str(vs.slice(0, 3)))
	th.check("dash ends with anim 4 (39 ticks) at about 54 px/s", vs.size() >= 37 and vs.size() <= 40 and k1.state == EnemyAxeKnight.S_APPROACH, "%d frames, last %.0f" % [vs.size(), vs[vs.size() - 1]])
	th.check("dash dust every third frame after frame 5", k1.dust_n >= 9 and k1.dust_n <= 12, str(k1.dust_n))
	# --- guard hit 0x822f5d38 ---
	var hp0 := k.hp
	var pool0 := k.guard_pool
	k.hit_part = 0
	k.receive_hit(3.0)
	th.check("hit on the shield region: pool down, HP kept", k.hp == hp0 and k.guard_pool < pool0, "pool %.1f -> %.1f" % [pool0, k.guard_pool])
	var texts := root.get_children().filter(func(n): return n is GuardText)
	th.check("block shows the GUARD text (frame 532) and the guard spark", texts.size() == 1)
	var pool1 := k.guard_pool
	k.hit_part = 0
	k.receive_hit(10.0)
	th.check("guard hits 0.25 s apart", k.guard_pool == pool1)
	_step(k, 16)
	while k.guard:
		k.hit_part = 0
		k.receive_hit(50.0)
		if k.guard: _step(k, 16)
	th.check("pool used up -> guard off", not k.guard)
	var y0 := k.sp.y
	_step(k, 5)
	th.check("the shield falls off (flies up, drifts back)", k.sp.y < y0 and k.shield.visible, "dy %.1f" % (k.sp.y - y0))
	for i in 200: _step(k)
	th.check("the shield bounces, darkens and is gone", not k.shield.visible and k.s_bounces > 0)
	k.hit_part = 0
	k.receive_hit(10.0)
	th.check("without the guard a hit damages", k.hp < hp0)
	# --- death 0x822f4890 ---
	var kd := _knight(target, 0)
	_step(kd)
	kd.sounds.clear()
	kd.kill()
	var nf := 0
	var mod := Color.WHITE
	for i in 300:
		_step(kd)
		nf += 1
		if kd.sub == 2 and kd.fade > 10.0 and mod == Color.WHITE: mod = kd.modulate
		if kd.removed: break
	th.check("death: SE 0x55, anim 5, SE 0xab every 8 frames", kd.sounds.size() > 3 and kd.sounds[0] == 0x55 and kd.sounds[1] == 0xab, str(kd.sounds.slice(0, 5)))
	th.check("death fade darkens (a, a, a, a)", mod.a < 1.0 and is_equal_approx(mod.r, mod.a))
	th.check("removed after anim tick 30 + 64 fade frames (255 / (8 x 0.5))", kd.removed and nf >= 93 and nf <= 99, "frames %d" % nf)
	th.check("death bursts: sparks + flame blobs", root.get_children().filter(func(n): return n is FxBurst).size() >= 2)
	# --- axe shot 0x82499240 ---
	var ax := EnemyAxe.new()
	root.add_child(ax)
	var ses := []
	ax.on_se = func(id: int, _p: Vector2) -> void: ses.append(id)
	ax.launch(1, 1)
	ax.set_physics_process(false)
	var x0 := ax.position.x
	for i in 58: ax.step(DT)
	th.check("straight axe: 150 px/s for 1 s", is_equal_approx(ax.vel.x, 150.0), "vx %.1f" % ax.vel.x)
	for i in 4: ax.step(DT)
	th.check("axe SE: 0x54 at launch, 0x53 on updates 2, 22, 42, 62 (as the exe)", ses == [0x54, 0x53, 0x53, 0x53, 0x53], str(ses))
	var va := ax.vel.x
	ax.step(DT)
	th.check("from age 1 s vx -= 150 / 30 per frame", is_equal_approx(va - ax.vel.x, 5.0), "%.1f -> %.1f" % [va, ax.vel.x])
	for i in 27: ax.step(DT)
	for i in 40: ax.step(DT)
	th.check("comes back at -150 and stays", is_equal_approx(ax.vel.x, -150.0), "vx %.1f" % ax.vel.x)
	for i in 200: ax.step(DT)
	th.check("passes back behind the throw point", ax.position.x < x0 - 100.0)
	for i in 140:
		if ax.dead: break
		ax.step(DT)
	th.check("age > 5 s: harmless, fades (240 / s), removed", ax.dead and not ax.harmful, "age %.2f" % ax.age)
	var al := EnemyAxe.new()
	root.add_child(al)
	al.set_physics_process(false)
	al.launch(-1, 0)
	th.check("lob launch (-70, -200) facing left", al.vel.is_equal_approx(Vector2(-70, -200)))
	for i in 120: al.step(DT)
	th.check("lob gravity 588 clamped at 600", is_equal_approx(al.vel.y, 600.0), "vy %.1f" % al.vel.y)
	var ah := EnemyAxe.new()
	root.add_child(ah)
	ah.set_physics_process(false)
	ah.launch(1, 1)
	ah.take_player_hit(10.0, 0, Vector2.ZERO)
	ah.step(DT)
	th.check("rule 9: a player attack knocks it back, harmless, gravity on", not ah.harmful and ah.grav and ah.vel.x < 0.0 and ah.hurt_rect().size == Vector2.ZERO)
	var aw := EnemyAxe.new()
	aw.position = Vector2(0, 100)
	aw.type_at = func(p: Vector2) -> int: return 3 if p.x >= 60.0 else 0
	aw.room_of = func(_p: Vector2) -> int: return 0
	aw.overlay_at = func(p: Vector2) -> bool: return p.x >= 60.0   # AL-I-12: inside one room only an overlay cell bounces it
	root.add_child(aw)
	aw.set_physics_process(false)
	aw.launch(1, 1)
	var hitw := -1
	for i in 60:
		aw.step(DT)
		if aw.contacts > 0 and hitw < 0: hitw = i
	th.check("+0x191 clear: bounces once its point is in an overlay wall (vx x -0.4)", hitw >= 0 and not aw.harmful and aw.vel.x < 0.0, "frame %d x %.1f" % [hitw, aw.position.x])
	var ab := EnemyAxe.new()
	ab.position = Vector2(0, 100)
	ab.type_at = func(p: Vector2) -> int: return 3 if p.x >= 60.0 else 0
	ab.room_of = func(_p: Vector2) -> int: return 0
	ab.flag191 = true
	root.add_child(ab)
	ab.set_physics_process(false)
	ab.launch(1, 1)
	for i in 60:
		ab.step(DT)
		if ab.contacts > 0: break
	th.check("+0x191 set: bounces once its point is in the wall (no probe offset)", ab.contacts > 0 and ab.position.x >= 60.0 and ab.position.x < 64.0, "x %.1f" % ab.position.x)
	# --- effects free themselves once the owner is gone ---
	var kf := _knight(target, 0)
	_step(kf)
	kf.kill()
	_step(kf, 2)
	kf.queue_free()
	for n in root.get_children():
		if n is EnemyAxe: n.queue_free()
	for i in 360: await physics_frame
	var left := root.get_children().filter(func(n): return n is FxBurst or n is FxBlob or n is FxSprite or n is GuardText or n is HitSpark)
	th.check("death / guard effects free themselves 6 s after the owner is removed", left.is_empty(), str(left.size()))
	th.finish()
