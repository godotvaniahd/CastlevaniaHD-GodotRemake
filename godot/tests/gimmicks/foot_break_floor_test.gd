# Headless test: godot --headless --path godot --script res://tests/gimmicks/foot_break_floor_test.gd   (docs/gimmicks/footBreakFloor.md fix list 1, 2, 3, 5)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	StageObjects.EMPTY_STAGES = []
	var hit := StageHit.load_bin("res://assets/stage00_07/stage00_07_hit.bin")
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_07", [])
	var fl: Array = []
	for n in so.nodes_by_index.values():
		if n is GimmickFootBreakFloor:
			fl.append(n)
	th.check("5 footBreakFloor in 00_07", fl.size() == 5)
	var f: GimmickFootBreakFloor = fl[0]
	th.check("drawn in layer 3 depth 5065.536: behind the players (z 0)", f.z_index == DrawOrder.layer_depth(3, 5065.536) and f.z_index < 0, str(f.z_index))
	# p0 >= 3: no sprite, no collider
	var bad := GimmickFootBreakFloor.add_to(so, {"x": 64, "y": 64, "params": [3]})
	th.check("p0 3: no sprite, not active, not solid", bad.variant == -1 and bad.spr == null and not bad.active() and not so.hit.mover_solid(72, 72))
	bad.update(1.0, [])
	th.check("p0 3 stays inert", not bad.broken)
	# break: pieces
	var before := so.get_child_count()
	f.advance(10.0, 4)
	th.check("breaks", f.broken and not f.active())
	var rp: RockPieces = null
	for c in so.get_children():
		if c is RockPieces: rp = c
	th.check("pieces burst: 8 cells of the break frame", rp != null and rp.pieces.size() == 8, str(rp.pieces.size() if rp else -1))
	var ok_up := true
	var ok_speed := true
	for p in rp.pieces:
		var v: Vector2 = p.v
		ok_up = ok_up and v.y < 0.0 and absf(v.angle_to(Vector2.UP)) <= 0.5236 + 0.001
		ok_speed = ok_speed and v.length() >= 80.0 - 0.01 and v.length() <= 200.0 + 0.01
	th.check("pieces fly straight up +- 30 deg, speed 80..200", ok_up and ok_speed)
	# run the pieces until they land / end: they free themselves, the landing leaves orange smoke
	var smokes := 0
	var smoke_ok := true
	var faded := false
	var t := 0.0
	while t < 6.0 and not rp.is_queued_for_deletion():
		rp.step(1.0 / 60.0)
		t += 1.0 / 60.0
		for c in so.get_children():
			if c is FxSprite and not c.is_queued_for_deletion() and absf(c.modulate.g - 128.0 / 255.0) < 0.01:
				smokes += 1
				smoke_ok = smoke_ok and absf(c.modulate.r - 1.0) < 0.01 and c.modulate.b < 0.01 and c.scale.x >= 0.5 - 0.001 and c.scale.x <= 1.5 + 0.05 and absf(c.grow - 2.0) < 0.001 and absf(c.life - 0.5) < 0.001 and absf(c.vel.y + 4.0) < 0.001 and absf(c.alpha - 240.0 / 255.0) < 0.001 and c.fade_out and c.z_index == DrawOrder.FRONT and c.z_index > DrawOrder.EFFECT_ORTHO
				c._physics_process(1.0 / 60.0)   # the test loop runs no engine frames: step the puff by hand (fade)
				faded = faded or c.modulate.a < 240.0 / 255.0 - 0.01
	th.check("pieces free themselves (<= 5 s)", rp.is_queued_for_deletion() and t <= 5.1, "t=%.2f" % t)
	th.check("landing smoke orange alpha 0xf0 (p_com00 0x8222dd18 via 0x82392350)", smokes > 0, str(smokes))
	th.check("smoke: orange (1, 0.5, 0), scale 0.5 -> 1.5, life 0.5 s, rise 4, alpha 240 -> 0 fade, layer 5", smoke_ok and faded)
	# GIM-3: the clock 0x823d3330 ends at total - 1 = 29 of 30 ticks: one player (x 0.25) breaks it on frame 116, two on 58, four on 29; a pause keeps the clock
	var at: Array = []
	for n in [1, 2, 4, 9]:
		var g := GimmickFootBreakFloor.add_to(so, {"x": 64, "y": 64, "params": [0]})
		var k := 0
		while not g.broken and k < 200:
			g.advance(1.0 / 60.0, n)
			g.advance(1.0 / 60.0, 0)   # nobody on it: the clock stands
			k += 1
		at.append(k)
	th.check_eq("GIM-3 breaks on frame 116 / 58 / 29 / 29 for 1 / 2 / 4 / 9 players", at, [116, 58, 29, 29])
	th.finish()
