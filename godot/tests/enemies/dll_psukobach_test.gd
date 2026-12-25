# Headless test: godot --headless --path godot --script res://tests/enemies/dll_psukobach_test.gd   (docs/enemies/DLL_PSukobach.md)
# DLL_PSukobach (bouncing fire spirit) on EnemyDllBase; values from the DLL (0x8879xxxx).
extends SceneTree
const DIR := "res://assets/enemies_dlc/04/dll_psukobach/ukback"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _box() -> StageHit:   # one room (id 1): 40 x 30 tiles, walls on the border
	var h := StageHit.new()
	h.w = 40
	h.h = 30
	h.data.resize(40 * 30 * 2)
	for y in 30:
		for x in 40:
			h.data[(y * 40 + x) * 2] = 1
	for x in 40:
		h.set_type(x, 0, 2)
		h.set_type(x, 29, 3)
	for y in 30:
		h.set_type(0, y, 2)
		h.set_type(39, y, 2)
	return h

func _make(hit: StageHit, pos: Vector2, facing: int, target: Node2D, param := 0, hard := false) -> EnemyDllPSukobach:
	var z := EnemyDllPSukobach.new()
	z.position = pos
	z.facing = facing
	z.param = param
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSukobach")}, target, hard)
	return z

func _init() -> void:
	SePlayer.enabled = false
	var hit := _box()
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	th.check("stats row from the DLC EnemyParam", StageObjects._dlc_stats("DLL_PSukobach") != null)
	# 1. spawn: param 0 = up, facing right: heading -pi/4, speed 59.94, probes registered, no gravity
	var z := _make(hit, Vector2(320, 240), 1, p)
	_step(z, 2)
	th.check("bounce state, heading -pi/4, speed 59.94", z.state == EnemyDllPSukobach.S_BOUNCE and absf(z.ang + PI / 4.0) < 0.01 and absf(z.vel.length() - 59.94) < 0.1, "%f %s" % [z.ang, z.vel])
	th.check("moves up-right", z.vel.x > 0.0 and z.vel.y < 0.0)
	th.check("draw: the glow part (record +0x34 = 1) is ADDITIVE (blend_add shader), flame and body normal; glow z < flame z < body z (depth +0 / +0.002 / +0.004)", z.glow.material is ShaderMaterial and "blend_add" in z.glow.material.shader.code and not ("blend_add" in z.spr.material.shader.code) and z.glow.z_index < z.flame.z_index and z.flame.z_index < z.spr.z_index)
	th.check("probes (0,16) floor, (-16,0) / (16,0) walls, (0,-16) ceiling", z.p_floor_ofs == Vector2(0, 16) and z.p_ceil_ofs == Vector2(0, -16) and z.p_wall_l_ofs == Vector2(-16, 0) and z.p_wall_r_ofs == Vector2(16, 0))
	th.check("hurt box present", not z.hurt_boxes().is_empty())
	var zd := _make(hit, Vector2(320, 240), -1, p, 1)
	_step(zd, 2)
	th.check("param 1, facing left: heading 3pi/4 (down-left)", absf(zd.ang - 3.0 * PI / 4.0) < 0.01 and zd.vel.x < 0.0 and zd.vel.y > 0.0, "%f" % zd.ang)
	var hz := _make(hit, Vector2(320, 240), 1, p, 0, true)
	_step(hz, 1)
	th.check("Hard speed 71.928", absf(hz.speed - 71.928) < 0.001)
	# 2. bounce: it stays inside the room and turns off the walls (pi/2 + 0..pi/8 per bounce)
	var minx := 1e9
	var maxx := -1e9
	var miny := 1e9
	var maxy := -1e9
	for i in 1200:
		_step(z, 1)
		minx = minf(minx, z.position.x)
		maxx = maxf(maxx, z.position.x)
		miny = minf(miny, z.position.y)
		maxy = maxf(maxy, z.position.y)
	th.check("bounces about inside the room (20 s)", minx > -16.0 and maxx < 656.0 and miny > 16.0 and maxy < 464.0 and maxx - minx > 100.0, "x %f..%f y %f..%f" % [minx, maxx, miny, maxy])
	# 3. shots: one per second while the player is in the same room, nothing otherwise
	var s := _make(hit, Vector2(320, 240), 1, p)
	_step(s, 400)
	th.check("player in another room: no shot", s.shots_requested == 0, str(s.shots_requested))
	p.position = Vector2(300, 200)
	_step(s, 361)
	th.check("player in the room: one shot per second", s.shots_requested >= 5 and s.shots_requested <= 7 and s.shot_log[0].flags == 0x4000010a, str(s.shots_requested))
	th.check("each record builds a DllShotPsUkobach at the object point, power 1.2 x atk, breakable", s.shots.size() == s.shots_requested and s.shots[0] is DllShotPsUkobach and (s.shots[0].flags & 8) != 0 and absf(s.shots[0].atk - s.atk * 1.2) < 0.001)
	for q in s.shots:
		if is_instance_valid(q):
			q.free()
	# 4. death: parts hidden, body frame slides (x 0.9 per update), 10 puffs, fades over 0.8 s, removed, effects free
	var d := _make(hit, Vector2(320, 240), 1, p)
	var fx0 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	_step(d, 3)
	d.kill()
	_step(d, 2)
	th.check("death: parts hidden, body frame shown, no hurt box", d.state == EnemyDllPSukobach.S_DYING and not d.spr.visible and d.body_b.visible and d.hurt_boxes().is_empty())
	_step(d, 10)
	th.check("slides with speed x 0.9 per update", d.speed < 59.94 * 0.9 * 0.9 * 0.9 and d.vel.length() > 1.0, str(d.speed))
	_step(d, 40)
	var fx1 := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	# record [1] = kind = rand(0, 6) (0x88791f60: the word at +4 of the record), not the flip word [10]: dll_effect_record_test
	th.check("10 puffs after the slide", d.puffs == 10 and fx1 - fx0 >= 10, "%d %d" % [d.puffs, fx1 - fx0])
	_step(d, 20)
	th.check("body frame fading", d.b_alpha < 0.8, str(d.b_alpha))
	_step(d, 40)
	th.check("removed after the fade", d.removed and not d.body_b.visible)
	for i in 400:
		await physics_frame
	var left := root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()
	th.check("effects free themselves", left == 0, str(left))
	# online puppet (M5/34): no Init / Update runs there; the snapshot + net_extra must face its parts and flicker its glow
	var hz2 := _make(hit, Vector2(320, 240), -1, p)
	_step(hz2, 2)
	var pup := _make(hit, Vector2(320, 240), 1, p)
	pup.puppet = true
	pup._first = false
	pup.apply_snapshot(hz2.net_snapshot())
	th.check("puppet: parts face the host's way (flame placed like the host's)", pup.dir == hz2.dir and pup.flame.flip_h == hz2.flame.flip_h and pup.flame.position == hz2.flame.position, "%s %s / %s %s" % [pup.dir, pup.flame.position, hz2.dir, hz2.flame.position])
	var seen := {}
	for i in 4:
		pup._physics_process(DT)
		seen[pup.glow.modulate.a > 0.0] = true
	th.check("puppet: the glow flickers on its own", seen.size() == 2)
	th.finish()
