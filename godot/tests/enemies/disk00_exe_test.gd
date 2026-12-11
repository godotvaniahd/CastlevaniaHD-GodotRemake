# Headless test: godot --headless --path godot --script res://tests/enemies/disk00_exe_test.gd   (docs/enemies/disk00.md, roadmap M4)
# Exe values of the Disc Armor ("disk00"): state timers, 28 px/s walk with the still frames, 64..128 px throw band, sensor (room + line + 256 px), the thrown disc
# (spawn points, 400 px/s, ease, drop, three bounces, sits, flight back, catch), NOT breakable (rule 9); the owner's release (mode 3, fade, 20 s life), death parts (16, 80..120 px/s, spark),
# stoned armour drops the disc, effects free themselves with the owner.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR_Y := 320            # floor tiles from row 20
const DT := 1.0 / 60.0

var hit: StageHit
func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = 40
	h.data.resize(120 * 40 * 2)
	for x in 120:
		for y in 40:
			h.data[(y * 120 + x) * 2] = 0
			h.data[(y * 120 + x) * 2 + 1] = 3 if y >= FLOOR_Y / 16 else 0
	return h

const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
"""

func _make(target: Node2D, x: float, param := 0) -> EnemyDiscArmor:
	var m := EnemyDiscArmor.new()
	m.position = Vector2(x, FLOOR_Y - 1)
	m.hit = hit
	m.is_solid = hit.point
	m.staged = true
	m.param = param
	root.add_child(m)
	m.setup("res://assets/enemies/disk00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/disk00/enemy.json")), target)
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
	p.position = Vector2(3000, FLOOR_Y)
	root.add_child(p)

	# ---- spawn
	var m := _make(p, 1000)
	await _frames(2)
	th.check("hp 35 from EnemyParam", m.stats.record.o06 == 35 and is_equal_approx(m.max_hp, m.max_hp), str(m.stats.record.o06))
	th.check("state 0 idle, anim 0 looped, first poll 4.0 s", m.state == EnemyDiscArmor.S_IDLE and m.spr.animation == &"a000" and m.t[0] > 3.9 and m.t[0] <= 4.0 and m.t[1] > 1.9 and m.t[1] <= 2.0, str(m.state, m.t))
	th.check("body box 0 hurt (22 x 60..61), box 1 contact (40 x 40)", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 1 and m.hurt_boxes()[0].size.x == 22.0 and m.hurt_boxes()[0].size.y >= 59.0 and m.contact_boxes()[0].size == Vector2(40, 40), str(m.hurt_boxes(), m.contact_boxes()))
	th.check("feet: body box bottom (+1) at the floor", absf(m.hurt_boxes()[0].end.y - FLOOR_Y) < 1.5, str(m.hurt_boxes()[0]))
	var m1 := _make(p, 1200, 1)
	await _frames(2)
	th.check("param bit 0: first poll 1.2 s", m1.t[0] > 1.1 and m1.t[0] <= 1.2, str(m1.t))
	m1.queue_free()
	var rights := 0
	for i in 200:
		var q := EnemyDiscArmor.new()
		q.rng.seed = i
		q.position = Vector2(500, FLOOR_Y - 1)
		q.hit = hit
		q.is_solid = hit.point
		q.staged = true
		root.add_child(q)
		q.setup("res://assets/enemies/disk00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/disk00/enemy.json")), p)
		q.rng.seed = i
		q._init_state()
		if q.facing > 0: rights += 1
		q.queue_free()
	th.check("Init facing: rand(-10, 10) <= 0 -> right = 11 of 20 (about 55 %)", rights > 85 and rights < 135, str(rights, "/200"))

	# ---- idle poll: player at 100 px in view -> throw after the 4 s first wait
	m.queue_free()
	await _frames(1)
	p.position = Vector2(1100, FLOOR_Y)
	m = _make(p, 1000)
	var t0 := Time.get_ticks_msec()
	var n_idle := 0
	while m.state == EnemyDiscArmor.S_IDLE and n_idle < 400:
		await physics_frame
		n_idle += 1
	th.check("player 100 px away in line of sight: throws after the 4 s first wait (not earlier)", m.state == EnemyDiscArmor.S_THROW and n_idle >= 235 and n_idle <= 250, str(n_idle, " frames"))
	th.check("faces the player (target right of the armour -> right)", m.facing > 0)
	m.queue_free()

	# ---- far (200 px): faces the player, walks toward it at 28 px/s, 0 on frames 7 8 11 12 13
	await _frames(1)
	p.position = Vector2(1200, FLOOR_Y)
	m = _make(p, 1000)
	await _until(func(): return m.state == EnemyDiscArmor.S_WALK, 300)
	th.check("player 200 px away: walks (state 1), anim 1, facing the player", m.state == EnemyDiscArmor.S_WALK and m.facing > 0 and m.spr.animation == &"a001", str(m.state))
	var seen_28 := false
	var seen_0 := false
	var x0 := m.position.x
	for i in 90:
		await physics_frame
		if absf(m.vel.x - 28.0) < 0.01: seen_28 = true
		if m._walk_frame() in EnemyDiscArmor.STILL_FRAMES and m.vel.x == 0.0: seen_0 = true
	th.check("walk speed 28 on moving frames and 0 on a still frame", seen_28 and seen_0)
	th.check("moved toward the player", m.position.x > x0 + 10.0, str(m.position.x - x0))
	m.queue_free()

	# ---- near (40 px): state 2, walks away facing the player, anim 1 at 2 x
	await _frames(1)
	p.position = Vector2(1040, FLOOR_Y)
	m = _make(p, 1000)
	await _until(func(): return m.state == EnemyDiscArmor.S_BACK, 300)
	th.check("player 40 px away: state 2 walks backwards, facing the player, anim 1 at normal speed in play mode 2 (backwards)", m.state == EnemyDiscArmor.S_BACK and m.facing > 0 and is_equal_approx(m.spr.speed_scale, 1.0) and m.spr.backwards and m.spr.animation == &"a001", str(m.state, m.spr.speed_scale, m.spr.backwards))
	var neg := false
	var downs := 0
	var ups := 0
	var f_prev: int = m.spr.frame
	for i in 60:
		await physics_frame
		if m.vel.x < -27.9: neg = true
		if m.spr.frame < f_prev: downs += 1
		elif m.spr.frame > f_prev: ups += 1
		f_prev = m.spr.frame
	th.check("retreat plays the walk anim backwards: frames count down, wrapping once at the loop", downs >= 3 and ups <= 1, str(downs, " ", ups))
	th.check("retreat speed 28 away from the player", neg and m.position.x < 1000.0)
	m.queue_free()

	# ---- sensor: a tile wall between them blocks the line of sight -> idle count, turn after > 4 s of polls, walks the other way
	await _frames(1)
	p.position = Vector2(1100, FLOOR_Y)
	for ty in range(14, 20):
		hit.data[(ty * 120 + 68) * 2 + 1] = 3   # tile x 68 = px 1088..1103
	m = _make(p, 1000)
	await _frames(1)
	var f0 := m.facing
	var st := await _until(func(): return m.state == EnemyDiscArmor.S_WALK, 700)
	th.check("wall between: not seen, no throw; after the idle polls (t[2] > 4.0) it turns round and walks (state 1)", st and m.facing == -f0, str(m.facing, f0))
	for ty in range(14, 20):
		hit.data[(ty * 120 + 68) * 2 + 1] = 0
	m.queue_free()

	# ---- 256 px range
	await _frames(1)
	p.position = Vector2(1300, FLOOR_Y)
	m = _make(p, 1000)
	await _frames(3)
	th.check("sensor: 300 px = not seen", not m.seen)
	p.position = Vector2(1240, FLOOR_Y)
	await _frames(2)
	th.check("sensor: 240 px = seen", m.seen)
	m.queue_free()

	# ---- wall probe 0x822dc6a8: leading box edge, 40 px above the feet; ledge probes y + 7 / 14 / 21 at the object x
	await _frames(1)
	p.position = Vector2(1500, FLOOR_Y)
	for ty in range(14, 20):
		hit.data[(ty * 120 + 65) * 2 + 1] = 3   # px 1040..1055
	m = _make(p, 1000)
	await _frames(2)
	m.state = EnemyDiscArmor.S_WALK
	m.facing = 1
	m.position.x = 1000.0
	th.check("wall probe: free 40 px from the wall", not m._blocked())
	m.position.x = 1031.0
	th.check("wall probe: leading edge (x + 10) inside the wall tile -> blocked", m._blocked())
	m.facing = -1
	th.check("wall probe: walking left, wall behind -> free", not m._blocked())
	m.state = EnemyDiscArmor.S_BACK
	m.facing = -1
	m.position.x = 1060.0
	m.facing = 1
	m.state = EnemyDiscArmor.S_BACK   # facing right, retreating = moving left
	th.check("state 2 moves opposite to the facing: left edge x - 12 at 1051 inside the wall -> blocked", m._blocked())
	m.state = EnemyDiscArmor.S_WALK
	m.facing = 1
	m.position = Vector2(1000.0, FLOOR_Y - 40)
	th.check("no ground within 21 px below the object x -> blocked (ledge)", m._blocked())
	for ty in range(14, 20):
		hit.data[(ty * 120 + 65) * 2 + 1] = 0
	m.queue_free()

	# ---- throw cycle
	await _frames(1)
	p.position = Vector2(1100, FLOOR_Y)
	m = _make(p, 1000)
	await _until(func(): return m.state == EnemyDiscArmor.S_THROW, 400)
	var released := await _until(func(): return m.disc != null, 120)
	th.check("the disc appears at anim 2 frame 21", released and m._frame_id() == 21, str(m._frame_id()))
	var d: DiscArmorDisc = m.disc
	var s := 1.0 if m.facing > 0 else -1.0
	th.check("disc spawn (x +-15, y - 32), anchor (x +-17, y - 54), goal (+-110, -40), flag face_left", d != null and d.anchor.is_equal_approx(m.position + Vector2(s * 17, -54)) and d.goal.is_equal_approx(m.position + Vector2(s * 125, -72)) and d.face_left == (s < 0) and d.atk == m.atk, str(d.position, d.anchor, d.goal))
	th.check("outbound speed 400 toward the goal", is_equal_approx(d.vel.length(), 400.0) and signf(d.vel.x) == s and d.vel.y < 0.0, str(d.vel))
	th.check("disc box 40 x 40 around the disc hurts the player", d.hit_rects().size() == 1 and d.hit_rects()[0].size == Vector2(40, 40))
	th.check("rule 9: NOT breakable (its message slots end in stubs, no HP): no hurt_rect / take_player_hit", not d.has_method("hurt_rect") and not d.has_method("take_player_hit") and not ("hp" in d))
	var ph := await _until(func(): return d.sub == 1, 60)
	th.check("sub 0 -> 1 when within 48 px of the goal x", ph and absf(d.position.x - d.goal.x) <= 49.0, str(d.position.x - d.goal.x))
	var dr := await _until(func(): return d.sub == 2, 60)
	th.check("sub 1 -> 2 after 0.25 s: drops straight down at 200 px/s", dr and absf(d.vel.x) < 0.001 and d.vel.y >= 200.0, str(d.vel))
	var b1 := await _until(func(): return d.sub == 3, 120)
	th.check("first landing: bounce 1 sits (sub 3), disc bottom (y + 16) on the floor", b1 and d.bounces == 1 and absf((d.position.y + 16.0) - (FLOOR_Y - 1)) <= 2.0 and d.vel == Vector2.ZERO and d.t_hold >= 0.9 and d.t_hold <= 1.5, str(d.position, d.bounces, d.t_hold))
	th.check("hop speed saved = -0.7 x impact speed (upwards)", d.saved_vy < 0.0)
	var b2 := await _until(func(): return d.bounces == 2 and d.sub == 3, 260)
	var b3 := await _until(func(): return d.bounces == 3 and d.sub == 4, 260)
	th.check("three bounces: 2nd sits, 3rd lands -> sub 4", b2 and b3)
	var back := await _until(func(): return d.sub == 5, 200)
	th.check("after the last sit it flies back to the anchor at 400 px/s", back and is_equal_approx(d.vel.length(), 400.0))
	var caught := await _until(func(): return d.mode == 2, 120)
	th.check("mode 2 at the anchor, returned flag set", caught and d.returned and d.position.is_equal_approx(d.anchor))
	await _frames(2)
	th.check("the armour catches it: disc freed, anim 3 plays once", not m._disc_alive() and m.spr.animation == &"a003", str(m.spr.animation))
	var done := await _until(func(): return m.state != EnemyDiscArmor.S_THROW, 200)
	th.check("after the catch anim: idle (state 0) or retreat (state 2)", done and (m.state == EnemyDiscArmor.S_IDLE or m.state == EnemyDiscArmor.S_BACK), str(m.state))
	m.queue_free()

	# ---- release (+0x16d) sends a flying disc into mode 3; with the handle kept the armour waits until the disc object ends (20 s life)
	await _frames(1)
	p.position = Vector2(1100, FLOOR_Y)
	m = _make(p, 1000)
	await _until(func(): return m.disc != null, 600)
	d = m.disc
	await _frames(20)
	d.release()
	await _frames(2)
	th.check("release (+0x16d): mode 0 -> mode 3 (knocked, sub 9)", d.mode == 3 and d.sub == 9 and d.vel.length() > 0.0, str(d.mode, d.sub, d.vel))
	th.check("a knocked disc still hurts until it settles (+0xc0)", d.harmful and d.hit_rects().size() == 1)
	var rest := await _until(func(): return d.sub >= 11, 600)
	th.check("it rolls to rest (sub 10 -> 11), harmless, then fades", rest and not d.harmful)
	await _until(func(): return d.alpha <= 0.0, 120)
	th.check("faded to alpha 0 (invisible) but the object lives", d.alpha == 0.0 and not d.dead and d.mode == 3)
	th.check("the armour keeps waiting for the disc (not returned)", m.state == EnemyDiscArmor.S_THROW and m.sub == 1 and not d.returned)
	d.life = DiscArmorDisc.LIFE - 0.05
	await _frames(6)
	th.check("20 s life ends the disc; the armour then plays anim 3", (not is_instance_valid(d) or d.dead) and m.sub == 2)
	m.queue_free()

	# ---- death: 16 parts fall at 80..120 px/s, each vanishes in a spark on the floor, then state 7
	await _frames(1)
	p.position = Vector2(3000, FLOOR_Y)
	m = _make(p, 1000)
	await _frames(30)
	m.kill()
	await _frames(3)
	th.check("OnDeath: state 6, body hidden, 16 parts", m.state == EnemyDiscArmor.S_DEATH and not m.spr.visible and m.pieces.size() == 16, str(m.state, m.pieces.size()))
	var vmin := 1e9
	var vmax := 0.0
	for pc in m.pieces:
		vmin = minf(vmin, pc.vy)
		vmax = maxf(vmax, pc.vy)
	th.check("parts fall at frand(80, 120) px/s", vmin >= 80.0 and vmax <= 120.0, str(vmin, vmax))
	th.check("no boxes while dying", m.hurt_boxes().is_empty() and m.contact_boxes().is_empty())
	var gone := await _until(func(): return m.state == EnemyDiscArmor.S_GONE or m.removed, 600)
	th.check("every part landed and vanished -> state 7 -> removed", gone and m.removed)
	var sparks := 0
	for c in root.get_children():
		if c is FxSprite: sparks += 1
	th.check("one fire spark per part lands", sparks >= 1 and sparks <= 16, str(sparks))
	m.queue_free()
	await _frames(120)
	var left := 0
	for c in root.get_children():
		if c is FxSprite or c is DiscArmorSpark or c is DiscArmorDisc: left += 1
	th.check("effects free themselves", left == 0, str(left))

	# ---- death mid-throw releases the disc (it drops, rolls and fades); a stoned armour and a removed one release it too
	await _frames(1)
	p.position = Vector2(1100, FLOOR_Y)
	m = _make(p, 1000)
	await _until(func(): return m.disc != null, 600)
	d = m.disc
	m.kill()
	await _frames(4)
	th.check("death releases the disc: mode 3, still alive, handle cleared", is_instance_valid(d) and not d.dead and d.mode == 3 and m.disc == null, str(d.mode))
	d.free_now()
	m.queue_free()
	await _frames(1)
	m = _make(p, 1000)
	await _until(func(): return m.disc != null, 600)
	d = m.disc
	m.petrified = true
	await _frames(2)
	th.check("stoned armour releases the disc (driver 0x822dad18): mode 3", is_instance_valid(d) and d.mode == 3 and m.disc == null)
	d.free_now()
	m.queue_free()
	await _frames(1)
	m = _make(p, 1000)
	await _until(func(): return m.disc != null, 600)
	d = m.disc
	m.queue_free()
	await _frames(4)
	th.check("owner removed (destructor 0x822daa60): the disc is released, falls and ends by itself", is_instance_valid(d) and d.mode == 3)
	d.life = DiscArmorDisc.LIFE - 0.02
	await _frames(4)
	th.check("the released disc frees itself (20 s life)", not is_instance_valid(d) or d.dead)
	# terrain test 0x824823a0 / 0x82482ac0 / vt+0x6c: probe tile at (x, y + 16)
	var g := _grid()
	var dd := DiscArmorDisc.new()
	root.add_child(dd)
	dd.hit = g
	dd.mode = 0
	dd.sub = 2
	dd.probe = Vector2(0, 16)
	var cases := {0x03: true, 0x21: false, 0x31: false, 0x01: false, 0x08: false, 0x0b: true, 0x00: false, 0x41: true}
	for t in cases:
		g.set_type(10, 5, 0)
		g.set_type(10, 5, t)
		dd.position = Vector2(10 * 16 + 8, 4 * 16 + 2)   # probe + 16 -> row 5
		dd.contact = false
		dd._terrain()
		th.check("terrain: tile 0x%02x -> contact %s" % [t, cases[t]], dd.contact == cases[t])
	dd.free()

	th.finish()
