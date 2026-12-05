# Headless test: godot --headless --path godot --script res://tests/characters/jump_test.gd
# Jump states 0xb/0xc/0xe on a flat floor (docs/roadmap/M1/05, 06). Prints PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player

func _init() -> void:
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3   # solid floor row
	for tx in 8:
		h.data[(((FLOOR - 64) >> 4) * h.w + tx) * 2 + 1] = 0x21   # one-way platform, x 0..127, top y 416
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	await physics_frame
	# 1. full hold: apex from vy -290, g 580 (analytic 72.5 px; explicit Euler adds ~v*dt/2)
	var a := await _jump([], 120)
	th.check_near("full jump apex", a, 72.5, 4.0)
	await _rest()
	# 2. tap (held 1 frame): state 0xe caps vy at -50, gravity 630
	a = await _jump_hold(1, 60)
	th.check_near("tapped jump apex", a, 290.0 / 60.0 + 50.0 * 50.0 / (2.0 * 630.0), 3.0)
	await _rest()
	# 3. double jump at the apex of a full jump: +~45.7 px (vy -203 held 0.05 s, g 580)
	var top := await _rise_to_apex()
	var a2 := await _jump([], 90, true)
	th.check_near("double jump gain", top - a2, 203.0 * 0.05 + 203.0 * 203.0 / (2.0 * 580.0), 4.0)
	await _rest()
	# 4. a third press in the air does nothing (jump, double jump, then press again while airborne)
	await _rise_to_apex()
	p.script_in = Vector3(0, 1, 0); await physics_frame   # double jump
	p.script_in = Vector3.ZERO
	for i in 20: await physics_frame
	var before := p.vel.y
	p.script_in = Vector3(0, 1, 0); await physics_frame   # third press
	th.check_near("no third jump (airborne, vy not reset)", 1.0 if (not p.on_ground and p.vel.y > before) else 0.0, 1.0, 0.0)
	await _rest()
	# 5. after landing the double jump is available again
	th.check_near("reset on landing", 0.0 if p.air_jump_used else 1.0, 1.0, 0.0)
	# 6. slide: down + jump on solid floor, 270 px/s, -540 px/s^2, 0.6 s -> 67.5 px
	var x0 := p.position.x
	p.script_in = Vector3(0, 0, 1); await physics_frame   # crouch
	p.script_in = Vector3(0, 1, 1)
	var frames := 0
	await physics_frame
	while p.slide_t >= 0.0 and frames < 120:
		await physics_frame; frames += 1
	th.check_near("slide distance", abs(p.position.x - x0), 270.0 * 270.0 / (2.0 * 540.0), 5.0)
	th.check_near("slide time", (frames + 1) / 60.0, 0.6, 0.05)
	p.script_in = Vector3.ZERO
	await _rest()
	# 7. platform drop: down + jump on a one-way floor falls to the floor below
	p.fx = 64.0; p.fy = FLOOR - 64; p.on_ground = true
	p.script_in = Vector3.ZERO; await physics_frame
	th.check_near("stands on one-way", 1.0 if p.on_ground and int(p.position.y) == FLOOR - 64 else 0.0, 1.0, 0.0)
	p.script_in = Vector3(0, 0, 1); await physics_frame
	p.script_in = Vector3(0, 1, 1); await physics_frame
	p.script_in = Vector3.ZERO
	await _rest()
	th.check_near("dropped to the floor", p.position.y, FLOOR, 0.0)
	# 8. dive kick: before the double jump, down + jump in the air double jumps instead
	p.fx = 320.0; await physics_frame
	await _rise_to_apex()
	p.script_in = Vector3(0, 1, 1); await physics_frame
	th.check_near("down+jump before double jump = double jump", 1.0 if p.air == Player.Air.DOUBLE else 0.0, 1.0, 0.0)
	p.script_in = Vector3(0, 0, 1)
	for i in 30: await physics_frame
	p.script_in = Vector3(1, 1, 1); await physics_frame
	th.check_near("kick after double jump (state 0x16)", 1.0 if p.air == Player.Air.KICK else 0.0, 1.0, 0.0)
	await physics_frame
	th.check_near("normal diagonal kick vy 450", p.vel.y, 450.0, 0.01)
	th.check_near("kick vx", p.kick_vx, 260.0, 0.0)
	p.kick_hit(); await physics_frame
	th.check_near("kick hit bounce vy", p.vel.y, -300.0 + 580.0 / 60.0, 0.5)
	th.check_near("bounce clears the double-jump flag", 1.0 if not p.air_jump_used else 0.0, 1.0, 0.0)
	p.script_in = Vector3.ZERO
	await _rest()
	# 9. back-dash: 270 px/s backwards, brake 810, stops after 0.333 s = 45 px, state 0.4 s
	p.facing = 1
	var bx := p.position.x
	p.script_dash = true; await physics_frame
	p.script_dash = false
	var df := 1
	while p.dash_t >= 0.0 and df < 60:
		await physics_frame; df += 1
	th.check_near("back-dash distance (backwards)", bx - p.position.x, 270.0 * 270.0 / (2.0 * 810.0), 3.0)
	th.check_near("back-dash time", df / 60.0, 0.4, 0.04)
	th.check_near("back-dash keeps facing", p.facing, 1.0, 0.0)
	th.finish()

func _rest() -> void:   # release and wait until landed
	p.script_in = Vector3.ZERO
	for i in 240:
		await physics_frame
		if p.on_ground: break
	await physics_frame

func _jump(_x, frames: int, from_air := false) -> float:   # press and hold; returns apex y
	if not from_air:
		p.script_in = Vector3.ZERO; await physics_frame
	p.script_in = Vector3(0, 1, 0)
	var best := p.position.y
	for i in frames:
		await physics_frame
		best = min(best, p.position.y)
		if i > 2 and p.on_ground: break
	return FLOOR - best if not from_air else best

func _jump_hold(n: int, frames: int) -> float:
	p.script_in = Vector3.ZERO; await physics_frame
	p.script_in = Vector3(0, 1, 0)
	var best := p.position.y
	for i in frames:
		await physics_frame
		if i + 1 >= n: p.script_in = Vector3.ZERO
		best = min(best, p.position.y)
		if i > 2 and p.on_ground: break
	return FLOOR - best

func _rise_to_apex() -> float:   # full jump, stop at the apex (vy >= 0), release the button
	p.script_in = Vector3.ZERO; await physics_frame
	p.script_in = Vector3(0, 1, 0)
	for i in 120:
		await physics_frame
		if p.vel.y >= 0.0: break
	p.script_in = Vector3.ZERO; await physics_frame
	return p.position.y
