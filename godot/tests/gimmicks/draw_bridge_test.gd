# Headless test: godot --headless --path godot --script res://tests/gimmicks/draw_bridge_test.gd   (docs/roadmap/M1/51)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var lever: LeverSwitch = so.nodes_by_index[55]
	var b: GimmickDrawBridge = so.nodes_by_index[56]
	th.check("starts raised: gap open, deck stands up", not hit.solid(1320, 1186) and hit.solid(1383, 1100), "")
	th.check("deck 96 px: tip at (1383 - 96, 1192) when down, (1383, 1096) when up", b.tip().is_equal_approx(Vector2(1383, 1096)) and absf(b.angle() - PI / 2.0) < 0.001)
	b.amount = 0.0
	th.check("tip down = (1287, 1192)", b.tip().is_equal_approx(Vector2(1287, 1192)) and b.contains(Vector2(1290, 1192)) and not b.contains(Vector2(1260, 1192)))
	b.amount = 0.0
	var r0 := b.rect()
	th.check("fix 6: lowered box x 1261..1393, y 1184..1196", is_equal_approx(r0.position.x, 1261.0) and is_equal_approx(r0.end.x, 1393.0) and is_equal_approx(r0.position.y, 1184.0) and is_equal_approx(r0.end.y, 1196.0), str(r0))
	th.check("fix 6: contains edges (gap from x 1264 closed)", b.contains(Vector2(1264, 1190)) and b.contains(Vector2(1390, 1185)) and not b.contains(Vector2(1390, 1197)) and not b.contains(Vector2(1390, 1183)))
	b.amount = 1.0
	var r1 := b.rect()
	th.check("fix 6: raised box x 1379..1391, y 1070..1202", is_equal_approx(r1.position.x, 1379.0) and is_equal_approx(r1.end.x, 1391.0) and is_equal_approx(r1.position.y, 1070.0) and is_equal_approx(r1.end.y, 1202.0), str(r1))
	b._apply()
	var ch := b.chain()
	var dirTA := (GimmickDrawBridge.CHAIN_A - b.tip()).normalized()
	var n1 := ceili((GimmickDrawBridge.CHAIN_A - b.tip()).length() / GimmickDrawBridge.LINK_STEP)
	var expect2: Vector2 = b.tip() + dirTA * GimmickDrawBridge.LINK_STEP * n1
	th.check("fix 7: segment 2 starts at the overshoot point (not A), whole pixels", Vector2(ch[n1][0]) == Vector2(int(expect2.x), int(expect2.y)) and ch[0][0] == Vector2(int(b.tip().x), int(b.tip().y)), str(ch[n1][0]) + " vs " + str(expect2))
	b.amount = 1.0
	b._apply()
	th.check("raised: 6 chain links (3 + 3); pool of 17 hidden beyond", b.link_count == 6 and b.links[5].visible and not b.links[6].visible, str(b.link_count))
	th.check("draw depths: odd links 5000 / even 5065 / deck / cap / pulley in one layer-3 z, absolute", b.deck.z_index == DrawOrder.layer_depth(3, 5131.072) and not b.deck.z_as_relative and b.pulley.position == Vector2(1423, 1054) and b.cap != null)
	th.check("link frames alternate 2 / 3", b.links[0].texture != b.links[1].texture)
	lever.message()
	var t := 0.0
	var landed := -1.0
	var locked := false
	var peak := 0.0
	for i in 150:
		await physics_frame
		t += 1.0 / 60.0
		if b.phase != 0 and lever.locks == 1: locked = true
		if b.phase == 6: peak = maxf(peak, b.amount)
		if landed < 0.0 and b.phase == 6: landed = t
	th.check("lowered via the switch in ~1.05 s (+0.2 s lever)", landed > 1.15 and landed < 1.35, str(landed))
	th.check("0x20b lock sent at the move start (lever locked while the bridge moves)", locked, "locks=%d" % lever.locks)
	th.check("sounds: loop 0xfc after the 0.05 s pause, 0xfb on landing", SePlayer.played.has("SE_GM_HANEBASHI_FALL") and SePlayer.played.has("SE_GM_HANEBASHI_CHAKUTI"), str(SePlayer.played))
	th.check("bounce peaks at 0.04 (0.08 x tri)", peak > 0.03 and peak <= 0.0401, "peak=%.4f" % peak)
	th.check("0x20c sent at the end: lever unlocked", lever.locks == 0, "locks=%d" % lever.locks)
	b.amount = 0.0
	b._apply()
	th.check("lowered: 17 chain links (cap)", b.link_count == 17, str(b.link_count))
	th.check("down: deck walkable over the gap at y 1184", b.at_end == 1 and hit.solid(1320, 1186) and not hit.solid(1320, 1180), "")
	lever.message()
	b.message()   # a request while moving is ignored
	th.check("request while moving ignored (phase stays raise)", b.phase == 2 or b.phase == 0)
	for i in 70: await physics_frame
	th.check("raise takes 1.3 s", b.phase == 2 and b.amount > 0.5 and b.amount < 1.0, "a=%.2f" % b.amount)
	for i in 40: await physics_frame
	th.check("raised again", b.at_end == 2 and b.amount == 1.0)
	th.finish()
