# Headless test: godot --headless --path godot --script res://tests/characters/dive_kick_test.gd
# Dive kick = state 0x16, down + jump after the double jump (docs/roadmap/M1/35-Soma-Dive-Kick.md, FACTS "Dive kick"). Prints PASS/FAIL per check.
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
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	await physics_frame
	# 1. normal diagonal kick entry: vx +-260 / vy 450, no gravity while kicking
	await _to_double_jumped()
	var x0 := p.fx
	var y0 := p.fy
	p.script_in = Vector3(1, 1, 1); await physics_frame
	th.check_near("kick state entered (0x16)", 1.0 if p.air == Player.Air.KICK else 0.0, 1.0, 0.0)
	th.check_near("diagonal kick vertical speed", p.vel.y, 450.0, 0.01)
	th.check_near("kick vx +260 (facing right)", p.kick_vx, 260.0, 0.01)
	th.check_near("kick first step 260 px/s", (p.fx - x0) * 60.0, 260.0, 0.01)
	th.check_near("kick first downward step 450 px/s", (p.fy - y0) * 60.0, 450.0, 0.01)
	p.script_in = Vector3.ZERO
	for i in 5: await physics_frame   # the kick starts ~5 px below the apex+double-jump height; 5 frames stay airborne
	th.check_near("no gravity while kicking", p.vel.y, 450.0, 0.01)
	th.check_near("kick still in the air after 5 frames", 1.0 if p.air == Player.Air.KICK else 0.0, 1.0, 0.0)
	await _rest()
	# 2. kick straight down: vx 0
	await _to_double_jumped()
	p.script_in = Vector3(0, 1, 1); await physics_frame
	th.check_near("kick vx 0 with no direction", p.kick_vx, 0.0, 0.01)
	th.check_near("kick straight down: vy 450", p.vel.y, 450.0, 0.01)
	await _rest()
	# 3. kick to the left: vx -260
	await _to_double_jumped()
	p.script_in = Vector3(-1, 1, 1); await physics_frame
	th.check_near("kick vx -260 (left)", p.kick_vx, -260.0, 0.01)
	th.check_near("left kick downward speed 450", p.vel.y, 450.0, 0.01)
	await _rest()
	# 4. hit: bounce vy -300 (after the gravity step of that frame: -300 + 580/60), no double jump, rise not cut
	await _to_double_jumped()
	p.script_in = Vector3(1, 1, 1); await physics_frame
	p.script_in = Vector3.ZERO
	for i in 5: await physics_frame
	p.kick_hit(); await physics_frame
	th.check_near("kick hit -> bounce vy -300 (+1 frame gravity)", p.vel.y, -300.0 + 580.0 / 60.0, 0.5)
	th.check_near("bounce -> rise state 0xb", 1.0 if p.air == Player.Air.RISE else 0.0, 1.0, 0.0)
	th.check_near("bounce: kick vx gone", p.kick_vx, 0.0, 0.01)
	th.check_near("bounce clears the double-jump flag (V capture)", 1.0 if not p.air_jump_used else 0.0, 1.0, 0.0)
	p.script_in = Vector3.ZERO
	var cut := false
	for i in 11:
		await physics_frame
		if p.air == Player.Air.CUT: cut = true
	th.check_near("bounce rise not cut when jump released early", 1.0 if cut else 0.0, 0.0, 0.0)
	th.check_near("bounce rise velocity (not capped at -50)", p.vel.y, -300.0 + 580.0 * 12.0 / 60.0, 0.5)   # bounce frame + 11
	# 5. after the bounce the next jump press double-jumps (flag cleared), then down + jump kicks again
	p.script_in = Vector3(0, 1, 0); await physics_frame
	th.check_near("bounce: jump press double-jumps (0xc)", 1.0 if p.air == Player.Air.DOUBLE and p.air_jump_used else 0.0, 1.0, 0.0)
	p.script_in = Vector3.ZERO
	for i in 5: await physics_frame
	p.script_in = Vector3(1, 1, 1); await physics_frame
	th.check_near("kick again after bounce + double jump", 1.0 if p.air == Player.Air.KICK else 0.0, 1.0, 0.0)
	await _rest()
	# 6. landing by kick time: short kick lands 0x11 (< 0.1 s), 0x12 (< 0.15 s), longer lands 0x13 / 0x14 by vx
	await _kick_from_height(30.0)
	th.check_near("kick landing 0x11 (4 frames, < 0.1 s)", p.land, 0x11, 0.0)
	await _rest()
	await _kick_from_height(60.0)
	th.check_near("kick landing 0x12 (8 frames, 0.1..0.15 s)", p.land, 0x12, 0.0)
	await _rest()
	await _kick_from_height(120.0)
	th.check_near("kick landing 0x14 (16 frames, >= 0.15 s, |vx| 260 > 135)", p.land, 0x14, 0.0)
	await _rest()
	await _rest()
	SkeletonForm.become(p)
	p.script_up = true
	for tick in 5:
		await physics_frame
	th.check("skeleton rejects the look-up pose", not p.look_up and p._ground_anim_state != 0x21)
	p.script_up = false
	for tick in 4:
		await physics_frame
	var before_dash := p.fx
	p.script_dash = true
	for tick in 3:
		await physics_frame
	th.check("skeleton refuses back-dash without displacement", p.dash_t < 0.0 and p.fx == before_dash)
	p.script_dash = false
	await _to_double_jumped()
	th.check_eq("skeleton double jump uses the skeleton jump frames", p.spr.animation, &"a006")
	th.check("skeleton reached double jump", p.air_jump_used and not p.on_ground)
	p.script_in = Vector3(1, 1, 1)
	await physics_frame
	p.script_in = Vector3.ZERO
	th.check("skeleton rejects down+jump without starting the kick", p.air != Player.Air.KICK and p.vel.y < 0.0, str(p.air))
	await _rest()
	p.script_dash = true
	await physics_frame
	SkeletonForm.revive(p)
	await physics_frame
	th.check("revival does not manufacture a fresh dash press", p.dash_t < 0.0)
	p.script_dash = false
	p.script_up = true
	for tick in 5:
		await physics_frame
	th.check("revived player can look up", p.look_up)
	p.script_up = false
	for tick in 4:
		await physics_frame
	p.script_dash = true
	await physics_frame
	th.check("revived player can back-dash on a new press", p.dash_t >= 0.0)
	p.script_dash = false
	th.finish()

