# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/swing_flight_brake_test.gd
# JU-S1 (docs/attacks/art/magnet-swing.md): after a swing launch, holding a direction with |vx| at or below the walk speed also ends the brake (Julius 0x832e33f0, Shanoa 0x83252b28),
# so the flight settles at exactly the walk speed.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	for id in [4, 6]:
		var h := StageHit.new()
		h.w = 200
		h.h = 200
		h.data.resize(200 * 200 * 2)
		var kit := CharacterRegistry.kit(id)
		var p := Player.new()
		p.def = kit.player_def()
		p.hit = h
		p.use_script = true
		p.fx = 800
		p.fy = 400
		p.position = Vector2(800, 400)
		root.add_child(p)
		kit.build(p, null, SaveData.new())
		p.set_physics_process(false)
		await physics_frame
		var s: Variant = (p.attack as JuliusAttack).swing if id == 4 else p.skill
		th.check("%s: swing found" % p.def.key, s is JuliusSwing or s is ShanoaMagnes, str(s))
		s.phase = s.Phase.FLIGHT
		s.vx = 150.0
		s.vy = -100.0
		s.ax = -45.0
		s.steer_free = false
		s.script_right = true
		var seen := []
		for i in 100:
			s._flight(1.0 / 60.0)
			if s.phase != s.Phase.FLIGHT:
				break
			if s.steer_free:
				seen.append(s.vx)
		th.check("%s: held right, vx settles at exactly the walk speed" % p.def.key, seen.size() > 5 and seen.slice(1).all(func(v: float) -> bool: return is_equal_approx(v, p.walk_speed())), str(seen.slice(0, 4)))
		p.free()
	th.finish()
