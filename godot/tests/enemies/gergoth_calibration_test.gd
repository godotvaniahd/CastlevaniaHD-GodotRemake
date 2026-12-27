# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_calibration_test.gd   (roadmap M7/12)
# Calibration against V's live recordings of the original fight (Xenia, tools/ce/gergoth_log.py: gergoth1 2026-10-26, 6821 frames; gergoth2 2026-10-28, 10720 frames; docs/enemies/gergoth.md
# "Live log"). Every expected value below is a MEASURED number from that log (tick evidence in the docs); Godot must stay within the tolerance.
# Real stage, time stepped by hand at 60 Hz. Ticks = 60 Hz frames.
extends SceneTree
const DT := 1.0 / 60.0

var th := TestHarness.new(self)
var g: EnemyGergoth
var p: Player

# MEASURED excerpts (tick, value) of _scratch/gergoth1.csv
const WALK_A := {"x0": 3346.4, "dir": -1, "x1": 3255.0, "ticks": 107.0}      # rows 375..481, in band, cut at x < 3280
const WALK_B := {"x0": 3177.6, "dir": 1, "x1": 3362.2, "ticks": 268.0}       # rows 660..926, starts outside the band, cut at x > 3360
const WALK_RAGE := {"x0": 3344.3, "dir": -1, "x1": 3252.6, "ticks": 91.0}    # rows 4649..4739, leggings broken (speed 1.2)
const BACK_A := {"x0": 3362.2, "dir": 1, "x1": 3287.0, "ticks": 187.0, "px": 3497.0}       # rows 927..1113 (dir = facing, he moves the other way); px = the logged target x
const BACK_B := {"x0": 3452.9, "dir": 1, "x1": 3302.0, "ticks": 367.0, "px": 3508.0}      # rows 2592..2958, two anim cycles: cut at the first wrap (t3c8 0.066 / t3d0 0.033 at tick 2836 while still in state 15), re-decided "step back" (target ahead, more room behind)
const TURN_TICKS := 145.0               # rows 482..627 / 1676..1821 / 2148..2292 / 3521..3665 / 6076..6220 (144..146)
const WAIT_TICKS := 31.0                # state 14 after turn, laser, lash and fall (30..31)
const LASER_FIRE_TICKS := 211.0         # state 8 (angled set 0x2e..) entry to the 0x30 anim: 66.5 -> 277.7
const LASER_ANIM_END := 121.0           # fire to end of state 8 (rows 222..342)
const RECOIL_V10 := 64.3                # vx 10 ticks after the shot (rows 232, 4443: 64.30 / 64.89)
const RECOIL_END_TICK := 14.0           # vx changes sign 14 ticks after the shot
const LASH_TICKS := 531.0               # state 16 entry to its end (2 runs)
const LASH_SPIT_FIRST := 292.0          # +0xf434 window opens (rows 1248+: tick 292 of the state)
const LASH_SPIT_FRAMES := 88.0          # and stays set for 1.5 s (292..380)
const LEAP1_LAUNCH := 75.0              # shatter: anim 5 step 3 at tick 74..76 (legs broken, speed 1.2)
const LEAP1_DX := 185.5                 # 3310.5 -> 3496.0
const LEAP1_APEX := 85.3                # vy0^2 / 2g (the log pos y reads 87.7 incl. pose offsets: launch y 281.6 -> apex 193.9)
const STOMP_XS := 3336.0                # stomp leap lands at 3335.7..3336.8
const FALL_TICKS := 218.5               # start of anim 0x1f (tick 5547) to the landing anim (5765.5)
const FALL_SPEED := 480.0               # 537.2 -> 1891.9 in 169.5 ticks = 479.5 px/s
const STAND_TICKS := 240.7              # anim 0x17 hold after the landing
const DEATH_TICKS := 213.0              # anim 0x19 once (step counter 5 at +213), thud at +120
# MEASURED excerpts of _scratch/gergoth2.csv (V, 2026-10-28)
const JUMP_A := {"x0": 3306.0, "dir": -1, "px": 3094.0, "launch": 91.0, "ticks": 226.0}   # rows 299..524 (3 jumps: 226 / 227 / 226 ticks, launch at +91)
# jump back + slide (state 17): x0 = state start, vx, landing x, crouch 0x2b / slide 0x2c / stand 0x2d ticks, slide stop x, whole state
const SLIDE_A := {"x0": 3324.2, "dir": -1, "vx": 172.94, "land": 3485.7, "crouch": 105.3, "slide": 90.3, "stop": 3214.6, "stand": 119.0, "ticks": 467.0}   # rows 2666..3131
const SLIDE_B := {"x0": 3351.0, "dir": 1, "vx": -217.56, "land": 3145.5, "crouch": 105.2, "slide": 88.2, "stop": 3416.7, "stand": 120.0, "ticks": 466.0}  # rows 3610..4074
const JB_LAUNCH := 90.5                 # jump back cue: anim 5 step 3 at +90..91 (speed 1.0)
const SHATTER2 := {"x0": 3341.0, "dir": 1, "vx": -202.52, "land": 3126.9}   # gergoth2 rows 5761..5903: the first shatter leap aims like the jump back

