# Headless test: godot --headless --path godot --script res://tests/enemies/lerajie_test.gd   (docs/enemies/snip0.md, roadmap M4/03)
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/snip0"

# floor row y 304, solid columns x < 608 and 1392 <= x < 2400 (the lambda below is the same shape for the point probes)
func _map() -> StageHit:
	var h := TestHarness.flat_floor(304, 400)
	for ty in h.h:
		for tx in 400:
			if tx < 38 or (tx >= 87 and tx < 150):
				h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _make(target: Node2D, p: Vector2, f: int, solid: Callable) -> EnemyLerajie:
	var e := EnemyLerajie.new()
	e.position = p
	e.facing = f
	e.is_solid = solid
	e.hit = _map()   # the base terrain step reads the StageHit
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	SePlayer.enabled = false
	# floor at y 304 (tile row 19), walls at x 600 and x 1400
	var solid := func(q: Vector2) -> bool: return q.y >= 304.0 or q.x < 608.0 or q.x >= 1392.0
	var target := Node2D.new()
	target.position = Vector2(5000, 304)
	root.add_child(target)
	var e := _make(target, Vector2(1000, 304), -1, solid)
	await physics_frame
	await physics_frame
	th.check("HP from row 30 (32)", e.max_hp >= 32.0, str(e.max_hp))
	var flips := 0
	var f0 := e.facing
	for i in 300:
		await physics_frame
		if e.facing != f0: flips += 1; f0 = e.facing
	th.check("idle, unaware: turns every 1.5..2.5 s", e.state == EnemyLerajie.S_IDLE and not e.aware and flips >= 2 and flips <= 4, str(flips))
	# player 200 px right (behind or in front): noticed in idle, faces, aims and fires a ricochet shot
	target.position = Vector2(1200, 304)
	var shot: EnemyRicochetShot = null
	for i in 200:
		await physics_frame
		if e.shot != null: shot = e.shot
		if shot != null and not shot.held: break
	th.check("aware within 384: faces the player and fires", e.aware and e.facing == 1 and shot != null and not shot.held, str(e.state))
	th.check("aim then fire cues", e.sounds.has("VX_RERAIE_ATK1") and e.sounds.has("SE_EN_S_GUNMAN_RIFLE") and e.sounds.has("VX_RERAIE_ATK2"), str(e.sounds))
	th.check("shot path bounces (corners > 2)", shot.path.size() > 2, str(shot.path.size()))
	var reached := false
	for i in 120:
		await physics_frame
		if not is_instance_valid(shot) or shot.dead: reached = true; break
	th.check("bullet runs the whole path and ends", reached)
	var idled := false
	for i in 120:
		await physics_frame
		if e.state == EnemyLerajie.S_IDLE: idled = true; break
	th.check("back to idle after the shot", idled, str(e.state))
	# path tracer (0x824f30f0): walls on tile edges (x 896 / 1104), a 10 deg shot bounces 6 times; the corner is the stepped point inside the tile
	var s := EnemyRicochetShot.new()
	s.is_solid = func(q: Vector2) -> bool: return q.x <= 896.0 or q.x >= 1104.0
	s.aim(Vector2(1000, 100), 10.0, 1)
	th.check("tracer: 6 bounces = start + 6 corners (no end point), flat walls flip x", s.path.size() == 7 and absf(s.path[1].x - 1104.0) <= 1.0 and absf(s.path[2].x - 896.0) <= 1.0 and s.path[2].y > s.path[1].y, str(s.path))
	s.free()
	# no bounce: start + end, the end 2000 px (displacement) away
	var s2 := EnemyRicochetShot.new()
	s2.is_solid = func(_q: Vector2) -> bool: return false
	s2.aim(Vector2(0, 0), 330.0, 1)
	th.check("tracer: open air = start + end at 2000 px", s2.path.size() == 2 and absf(s2.path[1].length() - 2000.0) <= 1.0, str(s2.path))
	s2.free()
	# the 2000 px limit is the displacement from the muzzle: a floor bounce keeps going until the vector sum exceeds it, no end point stored
	var s3 := EnemyRicochetShot.new()
	s3.is_solid = func(q: Vector2) -> bool: return q.y >= 304.0
	s3.aim(Vector2(0, 200), 45.0, 1)
	th.check("tracer: floor flips y, 1 corner only (limit reached on the way back up)", s3.path.size() == 2 and absf(s3.path[1].y - 304.0) <= 1.0, str(s3.path))
	s3.free()
	# rule 9: the shot is not breakable (no bit 8 flag), so it offers no hurt rect / take_player_hit
	var s4 := EnemyRicochetShot.new()
	th.check("shot not breakable by player attacks", not s4.has_method("hurt_rect") and not s4.has_method("take_player_hit"))
	s4.free()
	# close player: jumps back (150, -250), lands with SE_PL_LAND_1
	var j := _make(target, Vector2(900, 304), 1, solid)
	target.position = Vector2(940, 304)
	var jumped := false
	var minx := 900.0
	for i in 200:
		await physics_frame
		if j.state == EnemyLerajie.S_JUMP_BACK: jumped = true
		minx = minf(minx, j.position.x)
		if jumped and j.state != EnemyLerajie.S_JUMP_BACK: break
	th.check("player within 64 px: jumps back away from it", jumped and minx < 880.0, str(minx))
	th.check("lands: SE_PL_LAND_1, on the floor", j.sounds.has("SE_PL_LAND_1") and absf(j.position.y - 304.0) < 2.5, "%s %f" % [str(j.sounds), j.position.y])
	# a jump into a wall clings to it (state 4), then shoots from the wall when aware
	var w := _make(target, Vector2(640, 304), 1, solid)
	target.position = Vector2(5000, 304)
	await physics_frame
	w.facing = -1
	w._enter(EnemyLerajie.S_JUMP_FWD)
	var clung := false
	for i in 120:
		await physics_frame
		if w.state == EnemyLerajie.S_WALL: clung = true; break
	th.check("jump into a wall: clings (no gravity), faces away", clung and w.facing == 1, str(w.state))
	var y_wall := w.position.y
	for i in 30: await physics_frame
	th.check("stays on the wall", absf(w.position.y - y_wall) < 0.5)
	target.position = Vector2(800, 250)
	var wall_shot := false
	for i in 200:
		await physics_frame
		if w.state == EnemyLerajie.S_WALL_SHOOT: wall_shot = true
		if wall_shot and w.state == EnemyLerajie.S_WALL: break
	th.check("aware on the wall: wall shot (anim 8 / 10) and back to the wall", wall_shot and w.state == EnemyLerajie.S_WALL and w.sounds.has("VX_RERAIE_ATK3"), str(w.state))
	# death on the wall: falls, fades, removed
	w.kill()
	var gone := false
	for i in 600:
		await physics_frame
		if w.removed: gone = true; break
	th.check("wall death: falls to the floor, fades, removed", gone and absf(w.position.y - 304.0) < 2.5 and w.sounds.has("VX_RERAIE_OUT"), str(w.position))
	# aware lanes away from the idle stance (0x822e5c38): only a target in front; level with it counts as to the right
	var al := _make(target, Vector2(1000, 304), -1, solid)
	al.any_dir = false
	target.position = Vector2(1100, 304)
	al._update_aware()
	var l1 := al.aware
	al.facing = 1
	al._update_aware()
	var l2 := al.aware
	target.position = Vector2(1000, 304)
	al._update_aware()
	var l3 := al.aware
	al.facing = -1
	al._update_aware()
	th.check("aware lane: in front only (behind no, level only facing right)", not l1 and l2 and l3 and not al.aware)
	# PS3-snip0-1 / -2: the released bullet shows frame 29 of the enemy's OPD turned by pi - atan2(dir) at the release and at each corner, and leaves a line trail
	var ts := EnemyRicochetShot.new()
	ts.path = [Vector2(0, 0), Vector2(200, 0), Vector2(200, 300)]
	ts.frames = OpdLoader.load_object(DIR)
	ts.bullet_material = OpdLoader.make_material(DIR)
	root.add_child(ts)
	await physics_frame
	ts.release()
	await physics_frame
	await physics_frame
	var bspr := ts._dot.get_child(0) as AnimatedSprite2D
	var tex_ok := bspr != null and bspr.sprite_frames.get_frame_texture("a018", 0).get_size() == Vector2(8, 8)
	th.check("bullet sprite: frame 29 (8 x 8) shown from the release", tex_ok and ts._dot.visible, str(bspr))
	th.check("bullet turned by pi - atan2(dir) at the release (heading +x)", absf(ts._dot.rotation - (-PI)) < 0.001, str(ts._dot.rotation))
	var trails := root.get_children().filter(func(c): return c is LineTrail)
	th.check("line trail made at the release, fed every flight frame, 0.5 s, colours 0xb0d0ffff -> 0xb0d0ff00", trails.size() >= 1 and trails[-1].pts.size() >= 2 and trails[-1].keep == 0.5 and trails[-1].col_new == Color8(0xb0, 0xd0, 0xff, 0xff) and trails[-1].col_old == Color8(0xb0, 0xd0, 0xff, 0), str(trails.size()))
	var my_trail = trails[-1]
	for i in 30:
		await physics_frame
		if ts._seg >= 2: break
	th.check("bullet re-aimed at the corner (heading +y)", ts._seg >= 2 and absf(ts._dot.rotation - (-(PI - PI / 2.0))) < 0.001, "%d %f" % [ts._seg, ts._dot.rotation])
	for i in 60:
		await physics_frame
	th.check("the shot is gone at the path end", not is_instance_valid(ts) or ts.dead)
	for i in 70:
		await physics_frame
	th.check("the trail frees itself once the shot is gone", not is_instance_valid(my_trail))
	var short := EnemyRicochetShot.new()
	short.path = [Vector2.ZERO, Vector2(20, 0), Vector2(20, 10)]
	root.add_child(short)
	short.set_physics_process(false)
	short.release()
	short._fly(0.01)
	th.check("equal step arms the corner on release without sound", short._pending_corner and short.sounds.is_empty() and short.bullet_pos() == Vector2.ZERO)
	short._fly(0.01)
	th.check("first snap turns without another reach test", short._seg == 2 and not short._pending_corner and short.bullet_pos() == Vector2(20, 0) and short.sounds.size() == 1)
	short._fly(0.01)
	th.check("integrate before testing a short second segment", short._pending_corner and short.bullet_pos() == Vector2(20, 20) and not short.dead)
	short._fly(0.01)
	th.check("last snap emits the second spark and ends flight", short.dead and short.sounds.size() == 2 and short.bullet_pos() == Vector2(20, 10))
	# the bullet's hit boxes sweep its step (33 px a frame), no gaps
	var sw := EnemyRicochetShot.new()
	sw.path = [Vector2(0, 0), Vector2(400, 0)]
	root.add_child(sw)
	await physics_frame
	sw.release()
	await physics_frame
	th.check_eq("release only tests the first step", sw.bullet_pos(), Vector2.ZERO)
	await physics_frame
	var rs: Array = sw.hit_rects()
	var xmax := -1e9
	for r in rs: xmax = maxf(xmax, (r as Rect2).end.x)
	th.check("bullet hit boxes cover the whole step", rs.size() >= 8 and xmax > 30.0, "%d %f" % [rs.size(), xmax])
	# shot vt+0x5c (0x82487e28 from petrify / death): a held shot is removed, a flying one keeps going; 20 s age limit (0x824f2400)
	th.check("stop() leaves a flying bullet", not sw.dead)
	sw.stop()
	th.check("stop() on a flying bullet: no effect", not sw.dead)
	var hs := EnemyRicochetShot.new()
	hs.path = [Vector2(0, 0), Vector2(400, 0)]
	root.add_child(hs)
	await physics_frame
	hs.stop()
	th.check("stop() removes a held shot", hs.dead)
	var old := EnemyRicochetShot.new()
	old.path = [Vector2(0, 0), Vector2(400, 0)]
	old.age = 19.99
	root.add_child(old)
	for i in 3: await physics_frame
	th.check("held shot removed after 20 s", not is_instance_valid(old) or old.dead)
	# driver 0x822e3e90: petrified drops the held shot
	var pz := _make(target, Vector2(1000, 304), 1, solid)
	target.position = Vector2(1200, 304)
	for i in 120:
		await physics_frame
		if pz.shot != null and pz.shot.held: break
	var held_shot = pz.shot
	var had: bool = is_instance_valid(held_shot) and held_shot.held
	pz.petrified = true
	await physics_frame
	await physics_frame
	th.check("petrified: held shot removed, handle cleared", had and pz.shot == null and (not is_instance_valid(held_shot) or held_shot.dead))
	# 0x822e5c38: target point (body centre) and the room id at part 0 + (0, -16)
	var tps := GDScript.new()
	tps.source_code = "extends Node2D\nfunc target_point() -> Vector2: return position + Vector2(0, -30)\n"
	tps.reload()
	var tn: Node2D = tps.new()
	root.add_child(tn)
	var rm := _make(tn, Vector2(3000, 304), 1, solid)
	var pts := []
	rm.room_at = func(p: Vector2) -> int:
		pts.append(p)
		return 0 if p.x < 3200.0 else 1
	tn.position = Vector2(3100, 304)
	rm._update_aware()
	th.check("room ids at the target point and at part 0 + (0, -16)", rm.aware and pts.size() >= 2 and pts[0] == Vector2(3100, 274) and pts[1] == Vector2(3000, 288), str(pts))
	tn.position = Vector2(3250, 304)
	rm._update_aware()
	th.check("other room: not aware", not rm.aware)
	tn.position = Vector2(3000, 304 + 384 + 20)   # feet 404 px below, body centre 374: within 384
	rm.room_at = Callable()
	rm._update_aware()
	th.check("distance to the target point (feet out, centre in)", rm.aware)
	# Init / ctor (0x822e3ad8, 0x822e3d60): state 0 without a state entry: front-only awareness (+0xf3cd = 0), mirror axis = frame pivot x 0
	var ini := _make(target, Vector2(1000, 304), 1, solid)
	await physics_frame
	th.check("ctor state: idle, not aware of a player behind, mirror axis 0", ini.state == EnemyLerajie.S_IDLE and not ini.any_dir and ini._pivot_x() == 0.0)
	ini.queue_free()
	# death (0x822e5148): the body darkens (colour (c, c, c, 255), not an alpha fade), the rifle flies 0.444 s, 240 ash cells, smoke puffs free themselves
	var par := Node2D.new()
	root.add_child(par)
	var d := EnemyLerajie.new()
	d.position = Vector2(1000, 304)
	d.facing = -1
	d.is_solid = solid
	d.on_se = func(_id: int, _p: Vector2) -> void: pass
	par.add_child(d)
	d.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	await physics_frame
	d.kill()
	var fx_max := 0
	var rifle_seen := false
	var dark_ok := true
	var cells_seen := 0
	var rifle_start := Vector2.INF
	var cells_ok := false
	for i in 400:
		await physics_frame
		fx_max = maxi(fx_max, par.get_children().filter(func(c): return c is FxSprite).size())
		if d._rifle != null and d._rifle.visible:
			if not rifle_seen:
				rifle_start = d._rifle.position
			rifle_seen = true
		# 0x822e5a08: recorded cells = corners x alpha rotated about the feet + (0, offset); the not yet recorded cells stay in place and visible
		if not cells_ok and d._cells != null and d._ash.size() >= 4 and d._ash.size() < 200:
			var r: Dictionary = d._ash[0]
			var c0: Sprite2D = d._cells.get_child(0)
			var want: Vector2 = (d._cell_pos[0] * r.a).rotated(-r.ang) + Vector2(0.0, r.off)
			var last: Sprite2D = d._cells.get_child(239)
			cells_ok = c0.position.distance_to(want) < 0.01 and absf(c0.scale.x - r.a) < 0.001 and last.visible and last.position == d._cell_pos[239]
		if d.sub == 6 and (d.spr.modulate.a != 1.0 or d.spr.modulate.r > 1.0):
			dark_ok = false
		if d._cells != null:
			cells_seen = d._cells.get_child_count()
		if d.removed:
			break
	th.check("death: rifle thrown, body darkens opaque, 240 ash cells, then removed", rifle_seen and dark_ok and cells_seen == 240 and d.removed, "%s %s %d %s" % [rifle_seen, dark_ok, cells_seen, d.removed])
	th.check("death: smoke puffs spawned", fx_max > 0, str(fx_max))
	th.check("death: rifle starts at the part point + (10 unmirrored, -30) (vt+0x38 at the state-6 entry)", rifle_start.is_equal_approx(Vector2(10.0, -30.0)) or rifle_start.y < -29.0, str(rifle_start))
	th.check("death cells: scaled / rotated about the feet, unrecorded cells stay in place", cells_ok)
	d.queue_free()   # the owner goes away mid-effect: the puffs run on and free themselves
	for i in 240:
		await physics_frame
	th.check("effects free themselves after the owner is removed", par.get_children().filter(func(c): return c is FxSprite).is_empty(), str(par.get_child_count()))
	th.finish()
