# Headless test: godot --headless --path godot --script res://tests/enemies/creature_exe_test.gd   (docs/enemies/frank.md, checklist 2026-11-02)
# Spawn (step 2): no set.dat param (vt+0x4c = stub), facing from set.dat, floor drop by the body box, no sound group. Boxes (step 5):
# the exe registers frame box 0 only as one 0x40020009 rect (hurt + contact): the contact box is box 0, not box 1. Shots (step 6): the
# bolt is not breakable (no flag bit 3), the cannonball is (0x8 -> hurt_rect / take_player_hit -> blast). Effects (step 7):
# the chunk pieces and the impact burst (death) and the cannonball contact bursts free themselves.
extends SceneTree
var th := TestHarness.new(self)

const FLOOR := 300.0

func _make(target: Node2D, at: Vector2) -> EnemyCreature:
	var m := EnemyCreature.new()
	m.position = at
	m.facing = -1
	m.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	m.on_se = func(_id: int, _p: Vector2) -> void: pass
	m.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(m)
	m.setup("res://assets/enemies/frank", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/frank/enemy.json")), target)
	return m

# the effect nodes of one class under root, freed so the next step counts only its own
func _take(is_cls: Callable) -> Array:
	var r := root.get_children().filter(is_cls)
	for n in r:
		root.remove_child(n)
		n.queue_free()
	return r

class Boxless extends EnemyCreature:
	func boxes() -> Array:
		return []

# FRANK-HOLD and PS3-frank-5: the held player is pinned without damage, let go at 0.8 s and struck once by the slam; frame 64 and the depth swap during the hold.
func _player_hold() -> void:
	for f in [1, -1]:
		var h := StageHit.new()
		h.w = 80
		h.h = 60
		h.data.resize(h.w * h.h * 2)
		for tx in h.w:
			h.set_type(tx, 40, 3)   # floor at y 640
		var p := Player.new()
		p.hit = h
		p.use_script = true
		p.fx = 600.0
		p.fy = 640.0
		p.position = Vector2(600, 640)
		root.add_child(p)
		p.set_physics_process(false)
		p.max_hp = 1000.0
		p.hp = 1000.0
		var m := Boxless.new()
		m.position = Vector2(600, 640)
		m.facing = f
		m.on_se = func(_a: int, _b: Vector2) -> void: pass
		root.add_child(m)
		m.setup("res://assets/enemies/frank", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/frank/enemy.json")), p)
		m.set_physics_process(false)
		var st := StageObjects.new()
		st.static_enemies = [m]
		var pd := PlayerDamage.new()
		pd.setup(p, st)
		p.damage = pd
		p.add_child(pd)
		pd.set_physics_process(false)
		m.facing = f
		m.grabbed = p
		m._go(EnemyCreature.S_HOLD)
		var bp := m.position + EnemyCreature.BODY_POINT
		var pins := {}
		var frames := []
		var front := []
		var hits := []
		var free_at := -1.0
		p.damage.hurt.connect(func(d: float) -> void: hits.append([snappedf(m.t, 0.01), d]))
		for i in 72:   # 1.2 s
			m.spr._physics_process(1.0 / 60.0)
			m._think(1.0 / 60.0)
			if m.state == EnemyCreature.S_HOLD:
				for w in [0.05, 0.15, 0.5]:
					if absf(m.t - w) < 0.006:
						pins[w] = p.position + p.stand_box().get_center() - bp
				for w in [0.25, 0.5, 1.0]:
					if absf(m.t - w) < 0.006:
						frames.append(int(m.sf.get_meta("steps")[&"a002"][m.spr.frame]))
						front.append(m.z_index > p.z_index)
			if free_at < 0.0 and p.held_by == null:
				free_at = m.t
			p._physics_process(1.0 / 60.0)
			pd._physics_process(1.0 / 60.0)
		th.check_eq("hold, facing %d: the body centre sits on the three pin points" % f, pins, {0.05: Vector2(54 * f, 7), 0.15: Vector2(54 * f, -17), 0.5: Vector2(50 * f, -23)})
		th.check("  let go at 0.8 s", absf(free_at - 0.8) < 0.02, str(free_at))
		th.check("  no damage before that, then one slam of ATK x 1.3", hits.size() == 1 and hits[0][0] >= 0.8 and is_equal_approx(hits[0][1], floorf(CvDamage.enemy_hits_player(m.atk * 1.3, 0x40020101, p.defense(), p.magic_defense(), p.max_hp, []))), str(hits))
		th.check("  frame 64 and in front of the player at 0.25 / 0.5 / 1.0 s, behind after it", frames == [64, 64, 64] and front == [true, true, true] and m.z_index < p.z_index, "%s %s" % [frames, front])
		m._go(EnemyCreature.S_IDLE)
		m.grabbed = p
		m._go(EnemyCreature.S_HOLD)
		m._think(1.0 / 60.0)
		var was: bool = p.held_by == m
		m._go(EnemyCreature.S_DEATH)
		th.check("  his death lets the player go", was and p.held_by == null and m.z_index < p.z_index)
		for c in root.get_children():   # the bursts call back into him
			if c is FxBurst or c is FxSprite or c is CreatureChunk:
				c.free()
		m.free()
		p.free()
		st.free()

# PS3-frank-1..4: the hold bursts, the landing dust, the recoil dust and the chunk sprite (no frames are awaited: the AI stays out of the way)
func _ps3_effects(m: EnemyCreature) -> void:
	var is_burst := func(n: Node) -> bool: return n is FxBurst
	var is_smoke := func(n: Node) -> bool: return n is FxSprite
	var f := float(m.facing)
	var bp := m.position + EnemyCreature.BODY_POINT
	_take.call(is_burst)
	m.sounds.clear()
	m._go(EnemyCreature.S_HOLD)
	m.t = 0.0
	m._hold(true)
	m._hold(false)
	var b: Array = _take.call(is_burst)
	th.check("PS3-frank-1: hold t < 0.1: one burst (r 15, 4 objects, d 0.1) at part 0 + (F x 54, +7), anim 2 played once", b.size() == 1 and b[0].count == 4 and b[0].radius == 15.0 and is_equal_approx(b[0].duration, 0.1) and b[0].position.is_equal_approx(bp + Vector2(f * 54.0, 7.0)) and not m.sf.get_animation_loop("a002"), str(b.size()))
	var want := [[0.15, 0.2, Vector2(54, -17)], [0.25, 0.3, Vector2(50, -23)], [0.5, 0.8, Vector2(50, -23)]]
	for w in want:
		m.t = w[0]
		m._hold(false)
		m._hold(false)
		b = _take.call(is_burst)
		th.check("PS3-frank-1: hold t %.2f: one burst, d %.1f, at (F x %d, %d)" % [w[0], w[1], w[2].x, w[2].y], b.size() == 1 and b[0].count == 4 and is_equal_approx(b[0].duration, w[1]) and b[0].position.is_equal_approx(bp + Vector2(f * w[2].x, w[2].y)), str(b.size()))
	m.t = 0.9
	m._hold(false)
	m._hold(false)
	b = _take.call(is_burst)
	th.check("PS3-frank-1: hold 0.8..1.1 s: the impact (two bursts r 15, 0.05 s, 6) at (F x 50, -23) and SE 0x7d once", b.size() == 2 and b[0].count == 6 and b[1].count == 6 and b[0].position.is_equal_approx(bp + Vector2(f * 50.0, -23.0)) and m.sounds.count(0x7d) == 1, "%d %s" % [b.size(), m.sounds])
	_take.call(is_smoke)
	m._go(EnemyCreature.S_IDLE)
	# PS3-frank-2: landing dust
	m._go(EnemyCreature.S_AIR)
	m.enter = false
	m.t = 2.0
	m.land_t = 0.1
	m._air(0.016, false)
	var d: Array = _take.call(is_smoke)
	d.sort_custom(func(a, c): return a.vel.x * f > c.vel.x * f)
	th.check("PS3-frank-2: landing: two smokes (life 1.3, 0.6 -> 1.0), A at x + F x 20 moving F x 40, B at x - F x 10 moving -F x 40, state land", d.size() == 2 and m.state == EnemyCreature.S_LAND and is_equal_approx(d[0].life, 1.3) and is_equal_approx(d[0].scale.x, 0.6) and d[0].position.is_equal_approx(m.position + Vector2(f * 20.0, 0.0)) and d[0].vel.is_equal_approx(Vector2(f * 40.0, 0.0)) and d[1].position.is_equal_approx(m.position + Vector2(-f * 10.0, 0.0)) and d[1].vel.is_equal_approx(Vector2(-f * 40.0, 0.0)), str(d.size()))
	# PS3-frank-3: recoil dust only while |vx| > 5, every 0.1 s
	m._go(EnemyCreature.S_RECOIL)
	m.enter = false
	m.vel.x = 100.0
	var puffs := 0
	for i in 30:   # 0.5 s of 1 / 60 steps
		m._recoil(1.0 / 60.0)
		puffs += _take.call(is_smoke).size()
	th.check("PS3-frank-3: recoil at |vx| > 5: a pair of smokes about every 0.1 s (4..5 pairs in 0.5 s)", puffs >= 8 and puffs <= 10, str(puffs))
	m.vel.x = 3.0
	for i in 30:
		m._recoil(1.0 / 60.0)
		m.vel.x = 3.0
	th.check("PS3-frank-3: no dust while |vx| <= 5", _take.call(is_smoke).is_empty())
	m._go(EnemyCreature.S_IDLE)
	m.vel = Vector2.ZERO
	# PS3-frank-4: the chunk sprite is additive with a random angle and stays put
	var cs := []
	for i in 12:
		cs.append(CreatureChunk.spawn(root, Vector2(50, 50)))
	var angles := {}
	var add_ok := true
	for c in cs:
		angles[snappedf(c.rotation, 0.001)] = true
		add_ok = add_ok and c.get_child(0).material.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
		c._physics_process(0.02)
	th.check("PS3-frank-4: chunk sprite additive, random angles, no velocity", add_ok and angles.size() > 6 and cs.all(func(c): return c.position == Vector2(50, 50) and absf(c.rotation) <= PI), "%d angles" % angles.size())
	for c in cs:
		c.free()


# PS3-frank-1: across rooms the notice needs the target within 256 px of the body part and a clear line from the aim point (feet - 48)
func _ps3_notice(m: EnemyCreature, target: Node2D) -> void:
	var was := [m.position, target.position, m.hit, m.room_at]
	m.position = Vector2(496, FLOOR)
	target.position = Vector2(296, FLOOR)
	m.room_at = func(p: Vector2) -> int: return 0 if p.x < 400.0 else 1
	var wall := StageHit.new()
	wall.w = 60
	wall.h = 40
	wall.data.resize(wall.w * wall.h * 2)
	for ty in wall.h:
		wall.data[(ty * wall.w + 25) * 2 + 1] = 3
	m.hit = wall
	m.noticed = false
	th.check("PS3-frank-1: player 200 px away in another room behind a wall stays unnoticed", not m._notice() and not m.noticed)
	wall.data.fill(0)
	th.check("PS3-frank-1: with a clear line he is noticed", m._notice() and m.noticed)
	m.noticed = false
	target.position.x = 196.0
	th.check("PS3-frank-1: clear line but 300 px away: unnoticed", not m._notice())
	m.position = was[0]
	target.position = was[1]
	m.hit = was[2]
	m.room_at = was[3]

# PS3-frank-3: the cannon turns toward the target at PI/4 rad/s (not instantly) and only while he is in front
func _ps3_aim(m: EnemyCreature, target: Node2D) -> void:
	var was := target.position
	target.position = m.position + Vector2(-50.0, -300.0)   # in front (facing -1), far above: the target angle is ~ -1.4 rad
	m._go(EnemyCreature.S_AIM)
	m.aim = 0.0
	for i in 15:   # 0.25 s
		m._think(1.0 / 60.0)
	th.check("PS3-frank-3: aim 0.25 s in: ~PI/4 x 0.25 = 0.196 rad up, not on the target", m.state == EnemyCreature.S_AIM and absf(m.aim + PI * 0.25 * 0.25) < 0.01, "aim %.3f" % m.aim)
	for i in 30:   # 0.5 s more
		m._think(1.0 / 60.0)
	th.check("PS3-frank-3: aim 0.75 s in: ~0.589 rad (45 deg/s)", absf(m.aim + PI * 0.25 * 0.75) < 0.02, "aim %.3f" % m.aim)
	var held := m.aim
	target.position = m.position + Vector2(300.0, -50.0)   # behind
	m._think(1.0 / 60.0)
	th.check("PS3-frank-3: target behind: the aim does not move", is_equal_approx(m.aim, held), "aim %.3f" % m.aim)
	target.position = m.position + Vector2(-300.0, -45.0 - 24.0 + 45.0)   # level with the pivot: target angle ~0, clamped, no overshoot
	for i in 60:
		m._think(1.0 / 60.0)
	th.check("PS3-frank-3: no overshoot past the target angle", absf(m.aim) < 0.2, "aim %.3f" % m.aim)
	target.position = was
	m._go(EnemyCreature.S_IDLE)

# PS3-frank-4: the cannonball flight has no life timer (ends on a contact only)
func _ps3_ball_flight() -> void:
	var b := EnemyCreatureBall.launch(Vector2(0, -2000), Vector2.RIGHT, 10.0)
	root.add_child(b)
	await physics_frame
	for i in 50:   # 5 s of 0.1 s steps (past the old 4 s cap)
		b.step(0.1)
	th.check("PS3-frank-4: a ball airborne for 5 s with no contact is neither blasting nor dead", not b.blasting and not b.dead, "t=%.1f" % b.t)
	b.free()

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(900, FLOOR)
	root.add_child(target)
	# Shots (rule 9): the bolt is not breakable, the cannonball is.
	var bolt := EnemyCreatureBolt.make(Vector2.ZERO, -1, 10.0)
	root.add_child(bolt)
	th.check("bolt carries lightning and strong knockback", bolt.flags == 0x40020401, "flags=%x" % bolt.flags)
	th.check("bolt: not breakable (no flag bit 3 = 8, no hurt_rect / take_player_hit / hp)", (bolt.flags & 8) == 0 and not bolt.has_method("hurt_rect") and not bolt.has_method("take_player_hit") and not ("hp" in bolt), "flags=%x" % bolt.flags)
	# a held (unlaunched) bolt ends too when the owner dies (driver +0x1d2 -> 0x824cf3e0, 0.2 s), it used to stay forever
	await physics_frame
	bolt.finish()
	for i in 20:
		await physics_frame
	th.check("held bolt: finish() ends it within 0.2 s (0x824cf3e0)", not is_instance_valid(bolt) or bolt.dead, "")
	if is_instance_valid(bolt):
		bolt.free()
	var ball := EnemyCreatureBall.launch(Vector2.ZERO, Vector2.RIGHT, 10.0)
	root.add_child(ball)
	th.check("cannonball carries fire and strong knockback", ball.flags == 0x40020109, "flags=%x" % ball.flags)
	th.check("cannonball: breakable (0x8, has hurt_rect + take_player_hit)", (ball.flags & 8) == 8 and ball.has_method("hurt_rect") and ball.has_method("take_player_hit"), "flags=%x" % ball.flags)
	# a player attack detonates the ball -> it blasts (three bursts)
	var p := Node2D.new()
	p.position = Vector2.ZERO
	root.add_child(p)
	ball.position = Vector2(100, FLOOR - 10)
	await physics_frame   # _ready builds the part
	ball.take_player_hit(10.0, 0, p.position)
	th.check("cannonball: a player hit blasts it", ball.blasting)
	th.check("blast retains the cannonball flags", ball.flags == 0x40020109)
	# Boxes (step 5): a frame with two boxes (the arm) still uses box 0 for contact (the body, not box 1).
	var m := _make(target, Vector2(400, FLOOR))
	for i in 3:
		await physics_frame
	m.play(7, false)   # bolt-raise anim: frames with 2 boxes (body + arm)
	await physics_frame
	var hurt: Array = m.hurt_boxes()
	var cont: Array = m.contact_boxes()
	th.check("boxes: frame box 0 only for hurt and contact (no box-1 contact split)", hurt.size() == 1 and cont.size() == 1 and hurt[0] == cont[0], "hurt=%s cont=%s" % [hurt, cont])
	# Body point (part 0 vt+0x48 = frame pivot (73, 67)) = 45 px above the feet: the bolt is made at + (37 x facing, -34) from it, the grab
	# query spans body point .. + (54 x facing, 45), the hold slam square is +-16 around it in [0.8, 1.1) s of the hold (ATK x 1.3).
	m._make_bolt()
	var hand: Vector2 = m.bolt.position
	th.check("bolt hand = body point (feet - 45) + (37 x facing, -34)", hand.is_equal_approx(m.position + Vector2(-37.0, -79.0)), str(hand - m.position))
	m.bolt.finish()
	var gr: Rect2 = m.grab_rect()
	th.check("grab query rect = body point .. + (54 x facing, 45)", gr.is_equal_approx(Rect2(m.position + Vector2(-54.0, -45.0), Vector2(54.0, 45.0))), str(gr))
	m._go(EnemyCreature.S_HOLD)
	m.t = 0.5
	th.check("no slam square before 0.8 s of the hold", m.slam_rect().size == Vector2.ZERO)
	m.t = 0.9
	var sr: Rect2 = m.slam_rect()
	var body := Rect2(m.position + Vector2(-60.0, -80.0), Vector2(20.0, 20.0))
	var cd: float = m.contact_damage(body, 0.0, 0.0, 1000.0)
	th.check("slam square +-16 around the last pin point (body point + (50 F, -23)) at 0.9 s, power ATK x 1.3", sr.is_equal_approx(Rect2(m.position + Vector2(-66.0, -84.0), Vector2(32.0, 32.0))) and cd > 0.0, "%s cd=%.1f atk=%.1f" % [sr, cd, m.atk])
	m.t = 1.1
	th.check("no slam square from 1.1 s", m.slam_rect().size == Vector2.ZERO)
	m._go(EnemyCreature.S_IDLE)
	_ps3_effects(m)
	_player_hold()
	_ps3_notice(m, target)
	_ps3_aim(m, target)
	await _ps3_ball_flight()
	# PS3-frank-2: the by-name voice cues at the jump entry and the death entry
	SePlayer.played.clear()
	m._go(EnemyCreature.S_JUMP)
	m._think(0.016)
	th.check("PS3-frank-2: jump entry plays VX_FRANKEN_ATK", SePlayer.played.count("VX_FRANKEN_ATK") == 1, str(SePlayer.played))
	m._go(EnemyCreature.S_IDLE)
	# Death effects: chunk pieces (P_FRANK anim 0xb) + impact burst (sparks + smoke); every effect frees itself.
	m.kill()
	var fx_seen := false
	var n_pieces := -1
	var v0 := Vector2.ZERO
	var spin0 := 0.0
	for i in 1200:
		await physics_frame
		if m.fx_n >= 1:
			fx_seen = true
		if n_pieces < 0 and m.state == EnemyCreature.S_SCATTER and not m.pieces.is_empty():
			n_pieces = m.pieces.size()
			v0 = m.pieces[0][1]
			spin0 = m.pieces[0][2]
		if m.removed and m.fx_n >= 1:
			break
	th.check("death: chunk pieces + impact burst spawn", fx_seen and m.fx_n >= 1, "fx_n=%d removed=%s" % [m.fx_n, str(m.removed)])
	th.check("PS3-frank-2: death entry plays VX_FRANKEN_OUT once", SePlayer.played.count("VX_FRANKEN_OUT") == 1, str(SePlayer.played))
	# Death pieces (0x8231a520, table 0x82903a08): 14 parts of frame 95; part 0 = spin -90 deg/s, angle 80 deg, 130 px/s (facing -1:
	# vx = cos 80 x 130 x -1, vy = -sin 80 x 130 (+ one frame of gravity 250), Godot spin = +90 deg x -1).
	var want_v := Vector2(cos(deg_to_rad(80.0)) * 130.0 * -1.0, -sin(deg_to_rad(80.0)) * 130.0)
	th.check("death pieces: 14 parts from the exe table, part 0 velocity / spin", n_pieces == 14 and absf(v0.x - want_v.x) < 0.5 and absf(v0.y - want_v.y) < 6.0 and absf(spin0 - deg_to_rad(-90.0)) < 0.01, "n=%d v0=%s want=%s spin=%.3f" % [n_pieces, v0, want_v, spin0])
	# vt+0xa4: the head piece (13) bounces once (SE 0x68), its 2nd contact (SE 0x36) removes the enemy; other pieces burst on contact (SE 0x36).
	th.check("death pieces: head bounce SE 0x68, piece bursts SE 0x36, removed on the head's 2nd contact", m.removed and m.head_hits == 2 and m.sounds.has(0x68) and m.sounds.count(0x36) >= 2 and m.pieces.is_empty(), "removed=%s head_hits=%d sounds=%s" % [str(m.removed), m.head_hits, m.sounds])
	# 5 s after the body is gone: every effect freed itself (flame 0.05 s, bursts, smoke 0.2 s).
	var left := 0
	for i in 360:
		await physics_frame
		left = root.get_children().filter(func(c): return c is FxSprite or c is FxBurst or c is CreatureChunk).size()
		if left == 0:
			break
	th.check("effects free themselves when the owner is removed", left == 0, "left=%d" % left)
	for c in root.get_children():
		if c != target:
			c.queue_free()
	await physics_frame
	await physics_frame
	th.finish()
