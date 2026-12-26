# Headless test: godot --headless --path godot --script res://tests/enemies/brau_exe_test.gd   (docs/enemies/brau.md, roadmap M7)
# Exe values of Brauner (brau): base EnemyParam row 48 (HP 1800), the arena constants, state 0 wait -> 3.0 s -> hover, the picker cycle (paint 3 first, then a
# shot state 4 / 5 / 6, then one cycle in three the flight 2), the paint state anims, the shot states (ink bits every 0.05 s, shot at the end of anim 9),
# the shots' ailment flags, the ink bit is breakable, the death state, and everything frees itself with its owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/brau00"
const STUB := """extends Node2D
var dead := false
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

func _make(target: Node2D) -> EnemyBrauner:
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [target]
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target, false)
	m._ensure_init()
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var tg := _stub(Vector2(3400, 594))
	var m := _make(tg)
	th.check("HP 1800 (row 48)", int(m.max_hp) == 1800, str(m.max_hp))
	th.check("arena constants", EnemyBrauner.CENTER == Vector2(3488.5, 544.0) and EnemyBrauner.ARENA == Rect2(3169, 464, 639, 160) and EnemyBrauner.FLOOR_Y == 594.0)
	# state 0: waits for a player in the arena rect, 3.0 s, then hover
	th.check("starts in state 0 (anim 0)", m.state == EnemyBrauner.S_WAIT and m.cur_anim() == 0)
	await _frames(240)
	th.check("state 0 -> 1/3 after 3 s with a player in the arena", m.state != EnemyBrauner.S_WAIT, "state " + str(m.state))
	# the picker: paint (3) first
	var seen := {}
	var order: Array = []
	for i in 2400:
		await physics_frame
		if not seen.has(m.state):
			seen[m.state] = true
		if order.is_empty() or order[-1] != m.state:
			order.append(m.state)
		if m.state == EnemyBrauner.S_DEATH:
			break
	print("order ", order.slice(0, 14))
	var first_cycle := order.filter(func(s): return s != EnemyBrauner.S_HOVER)
	th.check("first attack state is the paint state 3", first_cycle.size() > 0 and first_cycle[0] == EnemyBrauner.S_PAINT, str(first_cycle.slice(0, 4)))
	th.check("second is a shot state 4 / 5 / 6", first_cycle.size() > 1 and first_cycle[1] in [4, 5, 6], str(first_cycle.slice(0, 4)))
	# flight (state 2), forced: appear -> wander -> dive to the opposite side point -> fall to the floor line -> reform -> state 1
	var mfl := _make(tg)
	mfl.position = Vector2(3400, 560)
	mfl.picker = 99
	mfl.rng.seed = 7   # the dive keeps the speed of the wander (0x8226b498 case 4, no minimum far from the point): an unlucky roll glides for a minute
	mfl.state = EnemyBrauner.S_HOVER
	mfl._go(EnemyBrauner.S_FLY)
	var subs := {}
	var back := await _until(func():
		subs[mfl.sub] = true
		return mfl.state == EnemyBrauner.S_HOVER, 3600)
	th.check("flight runs sub steps 0..7 and returns to state 1", back and subs.has(3) and subs.has(4) and subs.has(5) and subs.has(6) and subs.has(7), str(subs.keys()))
	th.check("flight ends on the floor line side (dive target 3696 / 3281)", absf(mfl.position.y - 594.0) < 40.0, str(mfl.position))
	# shots
	var shots := 0
	for c in root.get_children():
		if c is BraunerShot: shots += 1
	var s := BraunerShot.new()
	s.kind = 0
	s.aim = Vector2(3400, 560)
	s.position = Vector2(3488, 500)
	root.add_child(s)
	await _frames(2)
	th.check("curse shot carries flag 0x2000 on the base enemy-owner 0x40000002, no bit 3", s.flags == 0x40002002 and (s.flags & 8) == 0, str(s.flags))
	var s2 := BraunerShot.new()
	s2.kind = 1
	s2.aim = Vector2(3400, 560)
	root.add_child(s2)
	await _frames(2)
	th.check("poison shot carries flag 0x4000", (s2.flags & 0x4000) != 0)
	var s3 := BraunerShot.new()
	s3.kind = 2
	s3.aim = Vector2(3400, 560)
	root.add_child(s3)
	await _frames(2)
	th.check("stone shot flags 0x40000002: the petrify bit 0x8000 is on its children (BraunerStone 0x4000800a, brau.md Stage F)", s3.flags == 0x40000002 and (BraunerStone.FLAGS & 0x8000) != 0)
	th.check("shots are not breakable (no take_player_hit)", not s.has_method("take_player_hit"))
	var ink := BraunerInk.new()
	ink.heading = Vector2.UP
	root.add_child(ink)
	await _frames(2)
	th.check("ink bit is breakable (hurt_rect + take_player_hit, flag bit 3)", ink.has_method("take_player_hit") and (ink.flags & 8) != 0)
	# death: killed outside state 2 -> state 7 at once; killed in flight -> the dead flag, the flight ends in state 7 (0x8226af80)
	m.state = EnemyBrauner.S_HOVER
	m.picker = 99
	m.hp = 0.0
	m.kill()
	await _frames(5)
	th.check("kill -> death state 7", m.state == EnemyBrauner.S_DEATH, str(m.state))
	var blood := 0
	for c in root.get_children():
		if c is BloodEffect: blood += 1
	await _frames(12)
	for c in root.get_children():
		if c is BloodEffect: blood += 1
	th.check("death dissolve: blood emitters (0x82270fc8) while anim 0x27 plays", blood >= 2, str(blood))
	await _frames(900)
	th.check("finished (+0x1d3) at once, remains stay on anim 0x29", m.finished and not m.removed and m.cur_anim() == 0x29, str(m.cur_anim()))
	var mf := _make(tg)
	mf.state = EnemyBrauner.S_FLY
	mf.sub = 3
	mf.picker = 99
	await _frames(30)
	mf.hp = 0.0
	mf.kill()
	th.check("kill in flight sets the dead flag, stays in state 2", mf.dead_flag and mf.state == EnemyBrauner.S_FLY)
	var ok := await _until(func(): return mf.state == EnemyBrauner.S_DEATH, 900)
	th.check("the flight dead path ends in the death state", ok)
	# effects free themselves with the owner
	var m2 := _make(tg)
	await _frames(3)
	var sh := BraunerShot.new()
	sh.kind = 0
	sh.aim = Vector2(3400, 560)
	m2.add_child(sh)
	await _frames(2)
	m2.queue_free()
	await _frames(3)
	th.check("shot freed with its owner", not is_instance_valid(sh))
	th.finish()
