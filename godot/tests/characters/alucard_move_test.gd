# Headless test: godot --headless --path godot --script res://tests/characters/alucard_move_test.gd
# Roadmap M2/05: the shared Player runs Alucard (CharacterDef alucard.tres): walk, jump, double jump, slide, back-dash use the shared core values
# (CHARACTER_PHYSICS.md) and Alucard's sprite set through his anim table 0x83002260 (CHARACTERS.md "Anim id map"). Prints PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player

func _init() -> void:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3   # solid floor row
	var d: CharacterDef = load("res://characters/alucard/alucard.tres")
	th.check_eq("Alucard dive kick voice", d.dive_kick_voice, 3)
	th.check_eq("Fuma dive kick is silent", CharacterRegistry.kit(11).player_def().dive_kick_voice, 0)
	p = Player.new()
	p.def = d
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	await physics_frame
	th.check_near("Alucard sprite set loaded (86 anims)", p.spr.sprite_frames.get_animation_names().size(), 86, 0)
	th.check_near("stats from player_default (HP 300, MP 100)", p.max_hp + p.max_mp, 400, 0)
	th.check_near("idle plays OPD 0 TACHI_HIROI", 1.0 if p.spr.animation == "a000" else 0.0, 1.0, 0)
	# walk: 90 px/s, anim id 0xc -> OPD 9 ARUKI_ROOP
	var x0 := p.fx
	p.script_in = Vector3(1, 0, 0)
	for i in 30: await physics_frame
	th.check_near("walk speed 90 px/s", (p.fx - x0) / 30.0 * 60.0, 90.0, 0.5)
	# 83014de8: first completion selects DLL0a within state2;
	# only the second completion queues state3. Wait for both phases.
	for i in 200:
		if p.exe_state == 3: break
		await physics_frame
	th.check_near("walk anim OPD 9 ARUKI_ROOP", 1.0 if p.spr.animation == "a009" else 0.0, 1.0, 0)
	p.script_in = Vector3.ZERO
	for i in 40: await physics_frame
	# jump: vy -290 at the press, anim id 0x1c -> OPD 15 JUMP_UE1
	p.script_in = Vector3(0, 1, 0); await physics_frame
	th.check_near("jump vy (after one frame of gravity)", p.vel.y, -290.0 + 580.0 / 60.0, 0.5)
	th.check_near("jump anim OPD 15 JUMP_UE1", 1.0 if p.spr.animation == "a015" else 0.0, 1.0, 0)
	for i in 10: await physics_frame
	# double jump: release then press in the air -> state 0xc, vy -203, anim id 0x20 -> OPD 31 NIDAN_JUMP
	p.script_in = Vector3.ZERO; await physics_frame
	p.script_in = Vector3(0, 1, 0); await physics_frame
	th.check_near("double jump used", 1.0 if p.air_jump_used else 0.0, 1.0, 0)
	th.check_near("double jump anim OPD 31 NIDAN_JUMP", 1.0 if p.spr.animation == "a031" else 0.0, 1.0, 0)
	th.check_near("double jump vy -203 (held)", p.vel.y, -203.0 + 580.0 / 60.0, 0.5)
	var f := 0
	while not p.on_ground and f < 300:
		await physics_frame; f += 1
	p.script_in = Vector3.ZERO
	for i in 60: await physics_frame
	th.check_near("landed, air jump restored", 1.0 if p.on_ground and not p.air_jump_used else 0.0, 1.0, 0)
	# slide: crouch + jump, 270 px/s, anim id 0x17 -> OPD 61 WOLF_SLY
	p.script_in = Vector3(0, 0, 1); await physics_frame
	p.script_in = Vector3(0, 1, 1); await physics_frame
	th.check_near("slide entry 270 px/s", p.slide_vx, 270.0 * p.facing, 0.01)
	th.check_near("slide anim OPD 61 WOLF_SLY", 1.0 if p.spr.animation == "a061" else 0.0, 1.0, 0)
	p.script_in = Vector3.ZERO
	for i in 60: await physics_frame
	# back-dash: -270 px/s, 45 px, anim id 0x2a -> OPD 10
	var xb := p.fx
	p.script_dash = true; await physics_frame
	th.check_near("back-dash speed -270 (after one brake step)", p.dash_vx, -(270.0 - 810.0 / 60.0) * p.facing, 0.5)
	th.check_near("back-dash anim OPD 10 (id 0x2a)", 1.0 if p.spr.animation == "a010" else 0.0, 1.0, 0)
	p.script_dash = false
	for i in 40: await physics_frame
	th.check_near("back-dash distance 45 px", absf(p.fx - xb), 45.0, 3.0)
	th.finish()

