# Source oracle: Xbox TU2 state completion slots, recorded in the local trace.
# Tests queue priority and actual animation completion rather than wall timers.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	GameInput.setup()
	for cid in CharacterRegistry.KITS:
		var h := StageHit.new()
		h.w = 60; h.h = 40; h.data.resize(h.w * h.h * 2)
		for tx in h.w: h.set_grid_type(tx, 30, 3)
		var p := Player.new()
		p.def = CharacterRegistry.kit(cid).player_def()
		p.use_script = true; p.hit = h; p.on_ground = true
		p.position = Vector2(480, 480); p.fx = 480; p.fy = 480
		p.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(p)
		await process_frame
		var label := p.def.key
		p.script_in = Vector3(0, 0, 1)
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": down queues crouch entry", p._turn_request, 7)
		th.check_eq(label + ": request does not enter immediately", p.exe_state, 1)
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": next update enters crouch-down", p.exe_state, 7)
		th.check_eq(label + ": crouch-down selects DLL 14", p._last_dll_anim_id, 0x14)
		p.spr.speed_scale = 0.0
		for i in 120:
			p._body.begin_frame(); p._ground_animation_begin(Player.DT)
			p._body.end_frame(Player.DT); p._turn_animation_end()
		th.check_eq(label + ": elapsed time cannot finish a paused animation", p.exe_state, 7)
		p.script_in = Vector3.ZERO
		p._ground_animation_update()
		th.check_eq(label + ": down release queues stand-up during crouch entry", p._turn_request, 9)
		p._body.playing = false; p._turn_animation_end()
		th.check_eq(label + ": completion preserves input request", p._turn_request, 9)
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": enters stand-up", p.exe_state, 9)
		th.check_eq(label + ": stand-up selects DLL 16", p._last_dll_anim_id, 0x16)
		p._body.playing = false; p._turn_animation_end()
		th.check_eq(label + ": stand-up completion queues idle", p._turn_request, 1)
		th.check_eq(label + ": completion does not enter idle inline", p.exe_state, 9)
		p._ground_animation_begin(Player.DT)
		p.script_in = Vector3(p.facing, 0, 0)
		p._ground_animation_update(); p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": facing input enters walk-start", p.exe_state, 2)
		p._exe_t = 1000.0
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": state time cannot finish walk-start", p.exe_state, 2)
		p._body.playing = false; p._turn_animation_end()
		if p.def.key == "Alucard":
			th.check_eq(label + ": first walk-start completion keeps state 2", p._turn_request, 0)
			p._ground_animation_begin(Player.DT)
			th.check_eq(label + ": second walk-start phase selects DLL 0a", p._last_dll_anim_id, 0xa)
			p._body.playing = false; p._turn_animation_end()
		th.check_eq(label + ": walk-start completion queues walk-loop", p._turn_request, 3)
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": walk-loop uses DLL 0c", p._last_dll_anim_id, 0xc)
		p.script_in = Vector3.ZERO; p._ground_animation_update()
		th.check_eq(label + ": releasing movement queues walk-stop", p._turn_request, 4)
		p._ground_animation_begin(Player.DT)
		th.check_eq(label + ": walk-stop uses DLL 0d", p._last_dll_anim_id, 0xd)
		p._body.playing = false; p._turn_animation_end()
		th.check_eq(label + ": walk-stop completion queues idle", p._turn_request, 1)
		p.queue_free(); await process_frame
	th.finish()
