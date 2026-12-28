# Headless test: godot --headless --path godot --script res://tests/characters/alucard_fix_p3_test.gd
# Alucard fix list pass 3 (2026-11-22): AL-P3-1 Mist palette, AL-P3-2 guard route order, AL-P3-3 bone bounce, AL-P3-4 art part clock, AL-P3-5 Masamune slashes.
extends SceneTree
var th := TestHarness.new(self)

func _near(n: String, a: float, b: float, eps := 0.01) -> void:
	th.check_near(n, a, b, eps)

class FakeShot extends Node2D:
	var harmful := true
	var dead := false
	var atk := 50.0
	var flags := 0x40000009
	var rect := Rect2()
	var first_knock := -1.0
	var second := 0
	func hit_rects() -> Array:
		return [rect]
	func on_guarded(knock := 0.0) -> void:
		first_knock = knock
	func on_guarded_second() -> void:
		second += 1

func _player(world: Node2D) -> Player:
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	var h := StageHit.new()
	h.w = 60
	h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p.hit = h
	p.use_script = true
	p.fx = 200.0
	p.fy = 480.0
	p.on_ground = true
	p.position = Vector2(200, 480)
	world.add_child(p)
	return p

func _mist() -> void:
	var sh := load("res://characters/alucard/attacks/alucard_mist.gdshader") as Shader
	th.check_eq("AL-P3-1 default mist_palette = 11", sh.code.contains("mist_palette = 11"), true)
	th.check_eq("AL-P3-1 full alpha where v > 0 (no v / 15)", sh.code.contains("/ 15.0"), false)

func _bone() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var b := EnemyBone.new()
	world.add_child(b)
	b.bounces = 2
	b.vel = Vector2(100, -50)
	b._bounce()   # bounce 3 (no wall probe set)
	_near("AL-P3-3 bounce 3 vx = vx x 0.11", b.vel.x, 11.0)
	_near("AL-P3-3 bounce 3 vy = vy x -0.11", b.vel.y, 5.5)
	th.check_eq("AL-P3-3 bounce 3 does not end the bone", b.dead, false)
	var g := EnemyBone.new()
	world.add_child(g)
	g.vel = Vector2(30, -50)
	g.on_guarded()
	_near("AL-P3-3 guard step n=1: v x -0.3", g.vel.x, -9.0)
	g.bounces = 3
	g.vel = Vector2(30, -50)
	g._bounce(true)
	_near("AL-P3-3 guard step n=4: v x -0.33 / 4 on both axes", g.vel.x, -2.475)
	var z := EnemyBone.new()
	world.add_child(z)
	z.vel = Vector2(0, 40)
	z._bounce()
	th.check_eq("AL-P3-3 vx = 0 ends the bone", z.dead, true)
	world.queue_free()

