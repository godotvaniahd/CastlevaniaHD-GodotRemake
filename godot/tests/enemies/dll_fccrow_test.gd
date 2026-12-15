# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fccrow_test.gd   (docs/enemies/DLL_FCcrow.md)
# Values from the DLL (0x884917c0..): wake box, hover wait, swoop displacement, charge distance, Hard times, death flame, EnemyParam04 stats.
extends SceneTree
const DIR := "res://assets/enemies_dlc/02/dll_fccrow/fccrow"
var th := TestHarness.new(self)

func _crow(pos: Vector2, facing: int, target: Node2D, hard := false) -> EnemyDllFcCrow:
	var b := EnemyDllFcCrow.new()
	b.position = pos
	b.facing = facing
	root.add_child(b)
	b.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FCcrow")}, target, hard)
	return b

func _step(b: EnemyBase, n: int) -> void:
	for i in n:
		b._physics_process(1.0 / 60.0)

func _until(b: EnemyDllFcCrow, st: int, max_n := 400) -> int:
	var n := 0
	while b.state != st and n < max_n:
		_step(b, 1)
		n += 1
	return n

func _init() -> void:
	var t := Node2D.new()
	root.add_child(t)
	t.position = Vector2(5000, 5000)
	var c := _crow(Vector2(100, 100), 1, t)
	_step(c, 3)
	th.check_eq("one perch shift", c.position.y, 94.0)
	th.check("far: perched", c.state == EnemyDllFcCrow.S_PERCH)
	t.position = Vector2(100 + 128, 100)
	_step(c, 2)
	th.check("dx 128: no wake", c.state == EnemyDllFcCrow.S_PERCH)
	t.position = Vector2(100 + 127, 94 + 79)
	_step(c, 1)
	th.check("dx 127 dy 79: hover", c.state == EnemyDllFcCrow.S_HOVER, str(c.state))
	t.position = Vector2(100 + 127, 94 + 80)
	var c2 := _crow(Vector2(100, 100), 1, t)
	_step(c2, 2)
	th.check("dy 80: no wake", c2.state == EnemyDllFcCrow.S_PERCH)
	# hover from the perch decides at once (timer starts full); not near -> swoop
	t.position = Vector2(100 + 120, 100 + 20)
	_step(c, 3)
	th.check("woken: hover decides at once, far -> swoop", c.state == EnemyDllFcCrow.S_SWOOP, str(c.state))
	var p0 := c.position
	var n := _until(c, EnemyDllFcCrow.S_HOVER)
	var d := c.position - p0
	th.check("swoop lasts 1.5 s", absf(float(n) / 60.0 - 1.5) < 0.05, str(n))
	th.check("swoop moves toward the player (clamped to 64 per axis)", d.x > 0.0 and d.x <= 66.0 and absf(d.y) <= 66.0, str(d))
	th.check("swoop ends at rest", c.vel == Vector2.ZERO)
	th.check("facing the player", c.facing == 1 and c.dir == 1.0)
	# hover from a swoop waits 1.5 s
	var n2 := 0
	while c.state == EnemyDllFcCrow.S_HOVER and n2 < 400:
		_step(c, 1)
		n2 += 1
	th.check("hover after a swoop waits ~1.5 s", n2 > 85, str(n2))
	# near -> 70 % charge: run many decisions and count
	var charges := 0
	var total := 60
	var cc := _crow(Vector2(100, 100), 1, t)
	t.position = Vector2(150, 110)
	_step(cc, 2)
	for i in total:
		cc.position = Vector2(100, 100)
		cc.prev = 0
		cc._enter(EnemyDllFcCrow.S_HOVER)
		_step(cc, 2)
		if cc.state == EnemyDllFcCrow.S_CHARGE: charges += 1
		cc._enter(EnemyDllFcCrow.S_HOVER)
		cc.state = EnemyDllFcCrow.S_HOVER
	th.check("near: charge chosen in most rolls (70 %)", charges > total * 0.45 and charges < total, str(charges))
	# charge distance 96..144
	var ch := _crow(Vector2(100, 100), 1, t)
	t.position = Vector2(150, 110)
	_step(ch, 2)
	ch._enter(EnemyDllFcCrow.S_CHARGE)
	var x0 := ch.position.x
	_until(ch, EnemyDllFcCrow.S_HOVER)
	th.check("charge covers 96..144 px (Euler error ~1 %)", ch.position.x - x0 > 92.0 and ch.position.x - x0 < 148.0, str(ch.position.x - x0))
	var chh := _crow(Vector2(100, 100), 1, t, true)
	th.check("Hard times 0.8 / charge 160", chh._t() == 0.8)
	# hit wakes a perched crow without waiting
	t.position = Vector2(5000, 5000)
	var h := _crow(Vector2(100, 100), -1, t)
	_step(h, 2)
	h._on_hit_alive()
	_step(h, 2)
	th.check("damaged while perched: hover (decides at once)", h.state != EnemyDllFcCrow.S_PERCH, str(h.state))
	th.check("stats: HP 20 / ATK 17 / DEF 0", h.max_hp == 20.0 and h.atk == 17.0 and h.def == 0.0, "%s %s %s" % [h.max_hp, h.atk, h.def])
	# death: flame, removed after it ends
	h.kill()
	_step(h, 1)
	th.check("death: hidden, flame playing", not h.spr.visible and h.fx != null and h.fx.is_playing() and h.boxes().is_empty())
	await create_timer(0.6).timeout
	_step(h, 2)
	th.check("death: removed after the flame", h.removed and h.done)
	for k in root.get_children():
		if k != t: k.queue_free()
	await process_frame
	await process_frame
	th.check("no node left behind", root.get_children().size() == 1)
	# multi-player: the wake locks the host target (+0x44e4 = +0x44bc); the DLL then reads that player's record point, not the host target point
	var pa := Node2D.new()
	var pb := Node2D.new()
	root.add_child(pa)
	root.add_child(pb)
	pa.position = Vector2(4000, 4000)
	pb.position = Vector2(4000, 4000)
	var m := _crow(Vector2(100, 100), 1, pa)
	m.players = [pa, pb]
	pa.position = Vector2(150, 100)   # within the wake box
	_step(m, 3)
	th.check("wake locks the host target and asks for the player list", m.state != EnemyDllFcCrow.S_PERCH and m.lock_id == pa.get_instance_id() and m.want_players, "%d %d" % [m.state, m.lock_id])
	m.target = pb   # the host switches its target; the crow keeps the locked player's record
	pb.position = Vector2(-300, 100)
	_step(m, 2)
	th.check("target point = the locked player's record while it is in the list", absf(m._tp().x - 150.0) < 1.0, str(m._tp()))
	m.players = [pb]   # the locked player left the list: the host target replaces the lock
	_step(m, 3)
	th.check("locked player gone: lock = the host target", m.lock_id == pb.get_instance_id(), str(m.lock_id))
	th.finish()
