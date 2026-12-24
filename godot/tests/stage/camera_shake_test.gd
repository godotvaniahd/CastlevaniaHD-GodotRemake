# Headless: godot --headless --path godot --script res://tests/stage/camera_shake_test.gd
# Camera shake (0x82598c40 / 0x82598ee8, docs/CAMERA.md "Screen shake"): duration, bounce bounds, stop rules,
# and the decoded amplitudes of the original's 9 direct callers (docs/CAMERA.md "Callers").
extends SceneTree
const PlayerCameraScript := preload("res://stage/player_camera.gd")
var th := TestHarness.new(self)
# [label, duration s, amp (screen px x, y), n_min, n_max] from the decompiled xex (re/xe_decompiled.c, constants read from .rdata)
const CALLERS := [
	["last Think, 0x822a2ab0", 1.02, Vector2(3, 10), 4, 9],
	["last Think, 0x822a3680", 1.02, Vector2(3, 10), 4, 9],
	["last Think, 0x822a4070", 1.02, Vector2(3, 10), 4, 9],
	["last Think, 0x822a53d8", 1.02, Vector2(3, 10), 4, 9],
	["last Think, 0x822a5af8", 1.02, Vector2(3, 10), 4, 9],
	["last Think, 0x822a6320", 1.02, Vector2(3, 10), 4, 9],
	["puppet Think, 0x822aff70 (a)", 0.3, Vector2(6, 12), 6, 10],
	["puppet Think, 0x822aff70 (b)", 0.6, Vector2(10, 24), 8, 12],
	["DRA3 Think, 0x82288018", -1.0, Vector2.ZERO, 10, 10],   # amp not decoded (Ghidra drops the call block)
]

func step(cam, secs: float) -> void:
	for i in int(round(secs * 60.0)):
		cam._shake_step(1.0 / 60.0)

func _init() -> void:
	var cam = PlayerCameraScript.new()
	root.add_child(cam)

	# A 1.02 s shake with amp (3, 10): starts on, bounce target keeps the sign set, speed = 2 x amp x N.
	cam.shake(1.02, Vector2(3, 10), 4, 9)
	th.check("start: target = (+-3, +-10)", cam.shake_on and absf(cam.shake_dir.x) == 3.0 and absf(cam.shake_dir.y) == 10.0)
	var nx: float = cam.shake_spd.x / 6.0
	var ny: float = cam.shake_spd.y / 20.0
	th.check("x speed = 6 x N, N in 4..9", nx >= 4.0 and nx <= 9.0 and is_equal_approx(nx, roundf(nx)))
	th.check("y speed = 20 x N, N in 4..9", ny >= 4.0 and ny <= 9.0 and is_equal_approx(ny, roundf(ny)))

	# Bounce stays within the amplitude over the whole duration and clears at the end.
	var worst := Vector2.ZERO
	for i in int(1.0 * 60.0):
		cam._shake_step(1.0 / 60.0)
		worst.x = maxf(worst.x, absf(cam.shake_off.x))
		worst.y = maxf(worst.y, absf(cam.shake_off.y))
	th.check("offset never exceeds amp (max %.2f, %.2f)" % [worst.x, worst.y], worst.x <= 3.0 + 0.001 and worst.y <= 10.0 + 0.001)
	th.check("offset does move (max %.2f, %.2f)" % [worst.x, worst.y], worst.x > 0.5 and worst.y > 0.5)
	step(cam, 0.1)
	th.check("1.02 s shake ends and clears the offset", not cam.shake_on and cam.shake_off == Vector2.ZERO)

	# Infinite shake (-1) runs until stopped; zero duration / zero nMin stops at once.
	cam.shake(-1.0, Vector2(2, 2), 10)
	step(cam, 5.0)
	th.check("duration -1 keeps shaking after 5 s", cam.shake_on)
	cam.shake(0.0, Vector2(2, 2), 10)
	th.check("duration 0 stops the shake", not cam.shake_on and cam.shake_dir == Vector2.ZERO)
	cam.shake(0.5, Vector2(2, 2), 0)
	th.check("nMin 0 does not start a shake", not cam.shake_on)
	cam.shake(0.5, Vector2(2, 2), 6, 3)
	th.check("nMax < nMin does not start a shake", not cam.shake_on)

	# Fixed count (nMin == nMax): both axes use the same N.
	cam.shake(0.3, Vector2(12, 6), 6)
	th.check("N fixed at 6: speed (144, 72)", is_equal_approx(cam.shake_spd.x, 2.0 * 12.0 * 6.0) and is_equal_approx(cam.shake_spd.y, 2.0 * 6.0 * 6.0))

	# Every decoded caller parameter set runs without error and keeps the bounds.
	for c in CALLERS:
		cam.shake(c[1], c[2], c[3], c[4])
		var ok := true
		if c[1] > 0.0:
			for i in int((c[1] + 0.1) * 60.0):
				cam._shake_step(1.0 / 60.0)
				if absf(cam.shake_off.x) > c[2].x + 0.001 or absf(cam.shake_off.y) > c[2].y + 0.001:
					ok = false
			ok = ok and not cam.shake_on
		th.check("caller %s: amp bound%s" % [c[0], " and end of %s s" % str(c[1]) if c[1] > 0.0 else " (until stopped, not run)"], ok)

	cam.free()
	th.finish()
