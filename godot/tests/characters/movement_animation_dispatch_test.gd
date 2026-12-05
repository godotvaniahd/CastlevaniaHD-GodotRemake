# Original state 0x13 completion -> state 8, driven by each character's clip.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	GameInput.setup()
	for cid in CharacterRegistry.KITS:
		var h := StageHit.new()
		h.w = 60; h.h = 40; h.data.resize(h.w * h.h * 2)
		for tx in h.w: h.set_grid_type(tx, 30, 3)
		var p := Player.new()
		p.process_mode = Node.PROCESS_MODE_DISABLED
		p.def = CharacterRegistry.kit(cid).player_def()
		p.use_script = true; p.hit = h; p.on_ground = true
		p.position = Vector2(480, 480); p.fx = 480; p.fy = 480
		root.add_child(p); await process_frame
		var label := p.def.key
		p._set_land(0x13, 0.0)
		p._physics_process(Player.DT)
		th.check_eq(label + ": hard landing selects its DLL clip", p._last_dll_anim_id, 0x26)
		p.spr.speed_scale = 0.0
		for i in 60: p._physics_process(Player.DT)
		th.check_eq(label + ": paused hard landing cannot expire on Soma timer", p.land, 0x13)
		p.spr.speed_scale = 1.0
		var count := 0
		while p._movement_end_request.x == 0 and count < 180:
			p._physics_process(Player.DT); count += 1
		th.check(label + ": authored landing completion queues crouch", count < 180 and p._movement_end_request == Vector2i(0x13, 8))
		th.check_eq(label + ": queued completion keeps landing active this update", p.land, 0x13)
		p._physics_process(Player.DT)
		th.check_eq(label + ": next update enters crouch state", p.exe_state, 8)
		th.check_eq(label + ": landing is released by state transition", p.land, 0)
		p._play_slide_anim()
		th.check(label + ": flat slide uses a non-looping authored clip", not p.spr.sprite_frames.get_animation_loop(p.spr.animation))
		p.queue_free(); await process_frame
	th.finish()
