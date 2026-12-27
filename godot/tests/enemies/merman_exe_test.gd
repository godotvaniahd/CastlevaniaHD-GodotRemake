# Headless test: godot --headless --path godot --script res://tests/enemies/merman_exe_test.gd   (docs/enemies/fm68.md, checklist 2026-11-02)
# Pivot placement, wind-up end on OPD frame 12, spit holder (pivot + (30, -5), 0.12 s), leap / swim surface rules, edge probe, effects freeing themselves.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0

func _make(pos: Vector2, target: Node2D) -> EnemyMerman:
	var e := EnemyMerman.new()
	e.position = pos
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	e.is_water = func(p: Vector2) -> bool: return p.x >= 600.0 and p.y >= 215.0
	root.add_child(e)
	e.setup("res://assets/enemies/fm68", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/fm68/enemy.json")), target)
	return e

func _fx_count() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is FxBurst or c is EnemyMermanHolder or c is EnemyMermanShot:
			n += 1
	return n

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, FLOOR)
	root.add_child(target)
	var e := _make(Vector2(300, 280), target)
	await physics_frame
	await physics_frame
	th.check("pivot: exe point 27 px above the feet, art shifted by the pivot (79, 33)", e._pt() == e.position - Vector2(0, 27) and e.origin_shift == Vector2(-79, -60), str(e.origin_shift))
	var b: Rect2 = e._box()
	th.check("body box relative to the pivot (-3, -18, 8 x 42) on the walk frames", b.size == Vector2(8, 42) and absf(b.position.y + 18.0) < 0.01 and (absf(b.position.x + 3.0) < 0.01 or absf(b.position.x + 5.0) < 0.01), str(b))   # either facing (mirrored: -5)
	# wind-up ends when anim 1 shows OPD frame 12 (0x823d4098(sprite, 1) == 12)
	e.target = target
	e._set_action(EnemyMerman.A_WINDUP)
	var frames := 0
	while e.state == EnemyMerman.A_WINDUP and frames < 400:
		await physics_frame
		frames += 1
	# The sprite steps on idle (real) time and this loop counts physics ticks, so under load the two drift a few ticks apart; check the frame
	# shown when the action changed (the exe rule) and that it came well before the anim end (143 ticks), not an exact tick count (~110).
	var shown := e._frame_index()
	th.check("wind-up -> spit on frame 12 (about 110 ticks into anim 1), not at the anim end (143)", e.state == EnemyMerman.A_SPIT and shown == EnemyMerman.WINDUP_END_FRAME and frames >= 90 and frames <= 125, "frames=%d shown=%d" % [frames, shown])
	th.check("holder spawned with a glow child", not e.holder.is_empty() and e.holder_fx != null)
	var hp := e._holder_pos()
	th.check("holder at pivot + (30 facing, -5)", hp == e._pt() + Vector2(30.0 * e.facing, -5.0), str(hp))
	var fx: EnemyMermanHolder = e.holder_fx
	e._release()
	th.check("release fades the glow out (3 / s) and frees it", fx.released)
	for i in 40: await physics_frame
	th.check("glow freed after the release fade", not is_instance_valid(fx))
	# water: head test at the box top, walk -> swim with splash
	var ses: Array = []
	var w := _make(Vector2(800, 300), Node2D.new())
	w.on_se = func(id: int, _p: Vector2) -> void: ses.append(id)
	w.target.position = Vector2(5000, 0)
	await physics_frame
	await physics_frame
	th.check("spawn in water: first update starts as walk, then swim; no gravity", w.state == EnemyMerman.A_SWIM and not w.exe_terrain.registered and not w.exe_terrain.gravity_on, "s=%d" % w.state)
	th.check("surface = the exe y at the swim entry", absf(w.surface_y - w._pt().y) < 20.0, "%.1f" % w.surface_y)
	# a leap below the surface line cancels at once (0x822e0970: delta < 0 with vy <= 0)
	w.position.y = w.surface_y + w.FEET_BELOW + 12.0   # the base mover runs before Think: -400 px/s lifts it 6.7 px first, so it still reads delta < 0
	w._set_action(EnemyMerman.A_LEAP)
	await physics_frame
	await physics_frame
	th.check("leap started below the surface line goes back to swim at the surface", w.state == EnemyMerman.A_SWIM and absf(w._pt().y - w.surface_y) < 1.5, "s=%d y=%.1f" % [w.state, w._pt().y - w.surface_y])
	# death: debris effects exist, then all free themselves after the owner is removed
	var d := _make(Vector2(300, 280), target)
	await physics_frame
	await physics_frame
	var before := _fx_count()
	d.kill()
	var seen := 0
	for i in 40:
		await physics_frame
		seen = maxi(seen, _fx_count() - before)
	th.check("death spawns p_com00 debris", seen >= 3, "max=%d" % seen)
	for i in 300: await physics_frame
	th.check("removed after the fade", d.removed)
	th.check("nothing left 5 s after the death (debris, droplets, glow)", _fx_count() == before, "left=%d" % (_fx_count() - before))
	# water level follow 0x822e1b00: in the swim the merman moves down with a sinking surface, never up
	var wt := [300.0]
	var sw := _make(Vector2(700, 300), target)
	await physics_frame
	sw.water_top = func(_p: Vector2) -> float: return wt[0]
	sw._set_action(EnemyMerman.A_SWIM)
	sw.state = EnemyMerman.A_SWIM
	sw._water_follow()
	var y0 := sw.position.y
	wt[0] = 304.0
	sw._water_follow()
	var y1 := sw.position.y
	wt[0] = 301.0
	sw._water_follow()
	th.check("water follow: down with the surface (+4), not up", is_equal_approx(y1 - y0, 4.0) and is_equal_approx(sw.position.y, y1), "%f %f %f" % [y0, y1, sw.position.y])
	# driver 0x822df620: petrified -> the held holder is released
	sw.holder = {"t": 0.0, "age": 0.0}
	sw.petrified = true
	await physics_frame
	th.check("petrified: held spit holder released", sw.holder.is_empty())
	# draws (0x824f7638 / 0x824f6bb0): shot fan k = 2, plain blend (no additive material)
	var sh := EnemyMermanShot.new()
	root.add_child(sh)
	var hd := EnemyMermanHolder.new()
	root.add_child(hd)
	await physics_frame
	th.check("shot / holder draw: k = 2, plain blend", EnemyMermanShot.DRAW_K == 2.0 and sh.material == null and hd.material == null)
	sh.queue_free()
	hd.queue_free()
	# 0x822e1198 / 0x822e1224 / 0x822e1290: under water while winding up, spitting or closing the mouth -> splash and swim
	var wet := []
	for a in [EnemyMerman.A_WINDUP, EnemyMerman.A_SPIT, EnemyMerman.A_RELEASE]:
		var m := _make(Vector2(700, 260), null)
		m.set_physics_process(false)
		m._set_action(a)
		m.req = -1
		var n: int = m.splashes
		m._think(1.0 / 60.0)
		wet.append([m.state, m.splashes - n])
		m.queue_free()
	th.check_eq("under water in actions 2 / 3 / 4: one splash, then swim", wet, [[EnemyMerman.A_SWIM, 1], [EnemyMerman.A_SWIM, 1], [EnemyMerman.A_SWIM, 1]])
	th.finish()
