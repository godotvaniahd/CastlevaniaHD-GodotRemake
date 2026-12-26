# Constants that had been taken from the NEIGHBOUR of the real vector constant (our decompile text named 96 functions' constants half a quad too low; docs/GHIDRA.md "Vector constants
# named one half-quad too low"). The values here are read from the addresses the code itself builds (lis + addi).
extends SceneTree
var th := TestHarness.new(self)
const TABLE := [
	["enemies/skeleton/enemy_bone.gd", "DEFLECT_SPEED", 400.0, "0x8249e568 -> 0x821f8ea0"],
	["enemies/brauner/brauner_stone.gd", "KNOCK", 300.0, "0x824aa6a8 -> 0x821f8d70"],
	["enemies/brauner/enemy_brauner.gd", "INK_DY", -70.0, "0x8226e780 -> 0x821f93f0"],
	["enemies/mum/mum_ribbon.gd", "BOX", 2.0, "0x824ee058 -> 0x821f8940"],
	["enemies/specter/specter_lantern.gd", "SOUL_OFFSET", Vector2(16, -12), "0x824f4680 -> 0x821f8a00"],
	["enemies/buer/enemy_buer.gd", "TILT_K", 0.25 / 120.0, "0x822cb3d0 -> 0x821f8bb0 / 0x821f8eb0"],
	["enemies/harpy/enemy_harpy.gd", "FLAP_OFF", 30.0, "0x822d3590 -> 0x821f8c30 (the second test, -40 at 0x821f8e80, always holds then)"],
	["enemies/yorick/enemy_yorick.gd", "PICKUP", Vector2(0, 20), "0x82356ae0 -> 0x821f8990"],
	["enemies/yorick/enemy_yorick.gd", "SPAWN_AT", Vector2(-15, 20), "0x82355b48 -> 0x821f8990"],
	["enemies/yorick/enemy_yorick.gd", "BLIND_PROBE", 10.0, "0x82356ae0 -> 0x821f89d0"],
	["enemies/gurkha_master/enemy_gurkha_master.gd", "HAND_PROBE", 10.0, "0x82365880 / 0x82366ca8 -> 0x821f89d0"],
	["enemies/death/death_late_states.gd", "THROWN_PUSH", 2.0, "0x822c38d0 -> 0x821f8940"],
	["enemies/puppet/puppet_switch.gd", "SPARKLE_K", 0.8, "0x822b3218 -> 0x821f8c10"],
	["characters/soma/attacks/souls/soma_soul_gurkha.gd", "PROBE", 10.0, "0x825286f0 -> 0x821f89d0"],
	["characters/soma/attacks/souls/soma_soul_gergoth.gd", "DASH_ACC", 90.0, "0x824b7500 -> 0x821f9330"],
	["characters/alucard/attacks/arts/daybreak_shot.gd", "ARROW_PROBE", 7.0, "0x8255c990 -> 0x821f8b80"],
	["characters/alucard/attacks/arts/heavens_sword_art.gd", "PROBE", 20.0, "0x825647d8 -> 0x821f8990"],
	["characters/alucard/attacks/arts/heavens_sword_art.gd", "ROOM_AHEAD", 100.0, "0x82565760 -> 0x821f8f10"],
	["characters/alucard/attacks/arts/moon_rod_art.gd", "PROBE", 25.0, "0x8256d3c0 -> 0x821f89c0"],
	["characters/alucard/attacks/arts/shotel_art.gd", "PROBE", 10.0, "0x82574c10 / 0x82575520 -> 0x821f89d0"],
]

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for r: Array in TABLE:
		var c: Dictionary = (load("res://" + r[0]) as Script).get_script_constant_map()
		var v = c.get(r[1])
		th.check("%s %s = %s (%s)" % [str(r[0]).get_file(), r[1], r[2], r[3]], v != null and (v.is_equal_approx(r[2]) if r[2] is Vector2 else is_equal_approx(float(v), r[2])), str(v))
	var w := Node2D.new()
	root.add_child(w)
	var m := MumRibbon.make(Vector2(500, 300), 1, false, 15.0, null, null)
	w.add_child(m)
	m.set_physics_process(false)
	m._physics_process(1.0 / 60.0)
	th.check("bandage: nine 4 x 4 px boxes", m.hit_rects().size() == 9 and m.hit_rects()[0].size.is_equal_approx(Vector2(4, 4)), str(m.hit_rects()[0]))
	var h := EnemyHarpy.new()
	th.check("harpy: the flap latch has one line, home y - 30", h.flap_latch(100.0, 131.0) == false and h.flap_latch(100.0, 130.0) and h.flap_latch(104.0, 131.0))
	h.free()
	th.finish()
