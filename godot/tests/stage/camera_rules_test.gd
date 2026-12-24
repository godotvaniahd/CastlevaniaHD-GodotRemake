# Headless: godot --headless --path godot --script res://tests/stage/camera_rules_test.gd
# suite-timeout: 60
# Camera rules of the original (docs/CAMERA.md "Follow", "Right stick", "Zoom modes"; PS3-camera-1..4): the follow target takes the player's draw offset
# (0x824486b8), R3 and the look are refused while the player is locked, the look strength is the raw radial tilt (0x825c3c28), the clamp of a small stage
# (0x82598780). Driven through real pad events, main.gd's R3 handler and the camera's own physics step.
extends SceneTree
const MainScript := preload("res://main/main.gd")
var th := TestHarness.new(self)
var p: Player
var cam: PlayerCamera
var main

func _init() -> void:
	call_deferred("_run")

func _axis(x: float, y: float) -> void:
	for a in [[JOY_AXIS_RIGHT_X, x], [JOY_AXIS_RIGHT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		Input.parse_input_event(e)
	Input.flush_buffered_events()

func _r3() -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_RIGHT_STICK
	e.pressed = true
	main._input(e)

func _ticks(n: int) -> void:
	for i in n:
		cam._physics_process(1.0 / 60.0)

func _fresh(at: Vector2, atlas := Vector2(8000, 4000)) -> void:
	_axis(0, 0)
	GameInput.menu_mode = 0
	if p != null:
		p.free()
	p = Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.position = at
	cam = PlayerCamera.new()
	p.add_child(cam)
	cam.set_physics_process(false)
	cam.setup(atlas)
	main.cam = cam
	for i in 200:
		_ticks(1)
		if cam.intro_state == 6:
			break
	_ticks(2)

func _run() -> void:
	GameInput.setup()
	SePlayer.enabled = false
	main = MainScript.new()
	# 1. draw offset
	_fresh(Vector2(4000, 2000))
	var scr: Vector2 = cam._scr()
	var off0: Vector2 = cam.off
	p.draw_offset = Vector2(0, -70)
	_ticks(1)
	var half := maxf(scr.y * (0.5 - 0.45), 0.0)
	th.check("the view follows Soma's drawn hop (up 70 px): %s" % (cam.off - off0), absf((off0.y - cam.off.y) - (70.0 - half)) < 0.01 or half >= 70.0)
	p.draw_offset = Vector2(0, -170)
	_ticks(1)
	th.check("offset 170 px: the drawn point stands on the box edge", absf((p.position.y - 170.0) - (cam.off.y + scr.y * 0.45)) < 0.01)
	p.draw_offset = Vector2.ZERO
	cam.focus(Vector2(1000, 1500), PlayerCamera.ACTUAL, 0.0)
	p.draw_offset = Vector2(0, -170)
	_ticks(1)
	th.check("a fixed focus ignores it", cam.off.distance_to(Vector2(1000, 1500) - scr * 0.5) < 0.01)

	# 2. R3 and the look under a lock
	_fresh(Vector2(4000, 2000))
	var s0: int = cam.slot
	GameInput.menu_mode = 1
	_r3()
	th.check("R3 with a menu open: nothing", cam.slot == s0 and cam.z_rate == 0.0)
	GameInput.menu_mode = 0
	_r3()
	th.check("R3 in play: next slot", cam.slot != s0 and cam.z_rate != 0.0)
	var s1: int = cam.slot
	_ticks(3)
	_r3()
	th.check("R3 while the zoom runs: nothing", cam.slot == s1)
	_ticks(60)
	cam.focus(Vector2(1000, 1500), PlayerCamera.X3, 0.0)
	_r3()
	th.check("R3 during a fixed focus: nothing", cam.slot == s1)
	_fresh(Vector2(4000, 2000))
	cam.start_intro()
	s0 = cam.slot
	_r3()
	th.check("R3 in the stage intro: nothing", cam.slot == s0 and cam.z_rate == 0.0)
	_fresh(Vector2(4000, 2000))
	_axis(1.0, 0.0)
	_ticks(4)
	var amt: float = cam.look_amt
	th.check("the look runs in play", amt > 0.4 and cam.look.x > 0.0)
	GameInput.menu_mode = 1
	_ticks(5)
	th.check("no look with a menu open", cam.look == Vector2.ZERO)
	th.check("the look amount stays (%.2f)" % cam.look_amt, is_equal_approx(cam.look_amt, amt))
	GameInput.menu_mode = 0
	_ticks(1)
	th.check("and goes on from there", is_equal_approx(cam.look_amt, minf(amt + 0.12, 1.0)))

	# 3. strength = raw radial tilt: d = |(8689, 8689)| / 32767 = 0.375
	for c in [[Vector2(0.45, 0), 0.0], [Vector2(0.49, 0), 0.0], [Vector2(0.6, 0), 0.2], [Vector2(0.45, 0.45), 0.2728], [Vector2(1, 0), 1.0]]:
		_fresh(Vector2(4000, 2000))
		_axis(c[0].x, c[0].y)
		_ticks(20)
		th.check("stick %s: look amount %.3f (want %.3f)" % [c[0], cam.look_amt, c[1]], absf(cam.look_amt - c[1]) < 0.002)

	# 4. clamp with a stage smaller than the view
	_fresh(Vector2(200, 200), Vector2(cam._scr().x - 20.0, 4000))
	th.check("r = -20: o = -1 -> 0", cam._clamp_off(Vector2(-1, 0), 1.0).x == 0.0)
	th.check("r = -20: o = 0 -> -20", cam._clamp_off(Vector2(0, 0), 1.0).x == -20.0)
	# 5. what the picture shows (CAM-1): the original renders 1920 x 1080, so 1920 / 960 / 640 world px wide whatever our canvas is
	_fresh(Vector2(4000, 2000))
	for m in [[PlayerCamera.ACTUAL, Vector2(1920, 1080)], [PlayerCamera.X2, Vector2(960, 540)], [PlayerCamera.X3, Vector2(640, 360)]]:
		cam._switch(m[0], 0.0)
		_ticks(2)
		await process_frame
		var inv := cam.get_canvas_transform().affine_inverse()
		var seen := inv.basis_xform(root.get_visible_rect().size)
		th.check("mode %d shows %s world px (want %s)" % [m[0], seen, m[1]], seen.distance_to(m[1]) < 0.01)
	cam._switch(PlayerCamera.ACTUAL, 0.0)
	_ticks(2)
	await process_frame
	var tl := cam.get_canvas_transform().affine_inverse() * Vector2.ZERO
	p.position.x = tl.x + 1920.0 * 0.55 + 100.0
	_ticks(1)
	await process_frame
	var tl2 := cam.get_canvas_transform().affine_inverse() * Vector2.ZERO
	th.check("the push box is 192 px wide: 100 px past its edge moves the view 100 px (%.2f)" % (tl2.x - tl.x), absf(tl2.x - tl.x - 100.0) < 1.01)
	var dn := DamageNumber.new()
	root.add_child(dn)
	for m in [[PlayerCamera.ACTUAL, 1.0], [PlayerCamera.X3, 1.0], [PlayerCamera.FULL, 1.0 / 0.24]]:
		cam._switch(m[0], 0.0)
		_ticks(2)
		await process_frame
		th.check("damage digits at mode %d: %.3f world px per sprite px (want %.3f)" % [m[0], dn.screen_scale(), m[1]], absf(dn.screen_scale() - m[1]) < 0.01)
	# 6. order, whole px, the sound camera mode (CAM-LAG1, CAM-INT1, CAM-SND1 / 2) and a pan without a zoom while the follow is on
	_fresh(Vector2(4000, 2000))
	th.check("the camera updates before the players", cam.process_physics_priority < p.process_physics_priority)
	cam._switch(PlayerCamera.X3, 0.0)
	p.position = Vector2(4000.37, 2000.21)
	cam.off = p.position * 3.0 - cam._scr() * 0.5
	_ticks(1)
	th.check("the view stands on whole px of the picture: %s" % (cam.global_position * 3.0), (cam.global_position * 3.0).distance_to((cam.global_position * 3.0).round()) < 0.002)
	cam._switch(PlayerCamera.ACTUAL, 0.0)
	th.check_eq("sound camera at Actual Size", SePlayer.cam_mode, 9)
	cam._switch(PlayerCamera.X3, 0.3)
	_ticks(5)
	th.check_eq("the sound camera changes when the zoom has ended: running", SePlayer.cam_mode, 9)
	_ticks(20)
	th.check_eq("... ended", SePlayer.cam_mode, 7)
	cam.focus(Vector2(1000, 1500), PlayerCamera.X2, 0.0)
	cam.set_view(1.2, Vector2(1000, 1500))
	th.check_eq("a painting warp back at zoom 1.2: the sound camera follows", SePlayer.cam_mode, 9)
	var wf := GimmickWarpFrame.new()   # its camera return centres on the body centre, not the feet (CAM-WF1, 0x82448730)
	root.add_child(wf)
	wf.set_physics_process(false)
	wf.user = p
	wf.cam_zoom = 1.0
	wf.state = 9
	wf.t = 0.2
	wf._physics_process(1.0 / 60.0)
	th.check("painting warp: the view returns to the body centre", absf(cam.off.y + cam._scr().y * 0.5 - p.target_point().y * cam.z) < 0.01, "%s %s" % [cam.off, cam.z])
	wf.state = 1
	wf.queue_free()
	_fresh(Vector2(4000, 2000))
	cam.start_intro(Vector2(1000, 1500), 0.5)
	cam._switch(PlayerCamera.FULL, 0.0)
	th.check_eq("intro on the map", SePlayer.cam_mode, 10)
	while cam.intro_state < 2:
		_ticks(1)
	th.check_eq("intro on the boss at zoom 1", SePlayer.cam_mode, 9)
	_fresh(Vector2(4000, 2000))
	cam.focus(Vector2(1000, 1500), PlayerCamera.ACTUAL, 0.0)
	cam.release(PlayerCamera.ACTUAL, 1.0)
	_ticks(1)
	th.check("release without a zoom: the player is on the box edge at once (%.0f)" % cam.off.x, absf(cam.off.x + 1920.0 * 0.55 - 4000.0) < 60.0)
	_ticks(70)
	th.check("... and centred in the end", cam.off.distance_to(Vector2(4000, 2000) - cam._scr() * 0.5) < 0.01)
	_axis(0, 0)
	main.free()
	th.finish()
