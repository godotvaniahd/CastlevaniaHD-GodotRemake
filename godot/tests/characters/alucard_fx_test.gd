# Headless test: godot --headless --path godot --script res://tests/characters/alucard_fx_test.gd
# Alucard 2026-11-17: HS-B1 afterimages (every 0.03 s, palette cycle, 0.7 s fade, freed), AS-S1 sword sparkle (32 / 24 dots, gone by 0.4 s), SH-D1 Dark Shield face (palette rows 0..14).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var hs := AlucardHeavensSword.new()
	hs.setup_sword(1, Callable(), Vector2(100, 380), false)
	world.add_child(hs)
	await physics_frame
	var ghosts_seen: Array = []
	var hs_tex0 := hs.part.sprite.texture
	var vb := AlucardVorpalBlade.new()
	vb.setup_blade(1, Callable(), Vector2(100, 380), 0)
	world.add_child(vb)
	await physics_frame
	var vb_tex0 := vb.part.sprite.texture
	th.check_eq("AR-F1 Vorpal shows P_ARSW01 frame 0", vb_tex0.resource_path.ends_with("frames/000.png"), true)
	th.check_eq("AR-F1 Heaven's Sword shows frame 5", hs_tex0.resource_path.ends_with("frames/005.png"), true)
	for i in 40:   # 0.667 s
		hs.step(1.0 / 60.0)
		vb.part.advance(1.0 / 60.0)
		for g in world.get_children():
			if g is AlucardSwordGhost and not ghosts_seen.has(g):
				ghosts_seen.append(g)
	th.check_eq("HS-B1 a copy every 0.03 s (about 22 in 0.667 s)", absi(ghosts_seen.size() - 22) <= 1, true)
	var pal: Array = ghosts_seen.slice(0, 16).map(func(g): return int((g.part.sprite.material as ShaderMaterial).get_shader_parameter("palette_offset")))
	th.check_eq("HS-B1 palette cycle 1..8..2 then repeats", pal, [1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 5, 4, 3, 2, 1, 2])
	th.check_eq("AR-F1 the shown frame does not change over the life", [hs.part.sprite.texture == hs_tex0, vb.part.sprite.texture == vb_tex0, ghosts_seen[0].part.sprite.texture.resource_path.ends_with("frames/005.png")], [true, true, true])
	vb.queue_free()
	var g0: AlucardSwordGhost = ghosts_seen[0]
	for i in 21:
		g0._physics_process(1.0 / 60.0)
	th.check_eq("HS-B1 copy alpha = 1 - t / 0.7", absf(g0.part.sprite.modulate.a - 0.5) < 0.03, true)
	for i in 25:
		g0._physics_process(1.0 / 60.0)
	await physics_frame
	await physics_frame
	th.check_eq("HS-B1 copy freed at 0.7 s", is_instance_valid(g0) and not g0.is_queued_for_deletion(), false)
	hs.free()
	var kept := ghosts_seen.filter(func(g): return is_instance_valid(g) and not g.is_queued_for_deletion())
	th.check_eq("HS-B1 copies outlive the sword (not tied to it)", kept.size() > 0, true)
	for i in 45:
		for g in kept:
			if is_instance_valid(g):
				g._physics_process(1.0 / 60.0)
	await physics_frame
	await physics_frame
	th.check_eq("HS-B1 all copies freed", ghosts_seen.filter(func(g): return is_instance_valid(g) and not g.is_queued_for_deletion()).size(), 0)
	# AS-S1
	th.check_eq("AS-S2 sparkle +29 y: crouch + sideways + Down only", [AlucardAttack.sparkle_dy(true, 1.0, 1.0), AlucardAttack.sparkle_dy(true, -1.0, 1.0), AlucardAttack.sparkle_dy(true, 0.0, 1.0), AlucardAttack.sparkle_dy(false, 1.0, 1.0)], [29.0, 29.0, 0.0, 0.0])
	th.check_eq("AS-S2 no offset without Down (forced crouch, up, neutral)", [AlucardAttack.sparkle_dy(true, 1.0, 0.0), AlucardAttack.sparkle_dy(true, -1.0, 0.0), AlucardAttack.sparkle_dy(true, 1.0, -1.0), AlucardAttack.sparkle_dy(true, -1.0, -1.0), AlucardAttack.sparkle_dy(false, -1.0, 0.0)], [0.0, 0.0, 0.0, 0.0, 0.0])
	var sp := AlucardSwordSparkle.new()
	sp.setup_sparkle(1, Vector2(100, 380), false)
	world.add_child(sp)
	var sc := AlucardSwordSparkle.new()
	sc.setup_sparkle(-1, Vector2(100, 380), true)
	world.add_child(sc)
	th.check_eq("AS-S1 32 dots standing, 24 crouching", [sp.dots.size(), sc.dots.size()], [32, 24])
	th.check_eq("AS-S1 dot 1 at cast + (-5 + 2, -13 +- 4), moves up-back", [absf(sp.dots[1].p.x - 97.0) < 0.01, absf(sp.dots[1].p.y - 367.0) <= 4.0, sp.dots[1].v.x < 0.0, sp.dots[1].v.y < 0.0], [true, true, true, true])
	th.check_eq("AS-S1 alpha rises then falls", [AlucardSwordSparkle.alpha_of(0.0, 0.3) == 0.0, AlucardSwordSparkle.alpha_of(0.029, 0.3) > 0.95], [true, true])
	for i in 26:   # 0.433 s
		sp._physics_process(1.0 / 60.0)
	await physics_frame
	await physics_frame
	th.check_eq("AS-S1 all dots gone by 0.4 s, node freed", is_instance_valid(sp) and not sp.is_queued_for_deletion(), false)
	var sc2 := AlucardSwordSparkle.new()
	sc2.setup_sparkle(1, Vector2.ZERO, false)
	world.add_child(sc2)
	world.remove_child(sc2)   # owner removed: the effect is its own node; freeing the world frees it
	sc2.free()
	# SH-D1
	var sh := AlucardShield.new()
	var offs := {}
	var returned := true
	var prev := 0
	var events := 0
	for i in 20000:
		sh.face_step(1.0 / 60.0)
		offs[sh.face_offset] = true
		if sh.face_offset == 0 and prev != 0:
			events += 1
		prev = sh.face_offset
	th.check_eq("SH-D1 offsets within 0..14, 0 between events", [offs.keys().all(func(o): return o >= 0 and o <= 14), offs.has(0), offs.has(1), offs.has(14), events > 10], [true, true, true, true, true])
	sh.free()
	# SST-1..4 Soul Steal sparkle: side flag from x, star 25.6..32 px fixed, halo / star / trail z bands, trail outlives the sparkle and the node frees itself
	var tgt := Node2D.new()
	tgt.position = Vector2(300, 300)
	world.add_child(tgt)
	var spk := AlucardSoulParticle.new()
	spk.setup(Vector2(200, 300), tgt)
	var spk2 := AlucardSoulParticle.new()
	spk2.setup(Vector2(400, 300), tgt)
	world.add_child(spk)
	world.add_child(spk2)
	await physics_frame
	th.check_eq("SST-1 side flag from the horizontal offset (left of the goal -1, right +1)", [spk.side, spk2.side], [-1.0, 1.0])
	th.check_eq("SST-2 star scale 0.8..1.0 (25.6..32 px), fixed over the life", spk.star_scale >= 0.8 and spk.star_scale <= 1.0, true)
	var sc0 := spk.star_scale
	th.check_eq("SST-2/3/4 z: star over every effect (layer 6), halo in the front layer, trail behind the players, halo additive", [spk.star.z_index, spk.halo.z_index, spk.trail_layer.z_index, (spk.halo.material as CanvasItemMaterial).blend_mode, spk.star.material == null], [DrawOrder.EFFECT + 1, DrawOrder.FRONT, DrawOrder.ENEMY, CanvasItemMaterial.BLEND_MODE_ADD, true])
	for i in 30:
		await physics_frame
	th.check_eq("SST-2 scale unchanged, SST-4 one cross per tick", [spk.star_scale == sc0, spk.trail.size() >= 20], [true, true])
	spk.set_physics_process(true)
	spk._end()
	th.check_eq("SST-4 sparkle ended: star hidden, node kept for the crosses", [spk.dead, spk.star.visible, is_instance_valid(spk) and not spk.is_queued_for_deletion()], [true, false, true])
	for i in 70:   # life <= 1 s
		await physics_frame
	th.check_eq("SST-4 trail gone within 1 s and the node freed", is_instance_valid(spk) and not spk.is_queued_for_deletion(), false)
	spk2.queue_free()
	world.queue_free()
	th.finish()
