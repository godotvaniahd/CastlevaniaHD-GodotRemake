# Headless: godot --headless --path godot -s bone_test.gd  (skeleton throws, bone spawns/flies/bounces/fades/frees)
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var h := StageHit.new()
	h.w = 80; h.h = 20
	h.data.resize(80 * 20 * 2)
	for x in 80:
		for y in 20:
			h.data[(y * 80 + x) * 2 + 1] = 3 if y >= 10 else 0
	var root := Node2D.new()
	get_root().add_child(root)
	var tgt := Node2D.new(); tgt.position = Vector2(300, 160); root.add_child(tgt)
	var s := EnemySkeleton.new()
	s.position = Vector2(200, 160); s.hit = h
	var bones := []
	s.spawn_bone = func(b: EnemyBone) -> void:
		b.is_solid = func(p: Vector2) -> bool: return h.solid(int(p.x), int(p.y))
		b.wall_hit = func(p: Vector2) -> bool: return h.solid(int(p.x) + 1, int(p.y)) or h.solid(int(p.x) - 1, int(p.y))
		root.add_child(b); bones.append(b)
		print("bone spawned at ", b.position, " vel ", b.vel)
	root.add_child(s)
	s.setup("res://assets/enemies/ya_skl", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ya_skl/enemy.json")), tgt)
	var dt := 1.0 / 60.0
	var hit_frame := -1
	var seen := false
	for f in 1200:
		s._physics_process(dt)
		for b in bones:
			if is_instance_valid(b) and not b.dead:
				seen = true
				b._physics_process(dt)
				if hit_frame < 0 and b.harmful:
					var pr := Rect2(tgt.position + Vector2(-8, -40), Vector2(16, 40))
					for r in b.hit_rects():
						if HitCheck.overlap(r, pr):
							hit_frame = f; print("bone hits dummy at frame ", f, " pos ", b.position)
	print("state=", s.state, " seen=", seen, " hit=", hit_frame)
	await process_frame
	var alive := 0
	for b in bones:
		if is_instance_valid(b) and not b.is_queued_for_deletion(): alive += 1
	print("bones still alive: ", alive)
	# 0x8249e568 (2026-11-14): vy <= 16 deflects: velocity unit((bone - attacker) + region vector) x 400, flags 0x80420042, power x2; faster falling breaks
	var b1 := EnemyBone.new(); b1.vel = Vector2(80, -50); b1.atk = 10.0; b1.position = Vector2(100, 60); root.add_child(b1)
	b1.hit_from = Vector2(90, 60); b1.hit_vec = Vector2(-1, 0)   # attacker on the left swinging left: d = ((1, 0) + (-1, 0)) / 2 = 0 -> velocity 0
	b1.struck()
	var ok1 := b1.deflected and b1.vel == Vector2.ZERO and b1.flags == 0x80420042 and b1.power == 20.0 and b1.hit_rects().is_empty()
	var b3 := EnemyBone.new(); b3.vel = Vector2(80, 0); b3.position = Vector2(100, 60); root.add_child(b3)
	b3.hit_from = Vector2(100, 70); b3.hit_vec = Vector2(1, 0)   # attacker below, swing right: d = ((0, -1) + (1, 0)) / 2 -> unit (0.707, -0.707) x 400
	b3.struck()
	var ok3 := b3.vel.is_equal_approx(Vector2(1, -1).normalized() * 400.0)
	var b2 := EnemyBone.new(); b2.vel = Vector2(80, 50); root.add_child(b2)
	b2.struck()
	var ok2 := b2.dead
	b3.struck()   # a player-side bone struck again: nothing (Survival only breaks it)
	ok3 = ok3 and not b3.dead
	th.check("bone deflect (vy -50) / break (vy 50)", ok1 and ok2 and ok3, str(b1.vel, " / ", b3.vel))
	# boxes: quads turned with the sprite (vt+0x78 0x8249ea50): a quarter turn stands the 12 x 4 pair upright
	var b4 := EnemyBone.new(); b4.position = Vector2(50, 50); b4.angle = PI / 2.0
	var rb := b4.rect()
	var ok4 := absf(rb.size.x - 4.0) < 0.01 and absf(rb.size.y - 12.0) < 0.01 and b4.shapes()[0] is HitQuad
	th.check("bone boxes turn with the sprite", ok4, str(rb))
	b4.free()
	# a deflected bone hits enemies (player-side region, power 2 x ATK, re-hit 0.25 s)
	var e := EnemySkeleton.new(); e.position = Vector2(200, 160); e.hit = h
	root.add_child(e)
	e.setup("res://assets/enemies/ya_skl", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/ya_skl/enemy.json")), tgt)
	var b5 := EnemyBone.new(); b5.vel = Vector2(0, -50); b5.atk = 10.0; b5.position = Vector2(200, 140); root.add_child(b5)
	b5.hit_from = Vector2(190, 140); b5.struck()
	b5.targets = func() -> Array: return [e]
	e.max_hp = 1000.0; e.hp = 1000.0
	var hp0: float = e.hp
	b5._physics_process(dt)
	var hp1: float = e.hp
	b5._physics_process(dt)
	var ok5 := hp1 < hp0 and e.hp == hp1
	th.check("deflected bone hits an enemy once per 0.25 s", ok5, "hp %s -> %s -> %s" % [hp0, hp1, e.hp])
	# the skeleton death (skull bounces, burst, fade) is checked in skeleton_exe_test.gd
	th.finish()
