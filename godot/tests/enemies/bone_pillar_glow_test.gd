# Headless test: godot --headless --path godot --script res://tests/enemies/bone_pillar_glow_test.gd
# Bone Pillar fireball (docs/enemies/honeb.md "Fireball"): draw depth 10000 + 65.536 (behind the players), the glow object 0x821eb500 (optcam additive,
# scale 1.5, layer 5, lives as long as the shot and does not fade), the hit / wall slot 0x824da878 effects (fire trail + one layer-5 flame), all freed.
extends SceneTree
var th := TestHarness.new(self)

func _fx() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxSprite or c is FxBlob or c is FxBurst:
			n += 1
	return n

func _make(facing: int, solid: Callable) -> EnemyFireball:
	var dir := "res://assets/enemies/honeb"
	var sf := OpdLoader.load_object(dir)
	var f := EnemyFireball.new()
	f.facing = facing
	f.atk = 10.0
	f.is_solid = solid
	f.position = Vector2(300, 200)
	f.setup(dir, sf, OpdLoader.make_material(dir))
	root.add_child(f)
	return f

func _init() -> void:
	SePlayer.enabled = false
	var f := _make(-1, Callable())
	await physics_frame
	th.check("fireball between enemy parts and players", DrawOrder.effective_z(f) == DrawOrder.ENEMY_FIRE and DrawOrder.ENEMY < DrawOrder.ENEMY_FIRE and DrawOrder.ENEMY_FIRE < DrawOrder.PLAYER, str(DrawOrder.effective_z(f)))
	var g := f.glow
	var m := g.material as ShaderMaterial
	th.check("glow: optcam additive, amount 1, power 1", m != null and m.shader == Optcam.SHADER_ADD and m.get_shader_parameter("amount") == 1.0 and m.get_shader_parameter("power") == 1.0)
	th.check("glow: scale 1.5 about the shot point, anim 5, same flip", g.scale == Vector2(1.5, 1.5) and g.position == f.spr.position * 1.5 and g.animation == &"a005" and g.flip_h == f.spr.flip_h)
	th.check("glow: layer 5 (in front of the players)", DrawOrder.effective_z(g) == DrawOrder.FRONT - 1, str(DrawOrder.effective_z(g)))
	var before := _fx()
	f.take_player_hit(1.0, 0, Vector2.ZERO)
	await physics_frame
	var made := _fx() - before
	th.check("hit: fire trail emitter + flame emitter spawned", made >= 2, "made=%d" % made)
	var lit := false
	for c in root.get_children():
		if c is FxSprite and c.z_index == DrawOrder.FRONT:
			lit = true
	th.check("hit flame on layer 5", lit)
	for i in 6: await physics_frame
	th.check("the ball narrows (x scale, 0x8225c168), it does not turn see-through; the glow keeps its size", is_instance_valid(f) and f.modulate.a == 1.0 and f.spr.scale.x < 0.5 and is_equal_approx(f.spr2.scale.x, f.spr.scale.x * 0.8) and f.spr.scale.y == 1.0 and g.scale == Vector2(1.5, 1.5) and (g.material as ShaderMaterial).get_shader_parameter("amount") == 1.0)
	for i in 30: await physics_frame
	th.check("glow gone with the shot", not is_instance_valid(g))
	# wall: same slot, once per event
	var w := _make(1, func(p: Vector2) -> bool: return p.x >= 320.0)
	var before2 := _fx()
	var peak := 0
	var hit_wall := false
	for i in 20:
		await physics_frame
		peak = maxi(peak, _fx() - before2)
		if is_instance_valid(w) and w.wall_hit: hit_wall = true
	th.check("wall: stops, effects spawned", hit_wall and peak >= 1, "peak=%d" % peak)
	for i in 400: await physics_frame
	th.check("everything freed 5 s later", _fx() == 0, "left=%d" % _fx())
	th.finish()
