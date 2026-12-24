# Headless test: godot --headless --path godot --script res://tests/enemies/specter_exe_test.gd   (docs/enemies/spec00.md, roadmap M4)
# Exe values of the Specter ("spec00"): spawn (HP 13, anim 4 looped, speed frand(20, 60), dir = facing, oscillator rates pi/2 / pi/4), the
# body box 14 x 19 at the drawn point (logic + facing x 11.5 + bob), the accelerate (30 px/s^2 to 100) + brake (45 px/s^2; the turn waits
# for pulse 0) drift, the seen (192 px) range, chase / head-back picks, the death alpha arithmetic (always 0) + removal after 1 s, the
# lantern (no hit box: not breakable, rule 9; released on death, falls, breaks on the floor into shards + fire, all free themselves) and
# that a held lantern goes with its owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
"""

var hit: StageHit
func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = 40
	h.data.resize(120 * 40 * 2)
	for x in 120:
		for y in 40:
			h.data[(y * 120 + x) * 2] = 0
			h.data[(y * 120 + x) * 2 + 1] = 3 if y >= 20 else 0
	return h

func _make(target: Node2D, x: float) -> EnemySpecter:
	var m := EnemySpecter.new()
	m.position = Vector2(x, 300)
	m.hit = hit
	m.is_solid = hit.point
	root.add_child(m)
	m.setup("res://assets/enemies/spec00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/spec00/enemy.json")), target)
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	SePlayer.enabled = false
	hit = _grid()
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(2000, 300)
	root.add_child(p)

	# ---- spawn
	var m := _make(p, 200)
	await _frames(2)
	th.check("hp 13 from EnemyParam", m.stats.record.o06 == 13, str(m.stats.record.o06))
	th.check("state 0 drift, anim 4 looped", m.state == EnemySpecter.S_DRIFT and m.spr.animation == &"a004", str(m.state, m.spr.animation))
	th.check("speed frand(20, 60) + 30 dt, dir = (facing, 0)", m.speed >= 20.0 and m.speed <= 61.0 and m.dir == Vector2(float(m.facing), 0.0), str(m.speed, m.dir))
	th.check("oscillator rates pi/2, pi/4 (static init 0x827da6f0 / 0x827da708)", is_equal_approx(EnemySpecter.BOB_RATE, PI / 2.0) and is_equal_approx(EnemySpecter.PULSE_RATE, PI / 4.0))
	th.check("body box 0 = 14 x 19 (hurt)", m.hurt_boxes().size() == 1 and m.hurt_boxes()[0].size == Vector2(14, 19), str(m.hurt_boxes()))
	th.check("drawn point = logic + (facing x 11.5, bob)", m.position.is_equal_approx(m._logic() + Vector2(11.5 * m.facing, m.bob)), str(m.position, m._logic()))
	await _frames(3)
	th.check("lantern held at the anchor + (0, 9)", m.lantern != null and m.lantern.mode == 0 and m.lantern.held and m.lantern.position.distance_to(m.lantern.anchor + Vector2(0, 9)) < 2.0, str(m.lantern.position, m.lantern.anchor))
	th.check("rule 9: the lantern has no hit / hurt box (not breakable)", not m.lantern.has_method("hurt_rect") and not m.lantern.has_method("take_player_hit") and not ("harmful" in m.lantern))
	th.check("pulse = int(abs(sin) x 255)", m.pulse_mag == int(absf(sin(m.pulse_angle)) * 255.0), str(m.pulse_mag))

	# ---- drift: accelerates at 30 px/s^2 to 100
	m.speed = 20.0   # below 60 for all 30 frames: with home range 0 (fresh heap) a start speed > ~50 reaches 60 and brakes (spec00.md)
	var s0 := m.speed
	await _frames(30)
	th.check("state 0 accelerates (30 px/s^2)", m.speed > s0 + 10.0 and m.speed <= EnemySpecter.SPEED_CAP, str(s0, " -> ", m.speed))
	th.check("velocity = dir x speed", m.vel.is_equal_approx(m.dir * m.speed), str(m.vel, m.dir * m.speed))

	# ---- home range: drifting away from home brakes; the turn waits for pulse 0, then dir reverses at speed < 0
	m.home = m._logic() + Vector2(-100, 0)
	m.target_pt = m.home
	m.home_range = 64.0
	m.dir = Vector2(1, 0)
	m.facing = 1
	m.face_off = 11.5
	m.speed = 100.0
	await _frames(2)
	th.check("strayed > home range, moving away -> brake (state 1)", m.state == EnemySpecter.S_BRAKE, str(m.state))
	var b0 := m.speed
	await _frames(10)
	th.check("brake decelerates at 45 px/s^2", m.speed < b0 - 5.0, str(b0, " -> ", m.speed))
	var turned := await _until(func(): return m.flipped, 600)
	th.check("the turn happens on a pulse-0 update", turned and m.facing == -1 and is_equal_approx(m.face_off, -11.5), str(m.facing, m.pulse_mag))
	var rev := await _until(func(): return m.state == EnemySpecter.S_DRIFT and m.dir.x < 0.0, 600)
	th.check("then it reverses direction and drifts again", rev, str(m.dir))
	m.queue_free()
	await _frames(1)

	# ---- seen (192 px), chase pick: player in front -> 2, behind -> 1
	p.position = Vector2(500, 300)
	m = _make(p, 200)
	await _frames(2)
	th.check("player 300 px away: not seen", not m.seen, str(m._logic().distance_to(m._tp())))
	m.facing = 1
	p.position = m._logic() + Vector2(150, 20.5)
	m.player_pt = m._tp()
	th.check("player in front -> 2", m._front(m.player_pt))
	m.next = -1
	m._pick_player()
	th.check("pick 2 (chase)", m.next == EnemySpecter.S_AIM, str(m.next))
	m.next = -1
	m.facing = -1
	m._pick_player()
	th.check("player behind -> 1 (turn)", m.next == EnemySpecter.S_BRAKE, str(m.next))
	m.next = -1
	await _frames(2)
	th.check("player 150 px away: seen", m.seen)
	m.queue_free()
	await _frames(1)

	# ---- death alpha arithmetic: f32(pulse x t + 4294967040) always has alpha byte 0
	var all0 := true
	for pv in [0, 1, 64, 127, 128, 129, 200, 255]:
		for t in [1.0, 0.99, 0.5, 0.1, 0.0]:
			if EnemySpecter.death_alpha(pv, t) != 0: all0 = false
	th.check("death alpha byte is 0 for every pulse / time (single-precision sum)", all0)

	# ---- death: invisible, lantern released (falls, breaks on the floor at y 160), removed after 1 s; everything frees itself
	p.position = Vector2(2000, 300)
	m = _make(p, 200)
	m.position = Vector2(200, 120)
	await _frames(5)
	var ln: SpecterLantern = m.lantern
	m.kill()
	await _frames(2)
	th.check("OnDeath: state 4, anim 0, alpha 0, lantern released", m.state == EnemySpecter.S_DEATH and m.spr.animation == &"a000" and m.alpha_byte == 0 and ln.released and m.lantern == null, str(m.state, " ", m.alpha_byte))
	th.check("no boxes while dying", m.hurt_boxes().is_empty() and m.contact_boxes().is_empty())
	var fell := await _until(func(): return ln.mode == 1 and ln.vel.y > 50.0, 30)
	th.check("released lantern falls (vx 0, vy += 588 dt)", fell and ln.vel.x == 0.0, str(ln.vel))
	var broke := false
	for i in 120:
		await physics_frame
		if not is_instance_valid(ln) or ln.dead:
			broke = true
			break
	th.check("lantern breaks on the floor", broke)
	var shards := 0
	var fires := 0
	for c in root.get_children():
		if c is SpecterShard: shards += 1
		if c is SpecterFire: fires += 1
	th.check("break: 5..7 shards + one fire", shards >= 5 and shards <= 7 and fires == 1, str(shards, " ", fires))
	var gone := await _until(func(): return m.removed, 120)
	th.check("removed after the 1 s death state", gone)
	m.queue_free()
	await _frames(150)
	var left := 0
	for c in root.get_children():
		if c is SpecterLantern or c is SpecterGlow or c is SpecterShard or c is SpecterFire: left += 1
	th.check("lantern, glow, shards and fire freed themselves", left == 0, str(left))

	# ---- owner removed while holding: the lantern goes at once (destructor 0x82487e90), its glow fades out within 1 s
	m = _make(p, 200)
	await _frames(10)
	var ln2: SpecterLantern = m.lantern
	th.check("glow trail emits points", ln2.glow != null and is_instance_valid(ln2.glow) and ln2.glow.alive() > 0, str(ln2.glow.alive() if ln2.glow else -1))
	m.queue_free()
	await _frames(80)
	var left2 := 0
	for c in root.get_children():
		if c is SpecterLantern or c is SpecterGlow: left2 += 1
	th.check("owner removed: the held lantern and its glow are gone", left2 == 0, str(left2))

	# ---- RQ-spec00-1: a released lantern breaks on a one-way floor (tile type 1) too
	var ow := StageHit.new()
	ow.w = 40
	ow.h = 40
	ow.data.resize(40 * 40 * 2)
	for tx in 40:
		ow.set_type(tx, 12, 1)
	m = _make(p, 200)
	m.hit = ow
	await _frames(10)
	var ln3: SpecterLantern = m.lantern
	ln3.position = Vector2(200, 100)
	ln3.held = false
	ln3.mode = 1
	var y3 := 0.0
	for i in 120:
		await physics_frame
		if not is_instance_valid(ln3) or ln3.mode == 2:
			break
		y3 = ln3.position.y
	th.check("a falling lantern breaks at the one-way floor row (y 192)", y3 > 100.0 and y3 < 192.0, str(y3))
	m.queue_free()
	await _frames(80)

	th.finish()
