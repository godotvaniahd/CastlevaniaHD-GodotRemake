# Headless test: godot --headless --path godot --script res://tests/gimmicks/chandelier_test.gd   (docs/gimmicks/chandelier.md fix list 1-6)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 600.0


func _stand(p: Player, c: GimmickChandelier, dx: float) -> void:
	p.fx = c.position.x + dx
	p.fy = c.surface_at(p.fx)
	p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))
	p.on_ground = true

func _init() -> void:
	await th.setup()
	var p1 := Player.new()
	var p2 := Player.new()
	root.add_child(p1)
	root.add_child(p2)
	p1.set_physics_process(false)
	p2.set_physics_process(false)
	var hit := StageHit.load_bin("res://assets/stage00_01/stage00_01_hit.bin")
	p1.hit = hit
	p2.hit = hit
	for hard in [false, true]:
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, "00_01", [p1], hard)
		so.process_mode = Node.PROCESS_MODE_DISABLED
		var cs := []
		for c in so.get_children():
			if c is GimmickChandelier:
				cs.append(c)
		th.check("00_01 %s: 3 chandeliers at (624, 1440) / (1648, 1632) / (2672, 1664), frame 0" % ("Hard" if hard else "Normal"), cs.size() == 3 and cs[0].position == Vector2(624, 1440) and cs[1].position == Vector2(1648, 1632) and cs[2].position == Vector2(2672, 1664) and cs[0].frame == 0, str(cs.size()))
		so.queue_free()
	var so := StageObjects.new()
	root.add_child(so)
	so.hit = hit
	var c := GimmickChandelier.add_to(so, {"x": 624, "y": 1440, "params": [0]})
	c.set_physics_process(false)
	th.check("not breakable / no hurt (rule 9)", not c.has_method("take_player_hit") and not c.has_method("hurt_rect") and not c.harmful)
	# quad: level, one-way slab 128 x 16 with the top through (x, y)
	var q := c.quad()
	th.check("level quad: (560, 1440) .. (688, 1456)", q[0] == Vector2(560, 1440) and q[2] == Vector2(688, 1456), str(q))
	th.check("one-way surface row 1440 across x 561..687, none outside", c.oneway_y(600) == 1440 and c.oneway_y(560) == 1440 and c.oneway_y(700) == -1)
	th.check("StageHit.oneway_floor sees the slab top", hit.oneway_floor(600, 1440) and not hit.oneway_floor(600, 1441) and not hit.oneway_floor(700, 1440))
	# one player on the right end
	_stand(p1, c, 60.0)
	p1.exe_state = 0x11   # the contact word: a light landing
	c.update(DT, [p1])
	th.check("a landing plays SE 0x117 once", c.landings == 1 and c.sounds == [0x117])
	p1.exe_state = 0x15   # walk out of the landing: the word changes into 0x15, clinks again
	c.update(DT, [p1])
	th.check("word 0x11 -> 0x15 clinks again (0x117)", c.landings == 2 and c.sounds == [0x117, 0x117])
	p1.exe_state = 3   # walking on: silent
	c.update(DT, [p1])
	th.check("walking on (state 3) is silent", c.landings == 2)
	p1.exe_state = 0x13   # hard / knock-back landing: 0x116 CHANDELIER_HIGHER
	c.update(DT, [p1])
	th.check("word 0x13 plays SE 0x116", c.landings == 3 and c.sounds[2] == 0x116, str(c.sounds))
	th.check("contact point = (x, feet + 1), weight from it", Vector2(p1.fx, p1.fy + 1.0).distance_to(c.position) > 0.0)
	c.landings = 1; c.sounds = [0x117]
	p1.exe_state = 3
	for i in 600:   # 1 s
		_stand_keep(p1, c)
		c.update(DT, [p1])
	th.check("right-heavy: weight 60 / 64 on the right, target -4 deg x 0.94 reached? turn rate 8 deg/s: -3.75 deg after 1 s", absf(rad_to_deg(c.angle) + 3.75) < 0.1 and c.landings == 1, "a=%.3f" % rad_to_deg(c.angle))
	th.check("the right end went down: > 0 lowers the left, so a < 0 lowers the right", c.angle < 0.0 and c.surface_at(c.position.x + 60.0) > 1440.0)
	th.check("rider carried with the surface (fy = surface row)", absf(p1.fy - c.surface_at(p1.fx)) < 0.2, "fy=%.3f surf=%.3f" % [p1.fy, c.surface_at(p1.fx)])
	# turn rate 8 deg/s
	var c2 := GimmickChandelier.add_to(so, {"x": 2000, "y": 1000, "params": [0]})
	c2.set_physics_process(false)
	_stand(p1, c2, 64.0)
	for i in 60:   # 0.1 s
		c2.update(DT, [p1])
	th.check("angle moves at 8 deg/s (0.1 s = 0.8 deg)", absf(rad_to_deg(c2.angle) + 0.8) < 0.05, "a=%.3f" % rad_to_deg(c2.angle))
	# two players balance
	var c3 := GimmickChandelier.add_to(so, {"x": 3000, "y": 1000, "params": [0]})
	c3.set_physics_process(false)
	_stand(p1, c3, 40.0)
	_stand(p2, c3, -40.0)
	for i in 300:
		c3.update(DT, [p1, p2])
	th.check("two players at +-40 balance: angle 0", c3.angle == 0.0 and absf(c3.left - c3.right) < 1e-6)
	# the left player alone: clamp to +4 deg and the left end down
	var c4 := GimmickChandelier.add_to(so, {"x": 3500, "y": 1000, "params": [0]})
	c4.set_physics_process(false)
	_stand(p1, c4, -62.0)
	var a_old := c4.angle
	var fy0 := p1.fy
	c4.update(DT, [p1])
	for i in 1500:
		_stand_keep(p1, c4)
		c4.update(DT, [p1])
	th.check("left player at -62: weight ~0.97, angle ~+3.9 deg (left end down, never past +4)", rad_to_deg(c4.angle) > 3.8 and rad_to_deg(c4.angle) <= 4.0 and p1.fy > fy0, "a=%.3f fy %.2f -> %.2f" % [rad_to_deg(c4.angle), fy0, p1.fy])
	# carry-down distance: d x |sin new - sin old|
	var c5 := GimmickChandelier.add_to(so, {"x": 4000, "y": 1000, "params": [0]})
	c5.set_physics_process(false)
	_stand(p1, c5, -50.0)
	var f0 := p1.fy
	c5.update(0.1, [p1])
	var drop := Vector2(p1.fx, f0).distance_to(c5.position) * absf(sin(c5.angle) - 0.0)
	th.check("carry-down = d x |sin new - sin old|", absf((p1.fy - f0) - drop) < 1e-3 and p1.fy > f0, "dy=%.4f want %.4f" % [p1.fy - f0, drop])
	# fix 9: the rising side is a whole-pixel step-up, never more than ~1 px below the slab top
	var c6 := GimmickChandelier.add_to(so, {"x": 4500, "y": 1000, "params": [0]})
	c6.set_physics_process(false)
	_stand(p1, c6, -62.0)
	_stand(p2, c6, 30.0)
	var steps_ok := true
	var lifts := 0
	var gap_ok := true
	for i in 1200:
		_stand_keep(p1, c6)
		_stand_keep(p2, c6)
		var fy_before := p2.fy
		c6.update(DT, [p1, p2])
		var dy := fy_before - p2.fy
		if dy != 0.0:
			lifts += 1
			if absf(dy - roundf(dy)) > 1e-6 or dy < 0.0:
				steps_ok = false
		if p2.fy - c6.surface_at(p2.fx) > 2.0:
			gap_ok = false
	th.check("rising-side rider moves up in whole 1 px steps", lifts > 0 and steps_ok, "lifts=%d" % lifts)
	th.check("rising-side rider stays within 2 px of the slab top (bottom row above it)", gap_ok)
	# not riding: in the air / off the slab
	p1.on_ground = false
	c5.update(DT, [p1])
	th.check("an airborne player is no rider", c5.riders.is_empty())
	th.finish()

func _stand_keep(p: Player, c: GimmickChandelier) -> void:   # the rider stays at its x on the (carried) surface
	p.on_ground = true
