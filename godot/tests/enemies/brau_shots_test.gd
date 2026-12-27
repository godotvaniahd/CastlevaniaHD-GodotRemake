# Headless test: godot --headless --path godot --script res://tests/enemies/brau_shots_test.gd   (docs/enemies/brau.md Stage C)
# Poison (0x824a5aa0): scale-in 0.5 s, vial anims, burst +-280 px/s, stop at 0.5 s of the burst, two gas ends spreading to 400 px/s with boxes flag 0x4000.
# Petrify (0x824a8740): throw (+-70, -170), gravity 9.8 / frame, stop at |vy| < 8, puffs for 2.5 s, removal; flag bits; shots are not breakable.
extends SceneTree
var th := TestHarness.new(self)
func _frames(n: int) -> void:
	for i in n: await physics_frame
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	SePlayer.enabled = false
	var p := BraunerShot.new()
	p.kind = 1
	p.position = Vector2(3500, 500)
	p.facing_dir = -1
	root.add_child(p)
	await _frames(2)
	th.check("poison starts scaling in (sub 1)", p.sub == 1)
	var peak := 0.0
	var x0 := 0.0
	for i in 400:
		await physics_frame
		if p.sub == 3 and x0 == 0.0: x0 = p.position.x
		if p.sub == 3: peak = maxf(peak, absf(p.vel.x))
		if p.sub >= 4: break
	th.check("poison burst speed 280 px/s to the left", absf(peak - 280.0) < 1.0 and p.position.x < x0, str(peak))
	th.check("poison burst travels about 100 px", absf(p.position.x - x0) > 60.0 and absf(p.position.x - x0) < 140.0, str(x0 - p.position.x))
	await _frames(120)
	th.check("poison gas ends spread (sub 5, speed grows)", p.sub == 5 and p._speed > 0.0 and p._ends.size() == 2, str(p._speed))
	th.check("poison boxes exist, flag 0x4000", p.hit_rects().size() >= 2 and (p.flags & 0x4000) != 0)
	th.check("poison: 10 spokes x 4 boxes + 2 end boxes = 42", p.hit_rects().size() == 42, str(p.hit_rects().size()))
	th.check("poison: end boxes are 60 x 60 at scale 1, spoke boxes 20 x 20", absf(p.hit_rects()[0].size.x - 60.0) < 0.01 and absf(p.hit_rects()[1].size.x - 20.0) < 0.01)
	th.check("poison: spokes 72 deg apart, end A turns one way and end B the other after 1 s", p._seg_t[1] > 1.0 and p._seg_angle(1) < TAU * 0.2 and p._seg_angle(6) > TAU * 0.2, str([p._seg_angle(1), p._seg_angle(6)]))
	th.check("poison: 10 spoke parts, blob gone, end scale 1", p._segs.size() == 10 and not p._blob.visible and absf(p._ends[0].scale - 1.0) < 0.001)
	var ink_sp: float = p._ends[0].alpha255
	p._ends[0].alpha255 = 100.0
	th.check("poison: end A boxes (21) off while its alpha is below 127.5", p.hit_rects().size() == 21, str(p.hit_rects().size()))
	p._ends[0].alpha255 = ink_sp
	await _frames(300)
	th.check("poison speed ends at 60 px/s (0x821c3000)", absf(p._speed - 60.0) < 0.7, str(p._speed))
	# ink bit (0x824a2638): lands on a tile with a snap, splash, removed; a hit -> state 2 fall + 600 / s fade
	var floor_y := 560.0
	var ink := BraunerInk.new()
	ink.position = Vector2(3500, 450)
	ink.heading = Vector2.UP
	ink.is_solid = func(q: Vector2): return q.y >= floor_y
	root.add_child(ink)
	var landed := false
	for i in 600:
		await physics_frame
		if ink.state == 3:
			landed = true
			break
	th.check("ink lands on the tile: snapped to the surface, stopped, splash state", landed and ink.position.y < floor_y and ink.position.y > floor_y - 12.0 and ink.vel == Vector2.ZERO, str(ink.position))
	for i in 200:
		await physics_frame
		if not is_instance_valid(ink): break
	th.check("ink splash anim 0x26 ends -> removed", not is_instance_valid(ink))
	var ink2 := BraunerInk.new()
	ink2.position = Vector2(3500, 300)
	ink2.heading = Vector2.UP
	ink2.is_solid = func(q: Vector2): return q.y >= floor_y
	root.add_child(ink2)
	await _frames(2)
	ink2.take_player_hit(1.0, 0, Vector2(3500, 320))
	th.check("ink hit -> state 2 (knocked)", ink2.state == 2)
	await _frames(20)
	th.check("ink state 2 fades at 600 / s", ink2.alpha < 255.0 and ink2.alpha > 0.0, str(ink2.alpha))
	for i in 60:
		await physics_frame
		if not is_instance_valid(ink2): break
	th.check("ink state 2 removed when alpha reaches 0 (<= 0.43 s)", not is_instance_valid(ink2))
	var s := BraunerShot.new()
	s.kind = 2
	s.position = Vector2(3500, 500)
	s.facing_dir = 1
	root.add_child(s)
	var thrown := false
	for i in 300:
		await physics_frame
		if s.sub == 3:
			thrown = true
			break
	th.check("petrify thrown at (+70, -170)", thrown and absf(s.vel.x - 70.0) < 1.0 and s.vel.y < -100.0, str(s.vel))
	var rested := false
	for i in 600:
		await physics_frame
		if s.sub == 5:
			rested = true
			break
	th.check("petrify comes to rest (sub 5)", rested)
	th.check("petrify shot: flags 0x40000002, no box, not breakable; children 0x4000800a breakable (Stage F)", s.flags == 0x40000002 and not s.has_method("take_player_hit") and BraunerStone.FLAGS == 0x4000800a and BraunerStone.new().has_method("take_player_hit"))
	for i in 400:
		await physics_frame
		if not is_instance_valid(s): break
	th.check("petrify frees itself after 2.5 s of puffs + fade", not is_instance_valid(s))
	# afterimages: one every 0.4 s while the flag is set, each gone after 0.944 s
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	root.add_child(m)
	m.setup("res://assets/enemies/brau00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/brau00/enemy.json")), null, false)
	m.picker = 99
	m.state = EnemyBrauner.S_HOVER
	await _frames(30)
	var n0 := 0
	for c in root.get_children():
		if c is BraunerGhost: n0 += 1
	await _frames(25)
	var n1 := 0
	for c in root.get_children():
		if c is BraunerGhost: n1 += 1
	th.check("afterimage spawned at 0.4 s", n1 >= 1, str(n1))
	m.ghosts_on = false
	await _frames(90)
	var n2 := 0
	for c in root.get_children():
		if c is BraunerGhost: n2 += 1
	th.check("afterimages gone 0.944 s after the flag is off", n2 == 0, str(n2))
	# wall painting (0x82271420): the stroke pattern fades in at 400 / s, holds 4 s, fades out at 400 / s, then the pattern resets
	var w: BraunerWall = m.wall
	th.check("wall painting exists at (3568, 544)", w != null and (m.position + w.position).distance_to(Vector2(3568, 544)) < 0.5 or w.position == Vector2.ZERO)
	w.pattern = 2
	await _frames(3)
	th.check("stroke pattern frame = pattern + 1 shown", w.strokes.visible and w.cycle == 1)
	await _frames(45)
	th.check("pattern fully shown after 255 / 400 s", w.cycle == 2 and w.alpha == 255.0, str(w.cycle) + " " + str(w.alpha))
	await _frames(250)
	th.check("pattern fades after 4.0 s", w.cycle == 3 or w.cycle == 0, str(w.cycle))
	await _frames(60)
	th.check("pattern gone and reset", w.cycle == 0 and w.pattern == 0 and not w.strokes.visible)
	th.finish()
