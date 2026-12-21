# Headless test: godot --headless --path godot --script res://tests/enemies/mum_ribbon_test.gd   (docs/enemies/mum.md "Ribbon shot", roadmap M4)
# MumRibbon from the exe (0x824ec878 / 0x824ed238 / 0x824ed9c8): aim modes, v0 = dir x 80, out 0.2 s (s = u (2 - u)), return 0.15 s (s = 1 - u^2),
# status 1 / 2 / gone (3), 9 hit points of +-0.4 px, flags 0x40000042, not breakable, frees itself; the Mummy attack waits on the status.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	SePlayer.enabled = false
	th.check("aim: far -> 1", MumRibbon.aim_mode_for(Vector2(400, 0)) == 1)
	th.check("aim: 100 px away, 80 px above -> 0", MumRibbon.aim_mode_for(Vector2(100, -80)) == 0)
	th.check("aim: 100 px away, 20 px above -> 1", MumRibbon.aim_mode_for(Vector2(100, -20)) == 1)
	th.check("aim: level / below -> 2", MumRibbon.aim_mode_for(Vector2(100, 10)) == 2)
	var tex := load("res://assets/enemies/mum/frames/025.png") as Texture2D
	var r := MumRibbon.make(Vector2(500, 300), 1, true, 15.0, tex, null)
	root.add_child(r)
	th.check("flags 0x40000042, ATK 15, harmful, v0 = (-cos 0.25 x 80, -sin 0.25 x 80)", r.flags == 0x40000042 and r.atk == 15.0 and r.harmful and absf(r.v0.x + cos(0.25) * 80.0) < 0.01 and absf(r.v0.y + sin(0.25) * 80.0) < 0.01, str(r.v0))
	th.check("not breakable (no hit response)", not r.has_method("take_player_hit"))
	th.check("no hit points before the first update", r.hit_rects().is_empty())
	await physics_frame
	await physics_frame
	th.check("9 hit points of 0.8 px after the first update", r.hit_rects().size() == 9 and absf(r.hit_rects()[0].size.x - 0.8) < 0.001, str(r.hit_rects().size()))
	var st1 := -1.0
	var t := 0.0
	while r.status == 0 and t < 1.0:
		await physics_frame
		t += DT
	st1 = t
	th.check("status 1 after ~0.2 s (t > 0.2 from 0.02)", r.status == 1 and st1 > 0.15 and st1 < 0.25, str(st1))
	var reach := r.e.x
	th.check("end at 80 px out at the turn (s = 1): x = 500 - 77.5 - 24.2", absf(reach - 398.3) < 1.0, str(r.e))
	t = 0.0
	while r.status == 1 and t < 1.0:
		await physics_frame
		t += DT
	th.check("status 2 after ~0.15 s", r.status == 2 and t > 0.1 and t < 0.2, str(t))
	await physics_frame
	await physics_frame
	await physics_frame
	th.check("freed after the return", not is_instance_valid(r) or r.dead)
	th.finish()
