# Headless test: godot --headless --path godot --script res://tests/survival/survival_crown_test.gd
# Survival fix list 14 (docs/SURVIVAL.md "HUD: the crown"; roadmap M5/28): the crown object exists only in Survival, parks at (540, -100) while nobody has scored,
# otherwise moves to the first player with the highest score by (target - pos) x dt x 10, spawns a sparkle every 0.1 s at (x, y - 5), is drawn at (x - 8, y - 23);
# the clock counts down from 3:00 without the alert style (except while a penalty runs).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var pa := Player.new()
	var solo := Hud.create([pa])
	th.check_eq("no crown outside Survival", solo.crown, false)
	solo.free()
	var pb := Player.new()
	var pc := Player.new()
	root.add_child(pa)
	root.add_child(pb)
	root.add_child(pc)
	for p in [pa, pb, pc]:
		p.set_physics_process(false)
	pa.position = Vector2(300, 200)
	pb.position = Vector2(900, 400)
	pc.position = Vector2(500, 300)
	var hud := Hud.create([pa, pb, pc], true)
	root.add_child(hud)
	var scores := [0, 0, 0]
	hud.crown_scores = func() -> Array: return [[scores[0], pa], [scores[1], pb], [scores[2], pc]]
	await process_frame
	th.check_eq("the crown object exists in Survival", hud.crown, true)
	th.check_eq("clock limit 180 s: 3:00", hud.remaining(false), 180.0)
	th.check_eq("nobody scored: target (540, -100)", hud.crown_target(), Vector2(540.0, -100.0))
	th.check_eq("starts parked", hud.crown_pos, Vector2(540.0, -100.0))
	scores[1] = 120
	scores[2] = 120
	var t := hud.crown_target()
	var vp := root.get_viewport()
	var want: Vector2 = vp.get_canvas_transform() * pb.target_point() * (1920.0 / vp.get_visible_rect().size.x)
	th.check("first player with the highest score (a tie keeps the first): the leader's point", t.is_equal_approx(want), "%s want %s" % [t, want])
	scores[2] = 400
	th.check("a higher score takes over", hud.crown_target().is_equal_approx(vp.get_canvas_transform() * pc.target_point() * (1920.0 / vp.get_visible_rect().size.x)))
	scores[1] = 0
	scores[2] = 0
	th.check_eq("scores back to 0: parks again", hud.crown_target(), Vector2(540.0, -100.0))
	# motion: pos += (target - pos) x dt x 10
	scores[1] = 120
	hud.crown_pos = Vector2(0, 0)
	var tg := hud.crown_target()
	hud._step_crown(0.01)
	th.check("moves by (target - pos) x dt x 10", hud.crown_pos.is_equal_approx(tg * 0.1), "%s" % hud.crown_pos)
	for i in 100:
		hud._step_crown(0.016)
	th.check("converges onto the leader", hud.crown_pos.distance_to(tg) < 1.0, "%s" % hud.crown_pos.distance_to(tg))
	# sparkles every 0.1 s at (x, y - 5)
	hud._crown_sparks.clear()
	hud._crown_t = 0.0
	for i in 21:
		hud._step_crown(0.01)
	th.check_eq("two sparkles in 0.2 s", hud._crown_sparks.size(), 2)
	# Even the fastest fade takes over 0.6 s for both phases.
	for i in 45:
		hud._step_crown(0.01)
	th.check_eq("first sparkle still alive 0.56 s after spawn", hud._crown_sparks.size(), 6)
	var origin := hud.crown_pos + Vector2(0, -5)
	var spark := Hud._CrownSpark.new(origin, hud._spark_rng)
	var jitter := spark.pos - origin
	th.check("spark scatters above the emitter", jitter.x >= -8.0 and jitter.x < 8.0 and jitter.y >= -10.0 and jitter.y < 0.0)
	th.check("spark aspect", is_equal_approx(spark.size.y, spark.size.x * 0.7))
	spark.speed = 5.0
	spark.acceleration = 50.0
	spark.fade_rate = 500.0
	var start := spark.pos
	spark.advance(0.1)
	th.check("accelerates before moving", spark.pos.is_equal_approx(start + Vector2.UP))
	th.check_eq("fade in is 1.5 times faster", spark.alpha, 75.0)
	for i in 3:
		spark.advance(0.1)
	th.check_eq("clamp before fade out", spark.alpha, 255.0)
	spark.advance(0.1)
	th.check_eq("fade out at base rate", spark.alpha, 205.0)
	th.check_eq("retire at zero alpha", spark.advance(0.42), false)
	th.check_eq("guard2 origin", hud._spark_offset, Vector2(-7, -7))
	th.check_eq("spark palette", (hud._spark_layer.material as ShaderMaterial).get_shader_parameter("palette_offset"), 6)
	th.check("the crown texture is loaded", ResourceLoader.exists("res://assets/ui/menu/SurvivalCrown.png") and hud._t("SurvivalCrown") != null)
	# clock: no alert style in Survival without a penalty
	th.check_eq("draw offset (x - 8, y - 23)", Hud.CROWN_DRAW, Vector2(-8.0, -23.0))
	th.finish()
