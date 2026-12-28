# Headless test: godot --headless --path godot --script res://tests/gimmicks/sluice_test.gd   (docs/roadmap/M1/49)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var lever: LeverSwitch = so.nodes_by_index[50]
	var gate: GimmickSluice = so.nodes_by_index[51]
	var water: GimmickSluiceWater = so.nodes_by_index[52]
	th.check("lever 50 is one-shot", lever.one_shot)
	th.check("gate box 64 x 16 at (1328, 1568): solid in StageHit", gate.rect() == Rect2(1328, 1568, 64, 16) and hit.solid(1360, 1576) and not hit.solid(1360, 1600), str(gate.rect()))
	var g0 := GimmickSluice.geometry(0.0)
	var g25 := GimmickSluice.geometry(0.25)
	var g75 := GimmickSluice.geometry(0.75)
	var g1 := GimmickSluice.geometry(1.0)
	th.check("gate geometry at rest: door hidden, slab 1 at 1568", g0.ya == g0.yb and g0.b == 1.0 and g0.yb == 1568.0)
	th.check("gate geometry 0.25: A = 1 - cos(pi/4), slab shrinks, door at 1576", absf(g25.a - (1.0 - cos(PI / 4.0))) < 0.0001 and absf(g25.b - cos(PI / 4.0)) < 0.0001 and g25.ya == 1576.0 and absf(g25.yb - (1576.0 + 64.0 * g25.a)) < 0.001)
	th.check("gate geometry 0.75: A dips to 0.65, slab hidden, door 1584..1648", absf(g75.a - 0.65) < 0.0001 and g75.b < 0.0 and g75.ya == 1584.0 and g75.yb == 1648.0)
	th.check("gate geometry 1: door full height", absf(g1.a - 1.0) < 0.0001 and g1.b < 0.0)
	th.check("gate parts: tobira + danmen hidden at rest / drawn", gate.slab != null and gate.slab.visible and not gate.spr.visible)
	th.check("body colour word 0x0044804c read RGBA: (0, 68, 128), alpha 76", is_equal_approx(GimmickSluiceWater.BODY.r, 0.0) and is_equal_approx(GimmickSluiceWater.BODY.g, 68.0 / 255.0) and is_equal_approx(GimmickSluiceWater.BODY.b, 128.0 / 255.0) and is_equal_approx(GimmickSluiceWater.BODY.a, 76.0 / 255.0))
	lever.message()
	for i in 15: await physics_frame
	th.check("lever thrown -> gate message, SE 0xe8, value 0.15", gate.state == 2 and SePlayer.played.has("SE_GM_SWITCH_PUSH") and gate.open_v == 0.15, "state=%d" % gate.state)
	th.check("3 duck records on pool A (1..3 drawn), floating 4 x scale below the surface", water.drift.size() == 3 and water.level == 1.0 and water.drift[0][0].visible and absf(water.drift[0][1].y - (1408.0 + 4.0 * water.drift[0][1].scale)) < 0.01, "n=%d lv=%f" % [water.drift.size(), water.level])
	for i in 12: await physics_frame
	th.check("0.18 s later: collider off, SE 0xe6, water drains with the loop 0x19c", not hit.solid(1360, 1576) and water.state == 2 and SePlayer.played.has("SE_GM_SWITCH_KIRIKAE") and SePlayer.played.has("SE_GM_WATER_NAGARE"), "w=%d" % water.state)
	for i in 150: await physics_frame
	th.check("level falls linearly over 5 s + start anim", absf(water.level - (1.0 - water.t / (5.0 + water.start_len))) < 0.001 and absf(water.start_len - 29.0 / 60.0) < 0.001, "%.3f start=%.3f" % [water.level, water.start_len])
	th.check("pool B fills from the end of the start anim", absf(water.fill - (water.t - 29.0 / 60.0) * 0.2) < 0.001, str(water.fill))
	th.check("fix 10 depths: strips / waterfall layer 3 / depth 0 (ENEMY_BACK), body quad layer 3 / 20262.152 (in front of the players)", DrawOrder.effective_z(water) == DrawOrder.ENEMY_BACK and water.body_node != null and water.body_node.z_index == DrawOrder.layer_depth(3, 20262.152) and water.body_node.z_index > DrawOrder.PLAYER)
	th.check_eq("ducks (p_drift anim 3, pivot (0, 8)): drawn from 16 px above the point to the point (0x823b71b0)", water.drift[0][0].get_child(0).position, Vector2(-8, -16))
	th.check("fix 13: body quad drawn after every duck holder (same z, later in the tree)", water.drift.all(func(d): return d[0].get_parent() == water and water.body_node.get_index() > d[0].get_index() and d[0].z_index == water.body_node.z_index))
	th.check("waterfall loops with splash after the start anim", water.fall_anim == GimmickSluiceWater.A_LOOP and water.splash, "anim=%d" % water.fall_anim)
	th.check("fall reaches pool B surface", absf(water.fall_length() - (GimmickSluiceWater.surface(GimmickSluiceWater.POOL_B, water.fill) - 1568.0)) < 0.01, str(water.fall_length()))
	th.check("splash emitter on (+0x15d)", water.emitting)
	var puffs := func() -> Array: return water.get_parent().get_children().filter(func(n): return n is FxSprite and n.has_meta("sluice_splash"))
	var seen := {}
	for pf in puffs.call():
		seen[pf.get_instance_id()] = true
	var born := 0
	for i in 30:
		await physics_frame
		for pf in puffs.call():
			if not seen.has(pf.get_instance_id()):
				seen[pf.get_instance_id()] = true
				born += 1
	th.check("emitter: 60 puffs per second (30 frames -> ~30 born)", born >= 28 and born <= 32, "born=%d" % born)
	var rr := RandomNumberGenerator.new()
	rr.seed = 7
	var okr := true
	var pos_n := 0
	var neg_n := 0
	for i in 200:
		var pf := water.emit_particle(rr)
		var dx := pf.position.x - 1360.0
		okr = okr and absf(dx) <= 30.0 and absf(pf.position.y - (1568.0 + water.fall_length())) <= 5.0 and pf.scale.x >= 1.0 and pf.scale.x <= 1.5 and absf(pf.vel.x) >= 10.0 and absf(pf.vel.x) <= 60.0 and pf.vel.y >= -30.0 and pf.vel.y <= 20.0 and absf(pf.spin) <= PI / 2.0 + 0.001 and absf(pf.alpha - 208.0 / 255.0) < 0.001 and is_equal_approx(pf.life, 0.6)
		okr = okr and (pf.vel.x >= 0.0) == (dx >= 0.0)
		if dx >= 0.0: pos_n += 1
		else: neg_n += 1
	th.check("emitter ranges (x +-30, y +-5, s0 1..1.5, vy -30..20, |vx| 10..60, spin +-pi/2, alpha 208) and vx sign follows the x offset", okr and pos_n > 40 and neg_n > 40, "%d/%d" % [pos_n, neg_n])
	var one := water.emit_particle(rr)
	th.check("fix 11: puff z = layer 3 / depth 65535 (EFFECT_ORTHO)", one.z_index == DrawOrder.EFFECT_ORTHO and one.spin_accumulates)
	one.set_physics_process(false)
	one.spin = 1.0
	one.life = 10.0
	one.rotation = 0.0
	for i in 36: one._physics_process(1.0 / 60.0)
	th.check("fix 12: spin accumulates (w 1, 36 frames -> sum k / 60 = 11.1 rad)", absf(absf(one.rotation) - 11.1) < 0.01, str(one.rotation))
	one.queue_free()
	for i in 200: await physics_frame
	th.check("ducks stay visible while draining (they do not vanish with the level)", water.drift[0][0].visible, "lv=%.2f" % water.level)
	th.check("emitter off by 0.3 s into the end anim", not water.emitting or water.t < 0.3)
	th.check("drain over: waterfall end anim, splash off", water.state == 3 and water.fall_anim == GimmickSluiceWater.A_END and not water.splash, "w=%d anim=%d" % [water.state, water.fall_anim])
	for i in 100: await physics_frame
	th.check("drained, never refills; loop stopped, ducks gone", water.state == 4 and water.level == 0.0 and water.fall_anim == -1 and water.loop_h == null and water.drift[0][0].visible, "w=%d" % water.state)
	# fix 9: duck counts over many seeds, then a full run of a duck through states 1..7
	var cnt := [0, 0, 0]
	for i in 3000:
		cnt[water._duck_count(randf()) - 1] += 1
	th.check("fix 9: duck count weights ~35 / 60 / 5 %", absf(cnt[0] / 3000.0 - 0.35) < 0.04 and absf(cnt[1] / 3000.0 - 0.60) < 0.04 and absf(cnt[2] / 3000.0 - 0.05) < 0.02, str(cnt))
	var dk := GimmickSluiceWater.Duck.new()
	dk.x = 1250.0
	dk.y = 1412.0
	var lv := 1.0
	var fl := 0.0
	var reached := false
	var landed := false
	var f := 0
	dk.sink = true
	while dk.state < 7 and f < 60 * 40:
		lv = maxf(lv - 1.0 / (5.5 * 60.0), 0.0)
		fl = minf(fl + 0.2 / 60.0, 1.0)
		dk.step(1.0 / 60.0, lv, fl)
		reached = reached or dk.state == 3
		landed = landed or dk.state == 5
		f += 1
	th.check("fix 9: duck drifts to x 1360, falls to pool B's surface, ends in state 7 with rotation 0 and bob 0", reached and landed and dk.state == 7 and dk.rot == 0.0 and dk.bob == 0.0 and absf(dk.y - (1776.0 + 4.0 * dk.scale)) < 0.01, "state=%d rot=%.3f bob=%.2f y=%.1f x=%.1f f=%d" % [dk.state, dk.rot, dk.bob, dk.y, dk.x, f])
	th.check("gate ended open (door 1584..1648, geometry value 1)", gate.state == 4 and gate.geo.yb == 1648.0 and gate.spr.visible and not gate.slab.visible)
	lever.message()
	for i in 30: await physics_frame
	th.check("one-shot lever cannot be used again by RT", not lever.usable)
	th.finish()
