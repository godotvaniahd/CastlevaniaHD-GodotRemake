# Headless test: godot --headless --path godot --script res://tests/characters/landing_test.gd
# Landing states 0x11..0x14 (PLAYER_AUDIT.md rows 20, 21, 30, 35; roadmap M1/64). Prints PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const Rumble := preload("res://input/rumble.gd")
var p: Player

func _init() -> void:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = CharacterRegistry.kit(CharacterRegistry.SOMA).player_def()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	await physics_frame
	# vy at touch-down = sqrt(2 * 580 * drop)
	th.check_near("20 px drop -> 0x11", await _drop(20), 0x11, 0)
	th.check_near("60 px drop -> 0x12", await _drop(60), 0x12, 0)
	th.check_near("light landing zeroes vx", p.land_vx, 0.0, 0.0)
	th.check_near("200 px drop -> 0x13", await _drop(200), 0x13, 0)
	th.check_near("hard landing low hurt box", p.body_rect().size.y, Player.LOW_BOX.size.y, 0.0)
	var x0 := p.position.x
	p.script_in = Vector3(1, 0, 0)
	var n := 1
	while p.land == 0x13 and n < 90:
		await physics_frame; n += 1
	th.check_near("0x13 lock 21 ticks", n, 21, 1)
	th.check_near("0x13: no walk during the lock", p.position.x - x0, 0.0, 1.0)
	p.script_in = Vector3.ZERO; await physics_frame
	# 0x13 allows a jump
	await _drop(200)
	p.script_in = Vector3(0, 1, 0); await physics_frame; await physics_frame
	th.check_near("0x13 accepts jump", 0.0 if p.on_ground else 1.0, 1.0, 0.0)
	await _rest()
	# dive kick: long kick with vx 260 -> 0x14, skid 260^2 / (2 * 960) = 35.2 px, lock 36 ticks, no jump
	th.check_near("long kick -> 0x14", await _kick(100), 0x14, 0)
	x0 = p.position.x
	p.script_in = Vector3(0, 1, 0)
	n = 1
	while p.land == 0x14 and n < 90:
		await physics_frame; n += 1
	th.check_near("0x14 lock 36 ticks", n, 36, 1)
	th.check_near("0x14 skid (brake 960)", p.position.x - x0, 260.0 * 260.0 / (2.0 * 960.0), 5.0)
	th.check_near("0x14 refuses jump", 1.0 if p.on_ground else 0.0, 1.0, 0.0)
	p.script_in = Vector3.ZERO; await physics_frame
	th.check_near("short kick (< 0.1 s) -> 0x11", await _kick(20), 0x11, 0)
	th.check_near("kick 0.1..0.15 s -> 0x12", await _kick(55), 0x12, 0)
	# knockback hop (type 5, 128 px/s away): lands in 0x13 keeping vx, skid 128^2 / 960 = 17.1 px
	await _rest()
	p.facing = 1
	var kx := p.position.x
	p.knockback(5)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	th.check_near("knockback lands in 0x13", p.land, 0x13, 0)
	var lx := p.position.x
	for i in 60: await physics_frame
	th.check_near("knockback landing skid (brake 480)", lx - p.position.x, 128.0 * 128.0 / 960.0, 2.0)
	th.check_near("hop distance before the skid", kx - lx, 128.0 * 2.0 * 128.0 / Player.GRAVITY, 4.0)
	# state -> anim (Phase C): fall 0x22 = p_soma 9, hard landing 0x26 = 13, turn 0x11 = 3
	await _rest()
	p.land = 0
	p.fy = FLOOR - 200; p.on_ground = false; p.vel = Vector2.ZERO
	p._air(Player.Air.FALL)
	await physics_frame
	th.check_near("fall anim p_soma 9", int(p.cur_anim.substr(1)), 9, 0)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	th.check_near("hard landing anim p_soma 13", int(p.cur_anim.substr(1)), 13, 0)
	await _rest()
	for i in 30: await physics_frame
	p.facing = 1
	p.script_in = Vector3(-1, 0, 0); await physics_frame
	p.script_in = Vector3.ZERO; await physics_frame
	th.check_near("turn anim p_soma 3", int(p.cur_anim.substr(1)), 3, 0)
	for i in 30: await physics_frame
	th.check_near("turn anim ends (26 ticks)", int(p.cur_anim.substr(1)), 0, 0)
	p.script_in = Vector3(1, 1, 0); await physics_frame; await physics_frame
	th.check_near("walking jump anim p_soma 8", int(p.cur_anim.substr(1)), 8, 0)
	await _rest()
	p.script_in = Vector3(0, 1, 0); await physics_frame; await physics_frame
	th.check_near("vertical jump anim p_soma 11", int(p.cur_anim.substr(1)), 11, 0)
	await _rest()
	await _rumble_checks()
	th.finish()

