# Headless test: godot --headless --path godot --script res://tests/enemies/dullahan_exe_test.gd   (docs/enemies/dula00.md, checklist 2026-11-02)
# Spawn (step 2): no set.dat param, the facing comes from set.dat, no first-frame drop (probes registered in post-think after the base update).
# Shots (step 6): ground blades (all gain 0x80, no target bit) and the ghost head (soulset row 0x33 flags, no target bit) are
# NOT breakable by the player; the head box 0x40000009 (bit 3) is. Effects (step 7): the neck flame, the head ring and the piece smoke free themselves.
extends SceneTree
var th := TestHarness.new(self)

const FLOOR := 300.0

func _make(target: Node2D, at: Vector2) -> EnemyDullahan:
	var m := EnemyDullahan.new()
	m.position = at
	m.facing = -1
	m.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	m.on_se = func(_id: int, _p: Vector2) -> void: pass
	m.spawn_shot = func(s) -> void: root.add_child(s)
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")), target)
	return m

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(900, FLOOR)
	root.add_child(target)
	# Shots (rule 9): not breakable. The blade and ghost carry the exe hit flags, never bit 3 (8); the head box does.
	var b := EnemyGroundBlade.make(Vector2.ZERO, -1, 10.0)
	root.add_child(b)
	th.check("blade: not breakable (no flag bit 3 = 8, no hurt_rect / take_player_hit / hp)", (b.flags & 8) == 0 and not b.has_method("hurt_rect") and not b.has_method("take_player_hit") and not ("hp" in b), "flags=%x" % b.flags)
	var g := EnemyGhostChaser.launch(Vector2.ZERO, -1, 10.0, func() -> Array: return [])
	root.add_child(g)
	th.check("ghost head: not breakable (no flag bit 3 = 8)", (g.flags & 8) == 0 and not g.has_method("hurt_rect") and not g.has_method("take_player_hit") and not ("hp" in g), "flags=%x" % g.flags)
	b.free()
	g.free()
	# Death effects: neck flame (step 2), head ring (every 0.5 s while burning), piece smoke on the first floor touch. All free themselves.
	var m := _make(target, Vector2(400, FLOOR))
	await physics_frame
	await physics_frame
	m.kill()
	# the neck flame spawns at the death anim's step 2; the head ring while the head burns
	var fx_seen := false
	var flame: FxSprite = null
	var flame_ok := false
	var flame_z := 0
	var neck_d := 999.0
	var ring_turn := -1.0
	var neck_follow := false
	for i in 600:
		await physics_frame
		if m.fx_n >= 1:
			fx_seen = true
		if flame == null:
			for c in root.get_children():
				if c is FxSprite and c.animation == "a%03d" % EnemyDullahan.FLAME_ANIM:
					flame = c
					flame_ok = c.material != null and c.material.get_shader_parameter("palette_offset") == 0x97 and c.material.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
					flame_z = c.z_index
					break
		if ring_turn < 0.0 and not m._ring_fx.is_empty() and is_instance_valid(m._ring_fx[0]):
			var rb: FxBurst = m._ring_fx[0]
			var o0: float = rb.get_meta("offset")
			await physics_frame
			if is_instance_valid(rb):
				ring_turn = float(rb.get_meta("offset")) - o0
		if m._neck_fx != null and is_instance_valid(m._neck_fx) and m.jp.sk.points4.size() > 8:
			neck_d = m._neck_fx.position.distance_to(m._pts4_point(m.jp.sk.points4[8]))
			neck_follow = true
		if m.removed and m.fx_n >= 1:
			break
	th.check("neck flame + head ring + piece smoke spawn on death", fx_seen and m.fx_n >= 1, "fx_n=%d removed=%s" % [m.fx_n, str(m.removed)])
	# flame start 0x823097f0: anim 0x3b (not 0x97), palette row 0x97, additive, behind the body parts
	th.check("flame object: com00 anim 0x3b, palette 0x97, additive", flame_ok)
	th.check("flame object: z just behind the enemy parts", flame_z == m.z_index + m.jp.z_index + m.jp.min_draw_z() - 1, str(flame_z))   # one below the rearmost body joint (joint_overlay_depth_test)
	th.check("ring emitter turns pi rad/s (0x82309b20 / 0x82103530)", is_equal_approx(ring_turn, PI / 60.0), "%f" % ring_turn)
	th.check("neck emitter follows pts4 record 8 (one update behind the pose)", neck_follow and neck_d < 4.0, "%f" % neck_d)
	# 5 s after the body is gone: every effect freed itself (smoke life 2.5 s, flame anim, bursts)
	var left := 0
	for i in 360:
		await physics_frame
		left = root.get_children().filter(func(c): return c is FxSprite or c is FxBurst).size()
		if left == 0:
			break
	th.check("effects free themselves when the owner is removed", left == 0, "left=%d" % left)
	for c in root.get_children():
		if c != target:
			c.queue_free()
	await physics_frame
	await physics_frame
	th.finish()
