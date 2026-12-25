# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_base_terrain_test.gd
# BT-1 (docs/ENEMY_AI.md "Base terrain per class"): EnemyBase's one terrain path (mover vt+0x74, Think, base collision 0x82243ea8) for any class that sets
# exe_terrain: gravity 600 dt + 0.4 T^2, landing, wall stop, the frame-box registration helper, petrified / removed handling.
extends SceneTree
var t := TestHarness.new(self)
const DT := 1.0 / 60.0

class Walker extends EnemyBase:
	var walk := 0.0
	func _think(_dt: float) -> void:
		vel.x = walk

func _mk(hit: StageHit, p: Vector2) -> Walker:
	var w := Walker.new()
	w.hit = hit
	w.position = p
	w._first = false
	w.exe_terrain = EnemyTerrain.new()
	w.exe_terrain.add_foot(Vector2(0, 0))
	w.exe_terrain.add_foot(Vector2(-8, 0))
	w.exe_terrain.add_foot(Vector2(8, 0))
	root.add_child(w)
	return w

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for tx in range(200, 216):
		hit.set_type(tx, 40, 3)   # floor row at y 640
	for ty in range(30, 40):
		hit.set_type(213, ty, 3)  # wall column at x 3408
	var w := _mk(hit, Vector2(3250, 450))
	w._physics_process(DT)
	var want := 600.0 * DT + 0.4 * DT * DT
	t.check("airborne: base gravity 600 dt + 0.4 T^2 through EnemyBase", absf(w.vel.y - want) < 1e-3, "vy %.5f want %.5f" % [w.vel.y, want])
	var landed := false
	for i in 200:
		w._physics_process(DT)
		if not w.exe_terrain.in_air:
			landed = true
			break
	t.check("falls and lands on the floor row, vy 0", landed and w.vel.y == 0.0 and absf(w.position.y - 639.0) <= 2.0, "pos %s" % w.position)
	var y0 := w.position.y
	for i in 30:
		w._physics_process(DT)
	t.check("stands still on the floor", absf(w.position.y - y0) < 0.01)
	# gravity off (+0x11d = 0): no fall
	var f := _mk(hit, Vector2(3250, 450))
	f.exe_terrain.gravity_on = false
	for i in 20:
		f._physics_process(DT)
	t.check("gravity flag off: no fall", absf(f.position.y - 450.0) < 0.01 and f.vel.y == 0.0)
	# wall
	var m := _mk(hit, Vector2(3370, 639))
	m.exe_terrain.add_wall(Vector2(10, -20))
	m.walk = 120.0
	for i in 90:
		m._physics_process(DT)
	t.check("walls stop the walk before the wall column", m.position.x < 3408.0 and m.position.x > 3380.0, "x %.2f" % m.position.x)
	# petrified: no movement at all (the update 0x82241300 returns before the mover vt+0x74) and no collision response
	var p := _mk(hit, Vector2(3250, 630))
	p.petrified = true
	p.vel = Vector2(0, 100)
	for i in 30:
		p._physics_process(DT)
	t.check("petrified: stays where it is", p.position == Vector2(3250, 630), "y %.1f" % p.position.y)
	# removed and not visible: probes cleared
	var r := _mk(hit, Vector2(3250, 630))
	r.removed = true
	r.visible = false
	r._physics_process(DT)
	t.check("removed and hidden: +0x125 cleared", not r.exe_terrain.registered and r.exe_terrain.n_feet == 0)
	# helpers
	var h := EnemyTerrain.new()
	h.add_head(Vector2(0, -5))
	h.add_head(Vector2(1, -6))
	h.add_head(Vector2(2, -7))
	t.check("add_head: at most 2 records (+0x1a8 < 2 guard)", h.n_heads == 2 and h.registered)
	var b := EnemyTerrain.new()
	b.register_frame_box({"x": -10, "y": -40, "w": 20, "h": 40}, 0, 3)
	var c := EnemyTerrain.new()
	c.register_rect(-10, -40, 10, 3)
	t.check("register_frame_box = register_rect(x, y + dt, x + w, y + h + db)", b.feet == c.feet and b.walls == c.walls and b.n_walls == c.n_walls and b.heads == c.heads)
	var capped := EnemyTerrain.new()
	capped.vel = Vector2(900.0, 0.0)
	capped.move(1.0 / 60.0)
	var unc := EnemyTerrain.new()
	unc.uncapped = true
	unc.movable = false   # the uncapped mover 0x82316cc8 has no +0x117 gate
	unc.vel = Vector2(900.0, 0.0)
	unc.move(1.0 / 60.0)
	t.check("BT-0: 900 px/s moves 8 px capped, 15 px with the uncapped mover (frank / asyu / puppet), no movable gate", is_equal_approx(capped.pos.x, 8.0) and is_equal_approx(unc.pos.x, 15.0), "%.2f %.2f" % [capped.pos.x, unc.pos.x])
	t.finish()
