# Yorick skull physics trace: godot --headless --path godot --script res://tests/enemies/yorick_skull_trace_test.gd
# Logs position / velocity per frame after a kick and a toss on an in-memory StageHit and checks the values read from
# 0x824f8af0 / 0x824f7eb8 / 0x824f9100 / 0x824f95d8 (docs/enemies/succ.md "Skull").
extends SceneTree
const DT := 1.0 / 60.0
const FLOOR_Y := 320
var th := TestHarness.new(self)

func _grid() -> StageHit:   # 64 x 32 tiles: floor row 20 (y 320), wall column 50 (x 800), one 0x41 slope tile at (10, 19)
	var h := StageHit.new()
	h.w = 64
	h.h = 32
	h.data = PackedByteArray()
	h.data.resize(h.w * h.h * 2)
	for ty in h.h:
		for tx in h.w:
			var t := 0
			if ty >= 20 or tx == 50: t = 3
			h.data[(ty * h.w + tx) * 2 + 1] = t
	h.set_type(10, 19, 0x41)
	return h

func _skull(h: StageHit, p: Vector2) -> EnemyYorickSkull:
	var s := EnemyYorickSkull.new()   # not in the tree: stepped by hand at a fixed 1/60 s
	s.hit = h
	s.position = p
	s.step(DT)   # state 0 -> 1 (init tick)
	for i in 30: s.step(DT)   # settle on the floor
	return s

func _run(s: EnemyYorickSkull, tag: String, frames: int) -> Dictionary:
	var r := {"harm_frames": 0, "bounces": [], "min_y": s.position.y, "rest_frame": -1}
	var last_vy := s.vel.y
	for f in frames:
		var b0 := s.bounces
		s.step(DT)
		if s.bounces != b0: r.bounces.append([f, last_vy, s.vel])
		if s.harmful: r.harm_frames += 1
		r.min_y = minf(r.min_y, s.position.y)
		if r.rest_frame < 0 and not s.moving(): r.rest_frame = f
		if f < 40 or f % 10 == 0:
			print("%s f%03d pos (%.2f, %.2f) vel (%.2f, %.2f) b%d mode%d" % [tag, f, s.position.x, s.position.y, s.vel.x, s.vel.y, s.bounces, s.mode])
		last_vy = s.vel.y
	return r

