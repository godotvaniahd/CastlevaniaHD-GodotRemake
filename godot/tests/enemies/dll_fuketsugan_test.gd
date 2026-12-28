# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fuketsugan_test.gd   (docs/enemies/DLL_FuKetsugan.md)
# Values from the DLL (0x89091598 .. 0x89092b50): idle weave on a radius-8 circle (0.4 s), range 128 x 128 in the home room, chase toward a point 80 px above the player at 50 px/s (Hard 80)
# with rand(-0.3, 0.3) per axis, tail attack after 3 s when |dx| < 32 and 0 < dy < 112, return home when the player leaves the room, death effect.
extends SceneTree
const DIR := "res://assets/enemies_dlc/03/dll_ketsugan/ketsugan"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: EnemyBase, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _k(pos: Vector2, target: Node2D, hard := false) -> EnemyDllFuKetsugan:
	var z := EnemyDllFuKetsugan.new()
	z.position = pos
	z.facing = 1
	z.room_at = func(p: Vector2) -> int: return 1 if p.y < 5000.0 else 2
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FuKetsugan")}, target, hard)
	return z

func _init() -> void:
	var t := Node2D.new()
	root.add_child(t)
	t.position = Vector2(9000, 9000)   # other room
	# 1. start: state 0 -> idle, home saved, still, weave inside the circle
	var k := _k(Vector2(1000, 500), t)
	_step(k, 3)
	th.check("idle after the first update, home saved, v 0", k.state == EnemyDllFuKetsugan.S_IDLE and k.home == Vector2(1000, 500) and k.vel == Vector2.ZERO, "%s %s" % [k.state, k.home])
	var max_off := 0.0
	for i in 120:
		_step(k, 1)
		max_off = maxf(max_off, k.weave.length())
	th.check("weave offset stays within the radius 8", max_off <= 8.01 and max_off > 3.0, str(max_off))
	th.check("idle does not move", k.position == Vector2(1000, 500))
	# 2. range: same room, 128 x 128
	t.position = Vector2(1000 + 140, 500)
	t.position.y = 500
	_step(k, 2)
	th.check("player 140 px away: still idle", k.state == EnemyDllFuKetsugan.S_IDLE)
	t.position = Vector2(1000 + 100, 500 + 100)
	_step(k, 2)
	th.check("player in range (100, 100): chase", k.state == EnemyDllFuKetsugan.S_CHASE, str(k.state))
	th.check("chase speed per axis within 50 x (aim +- 0.3)", absf(k.vel.length() - 50.0) < 50.0 * 0.5, str(k.vel))
	# heading: toward (player x, player y - 80) = (1100, 520): right and a little down
	_step(k, 20)
	th.check("moves toward the point above the player", k.position.x > 1000.0 and k.position.x < 1100.0, str(k.position))
	# 3. no tail attack before 3 s even when aligned
	t.position = Vector2(k.position.x, k.position.y + 60)
	_step(k, 60)
	th.check("aligned below but under 3 s: still chasing", k.state == EnemyDllFuKetsugan.S_CHASE and k.chase_t < 3.0, "%s %f" % [k.state, k.chase_t])
	_step(k, 130)
	th.check("3 s later, aligned below within 112: tail attack", k.state == EnemyDllFuKetsugan.S_ATTACK, "%s %s %s" % [k.state, k.position, t.position])
	th.check("attack: v 0, anim a001 once", k.vel == Vector2.ZERO and k.spr.animation == &"a001")
	var saw_tail := false
	var max_h := 0.0
	for i in 120:
		_step(k, 1)
		await physics_frame
		if k.tail_on and k.tail_rect().size != Vector2.ZERO:
			saw_tail = true
			max_h = maxf(max_h, k.tail_rect().size.y)
		if k.state != EnemyDllFuKetsugan.S_ATTACK:
			break
	th.check("tail region seen, grows to 65 px, then the attack ends back in the chase", saw_tail and max_h == 65.0 and k.state == EnemyDllFuKetsugan.S_CHASE, "%s %s" % [max_h, k.state])
	# 4. tail hurts
	var b := _k(Vector2(1000, 500), t)
	_step(b, 3)
	b._go(EnemyDllFuKetsugan.S_ATTACK)
	b.entered = true
	b.tail_on = true
	b._anim_once(1)
	b.spr.set_frame_and_progress(4, 0.0)   # frame id 5: tail box (-4, 7, 8, 65)
	b.state = EnemyDllFuKetsugan.S_ATTACK
	var tr := b.tail_rect()
	th.check("tail box = OPD box 1 of the current frame", tr == Rect2(b.position + Vector2(-4, 7), Vector2(8, 65)), str(tr))
	th.check("tail damages a player rect inside it", b.contact_damage(Rect2(b.position.x - 3, b.position.y + 40, 8, 39), 2.0, 2.0, 300.0) > 0.0)
	# 5. leaving the room: return home, snap, idle
	t.position = Vector2(9000, 9000)
	_step(k, 110)
	th.check("player left the room: keeps chasing for 2 s (0x89091f1c, 0x89081cf0 = 2.0)", k.state == EnemyDllFuKetsugan.S_CHASE, str(k.state))
	_step(k, 15)
	th.check("player left the room 2 s ago: return", k.state == EnemyDllFuKetsugan.S_RETURN, str(k.state))
	var guard := 0
	while k.state == EnemyDllFuKetsugan.S_RETURN and guard < 3000:
		_step(k, 1)
		guard += 1
	th.check("back home exactly, idle, v 0", k.state == EnemyDllFuKetsugan.S_IDLE and k.position == Vector2(1000, 500) and k.vel == Vector2.ZERO, "%s %s" % [k.state, k.position])
	# 6. Hard speed
	var h := _k(Vector2(1000, 500), t, true)
	_step(h, 3)
	t.position = Vector2(1000, 560)
	_step(h, 2)
	th.check("Hard chase uses 80", h.state == EnemyDllFuKetsugan.S_CHASE and absf(h.vel.length() - 80.0) < 80.0 * 0.5, str(h.vel))
	# 7. death
	t.position = Vector2(9000, 9000)
	var d := _k(Vector2(1000, 500), t)
	_step(d, 3)
	d.kill()
	var before := root.get_child_count()
	_step(d, 1)
	th.check("death: hidden, removed, effect spawned", not d.spr.visible and d.removed and root.get_child_count() == before + 1)
	var fx: Node = root.get_child(root.get_child_count() - 1)
	th.check("effect at the position + the draw offset", fx is AnimatedSprite2D and (fx as AnimatedSprite2D).position.is_equal_approx(d.position + d.weave), str(fx.position))
	for i in 90:
		await physics_frame
	th.check("effect frees itself", not is_instance_valid(fx) or fx.is_queued_for_deletion())
	# several players: he locks the one he sighted (+0x44d8) through chase and attack, whoever is nearer; free again on the way home
	var pa := Node2D.new()
	var pb := Node2D.new()
	root.add_child(pa)
	root.add_child(pb)
	pa.position = Vector2(1100, 500)
	pb.position = Vector2(2000, 500)
	var kk := _k(Vector2(1000, 500), pa)
	kk.players = [pa, pb]
	_step(kk, 4)
	kk.target = pb   # what the nearest-player pick does when b comes closer
	pb.position = kk.position + Vector2(10, 0)
	_step(kk, 2)
	th.check("lock: still after the first player", kk.state == EnemyDllFuKetsugan.S_CHASE and kk._tp() == pa.position, str(kk.state, " ", kk._tp()))
	pa.position = Vector2(1100, 9000)   # leaves the room: 5 s later home, and b may be next
	var n := 0
	while kk.state == EnemyDllFuKetsugan.S_CHASE and n < 600:
		pb.position = Vector2(3000, 500)
		_step(kk, 1)
		n += 1
	_step(kk, 1)
	th.check("on the way home the lock is gone", kk.lock_id == -1 and kk._tp() == pb.position, str(kk.state, " ", n))
	kk.free()
	pa.free()
	pb.free()
	th.finish()
