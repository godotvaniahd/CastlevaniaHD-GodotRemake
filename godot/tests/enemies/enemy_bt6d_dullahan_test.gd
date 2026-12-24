# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_bt6d_dullahan_test.gd
# BT-6d (docs/ENEMY_AI.md "Base terrain per class", docs/enemies/dula00.md "Terrain"): the Dullahan registers 3 anchor feet while +0xf430 and 3 walls while moving
# (not turning) at the end of every Think (0x82308640); the base collision lands, pushes out and drops it; the spawn is the 256 px ray 0x8224ecc8.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 320

func _world(wall_tx := -1) -> StageHit:
	var h := StageHit.new()
	h.w = 200
	h.h = (FLOOR >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in range(FLOOR >> 4, h.h):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	if wall_tx >= 0:
		for ty in range(0, FLOOR >> 4):
			h.data[(ty * h.w + wall_tx) * 2 + 1] = 3
	return h

func _mk(x: float, y: float, world: StageHit, face := -1) -> EnemyDullahan:
	var e := EnemyDullahan.new()
	e.position = Vector2(x, y)
	e.facing = face
	e.hit = world
	e.is_solid = world.point
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	e.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(e)
	e.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")), null)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var e := _mk(400.0, FLOOR, _world())
	await th.wait_until(func() -> bool: return e.state == EnemyDullahan.S_IDLE, 60)
	await th.step(3)
	var t: EnemyTerrain = e.exe_terrain
	var a := int(e.jp.sk.poses[e.jp.from_pose].anchor)
	var jpos: Vector2 = e.jp.joint_pos(a)
	var ax := float(int(e.position.x + jpos.x) - int(e.position.x))
	var ay := float(int(e.position.y + jpos.y + float(e.jp.sk.poses[e.jp.from_pose].anchorY) * e.jp.body_scale) - 1 - int(e.position.y))
	th.check("idle: feet at (ax, ay) / +16 / -16 (relative to the skeleton origin)", t.n_feet == 3 and ay > 40.0 and t.feet[0] == Vector2(ax, ay) and t.feet[1] == Vector2(ax + 16.0, ay) and t.feet[2] == Vector2(ax - 16.0, ay), "%s ay %.1f" % [str(t.feet), ay])
	th.check("idle: stands on the floor line (1..2 px into the row), no walls", absf(e.anchor_point().y - FLOOR) < 2.5 and t.n_walls == 0, "y %.2f walls %d" % [e.position.y, t.n_walls])
	e._go(EnemyDullahan.S_FWD)
	await th.wait_until(func() -> bool: return absf(e.vel.x) > 0.0 and t.n_walls == 3, 30)
	var aoy: float = e.jp.anchor_off.y
	th.check("walking: walls (40, 40 / 5 / -30 + anchor_off.y)", t.n_walls == 3 and t.walls[0].x == 40.0 and t.walls[1].x == 40.0 and t.walls[2].x == 40.0 and absf(t.walls[0].y - 40.0 - aoy) < 3.0 and absf(t.walls[1].y - 5.0 - aoy) < 3.0 and absf(t.walls[2].y + 30.0 - aoy) < 3.0 and t.walls[0].y - t.walls[1].y == 35.0 and t.walls[1].y - t.walls[2].y == 35.0, str(t.walls.slice(0, t.n_walls)))
	e._go(EnemyDullahan.S_TURN)
	await th.step(3)
	th.check("turning: no walls", t.n_walls == 0, str(t.n_walls))
	e.queue_free()
	var sk := EnemyDullahan.new()
	th.check("one-way floors do not carry him (+0x12c, 0x823014dc)", sk.exe_terrain.skip_oneway)
	sk.free()
	# a drop 40 px above the floor: the base gravity lands it
	var d := _mk(400.0, FLOOR - 40.0, _world())
	d.spawn_pos = Vector2(400.0, FLOOR - 40.0)
	d.hit = StageHit.new()   # an empty stage at the spawn: no ray hit, the position stays
	d.hit.w = 200
	d.hit.h = (FLOOR >> 4) + 40   # the map bottom edge counts as ground: keep it beyond the 256 px ray
	d.hit.data.resize(d.hit.w * d.hit.h * 2)
	d._ensure_init()
	th.check("spawn with no floor within 256 px: the set.dat y stays", absf(d.position.y - (FLOOR - 40.0)) < 1.0, "y %.2f" % d.position.y)
	d.queue_free()
	var f := _mk(400.0, FLOOR - 40.0, _world())
	f.spawn_pos = Vector2(400.0, FLOOR - 40.0)
	f._ensure_init()
	th.check("spawn with a floor 40 px below: placed by the 256 px ray on the surface", absf(f.anchor_point().y - FLOOR) < 2.5, "y %.2f" % f.position.y)
	f.position.y -= 40.0
	await th.step(2)
	var fell: bool = await th.wait_until(func() -> bool: return f.exe_terrain.in_air, 30)
	var down: bool = await th.wait_until(func() -> bool: return absf(f.anchor_point().y - FLOOR) < 2.5 and not f.exe_terrain.in_air, 240)
	th.check("40 px above: falls under the base gravity and lands (1..2 px into the row)", fell and down and absf(f.anchor_point().y - FLOOR) < 2.5, "y %.2f" % f.position.y)
	f.queue_free()
	# a wall: the walk is stopped by the base push-out (both facings)
	for face in [-1, 1]:
		var x0 := 700.0 if face < 0 else 560.0   # wall column at x 640..655
		var k := _mk(x0, FLOOR, _world(40), face)
		await th.wait_until(func() -> bool: return k.state == EnemyDullahan.S_IDLE, 60)
		k._go(EnemyDullahan.S_FWD)
		var hit_wall: bool = await th.wait_until(func() -> bool: return k.exe_terrain.wall_hit, 300)
		await th.wait_seconds(1.0)
		var gap := (k.position.x - 656.0) if face < 0 else (640.0 - k.position.x)
		th.check("facing %d: walking into a wall: wall_hit, stops short of it by the base push-out (gap %.1f)" % [face, gap], hit_wall and gap > 0.0 and gap < 80.0 and absf(k.anchor_point().y - FLOOR) < 2.5)
		k.queue_free()
	# jump: gravity off from step 3 to the stick, the feet are not re-registered in the flight
	var j := _mk(400.0, FLOOR, _world())
	await th.wait_until(func() -> bool: return j.state == EnemyDullahan.S_IDLE, 60)
	j._go(EnemyDullahan.S_JUMP)
	await th.wait_until(func() -> bool: return j.sub == 2, 200)
	var feet0: Array = j.exe_terrain.feet.duplicate()
	var n0: int = j.exe_terrain.n_feet
	await th.step(10)
	th.check("jump flight: gravity_on false, snap off, feet not re-registered", not j.exe_terrain.gravity_on and not j.snap and j.exe_terrain.n_feet == n0 and j.exe_terrain.feet[0] == feet0[0], "%s" % str(j.exe_terrain.feet))
	j.exe_terrain.wall_hit = true   # a wall in the last resolve
	var vx: float = j.jump_v.x
	await th.step(1)
	th.check("jump with the base wall flag: jump_v.x zero", vx != 0.0 and j.jump_v.x == 0.0, "%.1f -> %.1f" % [vx, j.jump_v.x])
	var stuck: bool = await th.wait_until(func() -> bool: return j.sub >= 3, 240)
	th.check("the stick: snap and gravity_on back on", stuck and j.snap and j.exe_terrain.gravity_on)
	var recovered := await th.wait_until(func() -> bool: return j.state == EnemyDullahan.S_WAIT, 900, "jumping stab completes recovery")
	th.check("jumping stab reaches recovery state", recovered)
	j._go(EnemyDullahan.S_FWD)
	var max_height := 0.0
	for i in 60:
		await th.step(1)
		max_height = maxf(max_height, float(FLOOR) - j.anchor_point().y)
	th.check("walking after the jumping stab stays on floor, not one tile above", max_height < 2.5 and absf(j.anchor_point().y - FLOOR) < 2.5, "max above %.2f; final y %.2f" % [max_height, j.position.y])
	j.queue_free()
	for face in [-1, 1]:
		await _full_stab_recovery(face)
	th.finish()

func _full_stab_recovery(face: int) -> void:
	var e := _mk(600.0, FLOOR, _world(), face)
	await th.wait_until(func() -> bool: return e.state == EnemyDullahan.S_IDLE, 60)
	e._go(EnemyDullahan.S_JUMP)
	var recovered := await th.wait_until(func() -> bool: return e.state == EnemyDullahan.S_WAIT, 1200, "uninterrupted stab recovery facing %s" % face)
	th.check("uninterrupted stab completes facing %s" % face, recovered)
	e._go(EnemyDullahan.S_FWD)
	var above := 0.0
	for i in 60:
		await th.step(1)
		above = maxf(above, float(FLOOR) - e.anchor_point().y)
	th.check("uninterrupted stab then walk stays grounded facing %s" % face, above < 2.5 and absf(e.anchor_point().y - FLOOR) < 2.5, "max above %.2f; final %.2f" % [above, e.position.y])
	e.queue_free()