# MN-controller-settings-10: strength 2 = (constant 0.4, 0.15 s) per motor on the local 0x13 landing only (host 0x824480dc)
func _rumble_checks() -> void:
	var s := SaveData.new()
	Controls.set_vibration(s, true)
	SaveData._current = s
	await _rest()
	Rumble.clear()
	th.check_near("rumble: 200 px fall -> 0x13", await _drop(200), 0x13, 0)
	var q: Array = Rumble.queue().entries
	th.check_eq("0x13 queues strength 2 on both motors", q.map(func(e): return [e.motor, e.shape, e.amp, e.duration]), [[0, 0, 0.4, 0.15], [1, 0, 0.4, 0.15]])
	await _rest()
	Rumble.clear()
	await _drop(60)
	th.check_eq("0x12 queues none", Rumble.queue().entries.size(), 0)
	await _rest()
	Rumble.clear()
	th.check_near("angled long kick -> 0x14", await _kick(100), 0x14, 0)
	th.check_eq("0x14 queues none", Rumble.queue().entries.size(), 0)
	await _rest()
	Rumble.clear()
	p.kick_vx = 0.0
	p.land = 0
	p.fy = FLOOR - 100; p.on_ground = false
	p.vel = Vector2(0, Player.KICK_VY); p.gravity = 0.0
	p._air(Player.Air.KICK)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	th.check_near("straight long kick -> 0x13", p.land, 0x13, 0)
	th.check_eq("straight kick 0x13 queues strength 2", Rumble.queue().entries.size(), 2)
	await _rest()
	Rumble.clear()
	p.water = true
	p._land(500.0)
	th.check_eq("0x13 in water queues none", [p.land, Rumble.queue().entries.size()], [0x13, 0])
	p.water = false
	await _rest()
	Rumble.clear()
	p.facing = 1
	p.knockback(5)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	th.check_near("hop landing is 0x13", p.land, 0x13, 0)
	th.check_eq("hop landing queues none", Rumble.queue().entries.size(), 0)
	await _rest()
	SaveData._current = null
	# diffusionFloor strength 3: the ground jump from idle requests 0xb for exactly one tick
	p.script_in = Vector3(0, 1, 0)
	var seen := []
	for i in 4:
		await physics_frame
		seen.append(p.exe_req_state)
	th.check_eq("jump from idle: request 0xb for one tick", seen.count(0xb), 1)
	await _rest()

func _drop(h: int) -> int:   # fall from rest h px above the floor; returns the landing state
	p.script_in = Vector3.ZERO
	p.land = 0
	p.fy = FLOOR - h; p.on_ground = false; p.vel = Vector2.ZERO
	p._air(Player.Air.FALL)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	return p.land

func _kick(h: int) -> int:   # dive kick (vy 450, vx 260) from h px above the floor
	p.script_in = Vector3.ZERO
	p.land = 0
	p.fy = FLOOR - h; p.on_ground = false
	p.vel = Vector2(0, Player.KICK_VY); p.kick_vx = Player.KICK_VX; p.gravity = 0.0
	p._air(Player.Air.KICK)
	for i in 120:
		await physics_frame
		if p.on_ground: break
	return p.land

func _rest() -> void:
	p.script_in = Vector3.ZERO
	for i in 240:
		await physics_frame
		if p.on_ground and p.land == 0 and p.exe_state == 1: break
	await physics_frame

