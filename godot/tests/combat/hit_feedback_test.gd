# Headless test: godot --headless --path godot --script res://tests/combat/hit_feedback_test.gd
# What a hit on an enemy shows (0x82246df0 -> 0x82228d38 / 0x82228938, 0x825a8088; docs/ENEMY_AI.md "Hit feedback"): the blood flies with 150 px/s against the
# direction of the attack (its own vector, else victim centre - attacker centre), the number starts 16 px above the contact point.
extends SceneTree
var th := TestHarness.new(self)

func _new_of(w: Node, type: Variant) -> Node:
	for i in range(w.get_child_count() - 1, -1, -1):
		if is_instance_of(w.get_child(i), type):
			return w.get_child(i)
	return null

func _init() -> void:
	await th.setup()
	var w := Node2D.new()
	root.add_child(w)
	var dir := "res://assets/enemies/zombi"
	var e: EnemyBase = StageObjects.CLASSES["zombi"].new()
	var p := Node2D.new()
	p.position = Vector2(100, 200)
	w.add_child(p)
	e.position = Vector2(200, 200)
	e.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")), p)
	w.add_child(e)
	e.hp = 1e6
	e.max_hp = 1e6
	e.resist = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -100]
	await physics_frame
	# a shot flying left hits the enemy although the player stands on its left
	e.hit_at = Vector2(205, 170)
	HitCheck.mark_attack(e, Vector2(220, 170), 0.0, Vector2(-300, 0))
	e.receive_hit(20.0, 0x20)
	var b := _new_of(w, BloodEffect) as BloodEffect
	th.check("blood on a slash hit", b != null)
	th.check_near("speed 150", b.speed, 150.0, 0.001)
	th.check_near("an attack to the left: up right", b.center, -0.25 * PI, 0.0001)
	b._emit()
	var v: float = b.drops[-1].vel.length()
	th.check("a droplet starts with 75 .. 150 px/s", v >= 75.0 and v <= 150.0, str(v))
	var n := _new_of(w, DamageNumber) as DamageNumber
	th.check_eq("number 16 px above the contact", n.anchor, Vector2(205, 154))
	# no vector of its own: victim centre - attacker centre
	e.hit_at = Vector2(195, 170)
	HitCheck.mark_attack(e, Vector2(150, 170), 0.0, Vector2.ZERO)
	e.receive_hit(20.0, 0x80)
	b = _new_of(w, BloodEffect)
	th.check_near("attacker on the left: up left", b.center, -0.75 * PI, 0.0001)
	th.check_near("speed 150 again", b.speed, 150.0, 0.001)
	# fire: three additive explosions (p_com00 anims 0..2 at random) within 8 px over 0.1 s (0x82228780, factory 0x822288a0)
	e.hit_at = Vector2(195, 170)
	var seen := []
	w.child_entered_tree.connect(func(c: Node) -> void: if c is FxSprite: seen.append(c))
	e.receive_hit(20.0, 0x100)
	for i in 12:
		await physics_frame
	th.check_eq("fire: 3 explosions", seen.size(), 3)
	th.check("within 8 px, anims 0..2, additive", seen.all(func(c: Node) -> bool: return is_instance_valid(c) and c.position.distance_to(Vector2(195, 170)) <= 8.01 and String(c.animation) in ["a000", "a001", "a002"] and c.material.shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]))
	th.check("no stand-in spark", _new_of(w, HitSpark) == null)
	# poison: 16 px above the aim point
	e.receive_hit(1.0, 0x4000)
	for i in 3:
		await physics_frame
	n = _new_of(w, DamageNumber)
	th.check("poison number at the aim point - 16", n.anchor.distance_to(EnemyAimPoint.of(e) - Vector2(0, 16)) < 2.0, "%s aim %s" % [n.anchor, EnemyAimPoint.of(e)])
	# the player's own wound
	var pl := Player.new()
	pl.hit = StageHit.new()
	pl.hit.w = 60
	pl.hit.h = 40
	pl.hit.data.resize(60 * 40 * 2)
	pl.use_script = true
	pl.position = Vector2(400, 200)
	w.add_child(pl)
	pl.set_physics_process(false)
	var pd := PlayerDamage.new()
	pd.setup(pl, StageObjects.new())
	await physics_frame
	pd.take_hit(5.0, pl.position.x + 50.0, false, 0x40000029, true, true)
	b = _new_of(w, BloodEffect)
	th.check("player blood: 150 px/s, attacker on the right: up right", b != null and absf(b.speed - 150.0) < 0.001 and absf(b.center + 0.25 * PI) < 0.0001, "%s %s" % [b.speed, b.center])
	# an enemy shot: spark at the contact point of shot and body (0x823c70a8), not at the body centre
	var shot := HitCircle.new(pl.body_rect().get_center() + Vector2(14, -10), 4.0)
	if "hit_point" in pd: pd.hit_point = HitCheck.contact_point(shot, pl.body_rect())
	var want := HitCheck.contact_point(shot, pl.body_rect())
	var older := _new_of(w, HitSpark)
	if older != null:
		older.free()
	pl.hp = pl.max_hp
	pl.hurt_t = 0.0
	pl.knock = false
	pd = PlayerDamage.new()   # no hurt state, no protection
	pd.setup(pl, StageObjects.new())
	if "hit_point" in pd:
		pd.hit_point = want
	pd.take_hit(5.0, pl.position.x + 14.0, false, 0x40000040, false, false)
	var sp := _new_of(w, HitSpark) as HitSpark
	th.check("player spark at the contact point", sp != null and sp.position.distance_to(want) < 0.01 and want.distance_to(pl.body_rect().get_center()) > 5.0, "%s want %s" % [sp.position if sp != null else null, want])
	await _bloodless(w)
	th.finish()