func _rest() -> void:   # release and wait until landed and the landing state is over
	p.script_in = Vector3.ZERO
	for i in 300:
		await physics_frame
		if p.on_ground and p.land == 0: break
	await physics_frame

func _rise_to_apex() -> void:   # full jump from the floor, release at the apex
	p.script_in = Vector3(0, 1, 0)
	for i in 120:
		await physics_frame
		if p.vel.y >= 0.0: break
	p.script_in = Vector3.ZERO; await physics_frame

func _to_double_jumped() -> void:   # jump, double jump at the apex, released: air, double jump used
	await _rest()
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	await physics_frame
	await _rise_to_apex()
	p.script_in = Vector3(0, 1, 0); await physics_frame   # double jump
	p.script_in = Vector3.ZERO; await physics_frame

func _kick_from_height(h: float) -> void:   # air, double jump used, floor h px below the feet; kick down, wait for landing
	await _rest()
	p.fx = 320.0; p.fy = FLOOR - h; p.on_ground = false
	p.air = Player.Air.FALL; p.air_jump_used = true
	await physics_frame
	p.script_in = Vector3(1, 1, 1); await physics_frame   # facing right: kick vx +260
	p.script_in = Vector3.ZERO
	for i in 120:
		await physics_frame
		if p.on_ground: break