func _guard_route() -> void:
	th.check_eq("AL-P3-2 knock 0 reverses", EnemyMinoShot.guard_velocity(Vector2(100, 0), 0.0), Vector2(-100, 0))
	th.check_eq("AL-P3-2 knock 200 keeps direction at 200", EnemyMinoShot.guard_velocity(Vector2(50, 0), 200.0), Vector2(200, 0))
	th.check_eq("AL-P3-2 zero velocity reverses to zero", EnemyMinoShot.guard_velocity(Vector2.ZERO, 200.0), Vector2.ZERO)
	var world := Node2D.new()
	root.add_child(world)
	var r := EnemyMinoShot.new()
	world.add_child(r)
	r.vel = Vector2(100, 0)
	r.on_guarded(0.0)
	th.check_eq("AL-P3-2 rock knock 0: flies on at half speed", r.vel, Vector2(50, 0))
	var r2 := EnemyMinoShot.new()
	world.add_child(r2)
	r2.vel = Vector2(100, 0)
	r2.on_guarded(200.0)
	th.check_eq("AL-P3-2 rock knock 200: comes back at 100 px/s", r2.vel, Vector2(-100, 0))
	var k := EnemyHarpyKnife.make(Vector2.ZERO, Vector2.RIGHT, 10.0)
	world.add_child(k)
	k.state = 1
	k.on_guarded(0.0)
	th.check_eq("AL-P3-2 knife knock 0: bounces back (vx < 0, vy -160)", [k.state, k.vel.x < 0.0, k.vel.y], [3, true, -160.0])
	var k2 := EnemyHarpyKnife.make(Vector2.ZERO, Vector2.RIGHT, 10.0)
	world.add_child(k2)
	k2.state = 1
	k2.on_guarded(200.0)
	th.check_eq("AL-P3-2 knife knock 200: bounces on forward (vx > 0)", [k2.state, k2.vel.x > 0.0], [3, true])
	var p := _player(world)
	var kit := CharacterRegistry.kit(2)
	kit.build(p, null, SaveData.new())
	await physics_frame
	var atk := p.attack as AlucardAttack
	var sh: AlucardShield = p.guard_shield
	var item: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			item = d
			break
	atk.set_hands(item, null)
	p.facing = 1
	sh.script_hold = 0
	for i in 3:
		await physics_frame
	var gr := sh.guard_rect()
	var dmg := PlayerDamage.new()
	var st := StageObjects.new()
	dmg.setup(p, st)
	var a := FakeShot.new()
	var b := FakeShot.new()
	var c := FakeShot.new()
	a.rect = Rect2(gr.get_center() - Vector2(1, 1), Vector2(2, 2))
	b.rect = a.rect
	c.rect = Rect2(gr.get_center() + Vector2(2000, 0), Vector2(2, 2))
	st.bones = [a, b, c]
	p.knock_field = 200.0
	th.check_eq("AL-P3-2 guard query consumed", dmg._guard_query(), true)
	th.check_eq("AL-P3-2 first shot gets knock_field", a.first_knock, 200.0)
	th.check_eq("AL-P3-2 second shot (not taken) gets the reversal route once", [b.second, b.first_knock, a.second], [1, -1.0, 0])
	th.check_eq("AL-P3-2 a shot away from the guard is untouched", [c.second, c.first_knock], [0, -1.0])
	world.queue_free()
	await physics_frame

func _part() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var sw := AlucardSwordArt.new()
	sw.setup_art(1, Callable(), Vector2(100, 100))
	world.add_child(sw)
	if sw.sword.steps.is_empty():
		print("SKIP AL-P3-4 (no assets)")
		world.queue_free()
		return
	th.check_eq("AL-P3-4 sword part loops", sw.sword.loop, true)
	_near("AL-P3-4 SS00_J_UE loop length 18 ticks", sw.sword.loop_len(), 18.0)
	sw.sword.play(world, WeaponArtPart.AR, "arsw00", 3, 1, true)
	sw.sword.speed = 2.0
	for i in 12:   # 0.2 s at 60 fps
		sw.sword.advance(1.0 / 60.0)
	_near("AL-P3-4 sword clock wrapped into the second pass", sw.sword.clk, 12.0 / 60.0 * 59.94 * 2.0 - 18.0, 0.2)
	var arch := WeaponArtPart.new()
	arch.play(world, WeaponArtPart.AR, "arsw08", 8, -1, true)
	_near("AL-P3-4 archer clock wraps at 1.318 s", arch.loop_len() / WeaponArtPart.TICK_RATE, 1.318, 0.001)
	for i in 80:
		arch.advance(1.0 / 59.94)
	_near("AL-P3-4 archer clock wrapped (about 1 tick in)", arch.clock(), 1.0 / 59.94, 0.02)
	var nl := WeaponArtPart.new()
	nl.play(world, WeaponArtPart.AR, "arsw08", 8, 1, false)
	var ended := false
	for i in 120:
		ended = nl.advance(1.0 / 60.0) or ended
	th.check_eq("AL-P3-4 non-looping part ends and holds at L", [ended, absf(nl.clk - nl.loop_len()) < 1e-6], [true, true])
	# Kaiser: shared part advances once per live record
	var ff := FistFlurryArt.new()
	ff.shared = WeaponArtPart.new()
	ff.shared.play(world, WeaponArtPart.PL, "aru_00", 0x4b, 1, true)
	var before := ff.shared.clk
	ff.recs = [{"x": 0.0, "y": 0.0, "speed": 0.0, "age": 0.0, "part": null, "spr": null}, {"x": 0.0, "y": 0.0, "speed": 0.0, "age": 0.0, "part": null, "spr": null}, {"x": 0.0, "y": 0.0, "speed": 0.0, "age": 0.0, "part": null, "spr": null}]
	var dt := 0.004
	for _r in ff.recs:
		ff.shared.advance(dt)
	_near("AL-P3-4 Kaiser: 3 live records advance 3 x dt (ticks)", ff.shared.clk - before, 3.0 * dt * 59.94, 0.001)
	world.queue_free()

