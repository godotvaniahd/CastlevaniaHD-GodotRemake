class_name GergothLash extends RefCounted
# Split out of EnemyGergoth (M10 P4, pure move): the code below is the enemy's own, with member access through `g`.

var g: EnemyGergoth

func _init(p_g: EnemyGergoth) -> void:
	g = p_g

func _lash_step(_dt: float) -> void:
	if g.lash_on and g.sub >= 3:
		_spit()
	# MEASURED V Xenia log (2 lashes, 531 ticks each): 0x26 once (54), 0x27 squat hold 3.0 s (180), 0x28 once (56), 0x29 hold 3.0 s (180, the +0xf434
	# window is its first 1.5 s: ticks 292..380 of the state), 0x2a once (61).
	match g.sub:
		0:
			if g.anim_finished():
				g.play(g.A_LASH[1], true)
				g.sub = 1
				g.timer = 0.0
		1:
			if g.timer >= (g.SQUAT_T_HARD if g.hard else g.SQUAT_T):
				g.play(g.A_LASH[2], false)
				g.sub = 2
		2:
			if g.anim_finished():
				g.play(g.A_LASH[3], true)
				g.sub = 3
				g.timer = 0.0
		3:
			g.lash_on = g.timer < g.LASH_FLAG_T
			if g.timer >= g.LASH_T:
				g.lash_on = false
				g.play(g.A_LASH[4], false)
				g.sub = 4
		4:
			if g.anim_finished():
				g.lash_on = false
				g._end(g.DECIDE_MOVE)
# Organ lash (vt+0x6c 0x8228f3b8, the +0xf434 block; re-read 2026-11-03): one tongue per update, class 0x824ac220 = the Cave Troll's tongue
# (EnemyCaveTrollTongue, drawn from p_cyupa frame 0x22). Start point = a random point on the segment between joints 17 and 19 (+0x44 / +0x4c);
# direction = (object + joint 5 + (80 s, 16)) - start point, turned by -t x s radians (t = the lash timer +0xf3f0, 0..1.5 s: the fan sweeps
# up); max length frand(0.5, 1) x 192 x 0.0625 = 6..12 units of 16 px; life +0x1d8 = 1.0; flags 0x40000001; power ATK x 0.5.
# Rotation sense: INFERRED from the FAQ (the lash goes upward); the joint order of the segment is read as A + (B - A) x r (INFERRED).
func _tongue_assets() -> Dictionary:
	if g.tongue_art.is_empty():
		var dir := g.asset_dir.get_base_dir() + "/cyupa"
		var frame := {}
		var mat: Material = null
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
			var tsf := OpdLoader.load_object(dir)
			if tsf != null and tsf.has_meta("frames"):
				frame = tsf.get_meta("frames")[0x22]
				mat = OpdLoader.make_material(dir)
		g.tongue_art = {"dir": dir, "frame": frame, "mat": mat}
	return g.tongue_art

func _spit() -> void:
	var a := g.position + g.jp.joint_pos(g.LASH_JOINT_A)
	var b := g.position + g.jp.joint_pos(g.LASH_JOINT_B)
	var p := a + (b - a) * g.rng.randf()
	var ref := g.position + g.jp.joint_pos(5) + Vector2(g.LASH_AIM.x * g.facing, g.LASH_AIM.y)
	var d := (ref - p)
	if d.length() < 0.001:
		d = Vector2(g.facing, 0)
	d = d.normalized().rotated(-g.timer * g.facing)
	var s := EnemyCaveTrollTongue.new()
	s.flags = 0x40000001  # Organ lashes discard the Cave Troll's piercing element.
	s.position = p
	s.dir = d
	s.max_len = g.LASH_TONGUE_MAX * g.rng.randf_range(0.5, 1.0)
	s.life = 1.0
	s.atk = g.atk * g.SPIT_POWER
	var art := _tongue_assets()
	s.setup(art.dir, art.frame, art.mat)
	s.spr.flip_v = d.x < 0.0
	g.spits_n += 1
	g._shots.append(s)
	if g.spawn_shot.is_valid():
		g.spawn_shot.call(s)
	else:
		s.free()
