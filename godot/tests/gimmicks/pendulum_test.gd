# Headless test: godot --headless --path godot --script res://tests/gimmicks/pendulum_test.gd   (docs/roadmap/M1/43, 55)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	GameInput.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var g: GimmickPendulum = so.nodes_by_index[2]   # (1968,2200) type 0, amp 35, period 3.5
	th.check("type 0: length 96, amp 35 deg, period 3.5 s", g.length == 96.0 and absf(rad_to_deg(g.amp) - 35.0) < 0.01 and absf(g.rate - TAU / 3.5) < 1e-4, "%s %s" % [g.length, rad_to_deg(g.amp)])
	th.check("phase 0: bob straight below the pivot", g.position.is_equal_approx(Vector2(1968, 2296)), str(g.position))
	var maxx := 0.0
	for i in 53:   # quarter period = 0.875 s
		await physics_frame
		maxx = maxf(maxx, g.position.x - 1968.0)
	th.check("quarter period: full amplitude 96*sin(35)", absf(maxx - 96.0 * sin(deg_to_rad(35.0))) < 1.0, str(maxx))
	th.check("bob is solid", hit.solid(int(g.position.x), int(g.position.y)))
	var m: GimmickPendulum = so.nodes_by_index[3]
	th.check("negative amplitude mirrors the swing", m.amp < 0.0 and m.position.x < 2352.0, str(m.position))
	# SE 0x103 (type 4 only): once per half swing, when |angle| shrinks into the +-5 deg zone (docs/gimmicks/furiko.md fix 1)
	var so2 := StageObjects.new()
	so2.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so2)
	var f32 := func(v: float) -> int:
		var bb := PackedByteArray(); bb.resize(4); bb.encode_float(0, v)
		return bb.decode_u32(0)
	var t4 := GimmickPendulum.add_to(so2, {"x": 500, "y": 100, "params": [4, 0, f32.call(30.0), f32.call(4.0), f32.call(0.0)]})
	var t0 := GimmickPendulum.add_to(so2, {"x": 800, "y": 100, "params": [0, 0, f32.call(30.0), f32.call(4.0), f32.call(0.0)]})
	var cue := SePlayer.cue(0x103)
	SePlayer.played.clear()
	for i in 400:   # 4 s = one period = two half swings
		t4.step(0.01)
	var n103 := SePlayer.played.count(cue)
	th.check("type 4: SE 0x103 twice per period (once per half swing)", cue != "" and n103 == 2, str(n103))
	SePlayer.played.clear()
	for i in 400:
		t0.step(0.01)
	th.check("other types play no swing SE", SePlayer.played.count(cue) == 0)
	th.check("depths: rod 5000 (behind enemies and players), bob 20000 (in front of them)", t4.rod != null and t4.bob != null and t4.rod.z_index == DrawOrder.layer_depth(3, 5000.0) and t4.bob.z_index == DrawOrder.layer_depth(3, 20000.0) and t4.rod.z_index < DrawOrder.ENEMY and t4.bob.z_index > DrawOrder.PLAYER)
	var small := GimmickPendulum.add_to(so2, {"x": 1100, "y": 100, "params": [4, 0, f32.call(3.0), f32.call(4.0), f32.call(0.0)]})
	SePlayer.played.clear()
	for i in 400:
		small.step(0.01)
	th.check("amplitude under 5 deg never enters the zone: no SE", SePlayer.played.count(cue) == 0)
	var n: GimmickRotateNeedle = so.nodes_by_index[97]
	th.check("rotateNeedle 97: 4 slots, slot value 3 harmless", n.arms == [0, 1, 2, 3] and n.hit_rects().size() == 30, str(n.hit_rects().size()))
	var a0 := n.angle
	for i in 60: await physics_frame
	th.check("rotates 2 pi / 8 s", absf(fposmod(n.angle - a0, TAU) - TAU / 8.0) < 0.02, str(n.angle - a0))
	var r0 := n.screen_angle(0)
	await physics_frame
	var ccw := fposmod(n.screen_angle(0) - r0, TAU) > PI
	var drawn := n.sprs.is_empty() or absf(angle_difference(n.sprs[0].rotation, n.screen_angle(0))) < 0.001
	th.check("turns counter-clockwise on screen (V 2026-10-24): screen rotation decreases, sprite drawn at it", ccw and drawn, "%.4f -> %.4f" % [r0, n.screen_angle(0)])
	var tip := Vector2.from_angle(n.screen_angle(0))
	th.check("arm hit boxes follow the drawn arm", n.hit_rects()[9].get_center().distance_to(n.position + tip * 56.0) < 1.0)
	# exact rod polygon (0x823a4050): x 16..60 along the arm, +-4 across
	var nrm := Vector2(-tip.y, tip.x)
	var on_rod := Rect2(n.position + tip * 40.0 - Vector2(1, 1), Vector2(2, 2))
	var at_hub := Rect2(n.position + tip * 8.0 - Vector2(1, 1), Vector2(2, 2))
	var at_tip_side := Rect2(n.position + tip * 40.0 + nrm * 9.0 - Vector2(1, 1), Vector2(2, 2))
	var past_end := Rect2(n.position + tip * 66.0 - Vector2(1, 1), Vector2(2, 2))
	th.check("rod hurts, hub / spike tips / past the end do not", n.hits_rect(on_rod) and not n.hits_rect(at_hub) and not n.hits_rect(at_tip_side) and not n.hits_rect(past_end))
	var dmg := CvDamage.enemy_hits_player(n.atk, n.flags, 0.0, 0.0, 320.0, [])
	th.check("touch costs 10 % max HP (flags 0x30081 percent bit)", dmg == 32.0, str(dmg))
	th.finish()