func _masa() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var m := MasamuneArt.new()
	m.setup_art(1, Callable(), Vector2(100, 100))
	world.add_child(m)
	var slashes := []
	for i in 30:
		m.step(0.02)
		for ch in world.get_children():
			if ch is MasamuneArt.Slash and not slashes.has(ch):
				slashes.append(ch)
	if slashes.is_empty():
		print("SKIP AL-P3-5 (no assets)")
		world.queue_free()
		return
	th.check_eq("AL-P3-5 25 slashes", slashes.size(), 25)
	var rows := []
	for s in slashes:
		rows.append(int((s.spr.material as ShaderMaterial).get_shader_parameter("palette_offset")))
	th.check_eq("AL-P3-5 rows cycle 148..155", [rows[0], rows[1], rows[7], rows[8], rows[24]], [148, 149, 155, 148, 148])
	var s0: MasamuneArt.Slash = slashes[0]
	_near("AL-P3-5 pitch 1.11 n (sprite +0x30, about the horizontal axis)", s0.pitch, 1.11)
	_near("AL-P3-5 yaw 2.34 n f (sprite +0x34, about the vertical axis)", s0.yaw, 2.34)
	_near("AL-P3-5 roll 4.32 n f", s0.roll, 4.32)
	var p0 := s0.position
	var r0 := s0.roll
	s0.step(0.05)
	_near("AL-P3-5 roll -= 5 pi dt", s0.roll, r0 - 15.708 * 0.05, 0.001)
	_near("AL-P3-5 alpha 1 - 5 age", s0.spr.modulate.a, 0.75, 0.001)
	th.check_eq("AL-P3-5 stays where spawned", s0.position, p0)
	s0.step(0.16)
	th.check_eq("AL-P3-5 gone at 0.2 s", s0.is_queued_for_deletion(), true)
	var mm := MasamuneArt.Slash.make(1, -1, Vector2.ZERO)
	_near("AL-P3-5 mirrored roll sign", mm.roll, -4.32)
	mm.step(0.05)
	_near("AL-P3-5 mirrored roll += 5 pi dt", mm.roll, -4.32 + 15.708 * 0.05, 0.001)
	var bs := MasamuneArt.euler_basis(0.0, 0.0, 1.0)
	_near("AL-P3-5 pure roll = Godot rotation -roll", bs.x.angle(), -1.0, 0.001)
	# 2D part of the matrix 0x823d6bc8 builds, from running the exe's own code (rows m11 m12 / m21 m22, y up): slash 1 to the right, 1 to the left, 2 to the right
	for c in [[1, 1, -0.3286, -0.4109, -0.8888, -0.17], [1, -1, -0.3286, 0.4109, 0.8888, -0.17], [2, 1, -0.5397, -0.4272, 0.5862, 0.4277]]:
		var sl := MasamuneArt.Slash.make(c[0], c[1], Vector2.ZERO)
		var tr := sl.transform
		th.check_eq("AL-P3-5 slash %d facing %d: the exe's matrix" % [c[0], c[1]], [snappedf(tr.x.x / 0.95, 0.001), snappedf(-tr.x.y / 0.95, 0.001), snappedf(-tr.y.x / 0.95, 0.001), snappedf(tr.y.y / 0.95, 0.001)], [snappedf(c[2], 0.001), snappedf(c[3], 0.001), snappedf(c[4], 0.001), snappedf(c[5], 0.001)])
		sl.free()
	world.queue_free()

func _init() -> void:
	_mist()
	_bone()
	await _guard_route()
	_part()
	await _masa()
	th.finish()