func _near(name: String, v: float, want: float, tol: float) -> void:
	th.check(name, absf(v - want) <= tol, "got %.1f want %.1f +-%.1f" % [v, want, tol])

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	GameInput.setup()
	p = Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	so.set_physics_process(false)
	g = so.boss as EnemyGergoth
	g.set_physics_process(false)
	g.jp.set_physics_process(false)
	p.position = Vector2(3128, 350)
	p.fx = p.position.x
	g.receive_hit(1.0)
	for i in 800:   # wake, roar
		_step()
		if g.state == EnemyGergoth.S_IDLE:
			break
	_walks()
	_turn_wait()
	_laser()
	_lash()
	_jump_at_player()
	_jump_back_slide()
	_shatter2_leap()
	_shatter_fall_death()
	_walk_start()
	th.finish()

func _step() -> void:
	g._physics_process(DT)
	g.jp._physics_process(DT)

func _put(x: float, facing: int, st: int) -> void:
	g.position.x = x
	g.position.y = 368.0
	g.facing = facing
	g._place_sprite()
	g.vel = Vector2.ZERO
	g.jp.play(EnemyGergoth.A_IDLE, true)   # (snapped) a decision always starts from the idle pose; the next anim blends over from it
	g.jp.take_root_dx()
	g._enter(st)
	g.decide_t = 1.0e9

# Frames until the state changes (a walk cut changes no state: the decision 0.1 s later does, unless it picks the same state).
func _until_leaves(st: int, maxf := 2000) -> int:
	var n := 0
	while g.state == st and n < maxf:
		_step()
		n += 1
	return n

func _walks() -> void:
	p.position.x = 3128.0
	var cases := {"walk A": [WALK_A, EnemyGergoth.S_WALK, false], "walk B": [WALK_B, EnemyGergoth.S_WALK, false], "walk, legs broken": [WALK_RAGE, EnemyGergoth.S_WALK, true],
		"step back A": [BACK_A, EnemyGergoth.S_BACK, false], "step back B": [BACK_B, EnemyGergoth.S_BACK, false]}
	for name in cases:
		var c: Array = cases[name]
		var m: Dictionary = c[0]
		g.leg_a_broken = c[2]
		g.leg_b_broken = c[2]
		p.position.x = m.get("px", 3128.0)
		_put(m.x0, m.dir, c[1])
		var n := _until_leaves(c[1])
		_near("%s: duration (ticks)" % name, float(n), m.ticks, maxf(12.0, m.ticks * 0.06))
		_near("%s: end x" % name, g.position.x, m.x1, 6.0)
	p.position.x = 3128.0
	g.leg_a_broken = false
	g.leg_b_broken = false
	th.check("walk anim speed is 1.2 once the leggings are broken", _speed_after_break() == 1.2)

