# Headless test: godot --headless --path godot --script res://tests/enemies/dll_psberrigan_test.gd   (docs/enemies/DLL_PSberrigan.md)
# DLL_PSberrigan states (idle / chase / melee lunge / ranged throw / armour break flinch / death) on EnemyDllBase; values from the DLL (0x88d1xxxx).
extends SceneTree
const DIR := "res://assets/enemies_dlc/01/dll_psberrigan/beriga"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _flat() -> StageHit:   # one room (id 1), 200 x 60 tiles, solid floor row 40 (y 640)
	var h := StageHit.new()
	h.w = 200
	h.h = 60
	h.data.resize(200 * 60 * 2)
	for y in 60:
		for x in 200:
			h.data[(y * 200 + x) * 2] = 1
	for x in 200:
		h.set_type(x, 40, 3)
	return h

func _make(hit: StageHit, pos: Vector2, facing: int, target: Node2D, hard := false) -> EnemyDllPSberrigan:
	var z := EnemyDllPSberrigan.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSberrigan")}, target, hard)
	return z

func _init() -> void:
	SePlayer.enabled = false
	var hit := _flat()
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row from the DLC EnemyParam", StageObjects._dlc_stats("DLL_PSberrigan") != null)

	# 1. spawn: Load moves the exe position 32 px up, no gravity / drop, body rect (-27, -25, 12, 32)
	var z := _make(hit, Vector2(2800, 640), 1, p)
	_step(z, 3)
	th.check("Load lifts the exe position 32 px (608) and gravity (host default on) puts the feet (body rect bottom 31) back on the floor (probe = bottom - 1 on the pixel above the floor row): y 608", z.position.y == 608.0 and z.position.x == 2800.0, str(z.position))
	th.check("gravity ON, body registered, idle anim 1, armoured", z.terrain.gravity_on and z.terrain.registered and z.state == EnemyDllPSberrigan.S_IDLE and z.spr.animation == "a001" and z.armor)
	th.check("hp 113", absf(z.max_hp - 113.0) < 0.5, str(z.max_hp))
	th.check("hurt box present", not z.hurt_boxes().is_empty())
	# 2. idle detect (latching 256 x 80)
	p.position = Vector2(2800 + 250, 608)
	_step(z, 400)
	th.check("target in the detect box: chase", z.state >= EnemyDllPSberrigan.S_CHASE, str(z.state))
	# 3. chase: facing the target, walk speed 47.952 (x 1.5 without armour); Hard 59.94
	var c := _make(hit, Vector2(2800, 640), -1, p)
	p.position = Vector2(2900, 608)
	_step(c, 1)
	c.hit_flag = true
	_step(c, 2)
	th.check("hit wakes it: chase, faces the target (dir +1)", c.state == EnemyDllPSberrigan.S_CHASE and c.dir == 1.0, str(c.state))
	th.check("walk pick: anim 0 (armoured walk), |v| 47.952, floor probe (+-60, 35)", c.spr.animation == "a000" and absf(absf(c.vel.x) - 47.952) < 0.01 and c.p_floor and absf(c.p_floor_ofs.x) == 60.0 and c.p_floor_ofs.y == 35.0, "%s %s" % [c.spr.animation, c.vel])
	var ch := _make(hit, Vector2(2800, 640), 1, p, true)
	p.position = Vector2(2950, 608)
	_step(ch, 1)
	ch.hit_flag = true
	_step(ch, 3)
	th.check("Hard walk speed 59.94", ch.state == EnemyDllPSberrigan.S_CHASE and absf(absf(ch.vel.x) - 59.94) < 0.01, str(ch.vel))
	# 4. melee lunge: target ahead within 200: anim 5, lunge 119.88 at once, decel 119.88, anim 6 then done
	var a := _make(hit, Vector2(2800, 640), 1, p)
	p.position = Vector2(2850, 608)
	_step(a, 1)
	a.state = EnemyDllPSberrigan.S_ATTACK
	a.sub = 0
	_step(a, 2)
	th.check("melee: anim 5, lunge speed 119.88 x dir", a.spr.animation == "a005" and a.lunging and absf(a.vel.x - 119.88) < 4.5, "%s %s" % [a.spr.animation, a.vel])
	var n := 0
	while a.state == EnemyDllPSberrigan.S_ATTACK and n < 600:
		await physics_frame
		_step(a, 1)
		n += 1
	th.check("melee ends (anim 5 then 6 played out), back to idle", a.state == EnemyDllPSberrigan.S_IDLE and a.vel == Vector2.ZERO, "n %d" % n)
	# 5. ranged throw: |dx| >= 200 and armoured: anim 2 with the held part, spec, anim 3, anim 4
	var r := _make(hit, Vector2(2800, 640), 1, p)
	p.position = Vector2(3050, 608)
	_step(r, 1)
	r.state = EnemyDllPSberrigan.S_ATTACK
	r.sub = 0
	_step(r, 3)
	th.check("ranged: anim 2, held projectile shown", r.spr.animation == "a002" and r.hand.visible, r.spr.animation)
	n = 0
	while r.state == EnemyDllPSberrigan.S_ATTACK and n < 800:
		await physics_frame
		_step(r, 1)
		n += 1
	var rec: Dictionary = r.shot_log[0] if r.shot_log.size() == 1 else {}
	th.check("the throw builds a DllShotPsBerrigan spec: id 2, power ATK x 1.2, flags 0x4000010a, life 5, facing", r.shots.size() == 1 and rec.get("flags") == 0x4000010a and absf(rec.get("power", 0.0) - float(r.atk) * 1.2) < 0.01 and rec.get("face_left") == (r.dir < 0.0) and rec.get("life") == 5.0)
	th.check("throw spec recorded once, back to idle", r.shots_requested == 1 and r.state == EnemyDllPSberrigan.S_IDLE and not r.hand.visible, "n %d shots %d" % [n, r.shots_requested])
	# 6. armour break: a hit below 50 % hp while armoured -> flinch (anim 8), the piece flies, unarmoured set
	var b := _make(hit, Vector2(2800, 640), 1, p)
	_step(b, 3)
	b.hp = 50.0
	b.hit_flag = true
	_step(b, 2)
	th.check("armour off, flinch state, anim 8, piece flying", not b.armor and b.state == EnemyDllPSberrigan.S_FLINCH and b.spr.animation == "a008" and b.piece_on)
	_step(b, 30)
	th.check("piece moves up / back then falls (gravity 119.88)", b.piece_pos.x < 0.0 and b.piece_vel.y > -89.91, str(b.piece_pos))
	_step(b, 100)
	th.check("piece gone after 1.5 s", not b.piece_on and not b.piece.visible)
	n = 0
	while b.state == EnemyDllPSberrigan.S_FLINCH and n < 300:
		await physics_frame
		_step(b, 1)
		n += 1
	_step(b, 2)
	th.check("flinch ends -> idle, armour-off idle anim 10", b.state == EnemyDllPSberrigan.S_IDLE and b.spr.animation == "a010", "%s st %d n %d ended %s" % [b.spr.animation, b.state, n, b.anim_ended])
	# 7. armour-off speeds (x 1.5) and anim table
	b.hit_flag = true
	p.position = Vector2(2900, 608)
	_step(b, 3)
	th.check("armour off: walk anim 9, speed 71.928", b.state == EnemyDllPSberrigan.S_CHASE and b.spr.animation == "a009" and absf(absf(b.vel.x) - 47.952 * 1.5) < 0.01, "%s %s" % [b.spr.animation, b.vel])
	# 8. death: fade 1 s with x scale 1 - t, bursts of fire puffs, removed, effects free themselves
	var d := _make(hit, Vector2(2800, 640), 1, p)
	var fx0 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	_step(d, 3)
	d.kill()
	_step(d, 2)
	th.check("death: anim 13, hurt box gone, armour piece flies", d.state == EnemyDllPSberrigan.S_DYING and d.spr.animation == "a013" and d.hurt_boxes().is_empty() and d.piece_on, d.spr.animation)
	_step(d, 20)
	th.check("scale x shrinks, rgb darkens", d.scale_x < 0.9 and d.spr.modulate.r < 0.9, str(d.scale_x))
	var fx1 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	th.check("bursts of 3 fire puffs", fx1 - fx0 >= 3, str(fx1 - fx0))
	_step(d, 100)
	th.check("removed after the fade and the piece", d.removed, str(d.state))
	for i in 400:
		await physics_frame
	var left := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	th.check("effects free themselves", left == 0, str(left))
	th.finish()
