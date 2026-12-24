# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_bt6b_treant_test.gd
# BT-6 (docs/ENEMY_AI.md "Base terrain per class", docs/enemies/ent.md "Floor probes"): the Treant registers 3 anchor feet and, while |vel.x| > 1e-5, 8 wall probes
# at the end of every Think (0x8230d220) and the base collision does the rest: it lands from a drop, no own floor snap, the walls push out.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 320

func _world(floor_from_tx := 0) -> StageHit:
	var h := StageHit.new()
	h.w = 200
	h.h = (FLOOR >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in range(floor_from_tx, h.w):
		for ty in range(FLOOR >> 4, h.h):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _mk(x: float, y: float, world: StageHit) -> EnemyTreant:
	var e := EnemyTreant.new()
	e.position = Vector2(x, y)
	e.facing = 1
	e.hit = world
	e.is_solid = world.point
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup("res://assets/enemies/ent00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ent00/enemy.json")), null)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var e := _mk(400.0, FLOOR - 25.0, _world())
	e._ensure_init()
	await th.step(3)   # the probes are registered at the end of the first Think
	var landed: bool = await th.wait_until(func() -> bool: return e.position.y > FLOOR - 0.5 and not e.exe_terrain.in_air, 120)
	th.check("lands on the floor line by the base collision (1..2 px into the row)", landed and e.position.y - FLOOR < 2.5, "y %.2f" % e.position.y)
	var t: EnemyTerrain = e.exe_terrain
	var ax := float(int(e.jp.joint_pos(int(e.jp.sk.poses[e.jp.from_pose].anchor)).x))
	th.check("3 feet at the anchor foot x + {0, 16, -16}, y -1", t.n_feet == 3 and  t.feet[0] == Vector2(ax, -1.0) and t.feet[1] == Vector2(ax + 16.0, -1.0) and t.feet[2] == Vector2(ax - 16.0, -1.0), "n %d reg %s ax %.1f %s" % [t.n_feet, t.registered, ax, str(t.feet)])
	th.check("standing still: no wall probes", t.n_walls == 0, str(t.n_walls))
	e._enter(EnemyTreant.S_FWD)
	await th.wait_until(func() -> bool: return e.vel.x != 0.0, 30)
	th.check("moving: 8 wall probes (0, 48) .. (48, -64) relative to the root point; the base step mirrors them", t.n_walls == 8 and t.walls[0].x == 0.0 and t.walls[7].x == 48.0 and absf(t.walls[0].y - 48.0 - e.jp.anchor_off.y) < 3.0, str(t.walls.slice(0, t.n_walls)))
	e.queue_free()
	# a drop: no floor-snap stand-in left; 90 px above the floor falls under the base gravity and lands
	var d := _mk(400.0, FLOOR - 25.0 - 90.0, _world())
	d._ensure_init()
	await th.step(2)
	var fell: bool = await th.wait_until(func() -> bool: return d.exe_terrain.in_air, 60)
	var down: bool = await th.wait_until(func() -> bool: return d.position.y > FLOOR - 0.5 and not d.exe_terrain.in_air, 240)
	th.check("90 px above: falls (in air), then lands on the floor line", fell and down and d.position.y - FLOOR < 2.5, "y %.2f" % d.position.y)
	d.queue_free()
	# a ledge: the floor ends under the feet and the Treant falls
	var l := _mk(160.0, FLOOR - 25.0, _world(15))   # floor from x = 240 on
	l._ensure_init()
	var gone: bool = await th.wait_until(func() -> bool: return l.position.y > FLOOR + 20.0, 120)
	th.check("no floor under the probes: falls", gone, "y %.1f" % l.position.y)
	l.queue_free()
	# a one-way stretch (four 0x01 cells) under all three feet: Load 0x8230a8dc sets +0x12c, the floor probes skip it and he drops through
	var ow := _world()
	for ty in range(FLOOR >> 4, ow.h):
		for tx in range(18, 32):
			ow.data[(ty * ow.w + tx) * 2 + 1] = 1 if ty == (FLOOR >> 4) else 0
	var o := _mk(400.0, FLOOR - 25.0, ow)
	o._ensure_init()
	var through: bool = await th.wait_until(func() -> bool: return o.position.y > FLOOR + 20.0, 120)
	th.check("a one-way floor does not carry him", through, "y %.1f" % o.position.y)
	o.queue_free()
	# walls on both sides: the walk (root motion) is pushed out by the base collision
	for face in [1, -1]:
		var w := _world()
		for ty in range(0, FLOOR >> 4):
			w.data[(ty * w.w + 40) * 2 + 1] = 3   # a wall column at x 640..655
		var x0 := 570.0 if face == 1 else 726.0
		var k := _mk(x0, FLOOR - 25.0, w)
		k.facing = face
		await th.step(3)
		k._enter(EnemyTreant.S_FWD)
		await th.wait_seconds(7.0)
		var gap := (640.0 - k.position.x) if face == 1 else (k.position.x - 656.0)
		var moved := absf(k.position.x - x0) > 3.0
		th.check("facing %d: the walk stops at the wall by the base push-out (gap %.1f px, moved %s)" % [face, gap, moved], moved and gap > 0.0 and gap < 70.0 and k.position.y - FLOOR < 2.5)
		k.queue_free()
	th.finish()
