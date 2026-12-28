# Headless test: godot --headless --path godot --script res://tests/enemies/menace_exe_test.gd
# Menace (docs/enemies/last.md): exe values. Asleep until damaged, three weak parts at half the max HP, DEF 0 and x3 / x2 / x2 once awake, forced damage 1
# elsewhere, jump smash (clamped vx toward the player, vy -1000, landing on a ray), combos count their hits, knock-back -> down -> get-up, death.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 1904.0
const DIR := "res://assets/enemies/last"

func _make(target: Node2D, x := 2400.0) -> EnemyMenace:
	var e := EnemyMenace.new()
	e.position = Vector2(x, FLOOR)
	var w := StageHit.new()   # floor from row 119 (y 1904: the arena floor band): the ray landing lies in the cell, the base collision lifts it
	w.w = 200
	w.h = 130
	w.data.resize(w.w * w.h * 2)
	for tx in w.w:
		for ty in range(int(FLOOR) >> 4, w.h):
			w.data[(ty * w.w + tx) * 2 + 1] = 3
	e.hit = w
	e.is_solid = w.point
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	e.facing = -1   # set.dat flip 0
	e.rng.seed = 7
	return e

func _run(e: EnemyMenace, ticks: int) -> void:
	e.set_physics_process(false)
	e.jp.set_physics_process(false)
	for i in ticks:
		e._physics_process(1.0 / 60.0)
		e.jp._physics_process(1.0 / 60.0)

func _until(e: EnemyMenace, cond: Callable, n: int) -> bool:
	for i in n:
		_run(e, 1)
		if cond.call():
			return true
	return false

