# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_speed_cap_test.gd
# DLC-CAP: the host shell update 0x82490310 limits every DLL shot to 600 px/s after the DLL update (flag DLL vt+0x544 = +0x2f5, set to 1 in every ctor;
# v2 > 360000 -> v = unit(v) x 600). The move of a frame uses the previous update's v, so a faster launch gets one frame at full speed.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	# Slogra soul: (700, -200), gravity 1280
	var s := SomaSoulSlogra.new()
	s.self_step = false
	root.add_child(s)
	s.setup_soul(1, 1, 10.0)
	s.place(Vector2.ZERO)
	var p0 := s.position
	s.step(DT)
	th.check("Slogra soul: the first frame moves by the launch velocity", s.position.is_equal_approx(p0 + Vector2(700, -200) * DT), str(s.position - p0))
	th.check("Slogra soul: 600 px/s after the first update", absf(s.vel.length() - 600.0) < 0.01, str(s.vel.length()))
	var top := 0.0
	for i in 60:
		s.step(DT)
		top = maxf(top, s.vel.length())
	th.check("Slogra soul: never above 600 px/s in 1 s", top <= 600.01, str(top))
	# falling shots of the three families
	var ax := BelmontRetroAxe.new()
	_fall("R. Axe", ax, true)
	var jv := BelmontJavelin.new()
	_fall("Javelin", jv, true)
	var kn := BelmontKnife.new()
	root.add_child(kn)
	th.check("exe subweapons keep their own speed (no shell)", not kn.get("dll_shell"))
	var bone := DllShotBone.make(Vector2.ZERO, Vector2(60, -330), false, 10.0, RandomNumberGenerator.new())
	root.add_child(bone)
	bone.set_physics_process(false)
	for i in 150:
		bone._physics_process(DT)
	th.check("R. Skeleton bone falling 2.5 s: 600 px/s", absf(bone.vel.length() - 600.0) < 0.01, str(bone.vel))
	th.finish()

func _fall(name: String, s: BelmontShot, shell: bool) -> void:
	root.add_child(s)
	s.set_physics_process(false)
	s.dir = 1
	s._start()
	th.check(name + ": DLL shell", s.get("dll_shell") == shell)
	for i in 180:
		s.step(DT)
	th.check(name + " falling 3 s: 600 px/s", absf(s.vel.length() - 600.0) < 0.01, str(s.vel))
