# Headless test: godot --headless --path godot --script res://tests/enemies/minotaur_test.gd   (docs/roadmap/M1/42)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 304.0   # a floor row top: the base terrain step (BT-2) lands on tile rows, within 2 px of it
const DIR := "res://assets/enemies/mino_hd"

func _wait(s: float) -> void:
	await create_timer(s, true, true).timeout

func _make(target: Node2D, x := 200.0) -> EnemyMinotaur:
	var e := EnemyMinotaur.new()
	e.position = Vector2(x, FLOOR - 50.0)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	e.hit = TestHarness.flat_floor(int(FLOOR))
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(1000, FLOOR)
	root.add_child(target)
	var e := _make(target)
	th.check("EnemyParam HP 30 ATK 12 DEF 1", e.max_hp == 30.0 and e.atk == 12.0 and e.def == 1.0, "%s %s %s" % [e.max_hp, e.atk, e.def])
	await _wait(0.5)
	th.check("falls to the floor, dormant, anim 1", e.state == EnemyMinotaur.S_DORMANT and absf(e.position.y - FLOOR) < 2.5 and e.spr.animation == "a001", "state=%d y=%.1f %s" % [e.state, e.position.y, e.spr.animation])
	# Init 0x82336fb8: anim 1 starts at (int((x + y) x 0.1) % 12 + 1) x 0.1 s; (200 + 250) -> 1.0 s = 60 ticks, wrapped by the 52 - 1 tick loop (0x823d3330) -> frame 0 at 9/10
	var a1 := EnemyMinotaur.new()
	a1.init_pos = Vector2(200, 250)
	root.add_child(a1)
	a1.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	a1._init_state()
	th.check("anim 1 start time from the set.dat point", a1.spr.animation == "a001" and a1.spr.frame == 0 and absf(a1.spr.frame_progress - 0.9) < 0.01, "f=%d p=%.2f" % [a1.spr.frame, a1.spr.frame_progress])
	a1.init_pos = Vector2(207, 250)   # int(45.7) % 12 = 9 -> same 1.0 s; (215, 250) -> int(46.5) = 46 % 12 = 10 -> 1.1 s = 66 ticks -> 15 -> frame 1 at 5/9
	a1.init_pos = Vector2(215, 250)
	a1._init_state()
	th.check("anim 1 start time 1.1 s -> frame 1", a1.spr.frame == 1 and absf(a1.spr.frame_progress - 5.0 / 9.0) < 0.01, "f=%d p=%.2f" % [a1.spr.frame, a1.spr.frame_progress])
	a1.queue_free()
	th.check("param has no effect (+0xf406 = 1)", e.param_flag == 1)
	e.receive_hit(1.0)
	th.check("hit wakes it -> state 2 anim 0", e.state == EnemyMinotaur.S_WALK and e.spr.animation == "a000", "state=%d" % e.state)

	# Walk: approaches, stops 100 px short. The target enters the 200 box near the stop point, so the real 1-in-3 attack gate
	# would sometimes fire (and end between polls). Pin the RNG to a state whose next roll fails the gate, re-applied before
	# every physics tick, so no attack is picked here. Test-side only; the enemy code is unchanged.
	var no_atk := RandomNumberGenerator.new()
	no_atk.seed = 12345
	var pin := no_atk.state
	while no_atk.randi_range(0, 10000) % 3 == 0:
		pin = no_atk.state
	var pin_rng := func() -> void: e.rng.state = pin
	physics_frame.connect(pin_rng)
	target.position = Vector2(700, FLOOR)
	var mx := 0.0
	var x0 := e.position.x
	for i in 40:
		await _wait(0.1)
		mx = maxf(mx, absf(e.vel.x))
	th.check("walks toward the player", e.position.x > x0 + 20.0, "x=%.1f" % e.position.x)
	th.check("walk speed > base 10 (ramp)", mx > 10.0, "max=%.1f" % mx)
	for i in 300:   # ~25 px/s average walk: 200 -> 600 takes ~16 s
		await _wait(0.1)
		if e.state != EnemyMinotaur.S_WALK: break
		if absf(e.position.x - 600.0) < 1.0 and e.vel.x == 0.0: break
	th.check("stops ~100 px short", e.state == EnemyMinotaur.S_WALK and absf(e.position.x - 600.0) < 12.0, "x=%.1f state=%d" % [e.position.x, e.state])
	physics_frame.disconnect(pin_rng)

	# Leap: forced swing -> leap -> land.
	var l := _make(Node2D.new(), 300.0)
	await _wait(0.2)
	l._wake()
	l.facing = 1
	l.state = EnemyMinotaur.S_JUMP
	l.sub = 0
	var vy_min := 0.0
	var top := FLOOR
	var hit_seen := false
	var jump_anim := ""
	var swing_seen := false
	var ghosts := 0
	var was_shown := false
	var left_n := -1   # ghosts still there when the recording stops
	for i in 300:
		await _wait(0.02)
		if l.sub == 2 and jump_anim == "": jump_anim = l.spr.animation
		swing_seen = swing_seen or l.spr.animation == "a003"
		ghosts = maxi(ghosts, l.trail.ghosts().size())
		if was_shown and not l.trail.shown and left_n < 0: left_n = l.trail.ghosts().size()
		was_shown = l.trail.shown
		hit_seen = hit_seen or l.hit_active
		vy_min = minf(vy_min, l.vel.y)
		top = minf(top, l.position.y)
		if l.state == EnemyMinotaur.S_WALK: break
	th.check("leap: jump sound at tick 73, swing sound when anim 2 ends (in the air), landing", l.sounds == [0x78, 0x79, 0x76], str(l.sounds))
	th.check("axe box on from the take-off", hit_seen)
	th.check("anim 2 (crouch) first, anim 3 (swing) after it", jump_anim == "a002" and swing_seen, "%s %s" % [jump_anim, swing_seen])
	th.check("leap vy -400 (minus 1 frame gravity)", vy_min <= -380.0 and vy_min > -400.1, str(vy_min))
	th.check("leap rises and lands on floor", top < FLOOR - 50.0 and absf(l.position.y - FLOOR) < 2.5 and l.position.x > 300.0, "top=%.1f x=%.1f" % [top, l.position.x])
	th.check("leap afterimage trail (0.4 s, every 0.1 s) + 8 landing puffs (2 per frame x 4)", ghosts >= 3 and l.puff_n == 8 and not l.trail.shown, "ghosts=%d puffs=%d" % [ghosts, l.puff_n])
	th.check("landing only stops the recording: the ghosts are still there (0x82337a00, no delete)", left_n > 0, str(left_n))
	th.check("trail colour 0x0000ff80", l.trail.colour == Color8(0, 0, 0xff, 0x80))

	# Thrust (state 4): after tick 100 ONOTSUKI, slides forward (60 - u) px/s, rubble bursts.
	l.sounds.clear()
	l.puff_n = 0
	l.facing = 1
	l.state = EnemyMinotaur.S_THRUST
	l.sub = 0
	var tx0 := l.position.x
	var tv := 0.0
	for i in 400:
		await _wait(1.0 / 60.0)
		tv = maxf(tv, l.vel.x)
		if l.state == EnemyMinotaur.S_WALK: break
	th.check("thrust: ONOTSUKI, forward slide <= 60 px/s, puffs at frame 2, 8, 14, 20, 26 (u <= 60), back to walk", l.sounds == [0x7a] and tv > 50.0 and tv <= 60.0 and l.position.x > tx0 + 5.0 and l.puff_n == 10 and l.state == EnemyMinotaur.S_WALK, "%s v=%.1f dx=%.1f puffs=%d state=%d" % [str(l.sounds), tv, l.position.x - tx0, l.puff_n, l.state])

	# Guard (state 7, 0x82339288): anim 9, from tick 10 no damage + pose held until 2 s after the pick, then ends at tick 34.
	l._back_to_walk()
	l.state = EnemyMinotaur.S_GUARD
	l.sub = 0
	l.ft = 0.0
	await _wait(0.5)
	th.check("guard: anim 9, held, no damage", l.state == EnemyMinotaur.S_GUARD and l.spr.animation == "a009" and l.no_damage and not l.spr.is_playing(), "%s nd=%s" % [l.spr.animation, l.no_damage])
	var hp0 := l.hp
	SePlayer.played.clear()
	l.receive_hit(50.0, 0x40000009)
	th.check("guard: a hit does no damage (+0x221)", l.hp == hp0, "%.1f -> %.1f" % [hp0, l.hp])
	th.check_eq("... it clangs (SE 0x31) and says GUARD", [SePlayer.played.has(SePlayer.cue(0x31)), l.get_parent().get_children().any(func(c): return c is GuardText)], [true, true])
	await _wait(1.0)
	th.check("guard: still held before 2 s", l.state == EnemyMinotaur.S_GUARD and l.no_damage)
	await _wait(1.2)
	th.check("guard: ends after 2 s + the rest of anim 9", l.state == EnemyMinotaur.S_WALK and not l.no_damage, "state=%d" % l.state)
	# Attack boxes open only on the facing side (+0xf3f8; 0x823380e0: x from 0 to X * facing), about part 0 (feet - 40).
	var tgt: Node2D = l.target
	var keep := tgt.position
	tgt.position = l.position + Vector2(50, 0)
	var fwd := l._facing_box(1, 100, -50, 50)
	var fwd_left := l._facing_box(-1, 100, -50, 50)
	tgt.position = l.position + Vector2(-50, 0)
	var back := l._facing_box(1, 100, -50, 50)
	tgt.position = l.position + Vector2(50, -95)   # 55 px above part 0: outside y +-50
	var high := l._facing_box(1, 100, -50, 50)
	tgt.position = keep
	th.check("attack box only on the facing side, y about part 0", fwd and not fwd_left and not back and not high)
	# Walk ticks 5..20 face the target (0x82242a88); the ledge probe (0x8233af50) looks 15 px behind when walking left (exe quirk).
	var w := _make(Node2D.new(), 500.0)
	await _wait(0.3)
	w._wake()
	w.facing = 1
	w.target.position = Vector2(200, FLOOR)
	for i in 40:
		await _wait(1.0 / 60.0)
	th.check("walk turns toward the player (frames 5..20)", w.facing == -1 and w.walk_dir.x < 0.0, "f=%d dir=%.1f" % [w.facing, w.walk_dir.x])
	w.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR and p.x < 520.0   # floor ends 20 px right of it
	w.hit = null   # the point probe path of _ledge_ok (the stage ray needs a map)
	w.walk_dir = Vector2(-1, 0)
	w.vel.x = -10.0
	var left_ok := w._ledge_ok()   # probe at x + 15 = 515: floor
	w.position.x = 510.0
	var left_ok2 := w._ledge_ok()   # probe at 525: no floor
	w.walk_dir = Vector2(1, 0)
	w.vel.x = 10.0
	w.position.x = 500.0
	var right_ok := w._ledge_ok()   # probe at 515: floor
	w.position.x = 510.0
	var right_ok2 := w._ledge_ok()   # 525: none
	th.check("ledge probe: +15 when vel > 0, -15 x dir otherwise", left_ok and not left_ok2 and right_ok and not right_ok2)
	w.queue_free()
	# Axe box only while the hit flag is on (0x8233a008).
	l.hit_active = false
	var nb := l.contact_boxes().size()
	l.hit_active = true
	var nb2 := l.contact_boxes().size()
	l.hit_active = false
	th.check("contact: body box always, axe box only while +0xf405", nb <= 1 and nb2 >= nb, "%d %d" % [nb, nb2])

	var shots: Array = []
	l.spawn_shot = func(s) -> void: root.add_child(s); shots.append(s)
	# Dig (state 5): anim 8, HORU once, 6 rocks from tick 100, breakable.
	l.sounds.clear()
	l.state = EnemyMinotaur.S_DIG
	l.sub = 0
	for i in 200:
		await _wait(1.0 / 60.0)
		if l.state == EnemyMinotaur.S_WALK: break
	var rocks := shots.filter(func(s): return is_instance_valid(s) and s is EnemyMinoShot)
	th.check("dig: anim 8 -> 6 rocks, HORU once, back to walk", rocks.size() == 6 and l.sounds.count(0x77) == 1 and l.state == EnemyMinotaur.S_WALK, "n=%d %s state=%d" % [rocks.size(), str(l.sounds), l.state])
	if rocks.size() > 0:
		var r0: EnemyMinoShot = rocks[0]
		th.check("rock: frame 3..6, flag 8 (breakable)", r0.frame >= 3 and r0.frame <= 6 and (r0.flags & 8) != 0)
		var t := EnemyMinoShot.new()
		t.launch(Vector2.ZERO, Vector2(50, -300), 10.0)
		t.take_player_hit(10.0, 0, Vector2.ZERO)
		th.check("rock: a player hit knocks it back x -0.5, harmless", t.vel == Vector2(-25, 150) and t.hit_rects().is_empty(), str(t.vel))
		t.free()
		_check_rock_contacts()
	# Fire breath (state 6): anim 4, spray on after 0.6 s, 45 deg down-forward, off at the end.
	shots.clear()
	l.facing = 1
	l.state = EnemyMinotaur.S_BREATH
	l.sub = 0
	await _wait(0.4)
	th.check("breath: anim 4, spray not yet on", l.spr.animation == "a004" and not l.spray.launched, l.spr.animation)
	await _wait(0.4)
	th.check("breath: spray on after 0.6 s, aimed 45 deg down-forward", l.spray.launched and l.spray.dir.x > 0.6 and l.spray.dir.y > 0.6 and absf(l.spray.spread - PI / 6) < 0.001 and l.spray.range_px == 80.0, str(l.spray.dir))
	var hurt := false
	for i in 200:
		await _wait(1.0 / 60.0)
		for s in l.spray.particles: if is_instance_valid(s) and not s.hit_rects().is_empty(): hurt = true
		if l.state == EnemyMinotaur.S_WALK: break
	th.check("breath: flames hurt, spray off, back to walk", hurt and not l.spray.launched and l.state == EnemyMinotaur.S_WALK, "hurt=%s state=%d" % [hurt, l.state])

	# Death (0x82339388): MINO_OUT + anim 18 at once, FIRE_OUT every 8 frames, axe drop, then fade 240 / s.
	l.sounds.clear()
	l.kill()
	await _wait(0.05)
	th.check("death: no boxes, MINO_OUT, anim 18", l.state == EnemyMinotaur.S_DEATH and l.boxes().is_empty() and l.sounds.has(0x74) and l.spr.animation == "a018", "%s %s" % [str(l.sounds), l.spr.animation])
	await _wait(0.5)
	th.check("death: axe frame 92 dropped", l.axe != null and l.axe.visible, "")
	await _wait(1.7)
	th.check("death: FIRE_OUT every 8 frames", l.sounds.count(0xab) >= 12, str(l.sounds.count(0xab)))
	th.check("death flames: one per frame of death sub 1", l.flame_n >= 100, str(l.flame_n))
	var spray_ref := l.spray
	await _wait(0.5)
	var c := l.spr.modulate
	th.check("fade darkens rgb with alpha (colour v v v v)", c.r < 0.95 and absf(c.r - c.a) < 0.001, str(c))
	await _wait(1.0)
	th.check("gone after the 1.06 s fade", l.removed and not l.visible)
	# PS3-mino-1: the flame is additive with palette row 6; roll = atan2(-1, 30 sin 16 t), yaw = 8.75 t^2 squashes x by cos(yaw)
	var fl := MinoFlame.spawn(root, Vector2(100, 100), 0)
	var fm := fl.material as ShaderMaterial
	var fx_ok: bool = fm == FxSprite.spark_material(6) and fm.get_shader_parameter("palette_offset") == 6
	for i in 20: await physics_frame
	var sway := sin(fl.t * MinoFlame.SWAY_W) * MinoFlame.SWAY
	var roll_w := atan2(-1.0, sway)
	var cy := cos(fl.spin)
	var xa := fl.transform.x / MinoFlame.SCALE
	var ya := fl.transform.y / MinoFlame.SCALE
	var ang_ok := absf(fl.roll - roll_w) < 0.001 and absf(fl.spin - 8.75 * fl.t * fl.t) < 0.05 and absf(xa.x - cy * cos(-roll_w)) < 0.01 and absf(xa.y - sin(-roll_w)) < 0.01 and absf(ya.x + cy * sin(-roll_w)) < 0.01 and absf(ya.y - cos(-roll_w)) < 0.01
	th.check("death flame: additive palette row 6, roll / yaw transform", fx_ok and ang_ok, "roll %.3f want %.3f spin %.3f t %.3f" % [fl.roll, roll_w, fl.spin, fl.t])
	await _wait(3.0)
	var left := root.get_children().filter(func(n): return n is MinoFlame or n is FxSprite or (n is EnemyMinoShot and not n.dead))
	th.check("flames, puffs and rocks free themselves (5 s after death)", left.is_empty(), str(left.size()))
	l.queue_free()
	await _wait(0.1)
	th.check("the breath emitter is freed with its owner", not is_instance_valid(spray_ref))
	th.finish()

## Damage and attacker position do not determine the push vector.
func _check_rock_contacts() -> void:
	for body: bool in [true, false]:
		for knock: float in [0.0, 60.0]:
			var rock: EnemyMinoShot = EnemyMinoShot.new()
			rock.launch(Vector2.ZERO, Vector2(80, 0), 10.0)
			if body:
				rock.on_player_hit(knock)
			else:
				HitCheck.mark_attack(rock, Vector2.LEFT, knock, Vector2(0, -4))
				rock.take_player_hit(99.0, 0, Vector2.RIGHT)
			var expected: Vector2 = Vector2(-30, 0) if body else Vector2(0, 30)
			if knock == 0.0:
				expected = Vector2(40, 0)
			th.check_eq("rock owner knock %s body %s" % [knock, body], [rock.vel, rock.bounces, rock.harmful], [expected, 1, false])
			rock.free()