func _init() -> void:
	SePlayer.enabled = false
	th.check("constants", EnemyYorickSkull.GRAVITY == 300.0 and EnemyYorickSkull.MOVING == 10.0 and EnemyYorickSkull.WALL_BOUNCE == -0.7
		and EnemyYorickSkull.BOUNCE_X == 0.7 and EnemyYorickSkull.BOUNCE_Y == -0.7 and EnemyYorickSkull.BOX == 5.0 and EnemyYorickSkull.HALF == 3.0)
	var h := _grid()

	# kick: (200, -120) mode 1 from a resting skull
	var s := _skull(h, Vector2(300, FLOOR_Y - 5))
	# a resting skull keeps micro-bouncing inside the floor's top pixel row (every contact runs the handler)
	th.check("rests on the floor (feet on the top solid row)", absf(s.position.y - (FLOOR_Y - EnemyYorickSkull.BOX)) < 1.0 and not s.moving(), str(s.position))
	var x0 := s.position.x
	s.launch(Vector2(200.7, -120.4), EnemyYorickSkull.M_KICK)
	th.check("launch truncates to whole px/s, bounces = 0, spin 0.1", s.vel == Vector2(200, -120) and s.bounces == 0 and s.spin == 0.1, str(s.vel))
	var y_rest := s.position.y   # SO-P6-1: the exact mover rests with (int)(y + 5 + 1) on the floor top row (y = 314.065, succ.md Body mover), not at 315
	s.step(DT)
	th.check("frame 1: moved by the old v, then gravity 300 px/s^2", is_equal_approx(s.position.x, x0 + 200.0 * DT) and is_equal_approx(s.vel.y, -120.0 + 5.0), str(s.vel))
	th.check("in flight: harmful (mode 1), spin from launch", s.harmful and is_equal_approx(s.angle, -0.1))
	var r := _run(s, "kick", 240)
	var first: Array = r.bounces[0] if r.bounces.size() > 0 else []
	# the contact frame adds this frame's gravity (Think) before the mover calls the handler
	th.check("first floor bounce: vy x -0.7, vx x 0.7", first.size() == 3 and is_equal_approx(first[2].y, (first[1] + 300.0 * DT) * -0.7) and is_equal_approx(first[2].x, 200.0 * 0.7), str(first))
	th.check("bounces keep counting while resting (>= 5)", s.bounces >= 5, str(s.bounces))
	th.check("comes to rest and stops hurting", r.rest_frame > 0 and not s.harmful and s.mode == 0, "rest f%d" % r.rest_frame)
	th.check("apex about 24 px above the start (120^2 / 600)", absf((y_rest - r.min_y) - 24.0) < 1.5, str(y_rest - r.min_y))   # measured from the exe rest height (was 315: 25.93 before SO-P6-1, now 24.99)
	print("kick travel %.1f px, rest frame %d, bounces %s" % [s.position.x - x0, r.rest_frame, str(r.bounces.slice(0, 5))])

	# launch while still in flight (no bounce yet): velocity kept, mode/spin reset
	var s2 := _skull(h, Vector2(200, FLOOR_Y - 5))
	s2.launch(Vector2(-100, -50), EnemyYorickSkull.M_TOSS)
	s2.step(DT)
	var v_before := s2.vel
	s2.launch(Vector2(300, -300), EnemyYorickSkull.M_KICK)
	th.check("re-launch before a bounce keeps v", s2.vel == v_before and s2.mode == EnemyYorickSkull.M_KICK and s2.spin == 0.1, str(s2.vel))

	# toss: (100, -50) mode 0 never hurts
	var s3 := _skull(h, Vector2(400, FLOOR_Y - 5))
	s3.launch(Vector2(-100, -50), EnemyYorickSkull.M_TOSS)
	th.check("toss spin -0.1 for vx < 0", s3.spin == -0.1)
	var r3 := _run(s3, "toss", 120)
	th.check("toss never harmful", r3.harm_frames == 0)
	th.check("toss goes left and rests", s3.position.x < 400.0 and not s3.moving(), str(s3.position))

	# wall: kick into the wall column at x 800; the x+8 probe flips vx x -0.7
	var s4 := _skull(h, Vector2(780, FLOOR_Y - 5))
	s4.launch(Vector2(200, -120), EnemyYorickSkull.M_KICK)
	var flipped := Vector2.ZERO
	for f in 60:
		var vx := s4.vel.x
		s4.step(DT)
		if vx > 0.0 and s4.vel.x < 0.0:
			flipped = Vector2(vx, s4.vel.x)
			break
	th.check("wall bounce vx x -0.7", flipped != Vector2.ZERO and is_equal_approx(flipped.y, flipped.x * -0.7), str(flipped))
	th.check("never inside the wall", s4.position.x + EnemyYorickSkull.BOX <= 800.0, str(s4.position))

	# slope 0x41 ("\", downhill to the right): a skull on it gains vx += 300 dt per contact
	var s5 := EnemyYorickSkull.new()
	s5.hit = h
	s5.position = Vector2(164, 300)
	s5.step(DT)
	var gained := false
	for f in 60:
		s5.step(DT)
		if s5.vel.x > 0.0: gained = true
	th.check("slope 0x41 pushes right", gained, str(s5.vel))
	# breakable: 10 HP, player hits (0x824f97a8); a dive kick first sends it off at 150 px/s away from the attacker
	var s6 := _skull(h, Vector2(500, FLOOR_Y - 5))
	var dk := s6.take_player_hit(2.0, 0, s6.position + Vector2(-20, 0), true)
	th.check("dive kick: v = direction x 150, bounces 0", is_equal_approx(s6.vel.length(), 150.0) and s6.vel.x > 0.0 and s6.bounces == 0, str(s6.vel))
	th.check("hit damages the 10 HP skull", dk >= 1.0 and s6.hp == EnemyYorickSkull.HP_MAX - dk, "d %s hp %s" % [dk, s6.hp])
	var n := 1
	while not s6.dead and n < 20:
		s6.take_player_hit(2.0, 0, s6.position + Vector2(-20, 0))
		n += 1
	th.check("breaks at 0 HP", s6.dead and s6.hp <= 0.0 and s6.hit_rects().is_empty(), "%d hits" % n)
	var s6b := _skull(h, Vector2(500, FLOOR_Y - 5))
	s6b.take_player_hit(2.0, 0x100000, s6b.position + Vector2(-20, 0), true)   # DLL state 0xa: the slide also adds (0, -50) (0x824f9ae0)
	th.check("slide: v = direction x 150 + (0, -50)", s6b.vel.is_equal_approx(Vector2(150, -50)), str(s6b.vel))
	# PS3-succ-2: SetDamage 0x824f97a8 adds normalize(attacker region direction) x attacker knock word to the velocity
	var s7 := _skull(h, Vector2(500, FLOOR_Y - 5))
	s7.vel = Vector2(10, -20)
	HitCheck.mark_attack(s7, s7.position + Vector2(-20, 0), 120.0, Vector2(0, -3))
	s7.take_player_hit(2.0, 0, s7.position + Vector2(-20, 0))
	th.check("skull knock: v += unit(region dir) x knock", s7.vel.is_equal_approx(Vector2(10, -140)), str(s7.vel))
	var s8 := _skull(h, Vector2(500, FLOOR_Y - 5))
	s8.vel = Vector2.ZERO
	HitCheck.mark_attack(s8, s8.position + Vector2(-20, 0), 100.0)
	s8.take_player_hit(2.0, 0, s8.position + Vector2(-20, 0))
	th.check("skull knock without region vector: away from attacker", s8.vel.is_equal_approx(Vector2(100, 0)), str(s8.vel))
	th.finish()
