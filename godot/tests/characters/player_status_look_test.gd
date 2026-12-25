# Headless test: godot --headless --path godot --script res://tests/characters/player_status_look_test.gd --fixed-fps 60
# Player ailment status look (PLAYER_AILMENTS.md 6, object 0x8222c8f8): additive body copy, poison ff00ff / curse ffff00, life 1.5 s with a
# 0.2 / hold / 0.2 fade, four rotating corner colours; re-created while the ailment lasts, freed with the ailment or the player.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	var world := Node2D.new()
	root.add_child(world)
	var p := Player.new()
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p.hit = h
	p.use_script = true
	p.fx = 300.0; p.fy = 480.0; p.on_ground = true
	p.position = Vector2(300, 480)
	world.add_child(p)
	await physics_frame
	await physics_frame
	var a: PlayerAilments = p.ailments
	_eq("no look without an ailment", a.look == null, true)
	a.apply(PlayerAilments.POISON, 0.0, false)
	await physics_frame
	await physics_frame
	var l: PlayerStatusLook = a.look
	_eq("poison look created, type 1", l != null and l.type == 1, true)
	_eq("poison colour ff00ff", PlayerStatusLook.COLOURS[1], Color(1, 0, 1))
	_eq("curse colour ffff00", PlayerStatusLook.COLOURS[2], Color(1, 1, 0))
	_eq("additive material", l.material is ShaderMaterial or (l.material is CanvasItemMaterial and l.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD), true)
	if l.material is ShaderMaterial:
		_eq("flat additive colour (sprite +0x5c = 3, +0x8c = 1)", (l.material as ShaderMaterial).shader == StatusLook.FLAT, true)
	# fade: drive the object by hand
	var m := PlayerStatusLook.new()
	m.player = p
	p.add_child(m)
	var peak := 0.0
	var at_end := -1.0
	var fin := true
	var ticks := 0
	while fin and ticks < 200:
		fin = m.advance(1.0 / 60.0)
		ticks += 1
		if m.t > 0.14 and m.t < 0.16:
			_eq("fade-in reaches 0.5 at t = 0.15 (0.2 x 1.5 = 0.3 s)", snappedf(m.f, 0.01), 0.5)
		if m.t > 0.7 and m.t < 0.7 + 1.0 / 60.0:
			_eq("hold f = 1", m.f, 1.0)
		peak = maxf(peak, m.f)
		if fin:
			at_end = m.f
	_eq("object ends at 1.5 s (90 ticks of 1/60)", ticks >= 90 and ticks <= 91, true)
	_eq("fade-out last f small", at_end < 0.05, true)
	# corner rotation: the start corner steps every 0.25 x 0.1 s at first
	var r := PlayerStatusLook.new()
	r.player = p
	p.add_child(r)
	var c0 := r.corner
	for i in 3:
		r.advance(1.0 / 60.0)
	_eq("corner steps after 0.025 s", r.corner, (c0 + 1) % 4)
	r.f = 1.0
	var al := r.corner_alphas()
	_eq("four corner alphas, one ramps up", al.size() == 4 and al.max() > 0.0, true)
	# re-created after the previous one ended
	await create_timer(1.7).timeout
	_eq("a new look follows while the ailment lasts", a.look != null and is_instance_valid(a.look), true)
	# cured: the look frees itself
	a.clear(PlayerAilments.POISON)
	await physics_frame
	await physics_frame
	await physics_frame
	_eq("look freed when the ailment is gone", a.look == null or not is_instance_valid(a.look) or a.look.is_queued_for_deletion(), true)
	# curse look type 2; owner removed frees the look
	a.apply(PlayerAilments.CURSE, 0.0, false)
	await physics_frame
	await physics_frame
	var l2: PlayerStatusLook = a.look
	_eq("curse look type 2", l2 != null and l2.type == 2, true)
	p.queue_free()
	await physics_frame
	await physics_frame
	_eq("look freed with the player", not is_instance_valid(l2), true)
	# CI-1: the Cape of Invisibility hides the status look (gate 0x82453440 GetStat 0x23) and fades the body through the optcam shader
	var w2 := Node2D.new()
	root.add_child(w2)
	var pc := Player.new()
	pc.hit = h
	pc.use_script = true
	pc.fx = 300.0; pc.fy = 480.0; pc.on_ground = true
	pc.position = Vector2(300, 480)
	pc.equip_stat = {0x23: 1}
	w2.add_child(pc)
	await physics_frame
	await physics_frame
	pc.ailments.apply(PlayerAilments.POISON, 0.0, false)
	await physics_frame
	await physics_frame
	_eq("CI-1 Cape worn: no status look", pc.ailments.look == null, true)
	var plain_mat: Material = pc._plain_body_mat
	var om := pc.spr.material as ShaderMaterial
	_eq("CI-1 body drawn with the optcam shader, power 0.5", [om != null and om.shader == Optcam.SHADER, om.get_shader_parameter("power") if om != null else -1.0], [true, 0.5])
	_eq("CI-1 amount = the fade (+1.5 / s)", absf(float(om.get_shader_parameter("amount")) - pc.invis_fade) < 0.001 and pc.invis_fade > 0.0, true)
	for i in 60:
		await physics_frame
	_eq("CI-1 fade reaches 1.0 and so does the amount", [pc.invis_fade, om.get_shader_parameter("amount")], [1.0, 1.0])
	pc.equip_stat = {}
	for i in 60:
		await physics_frame
	_eq("CI-1 Cape off, fade 0: the plain material is back", [pc.invis_fade, pc.spr.material == plain_mat, pc._invis_mat == null], [0.0, true, true])
	await physics_frame
	await physics_frame
	_eq("CI-1 Cape off: the status look appears again", pc.ailments.look != null, true)
	th.finish()

func _eq(name: String, got, want) -> void:
	th.check_eq(name, str(got), str(want))

