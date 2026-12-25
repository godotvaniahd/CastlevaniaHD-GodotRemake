# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fuhiguruma_test.gd   (docs/enemies/DLL_FuHiguruma.md)
# Values from the DLL (0x89111580 .. 0x89112210): body rect, flags 0x40000109, roll 150 px/s, turn at a wall / at a room change 64 px ahead, hop (vy -200) at a ledge, landing, death effect.
# Floor / wall cells are made in an open part of 00_00 (as dll_fczombi_test.gd).
extends SceneTree
const DIR := "res://assets/enemies_dlc/03/dll_higuru/higuru"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

func _step(e: EnemyBase, n: int) -> void:
	for i in n:
		e._physics_process(DT)

func _w(hit: StageHit, pos: Vector2, facing: int, target: Node2D, hard := false, room_edge := 99999.0) -> EnemyDllFuHiguruma:
	var z := EnemyDllFuHiguruma.new()
	z.position = pos
	z.facing = facing
	z.hit = hit
	z.room_at = func(p: Vector2) -> int: return 1 if p.x < room_edge else 2
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FuHiguruma")}, target, hard)
	return z

func _clean() -> StageHit:   # 00_00 with the area x 3000..3500, y 400..700 emptied
	var h := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for tx in range(186, 220):
		for ty in range(24, 44):
			h.set_grid_type(tx, ty, 0)
	return h

func _init() -> void:
	var hit := _clean()
	for tx in range(190, 216):   # floor row y 640 over x 3040..3455, wall columns at x 3040 and x 3408
		hit.set_type(tx, 40, 3)
	for ty in range(30, 40):
		hit.set_type(213, ty, 3)
		hit.set_type(190, ty, 3)
	var p := Node2D.new()
	root.add_child(p)
	p.position = Vector2(9000, 9000)
	# 1. first frames: on the floor (100 px ray drop), rolling right at 150 once state 1 runs; flags 0x40000109 (fire)
	var z := _w(hit, Vector2(3150, 600), 1, p)
	_step(z, 4)
	th.check("on the floor row (y 640), not airborne", absf(z.position.y - 640.0) <= 1.0 and not z.airborne, "y %.2f" % z.position.y)
	th.check("rolling right at 150, anim speed 1, flags 0x40000109", z.state == EnemyDllFuHiguruma.S_WALK and z.vel.x == 150.0 and z.spr.speed_scale == 1.0 and z.flags == 0x40000109 and z.contact_flags() == 0x40000109, "%s %s" % [z.state, z.vel])
	th.check("body rect registered from the frame box: one head probe, feet", z.terrain.registered and z.terrain.n_feet == 3, str(z.terrain.n_feet))
	th.check("probe slots: walls (-+16, -8), ceiling (0, -32), floor (18, 6)", z.p_wall_r_ofs == Vector2(16, -8) and z.p_wall_l_ofs == Vector2(-16, -8) and z.p_ceil_ofs == Vector2(0, -32) and z.p_floor_ofs == Vector2(18, 6))
	# 2. turn at the wall: the right wall column at x 3408: wall probe (x + 16, y - 8) hits when x >= 3392
	var guard := 0
	while z.dir > 0.0 and guard < 600:
		_step(z, 1)
		guard += 1
	th.check("turns at the right wall (x about 3392 - 3400), now rolling left at -150", z.dir == -1.0 and z.vel.x == -150.0 and z.position.x > 3370.0 and z.position.x < 3410.0, str(z.position))
	th.check("art mirrored: facing follows dir", z.facing == -1)
	# 3. left wall turn
	guard = 0
	while z.dir < 0.0 and guard < 1200:
		_step(z, 1)
		guard += 1
	th.check("turns at the left wall, rolling right", z.dir == 1.0 and z.vel.x == 150.0 and z.position.x > 3040.0 + 10.0 and z.position.x < 3080.0, str(z.position))
	# 4. room change 64 px ahead: room edge at x 3300 -> turns when x + 64 >= 3300 (x >= 3236)
	var r := _w(hit, Vector2(3150, 640), 1, p, false, 3300.0)
	_step(r, 4)
	guard = 0
	while r.dir > 0.0 and guard < 600:
		_step(r, 1)
		guard += 1
	th.check("turns when the room 64 px ahead differs (x about 3236)", r.dir == -1.0 and r.position.x > 3230.0 and r.position.x < 3246.0, str(r.position))
	# 5. ledge: remove floor cells right of x 3200 -> floor probe (x + 18, y + 6) finds no ground -> hop (vy -200), lands again
	var hit2 := _clean()
	for tx in range(190, 201):   # floor ends at x 3215
		hit2.set_type(tx, 40, 3)
	for tx in range(206, 216):   # another floor further right so it can land
		hit2.set_type(tx, 40, 3)
	var l := _w(hit2, Vector2(3100, 640), 1, p)
	_step(l, 4)
	guard = 0
	while l.state != EnemyDllFuHiguruma.S_HOP and guard < 400:
		_step(l, 1)
		guard += 1
	th.check("ledge: hop state entered with the floor probe empty", l.state == EnemyDllFuHiguruma.S_HOP and l.r_floor == 0, str(l.position))
	_step(l, 2)
	th.check("hop: vy -200 (host gravity adds), airborne", l.vel.y < -100.0 and l.vel.y > -230.0, str(l.vel))
	guard = 0
	while l.state == EnemyDllFuHiguruma.S_HOP and guard < 900:
		_step(l, 1)
		guard += 1
	th.check("after the hop it is walking again (landed or fell back)", l.state == EnemyDllFuHiguruma.S_WALK, "%s %s" % [l.state, l.position])
	# 6. step probe: flat ground ahead = no rise
	var f := _w(hit, Vector2(3100, 640), 1, p)
	_step(f, 4)
	th.check("step probe: flat ground, no hop", not f._step_up())
	# 7. wake from a hit in state 0 (before the first update): straight to the walk state
	var h := _w(hit, Vector2(3100, 640), 1, p)
	h._on_hit_alive()
	_step(h, 1)
	# The first Think runs 8 px inside the floor (the spawn drop step of vt+0x14), so the walk state may leave for the hop at once (step probe 0x891120b0): only state 0 is skipped.
	th.check("hit in state 0 -> out of state 0, rolling at 150", h.state != EnemyDllFuHiguruma.S_NEW and absf(h.vel.x) == 150.0, "%d %s" % [h.state, h.vel])
	# 8. death: hidden, gravity / probes off, effect spawned at (x, y - 8), frees itself, removed
	var d := _w(hit, Vector2(3100, 640), 1, p)
	_step(d, 4)
	d.kill()
	var before := root.get_child_count()
	_step(d, 1)
	th.check("death: hidden, removed, effect spawned, gravity off", not d.spr.visible and d.removed and not d.terrain.gravity_on and root.get_child_count() == before + 1)
	th.check("no boxes after death", d.boxes().is_empty())
	var fx: Node = root.get_child(root.get_child_count() - 1)
	th.check("effect at (x, y - 8)", fx is AnimatedSprite2D and (fx as AnimatedSprite2D).position.is_equal_approx(d.position + Vector2(0, -8)), str(fx.position))
	for i in 90:
		await physics_frame
	th.check("effect frees itself", not is_instance_valid(fx) or fx.is_queued_for_deletion())
	th.finish()
