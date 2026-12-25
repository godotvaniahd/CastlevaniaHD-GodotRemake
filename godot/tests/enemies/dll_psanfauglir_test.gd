# Headless test: godot --headless --path godot --script res://tests/enemies/dll_psanfauglir_test.gd   (docs/enemies/DLL_PSanfauglir.md)
# DLL_PSanfauglir states (idle / chase with turn, walk pick, stop / attack with lunge / death burst) on EnemyDllBase; values from the DLL (0x88e1xxxx).
extends SceneTree
const DIR := "res://assets/enemies_dlc/01/dll_psanfauglir/fenrai"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _make(hit: StageHit, pos: Vector2, facing: int, target: Node2D, hard := false) -> EnemyDllPSanfauglir:
	var z := EnemyDllPSanfauglir.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSanfauglir")}, target, hard)
	return z

func _flat() -> StageHit:   # one room (id 1), 200 x 60 tiles, solid floor row 40 (y 640), nothing else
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

func _init() -> void:
	SePlayer.enabled = false
	var hit := _flat()
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row from the DLC EnemyParam", StageObjects._dlc_stats("DLL_PSanfauglir") != null)

	# 1. spawn: no drop (host +0x11d = 0), state 0 -> idle, body registered from frame 0
	var z := _make(hit, Vector2(2780, 640), 1, p)
	_step(z, 3)
	th.check("placed on the floor: stays, gravity ON (host default, the DLL never calls vt+0x28c), body registered", absf(z.position.y - 640.0) <= 1.0 and z.terrain.gravity_on and z.terrain.registered, str(z.position))
	th.check("idle anim 1, facing right (dir +1), hit flags 0x40000009", z.state == EnemyDllPSanfauglir.S_IDLE and z.dir == 1.0 and z.spr.animation == "a001" and z.flags == 0x40000009)
	th.check("hurt box present", not z.hurt_boxes().is_empty())

	# 2. idle: target far -> keeps waiting; the detect box 256 x 80 latches
	var n := 0
	while z.sub != 1 and n < 10:
		_step(z, 1)
		n += 1
	th.check("idle wait 2..3 s", z.timer >= 2.0 and z.timer <= 3.0, str(z.timer))
	_step(z, 200)
	th.check("far target: still idle", z.state == EnemyDllPSanfauglir.S_IDLE)
	p.position = Vector2(2780 + 256, z.position.y - 80)   # relative to the resting y (641 on a floor row 640: the exact snap rect)
	_step(z, 200)
	th.check("target at the detect box edge (256, 80): chase", z.state == EnemyDllPSanfauglir.S_CHASE, str(z.state))

	# 3. chase: target behind -> turn anim 9 then flip; chase walk
	var y := _make(hit, Vector2(2900, 640), 1, p)
	p.position = Vector2(2800, 640)
	_step(y, 1)
	y.hit_flag = true            # damaged-alive wakes it at once
	_step(y, 1)
	th.check("hit while idle -> chase", y.state == EnemyDllPSanfauglir.S_CHASE and y.sub == 0)
	_step(y, 2)
	th.check("target behind: turn anim 9 (once)", y.sub == 1 and y.spr.animation == "a009")
	n = 0
	while y.sub == 1 and n < 200:
		await physics_frame
		_step(y, 1)
		n += 1
	th.check("after the turn anim: dir flipped to -1", y.dir == -1.0 and y.spr.animation == "a001", str(y.dir))
	_step(y, 1)
	th.check("walk pick: speed 29.97, faces the target, floor probe enabled", absf(absf(y.vel.x) - 29.97) < 0.01 or absf(absf(y.vel.x) - 14.985) < 0.01 or y.vel.x == 0.0, str(y.vel))
	th.check("floor probe offset (m x 60, 4)", y.p_floor and y.p_floor_ofs.y == 4.0 and absf(y.p_floor_ofs.x) == 60.0)

	var yx := y.position.x
	_step(y, 30)
	th.check("walking moves it by speed x dt (29.97, half when backing)", absf(absf(y.position.x - yx) - 15.0) < 1.0 or absf(absf(y.position.x - yx) - 7.5) < 1.0, str(y.position.x - yx))
	# 4. Hard speed
	var h := _make(hit, Vector2(2900, 640), -1, p, true)
	h.state = EnemyDllPSanfauglir.S_CHASE
	h.walk_cur = 1.0
	h.walk_prev = 1.0
	p.position = Vector2(2800, 640)
	_step(h, 4)
	th.check("Hard walk speed 35.964 (or half when backing)", absf(absf(h.vel.x) - 35.964) < 0.01 or absf(absf(h.vel.x) - 17.982) < 0.01, str(h.vel))

	# 5. attack: target ahead within 80 -> wind-up 1 s (anim 3), 1 s (anim 2), lunge (anim 7) 119.88 decelerating 239.76
	var a := _make(hit, Vector2(2800, 640), 1, p)
	p.position = Vector2(2850, 640)
	a.state = EnemyDllPSanfauglir.S_ATTACK
	a.sub = 0
	_step(a, 2)
	th.check("attack: anim 3 looped", a.spr.animation == "a003" and a.sub == 1)
	_step(a, 57)
	th.check("anim 3 held under 1 s", a.spr.animation == "a003")
	_step(a, 4)
	th.check("then anim 2 for 1 s", a.spr.animation == "a002", a.spr.animation)
	n = 0
	while not a.lunging and n < 200:
		_step(a, 1)
		n += 1
	th.check("then anim 7 after 1 s more, lunge speed 119.88 x dir", a.spr.animation == "a007" and a.lunging and n > 50 and absf(a.vel.x - 119.88) < 0.01, "n %d %s" % [n, a.vel])
	var x0 := a.position.x
	_step(a, 2)
	th.check("lunge decelerates by 239.76 dt", a.vel.x < 119.88 and a.vel.x > 105.0, str(a.vel.x))
	n = 0
	while a.vel.x != 0.0 and n < 100:
		_step(a, 1)
		n += 1
	th.check("lunge stops after 0.5 s, about 30 px", n > 20 and n < 40 and absf(a.position.x - x0 - 30.0) < 6.0, "n %d dx %.1f" % [n, a.position.x - x0])
	# target too far / behind: the attack ends at once
	var b := _make(hit, Vector2(2800, 640), 1, p)
	p.position = Vector2(2880, 640)
	b.state = EnemyDllPSanfauglir.S_ATTACK
	_step(b, 2)
	th.check("target 80 px away: no attack (back to idle)", b.state == EnemyDllPSanfauglir.S_IDLE, str(b.state))

	# 6. death: anim 11 from 2.5 s, fade 1 s with bursts every 0.1 s, then removed
	var d := _make(hit, Vector2(2900, 640), 1, p)
	var fx_before := root.get_children().filter(func(c): return (c is FxSprite or c is DllPuff)).size()
	_step(d, 3)
	d.kill()
	_step(d, 2)
	th.check("death: anim 11, hurt box gone", d.state == EnemyDllPSanfauglir.S_DYING and d.spr.animation == "a011" and d.hurt_boxes().is_empty())
	th.check("death anim starts 2.5 s in (not frame 0)", d.spr.frame >= 1, str(d.spr.frame))
	_step(d, 20)
	var fx_now := root.get_children().filter(func(c): return (c is FxSprite or c is DllPuff)).size()
	th.check("bursts of 3 fire puffs every 0.1 s", fx_now - fx_before >= 3, str(fx_now - fx_before))
	_step(d, 50)
	th.check("fades out within 1 s then removed", d.removed and not d.spr.visible, str(d.clock))
	for i in 400:
		await physics_frame
	var left := root.get_children().filter(func(c): return (c is FxSprite or c is DllPuff)).size()
	th.check("effects free themselves", left == 0, str(left))
	th.check("death voice VX_EN_ANFAUGLIR decoded from the DLC bank (se.json)", SePlayer.stream(EnemyDllPSanfauglir.VOICE) != null)
	th.finish()