func _speed_after_break() -> float:
	g.leg_a_broken = true
	g.play(EnemyGergoth.A_WALK, true)
	var s := g.jp.speed
	g.leg_a_broken = false
	return s

func _turn_wait() -> void:
	_put(3300.0, -1, EnemyGergoth.S_TURN)
	var n := _until_leaves(EnemyGergoth.S_TURN)
	_near("turn: ticks", float(n), TURN_TICKS, 3.0)
	th.check("turn: facing flipped, then the wait state", g.facing == 1 and g.state == EnemyGergoth.S_IDLE)
	g.decide_t = EnemyGergoth.DECIDE_MOVE
	var w := _until_leaves(EnemyGergoth.S_IDLE)
	_near("wait after the turn: ticks (+0xf3c8 = 1.0 runs down twice as fast)", float(w), WAIT_TICKS, 3.0)

func _laser() -> void:
	p.position = Vector2(3100, 176)   # target high: the angled anim set 0x2e..0x30 like the first laser of the log
	g.angled = true
	_put(3338.0, -1, EnemyGergoth.S_LASER)
	var n := 0
	while g.sub < 2 and n < 800:
		_step()
		n += 1
	_near("laser (angled): ticks from the start to the shot", float(n), LASER_FIRE_TICKS, 4.0)
	var x0 := g.position.x
	var v10 := 0.0
	var end_tick := -1
	var f := 0
	while g.state == EnemyGergoth.S_LASER and f < 400:
		_step()
		f += 1
		if f == 10:
			v10 = g.vel.x
		if end_tick < 0 and f > 1 and g.vel.x == 0.0:
			end_tick = f
	_near("laser: recoil speed 10 ticks after the shot (px/s backwards)", v10, RECOIL_V10, 6.0)
	_near("laser: recoil ends (ticks after the shot)", float(end_tick), RECOIL_END_TICK, 2.0)
	th.check("laser: recoil pushes him backwards 10..25 px", g.position.x - x0 > 10.0 and g.position.x - x0 < 25.0, "dx %.1f" % (g.position.x - x0))
	_near("laser: state ends after the 0x30 anim (ticks after the shot)", float(f + 1), LASER_ANIM_END, 4.0)
	g.angled = false

func _lash() -> void:
	p.position = Vector2(3216, 350)
	_put(3290.0, 1, EnemyGergoth.S_LASH)
	var n := 0
	var first := -1
	var on := 0
	while g.state == EnemyGergoth.S_LASH and n < 1200:
		_step()
		n += 1
		if g.lash_on:
			on += 1
			if first < 0:
				first = n
	_near("lash: ticks", float(n), LASH_TICKS, 4.0)
	_near("lash: first shot (tick of the state)", float(first), LASH_SPIT_FIRST, 4.0)
	_near("lash: shot window (frames)", float(on), 90.0, 4.0)   # 1.5 s; the log shows 88 ticks between the first and the last sampled shot

func _jump_at_player() -> void:
	p.position = Vector2(JUMP_A.px, 368)
	p.fx = JUMP_A.px
	_put(JUMP_A.x0, JUMP_A.dir, EnemyGergoth.S_JUMP)
	g.target = p
	var n := 0
	var launch := -1
	var v := Vector2.ZERO
	while g.state == EnemyGergoth.S_JUMP and n < 600:
		_step()
		n += 1
		if launch < 0 and g.sub == 1:
			launch = n
			v = g.vel
	_near("jump at the player: launch (ticks)", float(launch), JUMP_A.launch, 3.0)
	_near("jump at the player: vx (px/s, capped)", v.x, -96.0, 1.0)
	_near("jump at the player: vy0 (px/s)", v.y, -288.0, 1.0)
	_near("jump at the player: whole state (ticks)", float(n), JUMP_A.ticks, 8.0)

