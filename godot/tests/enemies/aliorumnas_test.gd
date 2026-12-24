# Headless test: godot --headless --path godot --script res://tests/enemies/aliorumnas_test.gd   (docs/enemies/maze.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(550, 300)
	root.add_child(target)
	var counts := {"glyph": 0, "ignis": 0, "orb": 0, "atk": -1.0}
	var a := EnemyAliorumnas.new()
	a.position = Vector2(400, 300)
	a.is_solid = func(q: Vector2) -> bool: return q.y >= 320.0
	a.spawn_shot = func(s) -> void:
		if s is EnemyGlyphShot:
			counts.glyph += 1
			counts.atk = s.atk
			if s.id == ShanoaGlyphShot.IGNIS: counts.ignis += 1
		if s is EnemyMazeOrb: counts.orb += 1
		root.add_child(s)
	root.add_child(a)
	a.setup("res://assets/enemies/maze", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/maze/enemy.json")), target)
	var moved := false
	var cast := false
	var hover_max := 0.0
	var hover_x := false
	var move_ok := true
	var goal_ok := false
	a.rng.seed = 11
	a.spells = [true, false, false]   # Ignis only
	for i in 3000:
		var d0: Vector2 = a.goal - a.position   # Think runs before the move, on this position
		var in_move := a.state == EnemyAliorumnas.S_MOVE and a.sub == 1
		await physics_frame
		if in_move and a.state == EnemyAliorumnas.S_MOVE and a.sub == 1 and absf(a.vel.y - d0.y * 1.5) > 0.01: move_ok = false
		if a.state == EnemyAliorumnas.S_HOVER:
			hover_max = maxf(hover_max, a.vel.length())
			if absf(a.vel.x) > 1.0: hover_x = true
		if a.state == EnemyAliorumnas.S_MOVE and a.sub == 1:
			if not moved:
				goal_ok = is_equal_approx(a.goal.x, target.position.x - 100.0 * a.facing) and is_equal_approx(a.goal.y, target.position.y + 10.0)
			moved = true
		if counts.glyph > 0: cast = true
		if cast and a.state == EnemyAliorumnas.S_HOVER: break
	th.check("glides toward a point beside the player", moved)
	th.check("move goal = player x - dir x 100, player y + 10", goal_ok)
	th.check("move vel.y = d.y x 1.5 (not normalized)", move_ok)
	th.check("hover: circling velocity, at most 30 x (1 + 0.15)", hover_x and hover_max <= 34.6 and hover_max > 5.0, str(hover_max))
	th.check("casts a glyph (spells still enabled)", cast and counts.glyph >= 1, str(counts))
	th.check("Ignis = 3 fireballs per cast", counts.ignis == 3, str(counts.ignis))
	th.check("glyph damage = ATK", is_equal_approx(counts.atk, a.atk), "%f %f" % [counts.atk, a.atk])
	th.check("spell pick: -1 when none left", (func() -> bool:
		a.spells = [false, false, false]
		return a.pick_spell() == -1).call())
	for i in 3000:
		await physics_frame
		if counts.orb > 0: break
	th.check("no spells left: melee orb", counts.orb >= 1, str(counts))
	var got := []
	a.facing = 1
	a.spawn_shot = func(s) -> void:
		got.append(s)
		root.add_child(s)
	a._orb()
	th.check("orb at body + (dir x -10, -10)", got.size() == 1 and got[0].position.is_equal_approx(a.position + Vector2(-10, -10)), str(got[0].position - a.position) if got.size() > 0 else "none")
	# Orb parts (0x824eaa58 / 0x824eac98): part 0 anim 7 at alpha 0xcc, parts 1 / 2 anim 8 streaks fading 204 - 8 per frame (part 2 turned by pi);
	# a player hit -> state 2: box off, fades at 400 / 800 per s, a spark every 0.05 s; everything frees itself.
	var ob: EnemyMazeOrb = got[0]
	for i in 10: await physics_frame
	th.check("orb: anim 7 + two anim 8 streaks, streak alpha 204 - 8 per frame, part 2 turned by pi", ob.spr.animation == "a007" and ob.streaks.size() == 2 and ob.streaks[0].animation == "a008" and absf(ob.streaks[0].modulate.a * 255.0 - (204.0 - 8.0 * 9.0)) < 9.0 and is_equal_approx(ob.streaks[1].rotation, PI) and is_equal_approx(ob.spr.modulate.a * 255.0, 204.0), "streak a %.0f part0 a %.0f" % [ob.streaks[0].modulate.a * 255.0, ob.spr.modulate.a * 255.0])
	ob.on_player_hit()
	await physics_frame
	th.check("orb: a player hit -> state 2, box off", ob.state == 2 and ob.hit_rects().is_empty())
	var sparks_seen := 0
	var spark_nodes: Array = []
	for i in 60:
		await physics_frame
		for c in root.get_children():
			if c is EnemyMazeOrb.MazeOrbSpark and not spark_nodes.has(c): spark_nodes.append(c)
		if not is_instance_valid(ob): break
		sparks_seen = ob.sparks
	th.check("orb burst: sparks every 0.05 s, removed when part 0 fades (204 / 400 = 0.51 s)", not is_instance_valid(ob) and sparks_seen >= 8 and spark_nodes.size() >= 8, "sparks %d" % sparks_seen)
	for i in 90: await physics_frame
	th.check("orb sparks free themselves (fade 300..500 per s)", spark_nodes.all(func(s): return not is_instance_valid(s)))
	# rule 9: Grando (hit flags | 8) is shattered by a player hit; Ignis is not breakable
	var gr := EnemyGlyphShot.new()
	gr.setup_glyph(ShanoaGlyphShot.GRANDO, 1, 10.0, Vector2(2000, 200))
	root.add_child(gr)
	for i in 60:
		await physics_frame
		if gr.state == 2: break
	var flying := gr.state == 2 and gr.hurt_rect().size.x > 0.0
	gr.take_player_hit(10.0, 0x20, Vector2.ZERO)
	th.check("Grando in flight: hurt rect, a player hit shatters it", flying and gr.state == 3, "state %d" % gr.state)
	var ig := EnemyGlyphShot.new()
	ig.setup_glyph(ShanoaGlyphShot.IGNIS, 1, 10.0, Vector2(2500, 200))
	root.add_child(ig)
	await physics_frame
	th.check("Ignis: no hurt rect (not breakable)", ig.hurt_rect().size.x == 0.0)
	a.receive_hit(9999.0)
	th.check("death state 6", a.state == EnemyAliorumnas.S_DEAD)
	for i in 80: await physics_frame
	th.check("faded out (4 per frame)", a.removed)
	# set.dat param (vt+0x4c 0x82331350): one nibble per spell, 0 clears, 1 sets (00_01 places 0x1 and 0x10).
	var q := EnemyAliorumnas.new()
	q.param = 0x10
	q.apply_param()
	th.check("param 0x10: Grando only", q.spells == [false, true, false], str(q.spells))
	q.param = 0x101
	q.spells = [true, true, true]
	q.apply_param()
	th.check("param 0x101: Ignis + Fulgur", q.spells == [true, false, true], str(q.spells))
	q.param = 0x2f1
	q.spells = [false, false, false]
	q.apply_param()
	th.check("other nibble values leave the flag", q.spells == [true, false, false], str(q.spells))
	q.free()
	# Driver 0x82331a98: petrified -> the spell object is removed.
	var pz := EnemyAliorumnas.new()
	pz.sigil = EnemyMazeSpell.spawn(root, Vector2(100, 100), 0, false, 1)
	var sg := pz.sigil
	pz.petrified = true
	pz.removed = true   # base tick returns at once; only the driver's check runs
	pz._physics_process(1.0 / 60.0)
	th.check("petrified: spell object removed", pz.sigil == null and sg.killed)
	pz.free()
	# Draw / boxes: every body frame has the pivot (53, 48) = the exe point = the Godot position; the body box (47, 36, 10 x 45) is at
	# x -6..4, y -12..33 from it and mirrors about the pivot (not about its own centre) when the facing flips.
	var m := EnemyAliorumnas.new()
	m.position = Vector2(1000, 1000)
	root.add_child(m)
	m.setup("res://assets/enemies/maze", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/maze/enemy.json")), null)
	m.facing = m.art_dir
	var br: Rect2 = m.boxes()[0]
	th.check("body box relative to the pivot (art facing)", br == Rect2(1000 - 6, 1000 - 12, 10, 45), str(br))
	m.facing = -m.art_dir
	br = m.boxes()[0]
	th.check("body box mirrors about the pivot", br == Rect2(1000 - 4, 1000 - 12, 10, 45), str(br))
	# Draw parts (Load 0x823313e0, tail 0x82334420): hover = frame part 0 (static frame 0), the aura = anim 6 additive at alpha 102 behind the
	# body, the echo = a copy of the shown frame at the captured point, alpha 204 - f, f += 4 per frame in the hover (8 in the move), recaptured below 1.
	m.facing = m.art_dir
	for i in 3: await physics_frame
	var aura_add: bool = m.aura.material != null and (m.aura.material as ShaderMaterial).shader.resource_path.ends_with("palette_sprite_add.gdshader")
	th.check("hover body = static frame 0 (frame part 0, not anim 0)", m.spr.animation == "f000", m.spr.animation)
	th.check("aura: anim 6, additive, alpha 102, behind the body", m.aura.visible and m.aura.animation == "a006" and aura_add and absf(m.aura.modulate.a - 102.0 / 255.0) < 0.01 and m.aura.z_index < 0, "%s %s %.3f" % [m.aura.animation, aura_add, m.aura.modulate.a])
	var e0: float = m.echo_f
	var cap: Vector2 = m.echo_at
	await physics_frame
	th.check("echo: frame 0 copy at the captured point, f += 4 per hover frame", m.echo.visible and m.echo.animation == "f000" and absf(m.echo_f - e0 - 4.0) < 0.5 and cap.is_equal_approx(m.echo_at), "f %.1f -> %.1f" % [e0, m.echo_f])
	var rec := false
	for i in 60:
		await physics_frame
		if m.echo_f < 8.0 and not m.echo_at.is_equal_approx(cap): rec = true
	th.check("echo recaptured after 204 / 4 = 51 frames", rec or m.position.is_equal_approx(cap), "at %s cap %s" % [m.echo_at, cap])
	m._show_body(1)
	m.state = EnemyAliorumnas.S_MOVE
	m.sub = 1
	m.phase = 0.6
	m.goal = m.position + Vector2(300, 0)
	var e1: float = m.echo_f
	await physics_frame
	th.check("move: frame 2 -> frame 3 after 0.5 s, echo step 8", m.spr.animation == "f003" and absf(m.echo_f - e1 - 8.0) < 0.5 and m.echo.animation == "f003", "%s %.1f" % [m.spr.animation, m.echo_f - e1])
	m.receive_hit(9999.0)
	for i in 10: await physics_frame
	th.check("death: body 255 - c, aura 102 - 0.4 c (c += 4 per frame)", absf(m.spr.modulate.a * 255.0 - (255.0 - m.death_c)) < 1.0 and absf(m.aura.modulate.a * 255.0 - (102.0 - 0.4 * m.death_c)) < 1.0 and m.death_c > 30.0, "c %.0f body %.0f aura %.0f" % [m.death_c, m.spr.modulate.a * 255.0, m.aura.modulate.a * 255.0])
	m.free()
	gate_checks(target)
	th.finish()

# BT-7 (6): move sub 0 refuses only when the probe point (goal x, goal y - 30) lies inside a floor cell
func gate_checks(target: Node2D) -> void:
	var g := EnemyAliorumnas.new()
	g.position = Vector2(400, 300)
	root.add_child(g)
	g.setup("res://assets/enemies/maze", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/maze/enemy.json")), target)
	g.set_physics_process(false)
	g.hit = StageHit.new()
	g.hit.w = 100
	g.hit.h = 50
	g.hit.data.resize(100 * 50 * 2)
	g.goal = Vector2(400, 330)   # probe point (400, 300): open air
	g.state = EnemyAliorumnas.S_MOVE
	g.sub = 0
	g._move(1.0 / 60.0, 1.0)
	th.check("move gate: open air (no floor below) -> move starts", g.state == EnemyAliorumnas.S_MOVE and g.sub == 1)
	g.hit.data[((300 >> 4) * 100 + (400 >> 4)) * 2 + 1] = 3
	g.goal = Vector2(400, 330)
	g.state = EnemyAliorumnas.S_MOVE
	g.sub = 0
	g._move(1.0 / 60.0, 1.0)
	th.check("move gate: probe point inside a floor cell -> back to hover", g.state == EnemyAliorumnas.S_HOVER)
	g.free()
	# Fulgur against a real player (0x82533fa0 with an enemy owner): his body region, 16 rings of 16 px; found in random play 2026-12-24 (the search read enemy fields)
	var pl := Player.new()
	pl.hit = TestHarness.flat_floor(400, 200)
	root.add_child(pl)
	pl.set_physics_process(false)
	var fu := EnemyGlyphShot.new()
	fu.setup_glyph(ShanoaGlyphShot.FULGUR, 1, 10.0, Vector2(600, 350))
	root.add_child(fu)
	fu.set_physics_process(false)
	fu.targets_fn = func() -> Array: return [pl]
	pl.position = fu.position + Vector2(120, 20)
	th.check("Fulgur finds the player 120 px away", fu._pick_target() == pl)
	pl.position = fu.position + Vector2(400, 0)
	th.check("... not 400 px away (reach 256)", fu._pick_target() == null)
	pl.position = fu.position + Vector2(120, 20)
	pl.dead = true
	th.check("... and not a dead one", fu._pick_target() == null)
	fu.queue_free()
	pl.queue_free()
