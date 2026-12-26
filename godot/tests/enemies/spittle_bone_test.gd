# Headless test: godot --headless --path godot --script res://tests/enemies/spittle_bone_test.gd   (docs/enemies/boosk.md)
# Crawl on a StageHit grid (exe probes 0x823c37d0 / 0x823c2d80 / 0x823c29c8 / 0x823c2720 / 0x823c2468), slopes (states 5 / 6), corners,
# attach, wall start, instant turn (0x822fb180), head sprite, spit timer + spray, death fade (state 7 -> 8), effects freed with the owner.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

# W x H tile grid, every cell `fill` (room 1); cells set by `cells` {Vector2i: type}.
func _grid(w: int, h: int, cells: Dictionary) -> StageHit:
	var s := StageHit.new()
	s.w = w
	s.h = h
	s.data = PackedByteArray()
	s.data.resize(w * h * 2)
	for i in w * h:
		s.data[i * 2] = 1
	for c in cells:
		s.set_type(c.x, c.y, cells[c])
	return s

func _block(cells: Dictionary, x0: int, y0: int, x1: int, y1: int, t := 3) -> void:   # inclusive tile rect
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			cells[Vector2i(x, y)] = t

func _make(param: int, pos: Vector2, facing: int, hit: StageHit, target: Node2D = null, shots: Array = []) -> EnemySpittleBone:
	var e := EnemySpittleBone.new()
	e.param = param
	e.position = pos
	e.facing = facing
	e.hit = hit
	if hit != null:
		e.is_solid = hit.point
	e.spawn_shot = func(s) -> void:
		root.add_child(s); shots.append(s)
	root.add_child(e)
	e.setup("res://assets/enemies/boosk", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/boosk/enemy.json")), target if target != null else Node2D.new())
	e.set_physics_process(false)
	e._ensure_init()
	return e

func _run(e: EnemySpittleBone, frames: int, seen: Dictionary = {}) -> void:
	for i in frames:
		e._think(DT)
		seen[e.state] = true

## One solid tile. Only the leading coordinate enters it, leaving the tangential speed intact.
func _check_spray_probe(pos: Vector2, velocity: Vector2, corrected: Vector2) -> void:
	var particle := EnemySpray.SprayParticle.new()
	particle.hit = _grid(10, 10, {Vector2i(4, 4): 3})
	particle.position = pos
	particle.speed = velocity.length()
	particle.vdir = velocity.normalized()
	particle._physics_process(DT)
	th.check("signed spray probe at " + str(pos), particle.position.is_equal_approx(pos + corrected * DT), str(particle.position))
	particle.free()

## Crossing a seam depends on the tile behind each active axis.
func _check_part_contacts() -> void:
	var e: EnemySpittleBone = EnemySpittleBone.new()
	e.hit = _grid(6, 6, {Vector2i(2, 2): 3})
	var v: Vector2 = Vector2(12, 20)
	th.check_eq("isolated tie reflects x", EnemyParts.push_out(e.hit, Vector2(36, 36), v), [Vector2(31, 36), Vector2(-12, 20)])
	e.hit.set_type(1, 2, 8)
	th.check_eq("water neighbour is open", EnemyParts.push_out(e.hit, Vector2(36, 36), v), [Vector2(31, 36), Vector2(-12, 20)])
	e.hit.set_type(1, 2, 3)
	th.check_eq("floor seam keeps x", EnemyParts.push_out(e.hit, Vector2(33, 38), v), [Vector2(33, 31), Vector2(12, -20)])
	e.hit.set_type(2, 1, 3)
	th.check_eq("inside corner pushes both and reflects y", EnemyParts.push_out(e.hit, Vector2(33, 38), v), [Vector2(31, 15), Vector2(12, -20)])
	e.hit.set_type(1, 2, 0)
	th.check_eq("wall seam keeps y", EnemyParts.push_out(e.hit, Vector2(39, 33), v), [Vector2(31, 33), Vector2(-12, 20)])
	e.hit.set_type(2, 1, 0)
	th.check_eq("inactive x uses ceiling", EnemyParts.push_out(e.hit, Vector2(33, 36), Vector2(0, -8)), [Vector2(33, 48), Vector2(0, 8)])
	e.free()

func _init() -> void:
	_check_part_contacts()
	_check_spray_probe(Vector2(60, 68), Vector2(80, 60), Vector2(40, 60))
	_check_spray_probe(Vector2(87, 68), Vector2(-80, 60), Vector2(40, 60))
	_check_spray_probe(Vector2(68, 61), Vector2(80, 60), Vector2(80, 28))
	_check_spray_probe(Vector2(68, 85), Vector2(80, -60), Vector2(80, 60))
	SePlayer.enabled = false
	# --- StageHit slope rows (0x823c2d80 / 0x823c29c8) ---
	th.check("slope rows: 0x41 = x, 0x45 = 15 - x, 0x81 = x/2, 0xa1 = 8 + x/2, 0xc5 = (15-x)/4", StageHit.slope_row(0x41, 3) == 3 and StageHit.slope_row(0x45, 3) == 12 and StageHit.slope_row(0x81, 7) == 3 and StageHit.slope_row(0xa1, 7) == 11 and StageHit.slope_row(0xc5, 0) == 3)
	var sg := _grid(4, 4, {Vector2i(1, 1): 0x85, Vector2i(2, 1): 0x43})
	th.check("1:2 floor slope 0x85 is solid below its surface (was empty before)", sg.solid(16 + 15, 16 + 1) and not sg.solid(16, 16 + 6) and sg.solid(16, 16 + 8))
	th.check("ceiling slope 0x43 solid down to its row", sg.solid(32 + 5, 16 + 5) and not sg.solid(32 + 5, 16 + 6))
	th.check("floor probe lifts out of a solid stack to the free row above", _grid(2, 4, {Vector2i(0, 2): 3, Vector2i(0, 3): 3}).floor_ofs(5, 40) == -9)
	th.check("wall edges: right -1 - (x & 15), left 16 - (x & 15)", sg.edge_r(4, 0) == 0 and _grid(2, 2, {Vector2i(0, 0): 3}).edge_r(4, 3) == -5 and _grid(2, 2, {Vector2i(0, 0): 3}).edge_l(4, 3) == 12)

	# --- block: tiles x 6..18, y 19..24 (px 96..303 x 304..399) in a 40 x 40 empty room ---
	var bc := {}
	_block(bc, 6, 19, 18, 24)
	var block := _grid(40, 40, bc)
	var target := Node2D.new()
	target.position = Vector2(200, 200)
	root.add_child(target)
	var e := _make(0, Vector2(200, 250), 1, block, target)
	th.check("EnemyParam HP 10 ATK 9", e.max_hp == 10.0 and e.atk == 9.0, "%s %s" % [e.max_hp, e.atk])
	th.check("floor attach: 1024 px ray + floor probe -> free row above the floor (y 303)", e.state == EnemySpittleBone.S_FLOOR and e.position == Vector2(200, 303), str(e.position))
	var x0 := e.position.x
	_run(e, 60)
	th.check("crawl 60 px/s on the floor", e.state == EnemySpittleBone.S_FLOOR and absf(e.position.x - x0 - 60.0) < 0.5, "dx=%.2f" % (e.position.x - x0))
	th.check("not dormant -> ready", e.armed)
	th.check("head sprite (+0x108[2]) plays anim 7 KABSKL FACE", e.head != null and e.head.animation == &"a007")
	e.sweep = 0.3
	e._head()
	th.check("head sprite angle = body angle - sweep (exe) = rotation + sweep", absf(e.head.rotation - (e.rotation + 0.3)) < 1e-4)
	# vt+0x9c 0x822f9c18: the body box is a quad turned with the body (region 0x821e1948), not its bounding rect
	e.rotation = PI / 4.0
	var q: HitQuad = e.hurt_shapes()[0]
	var bb: Rect2 = e.boxes()[0]
	var corner := Rect2(bb.position, Vector2(2, 2))   # inside the bounding rect, outside the turned box
	th.check("quad region: 4 corners turned by the body angle about the position", q.pts.size() == 4 and absf((q.pts[1] - q.pts[0]).angle() - PI / 4.0) < 1e-4, str(q.pts))
	th.check("a hit at the bounding-rect corner misses the turned body (quad), the centre hits", not HitCheck.any([corner], q) and HitCheck.any([bb], q) and HitCheck.any([Rect2(q.get_center() - Vector2(1, 1), Vector2(2, 2))], q) and HitCheck.any([corner], bb))
	th.check("player attacks and contact use the quads (hurt_shapes / contact_shapes)", e.hurt_shapes()[0] is HitQuad and e.contact_shapes()[0] is HitQuad and e.contact_damage(corner, 0, 0, 100) == 0.0 and e.contact_damage(Rect2(q.get_center(), Vector2(2, 2)), 0, 0, 100) > 0.0)
	e.rotation = 0.0
	e.kill()
	th.check("no regions while dying", e.hurt_shapes().is_empty() and e.boxes().is_empty())

	var f := _make(8, Vector2(200, 250), 1, block)
	th.check("param n=8 -> 480 px/s", f.speed == 480.0, str(f.speed))
	var seen := {}
	var off := 0
	for i in 600:
		f._think(DT)
		seen[f.state] = true
		var g: Vector2 = f.grav()
		var p := f.position
		var near := block.solid(int(p.x + g.x), int(p.y + g.y)) or block.solid(int(p.x), int(p.y)) or (block.solid(int(p.x + 1), int(p.y - 1)) or block.solid(int(p.x - 1), int(p.y - 1)) or block.solid(int(p.x + 1), int(p.y + 1)) or block.solid(int(p.x - 1), int(p.y + 1)))   # an outer corner snaps diagonally next to the edge (exe: (x -+ 8, y -+ 8) + probes)
		if block.solid(int(p.x - g.x), int(p.y - g.y)) or not near:
			off += 1
	th.check("wraps round the block: states 1..4", seen.has(1) and seen.has(2) and seen.has(3) and seen.has(4), str(seen.keys()))
	th.check("stays on the surface (next to it or on its first row) every frame (diagonal at an outer corner, as the exe snaps)", off == 0, "off=%d" % off)
	f.kill()

	# inner corner: floor (y >= 304) meeting a wall (x >= 320), bone moving right -> state 4 at once, up the wall; the body angle eases at
	# 4.71239 rad/s at 60 px/s (0x822fb180, dt reaches the turn helper): pi/2 takes 20 frames
	var ic := {}
	_block(ic, 0, 19, 39, 39)
	_block(ic, 20, 0, 39, 18)
	var w := _make(0, Vector2(300, 303), 1, _grid(40, 40, ic))
	var wseen := {}
	var turned_at := -1
	var rot_half := 0.0
	for i in 60:
		w._think(DT)
		wseen[w.state] = true
		if turned_at >= 0 and i == turned_at + 10:
			rot_half = w.rotation
		if turned_at < 0 and w.state == EnemySpittleBone.S_RWALL:
			turned_at = i
			th.check("inner corner: x = last free column left of the wall (319), dir (0, -1)", w.position.x == 319.0 and w.dir == Vector2(0, -1), "%s %s" % [w.position, w.dir])
			th.check("corner turn eases: first frame turns 4.71239 / 60 rad", absf(w.rotation + TAU * 0.75 / 60.0) < 1e-3, str(w.rotation))
	th.check("half way after 10 more frames (-pi/4), done after 20 (-pi/2)", absf(rot_half + 11.0 * 4.71239 / 60.0) < 1e-3 and absf(w.rotation + PI / 2.0) < 1e-4, "%f %f" % [rot_half, w.rotation])
	th.check("inner corner reached and climbing", turned_at > 0 and w.state == EnemySpittleBone.S_RWALL and w.position.y < 290.0, "%s %s" % [wseen.keys(), w.position])
	th.check("head offset on the free side of the right wall (exe a = +pi/2: (-24 sin a, -24 cos a) = (-24, 0))", w.head_ofs.rotated(w.rotation).is_equal_approx(Vector2(-24, 0)), str(w.head_ofs.rotated(w.rotation)))
	w.sweep = 0.4
	w._head()
	th.check("aim and head sprite turn the same way", absf(Vector2(-1, 0).angle_to(w.aim_dir()) - 0.4) < 1e-4 and absf(w.head.rotation - (w.rotation + 0.4)) < 1e-4, "%s %f" % [w.aim_dir(), w.head.rotation])
	w.kill()

	# outer corner: moving right off the block's right edge (x 303) -> state 3 down the face, x = first free column (304)
	var oc := _make(0, Vector2(290, 303), 1, block)
	var oseen := {}
	_run(oc, 40, oseen)
	th.check("outer corner -> state 3 down the right face", oseen.has(3) and oc.state == EnemySpittleBone.S_LWALL and oc.position.x == 304.0 and oc.dir == Vector2(0, 1), "%s %s %s" % [oseen.keys(), oc.position, oc.dir])
	oc.kill()

	# 1:1 slope up: floor at y >= 320 (tile row 20), a "/" 0x45 cell at (10, 19) then a raised floor from column 11 (row 19 solid)
	var sc := {}
	_block(sc, 0, 20, 39, 39)
	sc[Vector2i(10, 19)] = 0x45
	_block(sc, 11, 19, 39, 19)
	var sh := _grid(40, 40, sc)
	var s1 := _make(0, Vector2(140, 319), 1, sh)
	var s1seen := {}
	var path := 0.0
	var last := s1.position
	var dir45 := false
	for i in 90:
		s1._think(DT)
		s1seen[s1.state] = true
		path += s1.position.distance_to(last)
		last = s1.position
		if s1.state == EnemySpittleBone.S_FSLOPE and s1.dir.is_equal_approx(Vector2(1, -1).normalized()):
			dir45 = true
	th.check("1:1 slope: state 5 with dir (1, -1)/sqrt 2, back to the floor on top", s1seen.has(5) and dir45 and s1.state == EnemySpittleBone.S_FLOOR and s1.position.y == 303.0, "%s %s" % [s1seen.keys(), s1.position])
	th.check("slope speed is along the path (no sqrt 2 boost)", path < 95.0, "path=%.1f" % path)
	s1.kill()

	# 1:2 slope down (00_01 marble stairs): raised floor row 19 up to column 9, then "\" 0x81 + 0xa1 in row 19 columns 10 / 11, floor row 20
	var s2c := {}
	_block(s2c, 0, 20, 39, 39)
	_block(s2c, 0, 19, 9, 19)
	s2c[Vector2i(10, 19)] = 0x81
	s2c[Vector2i(11, 19)] = 0xa1
	var s2 := _make(0, Vector2(140, 303), 1, _grid(40, 40, s2c))
	var dir12 := false
	var s2seen := {}
	for i in 120:
		s2._think(DT)
		s2seen[s2.state] = true
		if s2.state == EnemySpittleBone.S_FSLOPE and s2.dir.is_equal_approx(Vector2(2, 1).normalized()):
			dir12 = true
	th.check("1:2 slope down: dir (2, 1) normalised, ends on the lower floor (y 319)", dir12 and s2.state == EnemySpittleBone.S_FLOOR and s2.position.y == 319.0, "%s %s" % [s2seen.keys(), s2.position])
	s2.kill()

	# ceiling start (param & 0xf0): ray up + ceiling probe, angle pi
	var cc := {}
	_block(cc, 0, 0, 39, 9)
	var ce := _make(0x10, Vector2(200, 250), 1, _grid(40, 40, cc))
	th.check("ceiling attach: free row below the ceiling (y 160), state 2, rotation pi", ce.state == EnemySpittleBone.S_CEIL and ce.position == Vector2(200, 160) and absf(absf(ce.rotation) - PI) < 1e-4, "%d %s %f" % [ce.state, ce.position, ce.rotation])
	ce.kill()
	# wall start (param & 0xf00): walls at tiles x <= 6 (left face 112) and x >= 16 (right face 256); from x 200: right is nearer
	var wc := {}
	_block(wc, 0, 0, 6, 39)
	_block(wc, 16, 0, 39, 39)
	var ws := _make(0x100, Vector2(200, 250), 1, _grid(40, 40, wc))
	th.check("wall start: nearer right wall -> state 4, x = 255, dir (0, +1) (facing right)", ws.state == EnemySpittleBone.S_RWALL and ws.position.x == 255.0 and ws.dir == Vector2(0, 1), "%d %s %s" % [ws.state, ws.position, ws.dir])
	ws.kill()
	var wl := _make(0x100, Vector2(150, 250), -1, _grid(40, 40, wc))
	th.check("wall start: nearer left wall -> state 3, x = 112, dir (0, -1) (facing left)", wl.state == EnemySpittleBone.S_LWALL and wl.position.x == 112.0 and wl.dir == Vector2(0, -1), "%d %s %s" % [wl.state, wl.position, wl.dir])
	wl.kill()

	# aim: along the head offset (surface normal) rotated by the sweep, never at the player (no player read in 0x822f7658)
	var au := Node2D.new()
	au.position = Vector2(900, 900)
	root.add_child(au)
	var ae := _make(0, Vector2(200, 250), 1, block, au)
	ae.sweep = 0.0
	th.check("floor aim straight up with the player far away", ae.aim_dir().is_equal_approx(Vector2(0, -1)), str(ae.aim_dir()))
	ae.sweep = 0.5
	th.check("sweep turns the aim", absf(absf(ae.aim_dir().angle_to(Vector2(0, -1))) - 0.5) < 0.001)
	th.check("mouth 24 px up the normal + 8 px out", absf(ae.head_pos().distance_to(ae.position) - 24.0) < 0.01)
	ae.kill()

	var d := _make(4096, Vector2(200, 250), 1, block)
	th.check("param 4096 dormant 128, waits 5..10 s", d.dormant == 128 and not d.armed and d.wake >= 5.0 and d.wake <= 10.0, "%d %.1f" % [d.dormant, d.wake])
	# 0x822f9758: the spit routine is not called before it is ready: head straight, then the first spit at once, not up to 7 s later
	var swayed := false
	var ready_at := -1
	var spit_at := -1
	for i in 900:
		d._think(DT)
		if not d.armed and d.sweep != 0.0: swayed = true
		if ready_at < 0 and d.armed: ready_at = i
		if spit_at < 0 and d.spits > 0: spit_at = i
	th.check("dormant: the head does not sway", not swayed)
	th.check("dormant: spits as soon as it is ready", ready_at > 290 and spit_at >= ready_at and spit_at - ready_at <= 2, "ready %d spit %d" % [ready_at, spit_at])
	d.kill()

	# spit: rest timer 0 at ctor -> emitter at once; it lasts the 2 s sweep; then rest 5 s
	var log := []
	var s := _make(0, Vector2(200, 250), 1, block, target)
	s.spawn_shot = func(n) -> void:
		root.add_child(n)
		if n is EnemySpray.SprayParticle:
			log.append([1, n.atk, n.speed, n.decel, n.vdir, n.flags])
		else:
			log.append([0, n.atk, 0.0, 0.0, n.dir])
	s.set_physics_process(true)
	await create_timer(0.3).timeout
	th.check("first spit at once (rest timer 0 at ctor)", s.spits == 1 and log.size() >= 1 and log[0][0] == 0, "spits=%d" % s.spits)
	th.check("emitter kind 0 plays SE 0x6c on its first update", s.spray != null and s.spray.kind == 0 and s.spray._last_se == 0)
	await create_timer(1.3).timeout
	th.check("enemy-owned emitter outlives 1 s (limit is player-only, 0x8249a9f8)", s.spray != null and is_instance_valid(s.spray))
	await create_timer(0.6).timeout
	var parts := log.filter(func(r): return r[0] == 1)
	th.check("spray particles carry fire and strong knockback", not parts.is_empty() and parts.all(func(row: Array) -> bool: return row[5] == 0x40020102))
	th.check("emitter = the 2 s sweep, one particle per 4 frames (~30)", parts.size() >= 28 and parts.size() <= 32 and (s.spray == null or not is_instance_valid(s.spray)), "n=%d" % parts.size())
	var ok := parts.size() > 0
	for r in parts:
		if r[1] != 9.0 or r[2] < 86.4 or r[2] > 105.6 or absf(r[3] - 50.0) > 0.25:
			ok = false
	th.check("particles: ATK 9, speed 86.4..105.6, decel ~50", ok)
	await create_timer(0.2).timeout
	th.check("sweep 2 s then rest (sub 0, timer ~5 s)", s.sub == 0 and s.timer > 4.5 and s.spits == 1, "sub=%d t=%.2f" % [s.sub, s.timer])
	s.kill()
	# particle (0x8249ada0): box half 10*scale, harmful while alpha >= 127.5 (~0.26 s), gone at alpha 0 (~0.51 s), com00 flame
	var p := EnemySpray.SprayParticle.new()
	p.speed = 96.0
	p.grow = 10.0
	p.scale_max = 1.0
	root.add_child(p)
	var has_spr := p.spr != null and p.spr.animation == &"a000"
	await create_timer(0.15).timeout
	var r0: Array = p.hit_rects()
	th.check("particle flame sprite com00 anim 0", has_spr)
	th.check("particle box 20x20 at full scale", r0.size() == 1 and absf(r0[0].size.x - 20.0) < 0.5, str(r0))
	await create_timer(0.2).timeout
	# rule 9: spray particle flags 0x82533088(8, 4, ..) carry no target bit 8 -> the player's attacks do not break it (boosk.md "Shots")
	th.check("particle not breakable (no hurt_rect / take_player_hit)", not p.has_method("hurt_rect") and not p.has_method("take_player_hit"))
	th.check("particle harmless after alpha < 127.5", is_instance_valid(p) and p.hit_rects().is_empty())
	await create_timer(0.3).timeout
	th.check("particle gone after fade", not is_instance_valid(p))
	var pw := EnemySpray.SprayParticle.new()
	pw.speed = 96.0
	pw.is_solid = func(q: Vector2) -> bool: return q.x >= 30.0
	root.add_child(pw)
	await create_timer(0.3).timeout
	th.check("particle without stage probes: old vanish rule (no hit)", not is_instance_valid(pw) or pw.dead)
	# 0x8249b650: with the stage probes a particle meeting a wall is pushed off it (10 px probe ahead) and slides along it while it fades
	var wcells := {}
	_block(wcells, 4, 0, 39, 39)   # wall from x 64
	var wh := _grid(40, 40, wcells)
	var ps := EnemySpray.SprayParticle.new()
	ps.speed = 96.0
	ps.vdir = Vector2(1, -1).normalized()
	ps.hit = wh
	ps.position = Vector2(40, 300)
	root.add_child(ps)
	await create_timer(0.35).timeout
	th.check("particle at a wall slows horizontally and keeps rising while fading", is_instance_valid(ps) and not ps.dead and ps.position.x < 40.0 + 96.0 * 0.35 / sqrt(2.0) and ps.position.x > 57.0 and ps.position.y < 285.0, str(ps.position) if is_instance_valid(ps) else "freed")
	# motion: this frame moves at the speed before the brake; brake per update decel * age^2 (no dt)
	var pm := EnemySpray.SprayParticle.new()
	pm.speed = 100.0
	pm.decel = 50.0
	pm.vdir = Vector2.RIGHT
	pm.set_physics_process(false)
	root.add_child(pm)
	pm._physics_process(DT)
	th.check("particle moves at the old speed, then brakes by decel * age^2 once", absf(pm.position.x - 100.0 * DT) < 1e-4 and absf(pm.speed - (100.0 - 50.0 * DT * DT)) < 1e-4, "%s %f" % [pm.position, pm.speed])
	pm.queue_free()

	# death (OnDeath 0x822f9790): state 7, emitter dropped, 4 "die" parts fading by 2..4 alpha per frame, then state 8 hidden
	var plog := []
	var ks := _make(0, Vector2(200, 250), 1, block, target)
	ks.spawn_shot = func(n) -> void:
		root.add_child(n)
		if n is EnemySpray.SprayParticle: plog.append(n)
	ks.set_physics_process(true)
	await create_timer(0.2).timeout
	var kspray = ks.spray
	ks.kill()
	var n0 := plog.size()
	th.check("death: state 7, 4 die-frame parts, no boxes, head + body hidden", ks.state == EnemySpittleBone.S_DEAD and ks.parts.size() == 4 and ks.boxes().is_empty() and not ks.spr.visible and not ks.head.visible, "%d %d" % [ks.state, ks.parts.size()])
	var part0: Sprite2D = ks.parts[0][0]
	await create_timer(0.3).timeout
	th.check("death removes the emitter (no particles after)", n0 > 0 and plog.size() == n0 and not is_instance_valid(kspray), "%d -> %d" % [n0, plog.size()])
	await create_timer(2.0).timeout
	# part integrator 0x82247fd0 on the killing hit (direction target -> body, value = hit power, both INFERRED stand-ins for +0x1b4 / +0x1cc)
	var dk := _make(0, Vector2(200, 250), 1, block, target)
	target.position = Vector2(150, 303)
	dk.hp = 1.0
	dk.hit_from = Vector2(150, 290)   # PS3-boosk-3: the attacker record (HitCheck.mark_attack), ATK 200
	dk.hit_knock = 200.0
	dk.receive_hit(200.0)
	var ok_v := dk.state == EnemySpittleBone.S_DEAD and dk.parts.size() == 4
	for pp in dk.parts:
		var pv: Vector2 = pp[1]
		var sp := absf(pv.length() / 200.0)
		ok_v = ok_v and pv.x > 0.0 and sp >= 0.5 and sp <= 1.2 and pp[2] > 0.0 and absf(pp[2]) >= 0.314 and absf(pp[2]) <= 12.567
	th.check("hit from the left: parts fly right at power x 0.5..1.2, spin clockwise (exe negative)", ok_v)
	# PS3-boosk-3: direction = the region vector (+0x20) when set (here pointing left although the target is on the left), power = attacker ATK clamped >= 0
	var dv := _make(0, Vector2(200, 250), 1, block, target)
	dv.hp = 1.0
	dv.hit_from = Vector2(150, 290)
	dv.hit_vec = Vector2(-3, 0)
	dv.hit_knock = 100.0
	dv.receive_hit(1.0)
	th.check("fling input = region vector, ATK as power", dv._hit_dir == Vector2(-1, 0) and dv._hit_power == 100.0, "%s %.1f" % [dv._hit_dir, dv._hit_power])
	var dn := _make(0, Vector2(200, 250), 1, block, target)
	dn.hp = 1.0
	dn.hit_from = Vector2(150, 290)
	dn.hit_knock = -50.0
	dn.receive_hit(1.0)
	th.check("negative ATK clamps to 0", dn._hit_power == 0.0)
	# PS3-boosk-2: the rest is always 5 s and the sweep 2 s (the +0xf3b0 == 2 branch is dead)
	var tm := _make(0, Vector2(200, 250), 1, block, target)
	tm.dormant = 2
	tm.sub = 0
	tm.timer = -1.0
	tm._attack(DT)
	th.check("sweep length 2 s even with dormant == 2", tm.sub == 1 and tm.sweep_left == 2.0, str(tm.sweep_left))
	tm.sub = 3
	tm._attack(DT)
	th.check("rest 5 s even with dormant == 2", tm.timer == 5.0, str(tm.timer))
	dv.queue_free()
	dn.queue_free()
	tm.queue_free()
	var fall := _make(0, Vector2(120, 250), 1, block, target)
	fall.kill()
	var fp: Array = fall.parts[0]
	fall._dying(DT)
	th.check("kill without a hit: no fling (+0x1cc = 0), gravity 400 px/s^2 (+0xf354)", absf(fp[1].y - 400.0 * DT) < 1e-3 and fp[1].x == 0.0, str(fp[1]))
	for i in 50:   # landed after ~31 frames; alpha lasts >= 63 frames
		fall._dying(DT)
	var g0: Sprite2D = fall.parts[0][0]
	th.check("parts land on the floor and stay on it (bounce x 0.1; gravity re-accelerates them below 1 px, as in the exe)", block.floor_ofs(int(g0.global_position.x), int(g0.global_position.y)) == 0 and g0.global_position.y < 304.0 and g0.global_position.y >= 302.0 and fall.parts[0][1].length() < 25.0, "%s %s" % [g0.global_position, fall.parts[0][1]])
	dk.queue_free()
	fall.queue_free()
	th.check("parts faded out (255 / 2..4 per frame <= 128 frames) -> state 8 hidden, parts freed", ks.state == EnemySpittleBone.S_HIDDEN and ks.removed and not ks.visible and ks.parts.is_empty() and not is_instance_valid(part0), str(ks.state))
	# effects free themselves when the owner is removed (no death): emitter dropped by the Free slot (+0x0c 0x822f71b0)
	var fs := _make(0, Vector2(200, 250), 1, block, target)
	fs.set_physics_process(true)
	await create_timer(0.1).timeout
	var fspray = fs.spray
	var had_spray := fspray != null and is_instance_valid(fspray)
	fs.queue_free()
	await create_timer(0.1).timeout
	th.check("owner freed mid-sweep -> its emitter is freed", had_spray and not is_instance_valid(fspray))
	# owner freed while dying: the parts are children and go with it
	var fd := _make(0, Vector2(200, 250), 1, block, target)
	fd.kill()
	var fpart: Sprite2D = fd.parts[0][0]
	fd.queue_free()
	await create_timer(0.1).timeout
	th.check("owner freed while dying -> death parts freed", not is_instance_valid(fpart))
	_check_pillar()
	th.finish()

# A solid room object on the crawl loop (the Bone Pillar column of 00_02 (3400, 983)): the exe's probes ask for it before the tile, the bone climbs over it.
class Column extends RefCounted:
	var r: Rect2
	func rect() -> Rect2: return r
	func solid_kind() -> bool: return true
	func active() -> bool: return true

func _check_pillar() -> void:
	var cells := {}
	_block(cells, 0, 20, 39, 22)   # floor row y 320
	for face in [1, -1]:
		var g := _grid(40, 30, cells)
		var col := Column.new()
		col.r = Rect2(300.0, 239.0, 20.0, 81.0)
		g.movers.append(col)
		var e := _make(0, Vector2(260.0 if face == 1 else 360.0, 300.0), face, g)
		var far := 340.0 if face == 1 else 280.0
		var top := INF
		var inside := false
		var states := {}
		for i in 1200:
			e._think(DT)
			states[e.state] = true
			top = minf(top, e.position.y)
			if col.r.grow(-1.0).has_point(e.position):
				inside = true
			if (e.position.x - far) * face > 0.0 and e.state == EnemySpittleBone.S_FLOOR:
				break
		th.check("facing %d: climbs the pillar, crosses its top and comes down the far side" % face, not inside and absf(top - 238.0) < 1.5 and states.has(EnemySpittleBone.S_LWALL) and states.has(EnemySpittleBone.S_RWALL) and (e.position.x - far) * face > 0.0 and absf(e.position.y - 319.0) < 1.5, "pos %s top %.1f inside %s states %s" % [e.position, top, inside, states.keys()])
		e.queue_free()