func _jump_back_slide() -> void:
	p.position = Vector2(3128, 350)
	for m in [SLIDE_A, SLIDE_B]:
		var name := "jump back + slide (facing %d)" % m.dir
		_put(m.x0, m.dir, EnemyGergoth.S_SLIDE)
		SePlayer.played.clear()
		var n := 0
		var launch := -1
		var vx := 0.0
		var land_x := 0.0
		var t_crouch := -1
		var t_slide := -1
		var t_stand := -1
		while g.state == EnemyGergoth.S_SLIDE and n < 900:
			_step()
			n += 1
			if launch < 0 and g.sub == 1:
				launch = n
				vx = g.vel.x
			if t_slide > 0 and n == t_slide + 1:   # case 5 of 0x82297470 runs from the update after the crouch
				th.check(name + ": the slide sound starts with the slide", SePlayer.played.count("SE_BS_GEGOS_SLIUDE") == 1)
			if t_crouch < 0 and g.sub == 4:
				t_crouch = n
				land_x = g.position.x
			if t_slide < 0 and g.sub == 2:
				t_slide = n
			if t_stand < 0 and g.sub == 3:
				t_stand = n
				_near("%s: slide stop x" % name, g.position.x, m.stop, 12.0)
		_near("%s: launch (ticks)" % name, float(launch), JB_LAUNCH, 3.0)
		_near("%s: vx toward the aim point" % name, vx, m.vx, m.vx * 0.05 * signf(m.vx) + 2.0)
		_near("%s: landing x" % name, land_x, m.land, 6.0)   # exe landing probe + terrain step (2026-11-05): within 2 px of the log
		_near("%s: crouch 0x2b (ticks)" % name, float(t_slide - t_crouch), m.crouch, 3.0)
		_near("%s: slide 0x2c (ticks)" % name, float(t_stand - t_slide), m.slide, 4.0)
		_near("%s: stand up 0x2d (ticks)" % name, float(n - t_stand), m.stand, 3.0)
		_near("%s: whole state (ticks)" % name, float(n), m.ticks, 4.0)
		var w := _until_leaves(EnemyGergoth.S_IDLE, 200) if g.state == EnemyGergoth.S_IDLE else -1
		_near("%s: wait after it (ticks)" % name, float(w), WAIT_TICKS, 3.0)

func _shatter2_leap() -> void:
	p.position = Vector2(3400, 350)
	p.fx = 3400.0
	g.leg_a_broken = true
	g.leg_b_broken = true
	g.hp = g.max_hp * 0.7
	_put(SHATTER2.x0, SHATTER2.dir, EnemyGergoth.S_SHATTER)
	var n := 0
	var vx := 0.0
	while g.sub != 7 and n < 600:
		_step()
		n += 1
		if vx == 0.0 and g.sub == 1:
			vx = g.vel.x
	_near("shatter (gergoth2): first leap vx toward the aim point", vx, SHATTER2.vx, 12.0)
	_near("shatter (gergoth2): first leap landing x", g.position.x, SHATTER2.land, 6.0)
	g.leg_a_broken = false
	g.leg_b_broken = false

