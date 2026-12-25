extends SceneTree
var th := TestHarness.new(self)

class EndlagSkill extends CharacterSkill:
	var running := true
	func busy() -> bool: return running

func _init() -> void:
	GameInput.setup(); GameInput.menu_mode = 1
	for cid in CharacterRegistry.KITS: await _run(cid)
	th.finish()

func _run(cid: int) -> void:
	var kit := CharacterRegistry.kit(cid)
	var h := StageHit.new()
	h.w = 60; h.h = 40; h.data.resize(h.w * h.h * 2)
	for tx in h.w: h.set_grid_type(tx, 30, 3)
	var world := Node2D.new()
	root.add_child(world)
	var p := Player.new()
	p.def = kit.player_def(); p.hit = h; p.use_script = true
	world.add_child(p); kit.build(p, null, SaveData.new())
	p.soul.world = world
	p.set_physics_process(false); p.attack.set_physics_process(false); p.soul.set_physics_process(false)
	await physics_frame
	var a := p.attack
	for posture in ["stand", "crouch", "air"]:
		a.cancel(); p.soul.cancel(); a.cooldowns = [0.0, 0.0]
		_reset(p, posture)
		a.request()
		var primary_cast := not a.attacking and p.soul.cast_busy()   # Maria's X attack is a Doves cast.
		th.check(p.def.key + " " + posture + ": primary attack starts", a.attacking or primary_cast)
		var locked := true
		var saw_busy := false
		var open_turn := false
		for tick in 240:
			if not a.attacking and not p.soul.cast_busy(): break
			if posture == "crouch" and p.def.key == "Alucard" and tick == 5: a.busy_open = true; a.lock_t = 0.0   # force the busy-dropped window (the default weapon never opens)
			var busy := p.soul.cast_busy() or not a.press_open()
			saw_busy = saw_busy or busy
			p.script_in = Vector3(-1, 0, 1 if posture == "crouch" else 0)
			p._physics_process(Player.DT)
			if busy and not open_turn: locked = locked and p.facing == 1
			elif posture == "crouch" and a.attacking and p.facing == -1: open_turn = true   # Alucard 0x8301c498: crouch swing turns once press_open
			if primary_cast: p.soul._cast_step(Player.DT)
			else: a._physics_process(Player.DT)
		th.check(p.def.key + " " + posture + ": swing/endlag cannot turn", saw_busy and locked)
		if posture == "crouch" and p.def.key == "Alucard":
			th.check("alucard crouch swing turns once busy drops", open_turn)
		th.check(p.def.key + " " + posture + ": attack ends", not a.attacking and not p.soul.cast_busy())
		p.script_in = Vector3(-1, 0, 0)   # Release crouch: free crouch turning is a separate PR.
		p._physics_process(Player.DT)
		if p.on_ground and p.facing != -1:
			th.check_eq(p.def.key + " " + posture + ": free ground reversal is queued", p._turn_request, 5)
			p._physics_process(Player.DT)   # 0x830a69b0 queues; 0x830a42e8 consumes next update
		th.check(p.def.key + " " + posture + ": turns after endlag", p.facing == -1)
	for posture in ["stand", "air"]:
		a.cancel(); p.soul.cancel()
		_reset(p, posture)
		# Exercise the shared cast state even when this kit has no spell equipped by default.
		# Give the fixture an actual twelve-tick body clip. Changing only the
		# fallback counter no longer shortens a live animation-driven cast.
		var sf := p.spr.sprite_frames
		if not sf.has_animation("a999"):
			sf.add_animation("a999")
			sf.add_frame("a999", sf.get_frame_texture(p.spr.animation, 0), 12.0)
			sf.set_animation_speed("a999", OpdLoader.TICK_RATE)
			sf.set_animation_loop("a999", false)
			var offsets: Dictionary = sf.get_meta("offsets")
			offsets["a999"] = [offsets[p.spr.animation][0]]
			var steps: Dictionary = sf.get_meta("steps")
			steps["a999"] = [steps[p.spr.animation][0]]
		p.soul._start_cast(); p.soul.cast_opd = 999; p.soul.cast_ticks = 12.0
		var locked := true
		for tick in 11:   # a 12-tick anim ends at total - 1 = 11 updates (0x823d3460)
			p.script_in = Vector3(-1, 0, 0)
			p._physics_process(Player.DT)
			locked = locked and p.facing == 1
			p.soul._cast_step(Player.DT)
		th.check(p.def.key + " " + posture + ": cast/endlag cannot turn", locked)
		p._physics_process(Player.DT)
		if p.on_ground:
			th.check_eq(p.def.key + " " + posture + ": free cast-end reversal is queued", p._turn_request, 5)
			p._physics_process(Player.DT)
		th.check(p.def.key + " " + posture + ": turns after cast ends", not p.soul.cast_busy() and p.facing == -1)
	_reset(p, "air")
	var original_skill := p.skill
	var endlag_skill := EndlagSkill.new()
	p.add_child(endlag_skill); p.skill = endlag_skill
	p.script_in = Vector3(-1, 0, 0); p._physics_process(Player.DT)
	th.check(p.def.key + ": skill busy does not hold the facing lock (skills run their own states)", p.facing == -1)
	p.skill = original_skill
	world.queue_free()
	await physics_frame

func _reset(p: Player, posture: String) -> void:
	p.fx = 480.0; p.fy = 300.0 if posture == "air" else 480.0
	p.position = Vector2(p.fx, p.fy); p.on_ground = posture != "air"
	p.air = Player.Air.FALL if posture == "air" else Player.Air.NONE
	p.facing = 1; p.land = 0; p.turn_t = 0.0; p._turn_request = 0; p.drop_y = -1
	p._ground_anim_state = 0; p._movement_end_request = Vector2i.ZERO
	p.vel = Vector2.ZERO; p.gravity = 0.0
	p.air_mvx = 0.0; p.air_ax = 0.0
	p.script_in = Vector3(0, 0, 1 if posture == "crouch" else 0)
	p._physics_process(Player.DT)
