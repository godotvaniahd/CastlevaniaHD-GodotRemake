# Headless test: godot --headless --path godot --script res://tests/enemies/dead_warrior_test.gd   (docs/enemies/halfh.md, roadmap M4/04)
# Exe values of the Dead Warrior ("halfh"): gallop, skid, lunge, death pieces, and the effects freeing themselves when the owner is removed.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 400.0
const FEET := 37.0
var _hit := TestHarness.flat_floor(int(FLOOR), 250)

func _solid(p: Vector2) -> bool:
	return p.y >= FLOOR

const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
"""

func _make(target: Node2D, x: float, face := -1) -> EnemyDeadWarrior:
	var m := EnemyDeadWarrior.new()
	m.position = Vector2(x, FLOOR - FEET)
	m.facing = face            # the stage's set.dat facing: flag 0 = -1 -> the exe runs right
	m.is_solid = _solid
	m.hit = _hit   # the base terrain step reads the StageHit
	m.staged = true
	root.add_child(m)
	m.setup("res://assets/enemies/halfh", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/halfh/enemy.json")), target)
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
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(3000, FLOOR)
	root.add_child(p)

	# Init: set.dat flag 0 (stage facing -1) = unmirrored = faces and runs right; gallop 240 px/s
	var m := _make(p, 1000)
	await _frames(3)
	th.check("flag 0: faces right, gallop anim 1", m.facing == 1 and m.state == EnemyDeadWarrior.S_WALK and m.spr.animation == &"a001", str(m.facing, " ", m.state, " ", m.spr.animation))
	th.check("vel.x = 240", is_equal_approx(m.vel.x, 240.0), str(m.vel))
	th.check("pivot origin: feet 37 px below on the floor", is_equal_approx(m.position.y + FEET, FLOOR), str(m.position))
	th.check("2 boxes: body (hurt) + sword/hoof (contact)", m.hurt_boxes().size() == 1 and m.contact_boxes().size() == 1)
	var f1 := _make(p, 1500, 1)
	await _frames(3)
	th.check("flag 1: faces and runs left", f1.facing == -1 and is_equal_approx(f1.vel.x, -240.0), str(f1.facing, " ", f1.vel))
	f1.queue_free()

	# turn at home + 70 (+ the gallop overshoot), skid: anim 2, speed 240 -> 0 by 12 per update (20 updates), flip, 0 -> 240 by 48 (5 updates)
	var turned := await _until(func(): return m.state == EnemyDeadWarrior.S_TURN, 60)
	th.check("turns past home + 70", turned and m.position.x > m.home.x + 70.0 and m.position.x < m.home.x + 70.0 + 10.0, str(m.position.x - m.home.x))
	th.check("hoof beats SE 0x62 (SE_EN_D_TROOPER_UMAASHI) at anim ticks 10 / 20", SePlayer.played.count("SE_EN_D_TROOPER_UMAASHI") >= 1, str(SePlayer.played))
	await _frames(2)
	th.check("skid plays anim 2 from speed 240", m.spr.animation == &"a002" and m.speed_f < 240.0 and m.speed_f >= 216.0, str(m.speed_f, " ", m.spr.animation))
	var fl := await _until(func(): return m.sub == 2, 40)
	th.check("flip after 20 updates, anim 1, facing left", fl and m.facing == -1 and m.spr.animation == &"a001" and m.dir.x == -1.0, str(m.facing, " ", m.speed_f))
	var gal := await _until(func(): return m.state == EnemyDeadWarrior.S_WALK, 20)
	th.check("back to the gallop after 5 updates of +48, armed, timer 0", gal and m.armed and m.timer < 0.05, str(m.timer))
	th.check("dir -1 now: vel.x -240", is_equal_approx(m.vel.x, -240.0) or m.speed_f >= 240.0, str(m.vel))

	# lunge: speed 200 for 0.2 s, jump -300, frame part 14 / 15 / 16, ends on landing
	m.queue_free()
	m = _make(p, 1000)
	await _frames(3)
	m.state = EnemyDeadWarrior.S_LUNGE
	m.sub = 0
	m.timer = 0.0
	await _frames(2)
	th.check("lunge sub 0: vel.x 200", is_equal_approx(m.vel.x, 200.0), str(m.vel))
	var jumped := await _until(func(): return m.sub == 2, 30)
	th.check("jump at 0.2 s", jumped and m.vel.y < 0.0 and m.vel.y >= -300.0 - 1.0, str(m.vel))
	await _frames(2)
	th.check("frame part 14 shown, body hidden, contact box from the frame", m.fp_on and m.fp_frame == 14 and not m.spr.visible and m.contact_boxes().size() == 1, str(m.fp_frame))
	var f15 := await _until(func(): return m.fp_frame == 15, 20)
	var f16 := await _until(func(): return m.fp_frame == 16, 20)
	th.check("frames 15 (> 0.1 s) and 16 (> 0.2 s)", f15 and f16)
	var landed := await _until(func(): return m.state == EnemyDeadWarrior.S_WALK, 120)
	th.check("lands into the gallop, body shown", landed and m.spr.visible and not m.fp_on and absf(m.position.y + FEET - FLOOR) < 2.5, str(m.position))   # the base landing (EnemyTerrain.resolve) settles within 2 px of the row

	th.check("neigh SE 0x61 (SE_EN_D_TROOPER_UMA) at the jump", "SE_EN_D_TROOPER_UMA" in SePlayer.played, str(SePlayer.played))
	# attack gate: no lunge unless armed and the timer is < 0.05
	m.armed = false
	p.position = m.position + Vector2(m.dir.x * 100.0, 0)
	var n := 0
	for i in 60:
		m.timer = 0.0
		m.state = EnemyDeadWarrior.S_WALK
		await physics_frame
		if m.state == EnemyDeadWarrior.S_LUNGE: n += 1
	th.check("never attacks before the first skid", n == 0, str(n))
	m.armed = true
	n = 0
	for i in 400:
		m.timer = 0.0
		m.state = EnemyDeadWarrior.S_WALK
		m.sub = 0
		m.position = Vector2(1000, FLOOR - FEET)
		m.home = m.position
		m.vel = Vector2.ZERO
		p.position = m.position + Vector2(m.dir.x * 100.0, 0)
		await physics_frame
		if m.state == EnemyDeadWarrior.S_LUNGE: n += 1
	th.check("armed, player 100 ahead: about 1 in 20 updates", n > 5 and n < 50, str(n))
	# 0x823243d8: the lunge starts anim 0 (lance levelled); the landing 0x82323b04 starts none, so he gallops in it until the next skid
	m.state = EnemyDeadWarrior.S_WALK
	m.play(1, true)
	for i in 400:
		m.timer = 0.0
		await physics_frame
		if m.state == EnemyDeadWarrior.S_LUNGE: break
		m.position = Vector2(1000, FLOOR - FEET)
		p.position = m.position + Vector2(m.dir.x * 100.0, 0)
	th.check_eq("the lunge levels the lance (anim 0)", String(m.spr.animation), "a000")
	p.position = Vector2(3000, FLOOR)
	m.home = m.position
	await _until(func(): return m.state == EnemyDeadWarrior.S_WALK, 120)
	th.check_eq("still levelled after the landing", String(m.spr.animation), "a000")
	await _until(func(): return m.state == EnemyDeadWarrior.S_TURN and m.sub == 2, 200)
	th.check_eq("up again after the skid", String(m.spr.animation), "a001")
	p.position = Vector2(3000, FLOOR)
	m.queue_free()
	await _frames(1)

	# death: three fire bursts, SEs, 13 pieces fall and burn out on the floor, removed after 2 s; everything frees itself
	var par := Node2D.new()
	root.add_child(par)
	var d := EnemyDeadWarrior.new()
	d.position = Vector2(1000, FLOOR - FEET - 60)
	d.facing = -1
	d.is_solid = _solid
	d.staged = true
	par.add_child(d)
	d.setup("res://assets/enemies/halfh", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/halfh/enemy.json")), p)
	await _frames(3)
	d.kill()
	th.check("death: state 5, three emitters", d.state == EnemyDeadWarrior.S_DEATH and par.get_child_count() >= 4, str(par.get_child_count()))
	await _frames(3)
	th.check("death SEs 0xa8 + 0xab", "SE_EN_SKEL_SMALL_OUT" in SePlayer.played and "SE_EN_FIRE_OUT" in SePlayer.played, str(SePlayer.played))
	th.check("pieces shown, body hidden, no boxes", not d.spr.visible and d.hurt_boxes().is_empty() and d.contact_boxes().is_empty())
	var vis := 0
	for q in d.pieces:
		if q.node.visible: vis += 1
	th.check("13 pieces fall", vis == 13, str(vis))
	# 0x82324570 + listing 0x82324dc4: the part point = rec (mirrored) / rec + (2 cxp, 0) (unmirrored); rec starts at (0, 0) and moves by velocity only
	var mir: bool = d.facing != d.art_dir
	var pos_ok := true
	for q in d.pieces:
		var want: Vector2 = (Vector2.ZERO if mir else Vector2(2.0 * float(q.c.x), 0.0)) + q.pos
		pos_ok = pos_ok and q.node.position.is_equal_approx(want)
	th.check("pieces burst from the object point (mirrored) / at 2 x the frame x (unmirrored), not from their frame spots", pos_ok)
	var all_gone := await _until(func():
		for q in d.pieces:
			if int(q.st) < 3: return false
		return true, 240)
	th.check("every piece landed and vanished", all_gone)
	var gone := await _until(func(): return d.removed, 200)
	th.check("removed about 2 s after the pieces started", gone and d.timer > 2.0 and d.timer < 2.1, str(d.timer))
	# effects are children of the stage, not of the enemy: freeing the owner mid-effect must not leave anything behind
	var d2 := EnemyDeadWarrior.new()
	d2.position = Vector2(1200, FLOOR - FEET - 10)
	d2.facing = 1
	d2.is_solid = _solid
	d2.staged = true
	par.add_child(d2)
	d2.setup("res://assets/enemies/halfh", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/halfh/enemy.json")), p)
	await _frames(3)
	d2.kill()
	await _frames(40)
	d2.queue_free()
	await _frames(300)
	var left := 0
	for c in par.get_children():
		if c != d and (c is FxSprite or c is FxBurst or c is FxBlob or c is EnemyDeadWarrior): left += 1
	th.check("all effects freed 5 s after the owner left", left == 0, str(left))
	d.queue_free()
	th.finish()