func _shatter_fall_death() -> void:
	p.position = Vector2(3128, 350)
	p.fx = 3128.0
	g.leg_a_broken = true   # the log's shatter ran with broken leggings (anim speed 1.2)
	g.leg_b_broken = true
	g.hp = g.max_hp * 0.7
	_put(3326.0, -1, EnemyGergoth.S_SHATTER)
	var n := 0
	var launch := -1
	var y0 := 0.0
	var apex := 1.0e9
	var x_launch := 0.0
	var landed_x := 0.0
	var stomp_x := 0.0
	var fall_start := -1
	var hold_y := 0.0
	var hold_dev := 0.0
	var stomped_floors := 0
	var quads_n := 0
	var cracked_floors := 0
	var fall_end := -1
	var vmax := 0.0
	var fall_n := 0
	var prev_fall_y := 0.0
	while n < 3000:
		_step()
		n += 1
		if launch < 0 and g.sub == 1:
			launch = n
			y0 = g.position.y
			x_launch = g.position.x
		if launch >= 0 and landed_x == 0.0 and g.sub == 7:
			landed_x = g.position.x
		if launch >= 0 and g.sub == 1:
			apex = minf(apex, g.position.y)
		if g.sub == 5 and stomp_x == 0.0:
			stomp_x = g.position.x
		if g.state == EnemyGergoth.S_SHATTER and g.sub == 5:   # anim 0x1e: the stomped floor's quad colliders carry him
			if hold_y == 0.0:
				hold_y = g.position.y
				for f in g.fafni_floors:
					if is_instance_valid(f) and f.state == GimmickFafniFloor.STOMPED:
						stomped_floors += 1
						quads_n += f.quads.size()
			hold_dev = maxf(hold_dev, absf(g.position.y - hold_y))
		if g.state == EnemyGergoth.S_SHATTER and g.sub == 6 and fall_start < 0:
			fall_start = n
		if fall_start >= 0 and n == fall_start + 3:   # the crack ray runs every frame of anim 0x1f
			for f in g.fafni_floors:
				if is_instance_valid(f) and f.state == GimmickFafniFloor.CRACKED and f.quads.is_empty():
					cracked_floors += 1
		if g.state == EnemyGergoth.S_FALL and g.sub == 0:
			fall_n += 1
			if fall_n == 10:
				vmax = g.position.y - prev_fall_y   # the position step: the capped mover moves 8 px per tick (vel.y itself stays the carried ~496)
			prev_fall_y = g.position.y
		if g.state == EnemyGergoth.S_FALL and g.sub == 1 and fall_end < 0:
			fall_end = n
			break
	_near("shatter: leap cue (ticks, legs broken)", float(launch), LEAP1_LAUNCH, 3.0)
	_near("shatter: first leap lands at the measured x (3496; the arena clamp keeps him inside the right wall)", landed_x, 3496.0, 14.0)
	_near("shatter: first leap apex height", y0 - apex, LEAP1_APEX, 6.0)
	_near("shatter: stomp x", stomp_x, STOMP_XS, 12.0)
	th.check("shatter: the stomp leaves a STOMPED floor with two quad colliders, and he stays on them during anim 0x1e", stomped_floors == 1 and quads_n == 2 and hold_dev < 0.5, "floors %d quads %d dev %.2f" % [stomped_floors, quads_n, hold_dev])
	th.check("shatter: his anim-0x1f crack ray turns the stomped floor into a cracked one (quads gone) so he falls", cracked_floors >= 1, str(cracked_floors))
	_near("shatter: anim 0x1f start to the landing (ticks)", float(fall_end - fall_start), FALL_TICKS, 12.0)
	_near("fall speed in state 13 (px/s, position step of the capped mover)", vmax * 60.0, FALL_SPEED, 1.0)
	# stand (anim 0x17 loop) then head: from the landing
	var s := 0
	while g.state == EnemyGergoth.S_FALL and g.sub < 2 and s < 400:
		_step()
		s += 1
	var st := 0
	while g.state == EnemyGergoth.S_FALL and g.sub == 2 and st < 900:
		_step()
		st += 1
	_near("fall: anim 0x17 hold before the head anim (ticks)", float(st), STAND_TICKS, 4.0)
	# death: a kill during the fall (state 13) waits for its end (+0xf3c0, 0x82290f48); the log shows the same after a turn (death starts the tick the turn ends)
	g.hp = 1.0
	g.receive_hit(100.0)
	th.check("kill during the fall is deferred (death_pending, still state 13)", g.death_pending and g.state == EnemyGergoth.S_FALL)
	var fw := 0
	while g.state != EnemyGergoth.S_DEATH and fw < 900:
		_step()
		fw += 1
	th.check("the deferred death starts when the fall state ends", g.state == EnemyGergoth.S_DEATH, "after %d ticks" % fw)
	var d := 0
	while not g.finished and d < 600:
		_step()
		d += 1
	_near("death: anim 0x19 once (ticks)", float(d), DEATH_TICKS, 3.0)
	# exe aim formulas (0x82292080 / 0x82297470 / 0x82295d68): vx = sign(dx) x |(dx, dy)|, object point = floor - 86.379; logged launches
	g.position = Vector2(3290.478, 368.0)
	_near("aim: jump at the player is capped at 96", g._aim_vx(3094.211, 352.5, EnemyGergoth.JUMP_VX_MAX), -96.0, 0.01)
	g.position = Vector2(3366.522, 368.0)
	_near("aim: jump back = the whole vector length (log gergoth2 217.565)", g._aim_vx(3161.0, 353.0, INF), -217.565, 0.05)
	g.position = Vector2(3310.478, 368.0)
	_near("aim: shatter leap (log gergoth1 172.94)", g._aim_vx(3468.0, 353.0, INF), 172.94, 0.05)
	g.position = Vector2(3165.119, 368.0)
	g.facing = -1
	_near("aim: stomp leap vx = -|x - 3320| x s (log gergoth1 154.881)", -g.facing * absf(g.position.x - EnemyGergoth.STOMP_MID), 154.881, 0.001)
	# constants measured in V's second Xenia log (gergoth2, 2026-10-28)
	_near("jump at the player: vx cap (px/s)", EnemyGergoth.JUMP_VX_MAX, 96.0, 0.5)
	_near("jump launch vy0 (px/s)", EnemyGergoth.JUMP_VY, -288.0, 0.5)
	_near("slide start speed (px/s; CONFIRMED code 240, the log mean 236)", EnemyGergoth.SLIDE_V, 240.0, 0.5)
	_near("slide deceleration (px/s^2)", EnemyGergoth.SLIDE_DECEL, 90.0, 3.0)
	_near("vacuum pull (CONFIRMED message 0x205): d.x t^2 / 256 at d.x = 200, t = 1.5", 200.0 * 1.5 * 1.5 * EnemyGergoth.VAC_PULL_K, 1.7578, 0.001)
	_near("vacuum inhale time (s)", EnemyGergoth.VAC_TIME, 3.0, 0.01)
	_near("organ lash squat and lash (s)", EnemyGergoth.SQUAT_T + EnemyGergoth.LASH_T, 6.0, 0.01)


# Walk start (request 0x822913f0: blend byte +0x78 = 0, re-pin 0x823d0e48): from the idle pose the root motion alone gives V's logged distances
# 37 / 91 / 185 px at ticks 25 / 107 / 267, no extra push.
func _walk_start() -> void:
	var jp := JntPlayer.new()
	root.add_child(jp)
	jp.set_physics_process(false)
	jp.load_dir("res://assets/enemies/boss_fafni_00")
	jp.ground_anchor = true
	jp.play(EnemyGergoth.A_IDLE, true)
	jp.take_root_dx()
	jp.play(0, true, 0, EnemyGergoth.SNAP_ANIMS.has(0))
	var x := 0.0
	var at := {}
	for i in range(1, 268):
		jp.tick()
		x += jp.take_root_dx()
		jp.position.x = x   # the object moves with it
		if i in [25, 107, 267]: at[i] = absf(x)
	_near("walk start: 25 ticks", at[25], 37.0, 1.5)
	_near("walk start: 107 ticks", at[107], 91.0, 1.5)
	_near("walk start: 267 ticks", at[267], 185.0, 1.5)
	jp.queue_free()