## 0x82228938: slash (0x20) or spear (0x80) as the first shown element on an enemy without blood (EnemyParam o4a < 0) = the neutral pair of 0x82228d38: spark in palette
## row 0xd5 and SE 0x2a. Every other element, and every enemy with blood, keeps its own.
func _bloodless(w: Node2D) -> void:
	for c in [["ya_skl", 0x20, true], ["ya_skl", 0x80, true], ["ya_skl", 0x40, false], ["ya_skl", 0x120, false], ["zombi", 0x20, false]]:
		var dir := "res://assets/enemies/" + String(c[0])
		var e: EnemyBase = (StageObjects.CLASSES.get(c[0], StageObjects.STATIC_CLASSES.get(c[0])) as GDScript).new()
		var p := Node2D.new()
		w.add_child(p)
		e.position = Vector2(200, 200)
		e.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")), p)
		w.add_child(e)
		e.set_physics_process(false)
		e.resist = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
		for k in w.get_children():
			if k is HitSpark or k is BloodEffect:
				k.free()
		SePlayer.played.clear()
		e.hit_at = Vector2(205, 170)
		HitCheck.mark_attack(e, Vector2(220, 170), 0.0, Vector2(-300, 0))
		e._hit_feedback(20.0, int(c[1]))
		var want: String = "SE_HIT_NL" if c[2] else SePlayer.hit_cue(int(c[1]))
		th.check("%s hit with 0x%x: sound %s" % [c[0], c[1], want], SePlayer.played.has(want) and SePlayer.played.filter(func(x) -> bool: return String(x).begins_with("SE_HIT")).size() == 1, str(SePlayer.played))
		var sp := _new_of(w, HitSpark) as HitSpark
		if c[2]:
			var row: Variant = (sp.material as ShaderMaterial).get_shader_parameter("palette_offset") if sp != null and sp.material is ShaderMaterial else null
			th.check("%s hit with 0x%x: spark in row 0xd5, no blood" % [c[0], c[1]], row != null and int(row) == 0xd5 and _new_of(w, BloodEffect) == null, str(row))
		e.queue_free()
		await process_frame
