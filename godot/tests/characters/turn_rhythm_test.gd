extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await process_frame
	for cid in CharacterRegistry.KITS:
		await _run(cid)
	th.finish()

func _run(cid: int) -> void:
	var h := StageHit.new()
	h.w = 80; h.h = 40; h.data.resize(h.w * h.h * 2)
	for tx in h.w: h.set_grid_type(tx, 30, 3)
	var kit := CharacterRegistry.kit(cid)
	var p := Player.new()
	p.def = kit.player_def(); p.hit = h; p.use_script = true
	root.add_child(p); kit.build(p, null, SaveData.new())
	p.set_physics_process(false)
	await process_frame
	_priority_checks(p)
	await _completion_checks(p)
	for interval in [1, 2, 3, 4, 6, 8, 10, 12, 16, 20, 24, 26, 28, 32]:
		p.fx = 640.0; p.fy = 480.0; p.position = Vector2(640, 480)
		p.on_ground = true; p.facing = 1; p.turn_t = 0.0; p._turn_request = 0
		p.exe_state = 1; p.walk_dir = 0; p.moving = false; p.cur_anim = ""
		p.script_in = Vector3.ZERO
		for tick in 60: p._physics_process(Player.DT)
		var stuck := 0
		var held := 0
		var longest_hold := 0
		var changes := 0
		var last_frame := -1
		for tick in 240:
			p.script_in = Vector3(-1 if int(tick / interval) % 2 == 0 else 1, 0, 0)
			p._physics_process(Player.DT)
			if p.spr.frame != last_frame: changes += 1
			last_frame = p.spr.frame
			if p.turn_t > 0.0 and p._turn_request == 0 and not p._body.playing and p.spr.animation == "a%03d" % p.def.opd_of(0x11): stuck += 1
			held = held + 1 if not p._body.playing and p.spr.animation == "a%03d" % p.def.opd_of(0x11) else 0
			longest_hold = maxi(longest_hold, held)
		print("RHYTHM ", p.def.key, " interval=", interval, " stuck_ticks=", stuck, " frame_changes=", changes)
		th.check(p.def.key + " interval %d: completed turn dispatches or preserves a queued input" % interval, stuck == 0)
		if interval >= 2:   # There is an update without a new reversal request: end handler must be allowed through.
			th.check(p.def.key + " interval %d: no sustained finished-pose freeze" % interval, longest_hold <= 2)
	if p.def.key == "Soma":
		_neutral_checks(p)
	p.queue_free()
	await process_frame


func _completion_checks(p: Player) -> void:
	for release in [false, true]:
		p.fx = 640.0; p.fy = 480.0; p.position = Vector2(640, 480)
		p.on_ground = true; p.facing = 1; p.turn_t = 0.0; p._turn_request = 0
		p.exe_state = 1; p.walk_dir = 0; p.moving = false; p.cur_anim = ""
		p.script_in = Vector3.ZERO
		for tick in 60: p._physics_process(Player.DT)
		p.script_in = Vector3(-1, 0, 0)
		p._physics_process(Player.DT); p._physics_process(Player.DT)
		var length := int(ceil(p._dll_len(0x11) / Player.DT))
		var first_end := -1
		var end_state := -1
		for tick in range(length + 4):
			if release: p.script_in = Vector3.ZERO
			p._physics_process(Player.DT)
			if p.turn_t == 0.0:
				first_end = tick; end_state = p.exe_state; break
		th.check(p.def.key + ": turn completes on its own animation length", first_end >= 0 and first_end <= length + 1)
		th.check_eq(p.def.key + (": released turn enters idle" if release else ": held turn enters walk loop directly"), end_state, 1 if release else 3)

# Stick reversals pass through neutral; compare these with direct digital alternation.
func _neutral_checks(p: Player) -> void:
	for hold_ticks in [1, 2, 4, 6, 8, 12, 20, 28]:
		for gap_ticks in [1, 2, 4, 8]:
			p.fx = 640.0; p.fy = 480.0; p.position = Vector2(640, 480)
			p.on_ground = true; p.facing = 1; p.turn_t = 0.0; p._turn_request = 0
			p.exe_state = 1; p.walk_dir = 0; p.moving = false; p.cur_anim = ""
			p.script_in = Vector3.ZERO
			for tick in 60: p._physics_process(Player.DT)
			var stuck := 0
			for tick in 240:
				var cycle: int = hold_ticks + gap_ticks
				var direction := (-1 if int(tick / cycle) % 2 == 0 else 1) if tick % cycle < hold_ticks else 0
				p.script_in = Vector3(direction, 0, 0)
				p._physics_process(Player.DT)
				if p.turn_t > 0.0 and p._turn_request == 0 and not p._body.playing and p.spr.animation == "a%03d" % p.def.opd_of(0x11): stuck += 1
			th.check("Soma hold %d / neutral %d: completed turn dispatches or preserves a queued input" % [hold_ticks, gap_ticks], stuck == 0)


# Mirror the verified queue/Enter/Update/completion order, including the boundary
# where a reversal and a finished animation coincide (patched dllSoma 0x830af760).
func _priority_checks(p: Player) -> void:
	p.fx = 640.0; p.fy = 480.0; p.position = Vector2(640, 480)
	p.on_ground = true; p.facing = 1; p.turn_t = 0.0; p._turn_request = 0
	p.exe_state = 1; p.walk_dir = 0; p.moving = false; p.cur_anim = ""
	p.script_in = Vector3.ZERO
	for tick in 60: p._physics_process(Player.DT)
	p.script_in = Vector3(-1, 0, 0)
	p._physics_process(Player.DT)
	th.check_eq(p.def.key + ": reversal queues state 5", p._turn_request, 5)
	th.check_eq(p.def.key + ": request has not entered or flipped facing", p.facing, 1)
	p._physics_process(Player.DT)
	th.check_eq(p.def.key + ": next update enters turn", p.exe_state, 5)
	th.check_eq(p.def.key + ": turn Enter flips facing", p.facing, -1)
	var n := p.spr.animation
	p._body._pending = false
	p.spr.set_frame_and_progress(p.spr.sprite_frames.get_frame_count(n) - 1, 1.0)
	p._body.playing = false
	p.script_in = Vector3(1, 0, 0)
	p._physics_process(Player.DT)
	th.check_eq(p.def.key + ": pending reversal beats animation completion", p._turn_request, 5)
	p._physics_process(Player.DT)
	th.check_near(p.def.key + ": state re-entry resets state time, not animation time", p._exe_t, 0.0)
	th.check_eq(p.def.key + ": same-id turn re-entry keeps finished clock", p.spr.animation, n)
	th.check(p.def.key + ": re-entry does not force a clock restart", not p._body.playing)
	th.check_eq(p.def.key + ": unobstructed completion queues walk loop", p._turn_request, 3)
	p._physics_process(Player.DT)
	th.check_eq(p.def.key + ": following update consumes walk request", p.exe_state, 3)
