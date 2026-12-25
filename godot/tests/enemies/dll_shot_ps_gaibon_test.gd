# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_ps_gaibon_test.gd   (docs/enemies/DLL_PSgaibon.md "Shots")
# DllShotPsGaibon = dllshotPSgaibonshot (0xb, 3): normal fireball (anim 9, 3 s, breakable, bursts on tiles) and enraged fire (anim 10, 2 s, growing, fades, ignores tiles, not breakable).
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var floor_y := 1.0e9

func _solid(p: Vector2) -> bool:
	return p.y >= floor_y

func _mk(face_left: bool, enraged: bool, at := Vector2.ZERO) -> DllShotPsGaibon:
	var s := DllShotPsGaibon.make(at, face_left, enraged, 20.0, RandomNumberGenerator.new(), 0x40000102 if enraged else 0x4000010a)
	s.is_solid = _solid
	root.add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if s.dead:
			return
		s._physics_process(DT)

func _fx() -> int:
	return root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()

func _init() -> void:
	SePlayer.enabled = false
	# 1. normal: v = (dir x 60, 80), anim 9, life 3 s, rotated 50 deg x dir, breakable
	var r := _mk(false, false)
	var l := _mk(true, false)
	th.check("normal facing right: v (60, 80), anim a009, life 3", r.vel == Vector2(60, 80) and r.spr.animation == "a009" and r.life == 3.0)
	th.check("facing left: v (-60, 80)", l.vel == Vector2(-60, 80))
	th.check("rotated +-50 deg along the fall", absf(r.piv.rotation - 0.8726646) < 0.001 and absf(l.piv.rotation + 0.8726646) < 0.001, "%f %f" % [r.piv.rotation, l.piv.rotation])
	th.check("palette row 0..4", r.pal >= 0 and r.pal <= 4)
	th.check("hit box on", r.harmful and not r.hit_rects().is_empty())
	th.check("normal breakable: flags bit 3, hurt_rect non-empty", (r.flags & 8) != 0 and r.hurt_rect().size != Vector2.ZERO)
	_step(r, 60)
	th.check("no gravity: constant velocity", r.vel == Vector2(60, 80) and absf(r.position.x - 60.0) < 2.0 and absf(r.position.y - 80.0) < 2.0, str(r.position))
	# 2. breaking: hit -> hit box off, burst next update (1 puff), removed
	var fx0 := _fx()
	r.take_player_hit(5.0, 1, Vector2.ZERO)
	th.check("hit: hit box off, state 1", not r.harmful and r.state == 1 and not r.dead)
	_step(r, 1)
	th.check("burst: 1 puff, removed", r.dead and r.puffs == 1 and _fx() - fx0 == 1)
	var puff: Array = root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff))
	th.check("shot puff is the fixed anim 7 (ctor table 0x8222d5f8)", puff.size() > 0 and puff[puff.size() - 1].animation == "a007")
	# 3. life 3 s: burst after the clock passes 3 s (normal alpha 1 -> puff)
	var t := _mk(false, false)
	var n := 0
	while not t.dead and n < 400:
		_step(t, 1)
		n += 1
	th.check("normal removed ~3 s + 1 update", t.dead and t.puffs == 1 and absf(float(n) * DT - 3.0) < 0.1, str(n))
	# 4. tile contact bursts a normal shot
	floor_y = 40.0
	var f := _mk(false, false)
	n = 0
	while not f.dead and n < 200:
		_step(f, 1)
		n += 1
	th.check("normal shot bursts on the floor", f.dead and f.position.y >= 40.0 and f.position.y < 44.0, str(f.position))
	# 5. enraged: anim 10, life 2, scale 0.2 growing 1.4985 / s, palette cycles, not breakable, ignores tiles
	var e := _mk(false, true)
	th.check("enraged: anim a010, life 2, scale 0.2, hit box on", e.spr.animation == "a010" and e.life == 2.0 and absf(e.piv.scale.x - 0.2) < 0.001 and e.harmful)
	th.check("enraged not breakable: flags bit 3 clear, hurt_rect empty, take_player_hit does nothing", (e.flags & 8) == 0 and e.hurt_rect() == Rect2())
	e.take_player_hit(5.0, 1, Vector2.ZERO)
	th.check("enraged: player attack ignored", e.state == 0 and e.harmful)
	var p0 := e.pal
	_step(e, 7)
	th.check("palette row advances every 0.1 s (mod 5)", e.pal == (p0 + 1) % 5, "%d %d" % [p0, e.pal])
	_step(e, 53)
	th.check("scale grows 1.4985 / s (1 s)", absf(e.piv.scale.x - (0.2 + 1.4985 * 1.0)) < 0.05, str(e.piv.scale))
	th.check("flies through the floor (tile ignored)", not e.dead and e.position.y > 40.0)
	th.check("fading below 1.75 s remaining: alpha = remaining / 1.75", absf(e.alpha - (2.0 - e.clock) * 0.5714286) < 0.01, str(e.alpha))
	n = 60
	while not e.dead and n < 400:
		_step(e, 1)
		n += 1
	th.check("enraged ends at ~2 s with no puff (alpha < 0.1)", e.dead and e.puffs == 0 and absf(float(n) * DT - 2.0) < 0.1, "%d %d" % [n, e.puffs])
	var e2 := _mk(false, true)
	e2.on_player_hit()
	_step(e2, 1)
	th.check("player contact bursts an enraged shot (alpha 1: puff)", e2.dead and e2.puffs == 1)
	floor_y = 1.0e9
	# 6. effects free themselves
	for i in 400:
		await physics_frame
	var left := _fx()
	th.check("no FxSprite left after 6 s", left == 0, str(left))
	th.finish()
