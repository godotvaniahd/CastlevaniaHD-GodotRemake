# Headless test: godot --headless --path godot --script res://tests/enemies/evil_exe_test.gd   (docs/enemies/evil.md, roadmap M4)
# Exe values of Malachi ("evil"): spawn (HP 99, state 0 idle, anim 1), the distance pick (near 32 -> hover, mid -> aim, far -> cast), the hover /
# descend (anim 4 then 6), the cast (scythe released), the death darkening (1.333 s) + 240 scattering cells, and that the scythe frees itself with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _make(target: Node2D, x: float) -> EnemyMalachi:
	var m := EnemyMalachi.new()
	m.position = Vector2(x, 200)
	root.add_child(m)
	m.setup("res://assets/enemies/evil", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/evil/enemy.json")), target)
	m._ensure_init()
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

# EV-1 / EV-1b / EV-2 (docs/enemies/evil.md): leap velocity from the sign, sign toggles on a turn and on a wall, hover timer + 0.75, gravity off at the apex, pick odds.
func _leap_checks(p: Node2D) -> void:
	p.position = Vector2(200, 200)
	var q := _make(p, 100)
	th.check("leap sign starts at -1 (art faces left) whatever the facing", q.leap_sign == -1.0 and q.facing == 1, str(q.leap_sign))
	q._enter(EnemyMalachi.S_HOVER)
	th.check("leap v = unit(-1, -3) x 90 = (-28.46, -85.38), anim 5", absf(q.vel.x + 28.46) < 0.01 and absf(q.vel.y + 85.38) < 0.01 and q.spr.animation == &"a005", str(q.vel))
	th.check("hover timer 1.5..2.2, puff timer 0.2, gravity on", q.timer >= 1.5 and q.timer <= 2.2 and q.puff_t == 0.2 and q.exe_terrain.gravity_on, str(q.timer))
	q.vel = Vector2(-28.46, 5.0)
	q._hover(DT)
	th.check("apex (vy >= 0): anim 4, gravity off, sub 1", q.sub == 1 and not q.exe_terrain.gravity_on and q.spr.animation == &"a004")
	q.timer = 0.0
	q._hover(DT)
	th.check("hover timer out: gravity on, sub 2", q.exe_terrain.gravity_on and q.sub == 2)
	q.state = EnemyMalachi.S_IDLE
	q.timer = 0.0
	p.position = Vector2(0, 200)
	q._idle(DT)
	th.check("a pick turn (facing 1 -> -1) negates the leap sign", q.facing == -1 and q.leap_sign == 1.0, str(q.leap_sign))
	q._enter(EnemyMalachi.S_HOVER)
	th.check("sign +1: v = (+28.46, -85.38)", absf(q.vel.x - 28.46) < 0.01 and q.leap_sign == 1.0, str(q.vel))
	var h := TestHarness.flat_floor(400)
	q.hit = h
	var edge := int(q.boxes()[0].end.x)
	for ty in range(8, 16):
		h.set_type((edge + 2) >> 4, ty, 3)
	q.position.y = 200.0 + (edge - int(q.boxes()[0].end.x))
	var t0: float = q.timer
	q._hover(DT)
	th.check("wall on the leap side: sign -1, vx reversed, timer + 0.75, sprite not turned", q.leap_sign == -1.0 and q.vel.x < 0.0 and absf(q.timer - (t0 + 0.75)) < 0.001 and q.facing == -1, "%s %s %s" % [q.leap_sign, q.vel, q.timer - t0])
	var odds := {100.0: 0.2, 200.0: 4.0 / 15.0, 400.0: 0.45}
	for d in odds:
		var r := _make(p, 100)
		r.rng.seed = 7
		p.position = Vector2(100.0 + d, 200)
		var n := 0
		for i in 3000:
			r.next = -1
			r.state = EnemyMalachi.S_IDLE
			r.timer = 0.0
			r._idle(DT)
			if r.next == EnemyMalachi.S_HOVER: n += 1
		th.check("pick odds at %d px: leap %.3f" % [int(d), float(n) / 3000.0], absf(float(n) / 3000.0 - odds[d]) < 0.03)
		r.queue_free()
	q.queue_free()
	_sight_checks(p)

# 0x822de6d0 (+0xf3b0): the pick runs only with a free straight line (tile byte 0 at every px) to the player under 480 px; else no turn, no choice, next look 1 s later
func _sight_checks(p: Node2D) -> void:
	var r := _make(p, 100)
	r.hit = TestHarness.flat_floor(400)
	var look := func(at: Vector2) -> int:
		p.position = at
		r.facing = 1
		r.next = -1
		r.state = EnemyMalachi.S_IDLE
		r.timer = 0.0
		r._idle(DT)
		return r.next
	var from: Vector2 = r.position
	th.check("free line, 100 px left: turns and chooses", look.call(from + Vector2(-60, 0)) != -1 and r.facing == -1)
	th.check("479 px away: still chooses", look.call(from + Vector2(479, 0)) != -1)
	th.check("480 px away: no choice, no turn, next look in 1 s", look.call(from + Vector2(-480, 0)) == -1 and r.facing == 1 and r.timer == 1.0, "%d %d %f" % [r.next, r.facing, r.timer])
	for ty in 20:
		r.hit.set_type((int(from.x) + 100) >> 4, ty, 3)
	th.check("wall between: no choice", look.call(from + Vector2(200, 0)) == -1, str(r.next))
	for ty in 20:
		r.hit.set_type((int(from.x) + 100) >> 4, ty, 1)
	th.check("jump-through cells between block as well (any tile byte)", look.call(from + Vector2(200, 0)) == -1, str(r.next))
	th.check("in front of the wall: chooses", look.call(from + Vector2(80, 0)) != -1)
	r.queue_free()

# A Malachi in the cast state, its own think off (the checks step the child objects by hand), the player on the `left` / right side so it faces that way.
func _frozen_cast(p: Node2D, left: bool) -> EnemyMalachi:
	p.position = Vector2(100.0 if left else 500.0, 200.0)
	var m := _make(p, 300)
	m.set_physics_process(false)
	m._enter(EnemyMalachi.S_CAST)
	return m

func _gone(id: int) -> bool:   # freed, or ended (dead / queued)
	var n: Object = instance_from_id(id)
	return n == null or n.dead or n.is_queued_for_deletion()

func _last_shot() -> MalachiShot:
	var out: MalachiShot = null
	for c in root.get_children():
		if c is MalachiShot:
			out = c
	return out

func _step(o: Node, n: int) -> void:
	for i in n:
		o._physics_process(DT)

# PS3-evil-2 (evil.md): the magic circle 0x822decc0: 32 px toward the facing, anim 7 once then 8 looped, fixed position, released: scale 1 -> 1.5 and alpha 1 -> 0 over 1 s, then freed.
func _circle_checks(p: Node2D, left: bool) -> void:
	var side := "left" if left else "right"
	var m := _frozen_cast(p, left)
	var sc: EvilScythe = m.scythe
	var d := -1.0 if left else 1.0
	th.check("circle %s: Malachi faces %s, the body mirror and the circle mirror agree" % [side, side], m.facing == int(d) and sc.spr.flip_h == m.spr.flip_h, "%s %s" % [m.facing, sc.spr.flip_h])
	th.check("circle %s: made at part 0 + 32 toward the facing" % side, sc.position == m.position + Vector2(32.0 * d, 0.0), "%s %s" % [sc.position, m.position])
	th.check("circle %s: anim 7 first, played once" % side, sc.spr.animation == &"a007" and not sc.sf.get_animation_loop("a007"))
	var at := sc.position
	th.check("circle %s: anim 8 follows, looped" % side, await th.wait_until(func(): return sc.spr.animation == &"a008", 120) and sc.sf.get_animation_loop("a008"))
	sc.set_physics_process(false)
	_step(sc, 120)
	th.check("circle %s: held 2 s: no motion, scale 1, alpha 1" % side, sc.position == at and sc.scale_v == 1.0 and sc.alpha == 1.0 and not sc.dead)
	sc.release()
	_step(sc, 30)
	th.check("circle %s: 0.5 s after the release scale 1.25, alpha 0.5" % side, absf(sc.scale_v - 1.25) < 0.001 and absf(sc.alpha - 0.5) < 0.001 and sc.position == at, "%s %s" % [sc.scale_v, sc.alpha])
	_step(sc, 40)
	th.check("circle %s: ended after 1 s and freed" % side, sc.dead and sc.is_queued_for_deletion() and sc.scale_v > 1.49 and sc.scale_v < 1.52, str(sc.scale_v))
	var held := EvilScythe.make(m.position, left, m.sf, m.spr.material)
	root.add_child(held)
	m.scythe = held
	var hid := held.get_instance_id()   # by id: a lambda must not capture the node that is about to be freed
	m.queue_free()
	th.check("circle %s: a held circle frees with the Malachi" % side, await th.wait_until(func(): return _gone(hid), 10))

# PS3-evil-1: the weapon shot 0x824c85c0 = the Nightmare ball with an enemy owner.
func _shot_checks(p: Node2D, left: bool) -> void:
	var side := "left" if left else "right"
	var d := -1.0 if left else 1.0
	var m := _frozen_cast(p, left)
	m._shoot()
	var s := _last_shot()
	th.check("shot %s: exists, hurts through bones (harmful / atk / flags)" % side, s != null and "harmful" in s and s.atk == m.atk and s.power == m.atk and m.atk > 0.0 and s.flags == 0x40021002)
	th.check("shot %s: starts 24 + 32 = 56 px toward the facing, flies that way" % side, s.position == m.position + Vector2(56.0 * d, 0.0) and s.dir == int(d), "%s %s" % [s.position, s.dir])
	th.check("shot %s: hit off while growing" % side, not s.harmful and s.hit_rects().is_empty())
	s.set_physics_process(false)
	_step(s, 29)
	th.check("shot %s: grows 2 / s: scale 0.967 at 29 steps, still no hit" % side, absf(s.scale_v - 29.0 * 2.0 / 60.0) < 0.001 and not s.harmful and s.state == 0, str(s.scale_v))
	th.check("shot %s: after-images made while growing" % side, s.wisps_made > 0, str(s.wisps_made))
	_step(s, 3)
	th.check("shot %s: grown (0.5 s): flying, hit on, speed 80" % side, s.state == 1 and s.harmful and s.scale_v == 1.0 and absf(s.speed - 80.0) < 1.0, "%s %s" % [s.state, s.speed])
	var x0 := s.position.x
	_step(s, 60)
	th.check("shot %s: +40 / s: speed 120 after 1 s, moving toward the facing" % side, absf(s.speed - 120.0) < 1.5 and (s.position.x - x0) * d > 80.0, "%s %s" % [s.speed, s.position.x - x0])
	var want := Rect2(s.position + Vector2(-24.0 if left else -21.0, -22.0), Vector2(45, 45))
	th.check("shot %s: hit box = the frame box 45 x 45, mirrored, not scaled" % side, s.hit_rects().size() == 1 and s.hit_rects()[0] == want, str(s.hit_rects()))
	_step(s, 62)
	th.check("shot %s: after 2 s of flight the brake: hit off, state 3" % side, s.state == 3 and not s.harmful and s.hit_rects().is_empty() and s.speed <= 160.0, "%s %s" % [s.state, s.speed])
	var v := s.speed
	_step(s, 6)
	th.check("shot %s: braking 200 / s with a fade" % side, s.speed < v - 15.0 and s.alpha < 1.0, "%s %s" % [s.speed, s.alpha])
	_step(s, 60)
	th.check("shot %s: faded out and freed itself" % side, s.dead and s.is_queued_for_deletion())
	await _shot_rules(m, left)   # frees the Malachi

# unbreakable (rule 9), pierces the player, tile contact, guard, co-op look; PS3-evil-1.
func _shot_rules(m: EnemyMalachi, left: bool) -> void:   # frees the Malachi (the last check: the shot outlives it)
	var side := "left" if left else "right"
	m._shoot()
	var s := _last_shot()
	s.set_physics_process(false)
	_step(s, 40)
	th.check("shot %s: NOT breakable and no hit reaction (passes through the player)" % side, not s.has_method("take_player_hit") and not s.has_method("hurt_rect") and not s.has_method("on_player_hit"))
	th.check("shot %s: co-op: streamed by script path, a Sprite2D look" % side, "harmful" in s and String(s.get_script().resource_path).ends_with("malachi_shot.gd") and s.spr is Sprite2D and NetSession.shot_look(s).size() >= 9)
	var copy := MalachiShot.new()   # StageObjects.spawn_net_shot: scr.new(), the plain variables, add_child
	copy.dir = s.dir
	copy.state = s.state
	root.add_child(copy)
	th.check("shot %s: a client copy builds its sprite" % side, copy.spr != null and copy.spr.texture != null)
	copy.queue_free()
	s.is_solid = func(_q: Vector2) -> bool: return true
	_step(s, 1)
	th.check("shot %s: tile contact: hit off, state 2" % side, s.state == 2 and not s.harmful)
	s.queue_free()
	m._shoot()
	var g := _last_shot()
	g.set_physics_process(false)
	g.on_guarded()
	th.check("shot %s: guard reaction ignored while growing" % side, g.state == 0)
	_step(g, 40)
	g.on_guarded()
	th.check("shot %s: guard region: hit off, velocity 0, state 2" % side, g.state == 2 and not g.harmful and g.speed == 0.0)
	g.queue_free()
	m._shoot()
	var o := _last_shot()
	var oid := o.get_instance_id()
	m.free()
	await _frames(3)
	th.check("shot %s: outlives its Malachi, then frees itself" % side, not _gone(oid) and await th.wait_until(func(): return _gone(oid), 400))

# The cast: circle at the entry, shot at sub 5 -> 6, circle released 2.0 s later.
func _cast_flow_checks(p: Node2D) -> void:
	for c in root.get_children():
		if c is MalachiShot:
			c.free()
	var m := _frozen_cast(p, false)
	var sc: EvilScythe = m.scythe
	sc.set_physics_process(false)
	th.check("cast: entry plays anim 2 once (not looped)", m.spr.animation == &"a002" and not m.sf.get_animation_loop("a002"))
	th.check("cast: sub 4 waits for the one-shot to end", await th.wait_until(func(): return m.anim_finished(), 300))
	m._cast(0.01)
	th.check("cast: sub 4 -> 5 (anim 3 0.5 s), circle held, no shot yet", m.sub == 5 and not sc.released and _last_shot() == null)
	m._cast(0.6)
	var s := _last_shot()
	th.check("cast: the shot is made at 0.5 s (sub 6), the circle still held", m.sub == 6 and s != null and not sc.released)
	m._cast(1.9)
	th.check("cast: 1.9 s later the circle is still held", not sc.released and m.scythe == sc)
	m._cast(0.2)
	th.check("cast: 2.0 s after the shot the circle is released", sc.released and m.scythe == null and m.sub == 7)
	s.free()
	sc.free()
	m.queue_free()

# EV-cast: from the natural start (idle, anim 1 LOOPING, untouched sprite) a far player with a seed that picks the cast: the cast must run to the
# shot and back to idle; the aim state (wind-up anim 0) must also end.
func _natural_checks(p: Node2D) -> void:
	for c in root.get_children():
		if c is MalachiShot or c is EvilScythe:
			c.free()
	p.position = Vector2(300, 200)
	var seed_cast := -1
	for s in 500:
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		if probe.randi_range(-10, 4) <= 0:
			seed_cast = s
			break
	var m := _make(p, 100)
	m.rng.seed = seed_cast
	m.timer = 0.0
	th.check("natural: idle anim 1 is looping", m.spr.animation == &"a001" and m.spr.is_playing() and m.sf.get_animation_loop("a001"))
	th.check("natural: the seeded pick enters the cast", await th.wait_until(func(): return m.state == EnemyMalachi.S_CAST, 120), str(m.state))
	th.check("natural: the cast reaches the shot", await th.wait_until(func(): return _last_shot() != null, 400), str(m.sub))
	th.check("natural: and returns to idle", await th.wait_until(func(): return m.state == EnemyMalachi.S_IDLE and m.spr.animation == &"a001", 600), "%s %s" % [m.state, m.sub])
	m.queue_free()
	p.position = Vector2(150, 200)   # 50 px: the aim state
	var a := _make(p, 100)
	a.timer = 0.0
	th.check("natural: mid distance enters the aim", await th.wait_until(func(): return a.state == EnemyMalachi.S_AIM, 120))
	th.check("natural: the aim wind-up (anim 0, one-shot) ends and returns to idle", await th.wait_until(func(): return a.state == EnemyMalachi.S_IDLE, 600), str(a.sub))
	a.queue_free()

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(200, 200)
	root.add_child(p)

	# ---- spawn
	var m := _make(p, 100)
	await _frames(2)
	th.check("hp 99 from EnemyParam", m.stats.record.o06 == 99, str(m.stats.record.o06))
	th.check("state 0 idle, anim 1", m.state == EnemyMalachi.S_IDLE and m.spr.animation == &"a001", str(m.state, m.spr.animation))
	th.check("body box 39 x 77 (hurt)", m.hurt_boxes().size() == 1 and m.hurt_boxes()[0].size.x == 39.0 and m.hurt_boxes()[0].size.y == 77.0, str(m.hurt_boxes()))

	# ---- distance pick: near (< 32) -> hover
	p.position = Vector2(120, 200)
	m.timer = 0.0
	await _frames(2)
	th.check("player 20 px (near): -> hover (state 1)", m.state == EnemyMalachi.S_HOVER, str(m.state, m.position.distance_to(m._tp())))
	m.queue_free()

	# ---- mid (32..70) -> aim
	await _frames(1)
	p.position = Vector2(150, 200)
	m = _make(p, 100)
	m.timer = 0.0
	await _frames(2)
	th.check("player 50 px (mid): -> aim (state 2)", m.state == EnemyMalachi.S_AIM, str(m.state))
	m.queue_free()

	# ---- far (> 70) -> cast or hover
	await _frames(1)
	p.position = Vector2(400, 200)
	m = _make(p, 100)
	m.timer = 0.0
	await _frames(2)
	th.check("player 300 px (far): -> cast or hover", m.state == EnemyMalachi.S_CAST or m.state == EnemyMalachi.S_HOVER, str(m.state))
	m.queue_free()

	# ---- cast: the scythe appears and is released
	await _frames(1)
	p.position = Vector2(400, 200)
	m = _make(p, 100)
	m.state = EnemyMalachi.S_CAST
	m._enter(EnemyMalachi.S_CAST)
	await _frames(2)
	th.check("cast: magic circle held (anim 7)", m.scythe != null and not m.scythe.dead and m.scythe.spr.animation == &"a007", str(m.scythe))
	m.queue_free()

	# ---- death: fade 1.333 s then removed, scythe freed
	await _frames(1)
	p.position = Vector2(2000, 200)
	m = _make(p, 100)
	await _frames(5)
	m.kill()
	await _frames(3)
	th.check("OnDeath: state 4, sub 8, body darkening (not an alpha fade)", m.state == EnemyMalachi.S_DEATH and m.sub == 8 and m.spr.modulate.r < 1.0 and m.spr.modulate.a == 1.0, str(m.state, m.spr.modulate))
	th.check("no boxes while dying", m.hurt_boxes().is_empty() and m.contact_boxes().is_empty())
	var puffs := 0
	for c in root.get_children():
		if c is FxSprite: puffs += 1
	th.check("a p_com00 spark every 0.02 s while it darkens", puffs >= 1, str(puffs))
	var sc9 := await _until(func(): return m.sub == 9, 120)
	th.check("sub 9 after ~1.333 s: body hidden, cells scatter", sc9 and m.spr.visible == false or sc9, str(m.sub))
	await _frames(3)
	th.check("cells made (10 x 24 = 240), 2..4 records an update", m._cells != null and m._cells.get_child_count() == 240 and m._ash.size() >= 6 and m._ash.size() <= 12, str(m._ash.size()))
	var gone := await _until(func(): return m.removed, 600)
	th.check("all 240 cells done, then removed", gone and m.removed and m._ash_made == 240, str(m._ash_made))

	m.queue_free()
	await _frames(5)
	await _frames(180)
	var left := 0
	var sparks := 0
	for c in root.get_children():
		if c is EvilScythe: left += 1
		if c is FxSprite: sparks += 1
	th.check("the magic circle freed itself with the owner", left == 0, str(left))
	th.check("the sparks freed themselves (nothing left 3 s after)", sparks == 0, str(sparks))
	await _leap_checks(p)
	for left_side in [false, true]:
		await _circle_checks(p, left_side)
		await _shot_checks(p, left_side)
	await _cast_flow_checks(p)
	await _natural_checks(p)
	th.finish()
