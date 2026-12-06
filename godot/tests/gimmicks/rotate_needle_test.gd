# Headless test: godot --headless --path godot --script res://tests/gimmicks/rotate_needle_test.gd   (docs/gimmicks/rotateNeedle.md fix list 1, 2)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var needles: Array = so.get_children().filter(func(c): return c is GimmickRotateNeedle)
	th.check("two needles in 00_00", needles.size() == 2, str(needles.size()))
	var a: GimmickRotateNeedle = needles[0]
	var b: GimmickRotateNeedle = needles[1]
	th.check("(1904, 1688): 4 slots [0, 1, 2, 3], period 8 s, start 0", a.position == Vector2(1904, 1688) and a.arms == [0, 1, 2, 3] and absf(a.rate - TAU / 8.0) < 1e-5 and a.angle == 0.0, str(a.arms))
	th.check("(2400, 1688): arms [1, 0] opposite each other", b.position == Vector2(2400, 1688) and b.arms == [1, 0] and absf(b.arm_angle(1) - b.arm_angle(0) - PI) < 1e-5)
	# rotation step: rate x dt, counter-clockwise on screen
	a.set_physics_process(false)
	a.angle = 0.0
	a._physics_process(1.0 / 60.0)
	th.check("angle += rate x dt (2 pi / 8 s per second)", absf(a.angle - TAU / 8.0 / 60.0) < 1e-6, str(a.angle))
	th.check("screen rotation is -angle (counter-clockwise, V-observed)", absf(a.screen_angle(0) + a.angle) < 1e-9 and absf(a.sprs[0].rotation + a.angle) < 1e-6)
	for i in 60 * 8: a._physics_process(1.0 / 60.0)
	th.check("wraps to [0, 2 pi) after a full period", a.angle >= 0.0 and a.angle < TAU)
	# rate 0 (p1 = 0): frozen
	var f := GimmickRotateNeedle.add_to(so, {"x": 600, "y": 400, "params": [90, 0, 0, 1, 2, 3]})
	f.set_physics_process(false)
	var a0 := f.angle
	for i in 30: f._physics_process(1.0 / 60.0)
	th.check("start 90 deg, period 0: rate 0, the arms stay put", f.rate == 0.0 and f.angle == a0 and absf(a0 - PI / 2.0) < 1e-9)
	# slot 3 draws but does not hurt; the rod is 16..60 px from the hub
	var hr := f.hit_rects()
	var hurt3 := f.hits_rect(Rect2(f.position + Vector2.from_angle(f.screen_angle(3)) * 40.0 - Vector2(2, 2), Vector2(4, 4)))
	var hurt0 := f.hits_rect(Rect2(f.position + Vector2.from_angle(f.screen_angle(0)) * 40.0 - Vector2(2, 2), Vector2(4, 4)))
	th.check("slot value 3: no hitbox; the others hurt on the rod", not hurt3 and hurt0 and f.sprs.size() == 4, "%s %s" % [hurt3, hurt0])
	th.check("hub and tips do not hurt (rod only 16..60 px)", not f.hits_rect(Rect2(f.position - Vector2(2, 2), Vector2(4, 4))) and not f.hits_rect(Rect2(f.position + Vector2.from_angle(f.screen_angle(0)) * 70.0 - Vector2(2, 2), Vector2(4, 4))))
	# draw: layer 5 FRONT, slot i one step in front of slot i - 1 (tree order at the same z)
	var ok := true
	for i in f.sprs.size():
		ok = ok and f.sprs[i].z_index == DrawOrder.FRONT and (i == 0 or f.sprs[i].get_index() > f.sprs[i - 1].get_index())
	th.check("all arms in FRONT, slots in ascending draw order", ok)
	th.check("registered as a hazard (stage bones), flags 0x30081, power 10", so.bones.has(f) and f.flags == 0x30081 and f.atk == 10.0 and f.harmful)
	# re-hit 0.5 s (0x823c4c40 float; Discord 2026-11-30: a player standing in a slow arm was hit ~30 times and died at once)
	th.check("needle / fire pillar / boulder pass re-hit 0.5 s to the victim list", f.player_rehit == 0.5 and GimmickFirePillar.new().player_rehit == 0.5 and RockBoulder.new().player_rehit == 0.5)
	var so2 := StageObjects.new()
	so2.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so2)
	var p := Player.new()
	p.use_script = true
	p.position = Vector2(320, 480)
	root.add_child(p)
	p.set_physics_process(false)   # no stage terrain here: only the damage pass runs
	var pd := PlayerDamage.new()
	pd.setup(p, so2)
	p.max_hp = 300.0
	p.hp = 300.0
	var s := GimmickRotateNeedle.add_to(so2, {"x": 320, "y": 460, "params": [90, 0, 0, 3, 3, 3]})   # frozen, one arm
	s.set_physics_process(false)
	var body := p.body_rect()
	p.position += s.position + Vector2.from_angle(s.screen_angle(0)) * 40.0 - body.get_center()   # body centre on the rod
	th.check("player body sits on the frozen arm", s.hits_rect(p.body_rect()))
	for i in 120:   # 2 s standing in it; 0x30081 has strong 0x20000 -> knockback: land at once, still on the arm (worst case: pinned by a wall)
		p.knock = false
		pd._physics_process(1.0 / 60.0)
	var hits := int(round((300.0 - p.hp) / 30.0))   # 10 % of 300 per hit
	th.check("2 s in the arm: a few hits (flinch + 0.5 s re-hit), not one per frame", hits >= 3 and hits <= 5 and p.hp > 0.0, "hits=%d hp=%d" % [hits, int(p.hp)])
	so2.bones.clear()
	pd.free()
	p.free()
	th.finish()
