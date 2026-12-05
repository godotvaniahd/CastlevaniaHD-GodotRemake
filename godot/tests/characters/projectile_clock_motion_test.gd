extends SceneTree
var th := TestHarness.new(self)

func _ticks(s: AnimatedSprite2D) -> float:
	var t := 0.0
	for i in s.frame: t += s.sprite_frames.get_frame_duration(s.animation, i)
	return t + s.frame_progress * s.sprite_frames.get_frame_duration(s.animation, s.frame)

func _init() -> void:
	await process_frame
	var flames: Array[AlucardHellfire] = []
	for rate in [60.0, 59.94]:
		var h := AlucardHellfire.new()
		h.setup_spell(1, 5.0, Vector2(400, 300))
		root.add_child(h)
		h.set_physics_process(false); h.spr.set_physics_process(false)
		h.spr.sprite_frames.set_animation_speed(h.spr.animation, rate)
		flames.append(h)
	var same_motion := true
	var distinct_animation := false
	var retirement := [-1, -1]
	for frame in 110:
		for i in 2:
			var h := flames[i]
			if not h.dead:
				h._physics_process(Player.DT)
				h.spr._physics_process(Player.DT)
				if h.dead: retirement[i] = frame
		same_motion = same_motion and flames[0].position.is_equal_approx(flames[1].position) and flames[0].vel.is_equal_approx(flames[1].vel)
		distinct_animation = distinct_animation or absf(_ticks(flames[0].spr) - _ticks(flames[1].spr)) > 0.01
		if flames[0].dead and flames[1].dead: break
	th.check("different animation clocks were exercised", distinct_animation)
	th.check("Hellfire travel and velocity independent of animation rate", same_motion)
	th.check("Hellfire reaches timer-driven retirement", retirement[0] >= 0)
	th.check_eq("Hellfire timer-driven lifetime unchanged", retirement[0], retirement[1])
	for h in flames: h.queue_free()
	await process_frame
	th.finish()