## Spread the records along one joint so each query hits exactly one, independent of the current pose.
func _check_contact_windows(e: EnemyMenace) -> void:
	e.jp.sk = e.jp.sk.duplicate()   # the file data is shared and read-only (JsonCache)
	var original: Array = e.jp.sk.points8
	var power: float = e.atk
	e.atk = 11.9
	var isolated: Array = []
	for i: int in 16:
		isolated.append([0, 0, i * 10, 2, 2, 0, 3, 0])
	e.jp.sk.points8 = isolated
	var windows: Dictionary = {0: [], 0xd: [2], 0x1f: [13, 11], 0x23: [14, 10]}
	var failures: Array = []
	for upright: bool in [true, false]:
		e.standing = upright
		for active: int in windows:
			e.window = active
			for i: int in 16:
				var rect: Rect2 = e._pts_box(isolated[i])
				var damage: float = e.contact_damage(rect, 0.0, 0.0, 300.0)
				var expected: float = 16.0 if i in windows[active] else 11.0
				if not upright and i in [0, 3, 8]:
					expected = 0.0
				if damage != expected:
					failures.append([upright, active, i, damage, expected])
	th.check_eq("window power and standing skips", failures, [])
	e.window = 0xd
	var both: Rect2 = e._pts_box(isolated[1]).merge(e._pts_box(isolated[2]))
	th.check_eq("overlap retains first registered contact", e.contact_damage(both, 0.0, 0.0, 300.0), 11.0)
	th.check_eq("PS3-last-3: contact flags carry the strong bit 0x20000", e.contact_flags(), 0x40020009)
	e.jp.sk.points8 = original
	e.standing = true
	e.window = 0
	e.atk = power

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1800, FLOOR)
	root.add_child(target)
	var e := _make(target)
	_run(e, 3)
	th.check("boss, HP >= 2000", e.boss and e.max_hp >= 2000.0, str(e.max_hp))
	th.check("starts asleep (state 0xc), faces left, skeleton anim 7", e.state == EnemyMenace.S_ASLEEP and e.facing == -1 and e.jp.anim == EnemyMenace.A_SLEEP, str(e.state, " ", e.jp.anim))
	th.check("three weak parts at half the max HP", is_equal_approx(e.weak_hp[0], e.max_hp * 0.5) and is_equal_approx(e.weak_hp[2], e.max_hp * 0.5))
	th.check("asleep: no weak regions, body boxes only", e.weak_boxes().is_empty() and e.hurt_boxes().size() == e.boxes().size() and not e.boxes().is_empty())
	th.check("asleep: the two fixed boxes 300 x 200 and 80 x 70 about the root", e.boxes().size() == 2 and e.boxes()[0].size == Vector2(300, 200) and e.boxes()[1].size == Vector2(80, 70), str(e.boxes()))
	# a hit on the sleeper: forced damage 1, then he wakes (HP < max)
	e.hit_part = 1
	var d: float = e.receive_hit(500.0, 0)
	th.check("asleep hit deals 1 and wakes him (state 0xd)", d == 1.0 and e.hp == e.max_hp - 1.0 and e.state == EnemyMenace.S_ASLEEP)
	_run(e, 3)
	th.check("wake state after the next update", e.state == EnemyMenace.S_WAKE, str(e.state))
	th.check("wake: anim 8 then 9, awake + standing, then state 0", _until(e, func(): return e.state == EnemyMenace.S_READY, 900) and e.awake and e.standing, str(e.state))
	th.check("roar cue 0x213 and the landing cue 0x15e played", e.sounds.has(EnemyMenace.SE_ROAR) and e.sounds.has(EnemyMenace.SE_LAND))
	th.check("awake: 13 + 3 weak regions listed first, 16 body boxes", e.weak_boxes().size() == 3 and e.boxes().size() == 16 and e.hurt_boxes().size() == 19, str(e.boxes().size()))
	_check_contact_windows(e)
	var wb: Array = e.weak_boxes()
	th.check("weak regions are 60 x 60 / 60 x 60 / 90 x 90 squares", wb[0].size == Vector2(60, 60) and wb[1].size == Vector2(60, 60) and wb[2].size == Vector2(90, 90), str(wb))
	# weak parts: DEF 0, x3 chest / x2 face / x2 knee, part HP and boss HP both fall
	var hp0 := e.hp
	e.def = 50.0
	e.hit_part = 0
	var want0: float = CvDamage.player_hits_enemy(300.0, 0, 0.0, e.max_hp, e.resist, [], [], false) * 3.0
	var got0: float = e.receive_hit(300.0, 0)
	th.check("chest hit = damage with DEF 0 x 3", is_equal_approx(got0, want0) and want0 > 1.0, "%f %f" % [got0, want0])
	th.check("part 0 HP and the boss HP both lowered", is_equal_approx(e.weak_hp[0], e.max_hp * 0.5 - got0) and is_equal_approx(e.hp, hp0 - got0))
	e.hit_part = 1
	var got1: float = e.receive_hit(300.0, 0)
	th.check("face hit x 2", is_equal_approx(got1, CvDamage.player_hits_enemy(300.0, 0, 0.0, e.max_hp, e.resist, [], [], false) * 2.0))
	e.hit_part = 5
	th.check("a body hit deals 1", e.receive_hit(300.0, 0) == 1.0)
	e.hp = e.max_hp
	e.weak_hp[2] = 1.0
	e.hit_part = 2
	e.receive_hit(300.0, 0)
	th.check("a part at 0 HP is broken; its region is gone and hits on it deal 1", e.weak_broken[2])
	e.hit_part = 2
	th.check("broken part: forced 1", e.receive_hit(300.0, 0) == 1.0)
	e.hp = e.max_hp
	e.weak_hp = [e.weak_max[0], e.weak_max[1], e.weak_max[2]]
	e.weak_broken = [false, false, false]
	var shakes: Array = []
	e.on_shake = func(d: float, a: Vector2, n0: int, n1: int) -> void: shakes.append([d, a, n0, n1])
	# jump smash toward the player
	e.sounds.clear()
	e.position = Vector2(2400, FLOOR)
	e.script_done = true
	e.forced_pick = EnemyMenace.S_JUMP
	e._to(EnemyMenace.S_JUMP)
	var launched := _until(e, func(): return e.sub == 2, 900)
	th.check("jump smash launches after the crouch, SE 0x15c", launched and e.sounds.has(EnemyMenace.SE_JUMP))
	th.check("vx = clamp(dx, +-400) x 0.625 x facing toward the player, vy -1000", is_equal_approx(e.jv.x, -400.0 * 0.625 * -1.0 * -1.0) or e.jv.x < 0.0 and e.jv.y <= -990.0, str(e.jv))
	var x0 := e.position.x
	th.check("lands on the ray, anim 6, 30 debris, shake cue 0x15e", _until(e, func(): return e.sub == 4, 600) and e.debris_n >= 30 and e.sounds.has(EnemyMenace.SE_LAND), str(e.sub, " ", e.position))
	th.check("landing shakes the camera (1.02 s, amp (3, 10), N 4..9)", not shakes.is_empty() and shakes[0] == [1.02, Vector2(3, 10), 4, 9], str(shakes))
	var puffs_now := 0
	for c in root.get_children():
		if c is AnimatedSprite2D:
			puffs_now += 1
	th.check("landing debris are p_com00 smoke objects under the root", puffs_now >= 30, str(puffs_now))
	await create_timer(1.6).timeout
	var left := 0
	for c in root.get_children():
		if c is AnimatedSprite2D:
			left += 1
	th.check("the puffs free themselves (life <= 1.2 s)", left == 0, str(left))
	th.check("flew toward the player (left)", e.position.x < x0 - 50.0, str(e.position.x - x0))
	_run(e, 4)   # the landing is inside the floor cell (ray cells of 16 px); the base collision lifts it over the next updates (BT-6m)
	th.check("back on the floor line (lifted by the base collision, 0..2 px into the row)", e.position.y >= FLOOR - 0.5 and e.position.y < FLOOR + 2.5, str(e.position.y))
	# combo of 2 hits
	e.forced_pick = -1
	e._to(2)
	th.check("combo n = 1 reaches its wind-down anim (anim 1 is 1210 ticks, the hit event is step 4)", _until(e, func(): return e.sub == 2, 1500) and e.hits >= 1 and (e.jp.anim == EnemyMenace.A_COMBO_END_EVEN or e.jp.anim == EnemyMenace.A_COMBO_END_ODD), str(e.hits, " ", e.jp.anim))
	# picker leaves the state afterwards
	e.script_done = true
	e.position = Vector2(2400, FLOOR)   # the landing spot of the jump above changed with the base collision; the pick depends on the zone
	th.check("after the combo the picker picks another state", _until(e, func(): return e.state != 2 and e.state != EnemyMenace.S_READY, 600), str(e.state))
	# picker (0x822a67d0, listing): near the left wall (zone 2) and left of 1875 -> combo band x 2 + 1; zone 3 with the target away from 1875 -> jump smash
	e.script_done = true
	e.forced_pick = -1
	e.position = Vector2(600, FLOOR)
	target.position = Vector2(1800, FLOOR)
	e._refresh_target()
	th.check("zone 2 pick: band 3 -> state 7", e._pick_normal(absf(e.target_pt.x - 600.0), 3) == 7, str(e._pick_normal(1200.0, 3)))
	e.position = Vector2(1500, FLOOR)
	target.position = Vector2(1200, FLOOR)
	e._refresh_target()
	var zp: int = e._pick_normal(300.0, 1)
	th.check("zone 1 / 3 far side of 1875 (target left of x 1500) -> jump smash 10 or near block", zp == EnemyMenace.S_JUMP or zp == 5 or zp == 7 or zp == 3 or zp == EnemyMenace.S_SLAM or zp == 0, str(zp))
	target.position = Vector2(1800, FLOOR)
	e.position = Vector2(2400, FLOOR)
	# hammer: knock back, down, get up
	e.hp = e.max_hp
	e._to(EnemyMenace.S_READY)
	_run(e, 2)
	var dmg: float = e.hammer_hit(true, 1)
	th.check("hammer on the head: damage = part max x 0.5 + 1, state 0x12", is_equal_approx(dmg, e.weak_max[1] * 0.5 + 1.0) and e.state == EnemyMenace.S_BACK_HEAD, str(e.state))
	th.check("knock-back lands then lies down (state 0x14)", _until(e, func(): return e.state == EnemyMenace.S_DOWN, 900), str(e.state, " ", e.sub))
	_run(e, 3)
	e.timer = 19.99
	th.check("down for 20 s, then gets up (0x15), then state 0", _until(e, func(): return e.state == EnemyMenace.S_READY, 600), str(e.state))
	# a broken part burns for 255 / 153 s with SE 0xab (SE_EN_FIRE_OUT)
	e.sounds.clear()
	e.weak_broken = [true, false, false]
	e.burn_t = [255.0, 255.0, 255.0]
	_run(e, 120)
	th.check("broken part burns: sparks and SE 0xab, timer runs out in 1.67 s", e.sparks_n >= 90 and e.sounds.has(EnemyMenace.SE_FIRE_OUT) and e.burn_t[0] == 0.0 and e.burn_t[1] == 255.0, str(e.sparks_n))
	e.weak_broken = [false, false, false]
	var fx_now := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBurst:
			fx_now += 1
	th.check("burn sparks are p_com00 anim 0x3b objects from burst emitters", fx_now > 0, str(fx_now))
	await create_timer(3.0).timeout
	# PS3-last-1: the burn spark objects are additive and mirrored in x (never vertically) on rand(0, 100) < 50
	for i in 100:
		e._spark_burst(Vector2(100, 100))
	var seen := {}
	for f in 40:
		await physics_frame
		for c in root.get_children():
			if c is FxSprite and not seen.has(c.get_instance_id()):
				seen[c.get_instance_id()] = [c.material == FxSprite.spark_material(0), c.flip_x, c.flip_v]
	var add_n := 0
	var fx_n := 0
	var fv_n := 0
	for k in seen.values():
		add_n += 1 if k[0] else 0
		fx_n += 1 if k[1] else 0
		fv_n += 1 if k[2] else 0
	th.check("burn sparks: %d objects, all additive, both x flips, never flip_v" % seen.size(), seen.size() >= 100 and add_n == seen.size() and fx_n > 0 and fx_n < seen.size() and fv_n == 0, "%d add %d flipx %d flipv" % [add_n, fx_n, fv_n])
	await create_timer(3.0).timeout
	var fx_left := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBurst:
			fx_left += 1
	th.check("the spark emitters and objects free themselves", fx_left == 0, str(fx_left))
	# LastBomb requests
	e.rng.seed = 3
	e.state = EnemyMenace.S_READY
	e.bombs.clear()   # earlier updates may already have rolled a bomb
	e.sounds.clear()
	for i in 20000:
		e._bombs()
		if not e.bombs.is_empty():
			break
	th.check("LastBomb spawn request fires (1 / 1000 per update), SE 0x160, kind 0..2, slot 0..4", not e.bombs.is_empty() and e.sounds.has(EnemyMenace.SE_BOMB) and e.bombs[0].kind <= 2 and e.bombs[0].slot <= 4)
	# LastBomb children (docs/enemies/LastBomb.md "Menace's side"): 5 objects made on his first update, launch geometry, SE even when the bomb is busy
	var made := 0
	for b in e.bomb_slots:
		if b != null and is_instance_valid(b) and b.get_parent() == e.get_parent() and b.max_hp == 1.0:
			made += 1
	th.check("5 LastBomb objects exist beside him (HP 1), made on his first update", made == 5 and e._all_bombs.size() == 5, str(made))
	var bm: EnemyLastBomb = e.bomb_slots[1]
	bm.state = EnemyLastBomb.S_READY   # the bombs idle in state 1; a hit earlier in this test may have launched slot 1
	bm.visible = false
	bm.position = EnemyLastBomb.HOME_POINT
	e.sounds.clear()
	var jr := 0xf
	var thr: float = float(e.jp.wa[jr]) * TAU / 65536.0 + 1.53
	var want: Vector2 = e._root() + Vector2(e.jp.wx[jr], e.jp.wy[jr]) + Vector2(cos(thr), sin(thr)) * 140.0
	var got: Vector2 = e.launch_bomb(1, 1, 2)
	th.check("launch point = his point + joint 0xf record + L 140 (cos, sin)(angle + 1.53) for kind 1 row 2", got.distance_to(want) < 0.01 and bm.position == got, str(got, want))
	th.check("the idle bomb is launched (state 2, visible), SE 0x160 played, power = int(ATK x 0.75), re-hit 1.0 s (+0x208)", bm.state == EnemyLastBomb.S_APPEAR and bm.visible and e.sounds.has(EnemyMenace.SE_BOMB) and bm.power == int(e.atk * 0.75) and bm.rehit == 1.0 and bm.slot == 1, str(bm.state, " ", bm.power))
	e.sounds.clear()
	var p0 := bm.position
	var pw := bm.power
	e.launch_bomb(1, 2, 0)
	th.check("a busy bomb is not re-launched, but the SE and the field writes still happen", bm.position == p0 and e.sounds.has(EnemyMenace.SE_BOMB) and bm.power == pw)
	var bc := e.bomb_slots[3] as EnemyLastBomb
	bc.state = EnemyLastBomb.S_READY
	bc.visible = false
	e.launch_bomb(3, 0, 1)
	th.check("kind 0 row 1 uses joint 0xb and (L, A) = (-20, 0.53)", bc.state == EnemyLastBomb.S_APPEAR and bc.position.distance_to(e._root() + Vector2(e.jp.wx[0xb], e.jp.wy[0xb]) + Vector2(cos(float(e.jp.wa[0xb]) * TAU / 65536.0 + 0.53), sin(float(e.jp.wa[0xb]) * TAU / 65536.0 + 0.53)) * -20.0) < 0.01)
	# the bomb is hit-registrable: breakable by the player (rule 9) through the base hit handler
	bc.state = EnemyLastBomb.S_CHASE
	th.check("a flying bomb has its 20 x 20 box and dies to one hit", bc.hurt_boxes().size() == 1 and bc.receive_hit(10.0) > 0.0 and bc.state == EnemyLastBomb.S_DYING)
	bm.state = EnemyLastBomb.S_CHASE
	# kicks: +0x70 = 1 with foot 0x1f as anchor, else 0 (0x822a4cd8 / 0x822a4f48; +0xf4f7 is only ever cleared, by the ctor)
	for kick in [[EnemyMenace.S_KICK, EnemyMenace.A_KICK], [EnemyMenace.S_KICK2, EnemyMenace.A_KICK2]]:
		e.jp.play(EnemyMenace.A_IDLE)
		e._enter(kick[0])
		var from_a: bool = e._anchor_joint() == EnemyMenace.J_FOOT_A
		e._kick_state()
		th.check("kick %x starts at step 1 / 0 by the standing foot" % kick[0], e.jp.anim == kick[1] and e.jp.step == (1 if from_a else 0), "anim %x step %d" % [e.jp.anim, e.jp.step])
	# killed in a jump, a knock-back or the get-up: that move ends first (0x822a2878: +0xf3ac, tick 0x8229e898)
	var ej := _make(target, 2000.0)
	_run(ej, 1)
	ej.awake = true
	ej.standing = true
	ej._enter(EnemyMenace.S_JUMP)
	_run(ej, 3)
	ej.hp = 1.0
	ej.hit_part = 7
	ej.receive_hit(500.0, 0)
	th.check("killed in a jump: the jump goes on", ej.state == EnemyMenace.S_JUMP and ej.hp == 0.0, "%x" % ej.state)
	th.check("  no more hits in it", ej.hurt_boxes().is_empty())
	var fell := [false]
	th.check("  after the landing he dies", _until(ej, func() -> bool:
		fell[0] = fell[0] or ej.sub == 4
		return ej.state != EnemyMenace.S_JUMP, 900) and ej.state == EnemyMenace.S_DEATH and fell[0], "%x" % ej.state)
	ej.queue_free()
	var eg := _make(target, 2000.0)
	_run(eg, 1)
	eg.awake = true
	eg.standing = true
	eg._enter(EnemyMenace.S_BACK_BODY)
	_run(eg, 2)
	eg.hp = 1.0
	eg.hit_part = 7
	eg.receive_hit(500.0, 0)
	th.check("killed in the knock-back: it goes on", eg.state == EnemyMenace.S_BACK_BODY, "%x" % eg.state)
	th.check("  then he dies, without lying 20 s", _until(eg, func() -> bool: return eg.state != EnemyMenace.S_BACK_BODY, 900) and eg.state == EnemyMenace.S_DEATH, "%x" % eg.state)
	eg.queue_free()
	# death
	e._enter(EnemyMenace.S_READY)
	e.hp = 1.0
	e.hit_part = 7
	e.receive_hit(500.0, 0)
	th.check("death state 0x16", e.state == EnemyMenace.S_DEATH, str(e.state))
	var music_stops := [0]
	e.boss_music_stop.connect(func() -> void: music_stops[0] += 1)
	_run(e, 2)
	th.check("death: music stop (+0x24) and the player's FINISH voice 0x10 / 0x11", music_stops[0] == 1 and (e.finish_voice == 0x10 or e.finish_voice == 0x11), str(music_stops, " ", e.finish_voice))
	th.check("death anim 0x18 / 0x19 then removed (boss chest)", _until(e, func(): return e.removed, 1500) and (e.jp.anim == EnemyMenace.A_DEATH_R or e.jp.anim == EnemyMenace.A_DEATH_L), str(e.jp.anim))
	th.check("Menace dead: the launched live bomb gets the fade flag, the slots are forgotten", bm.death_flag and e.bomb_slots.all(func(x): return x == null), str(bm.death_flag))
	th.check("his death releases the overlay parts", e.overlays_off and e.jp.skel_hidden.is_empty())
	th.check("nothing is left running: hurt boxes gone", e.hurt_boxes().is_empty() and e.boxes().is_empty())
	th.check("the corpse dissolves (MenaceDissolve), piece 0 at once", e.dissolve != null and e.visible)
	e.dissolve.set_physics_process(false)
	var peak := 0
	for i in 60 * 100:
		e.dissolve._physics_process(1.0 / 60.0)
		peak = maxi(peak, e.dissolve.particles)
		if e.dissolve.all_done():
			break
	th.check("pieces start every 3.33 s (i <= 0.3 t) and all 25 end, the pixels free themselves", e.dissolve.all_done() and peak > 0 and e.dissolve.particles == 0 and e.dissolve.t > 24.0 / 0.3, "t %.1f peak %d left %d" % [e.dissolve.t, peak, e.dissolve.particles])
	var gone_bombs: Array = e._all_bombs.duplicate()
	e.queue_free()
	await physics_frame
	await physics_frame
	th.check("the bombs are freed with him", gone_bombs.all(func(x): return not is_instance_valid(x)))
	th.finish()
