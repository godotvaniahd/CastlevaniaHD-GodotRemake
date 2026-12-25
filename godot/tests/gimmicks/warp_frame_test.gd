# Headless: godot --headless --path godot --script res://tests/gimmicks/warp_frame_test.gd
# warpFrame (docs/gimmicks/warpFrame.md) + light: an inactive frame ignores RT; an active frame warps the player to (p2, p3) in about 3.5 s; the lever on the light
# switches which of its two frames works; a frame removed mid-sequence frees the player.
extends SceneTree
var th := TestHarness.new(self)
class StubSo extends Node2D:
	var hit: StageHit = null
	var players: Array = []
class StubPlayer extends Node2D:
	var dead := false
	var low := false
	func low_posture() -> bool: return low
	var held_by: Node = null
	var use_script := false
	var script_in := Vector3.ZERO
	var fx := 0.0
	var fy := 0.0
	var vel := Vector2.ZERO
	func _physics_process(dt: float) -> void:
		if use_script:
			position.x += script_in.x * 90.0 * dt
class StubBody extends StubPlayer:   # target_point() = position + the posture box centre (standing: 20.5 px above the feet, 0x82448730)
	func target_point() -> Vector2: return position + Vector2(0, -20.5)
class StubLever extends Node:
	var locks := 0
	func lock() -> void: locks += 1
	func unlock() -> void: locks = maxi(locks - 1, 0)

func _init() -> void:
	call_deferred("_run")
func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	SePlayer.enabled = false
	var so := StubSo.new()
	root.add_child(so)
	var pl := StubPlayer.new()
	so.add_child(pl)
	so.players = [pl]
	# 00_05 #1: light (1647, 1968) [1, 30, 0] with frames #2 [0, 0, 2671, 1502, 30] and #3 [0, 1, 2415, 1310, 30]
	var lamp := GimmickLight.add_to(so, {"x": 1647, "y": 1968, "params": [1, 1106247680, 0]})
	var f0 := GimmickWarpFrame.add_to(so, {"params": [0, 0, 2671, 1502, 30]})
	var f1 := GimmickWarpFrame.add_to(so, {"params": [0, 1, 2415, 1310, 30]})
	lamp.attach(f0)
	lamp.attach(f1)
	var lever := StubLever.new()
	so.add_child(lever)
	th.check("Init: index, destination, range", f0.index == 0 and f1.index == 1 and f0.dest == Vector2(2671, 1502) and f1.range_px == 30.0)
	th.check("light placed the frames at the beam ends (mirrored)", f0.floor_pt.distance_to(lamp.beam_point(false)) < 0.01 and f1.floor_pt.distance_to(lamp.beam_point(true)) < 0.01)
	th.check("side 0: frame 0 active, frame 1 not", f0.active and not f1.active)
	th.check("prompt text is the exe's 'Enter painting' (text 1137)", f0.prompt.text == "Enter painting")
	var mesh := GimmickWarpFrame.model_mesh()
	var mb := mesh.get_aabb() if mesh != null else AABB()
	th.check("fix 9: wpicture.model mesh (214 vertices, 224 triangles: one strip) drives the frame and destination parts", mesh != null and mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 214 and mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == 672 and f0._frame_draw.mesh == mesh and f0._dest_draw.mesh == mesh)
	th.check("fix 9: mesh height = FRAME_SIZE.y, bottom-centre anchored (y up -> screen y up from 0), width 0.162 / 0.205 of the height", absf(mb.size.y - GimmickWarpFrame.FRAME_SIZE.y) < 0.1 and absf(mb.end.y) < 0.01 and absf(mb.position.x + mb.end.x) < 0.5 and absf(mb.size.x / mb.size.y - 0.1616 / 0.2048) < 0.002, str(mb))
	# range (0x823ad9f0): standing, |dx| <= 30, floor - 64 <= y <= floor
	pl.position = Vector2(f0.frame_pt.x + 31.0, f0.floor_pt.y)
	var r_far := f0.in_range(pl)
	pl.position = Vector2(f0.frame_pt.x + 30.0, f0.floor_pt.y - 64.0)
	var r_edge := f0.in_range(pl)
	pl.position = Vector2(f0.frame_pt.x, f0.floor_pt.y - 65.0)
	var r_high := f0.in_range(pl)
	pl.position = Vector2(f0.frame_pt.x, f0.floor_pt.y + 1.0)
	var r_low := f0.in_range(pl)
	th.check("range: dx 31 out, dx 30 / 64 above in, 65 above out, below the floor out", not r_far and r_edge and not r_high and not r_low, str([r_far, r_edge, r_high, r_low]))
	# fix 9: the range test uses the body-box centre (0x82448730), not the feet
	var pb := StubBody.new()
	so.add_child(pb)
	pb.position = Vector2(f0.frame_pt.x, f0.floor_pt.y + 10.0)   # feet 10 below the floor row: centre y floor - 10.5 still inside
	var b_low_in := f0.in_range(pb)
	pb.position = Vector2(f0.frame_pt.x, f0.floor_pt.y - 44.0)   # centre floor - 64.5: out
	var b_high_out := f0.in_range(pb)
	pb.position = Vector2(f0.frame_pt.x, f0.floor_pt.y - 43.0)   # centre floor - 63.5: in
	var b_high_in := f0.in_range(pb)
	pb.position = Vector2(f0.frame_pt.x + 31.0, f0.floor_pt.y)
	var b_far := f0.in_range(pb)
	th.check("body centre: feet 10 below the floor in, centre 64.5 above out, 63.5 above in, dx 31 out", b_low_in and not b_high_out and b_high_in and not b_far, str([b_low_in, b_high_out, b_high_in, b_far]))
	pb.queue_free()
	th.check("swirl camera zoom 2 - 0.8 sin(phase) (1.2 .. 2.8)", absf(f0.cam_zoom_now() - 2.0) < 1e-6)
	f0.phase = PI * 0.5
	th.check("zoom 1.2 at phase pi / 2", absf(f0.cam_zoom_now() - 1.2) < 1e-6)
	f0.phase = 0.0
	f0.mid = (f0.frame_pt + f0.dest) * 0.5
	th.check("sprite path: segment 0 starts at the frame point, segment 1 ends at the destination, segments meet at mid", f0._spline(0, 0.0).is_equal_approx(f0.frame_pt) and f0._spline(1, 1.0).is_equal_approx(f0.dest) and f0._spline(0, 1.0).is_equal_approx(f0.mid) and f0._spline(1, 0.0).is_equal_approx(f0.mid))
	var held := [true]
	f0.use_pressed = func(): return held[0]
	f1.use_pressed = func(): return held[0]
	pl.position = Vector2(f1.floor_pt.x, f1.floor_pt.y)
	await _frames(20)
	th.check("inactive frame ignores RT (not busy, player free)", not f1.busy and pl.held_by == null and not pl.use_script)
	held[0] = false
	pl.position = Vector2(f0.floor_pt.x - 10.0, f0.floor_pt.y)
	await _frames(3)
	th.check("prompt shown near the active frame", f0.prompt.visible, str([f0.state, f0.busy, f0.active, f0.in_range(pl), pl.position, f0.floor_pt]))
	await th.wait_until(func(): return f0.prompt.can_confirm(), 60, "painting prompt open")
	held[0] = true
	await _frames(1)
	held[0] = false
	var n := 0
	var fly_vis := true
	var fly_n := 0
	var max_angle := 0.0
	var mid_run := 0
	while f0.warps == 0 and n < 400:
		await _frames(1)
		n += 1
		if f0.state >= 6 and f0.state <= 8:
			fly_vis = fly_vis and (f0.fly_draw.visible or f0.t <= 0.0)
			fly_n += 1
			max_angle = maxf(max_angle, f0.angle)
			if f0.state == 7 and f0.t > 1.0 and f0.t < 1.7:
				mid_run += 1
	var secs := n / 60.0
	# pass 3 (fix 10-15)
	th.check("fix 10: frame 62.8 x 79.6 px (360 x 1.08 per model unit)", absf(GimmickWarpFrame.PX_UNIT - 388.8) < 1e-6 and GimmickWarpFrame.FRAME_SIZE == Vector2(62.8, 79.6))
	var pm := f0.frame_pt + (f0.mid - f0.dest) * 0.0
	var s05: Vector2 = f0.frame_pt + 0.5 * 0.5 * (-3.0 * f0.frame_pt + 4.0 * f0.mid - f0.dest) + 0.25 * 0.5 * (f0.frame_pt - 2.0 * f0.mid + f0.dest)
	th.check("fix 11: the path is one parabola (quadratic end segments)", f0._spline(0, 0.5).is_equal_approx(s05) and f0._spline(1, 0.5).is_equal_approx(f0.frame_pt + 1.5 * 0.5 * (-3.0 * f0.frame_pt + 4.0 * f0.mid - f0.dest) + 2.25 * 0.5 * (f0.frame_pt - 2.0 * f0.mid + f0.dest)))
	th.check("fix 12: spin 20.944 rad/s, one SE 0x13e per turn, wrapped to [0, 2 pi) and 0 at the end", absf(GimmickWarpFrame.SPIN - 20.943952) < 1e-6 and max_angle > PI and max_angle < TAU and f0.whooshes >= 3 and f0.whooshes <= 12 and f0.angle == 0.0, str([max_angle, f0.whooshes, f0.angle]))
	th.check("fix 14: the flying frame part (+0xf0) is shown from state 6 to 8", fly_vis and fly_n > 100 and not f0.fly_draw.visible)
	th.check("fix 16: depth factor 1 / (1 - 0.7037 x zoom x sin(phase)): zoom 1.2 at phase pi / 2 -> 6.43; phase 0 -> 1", absf(GimmickWarpFrame.depth_factor(PI * 0.5, 1.2) - 6.43) < 0.01 and absf(GimmickWarpFrame.depth_factor(0.0, 2.0) - 1.0) < 1e-6)
	th.check("fix 17: factor applied about the view centre (100 px off -> 100 x factor)", GimmickWarpFrame.depth_point(Vector2(1100, 500), Vector2(1000, 500), 6.43).is_equal_approx(Vector2(1643, 500)))
	th.check("active frame warped the player to (p2, p3) = (2671, 1502)", f0.warps == 1 and pl.position == Vector2(2671, 1502), str([f0.warps, pl.position]))
	th.check("0.5 s + walk + 0.6 s + (6 / 7 clock to 1.8 s, dt x 0.15 over 0.8..1.0: 2.93 s) + 0.6 s: about 4.7 s from the press", secs > 4.3 and secs < 5.3, str(secs))
	th.check("voice WARP1 / WARP2 played through the character bank", SePlayer.played.any(func(c): return c == "VX_SOM_WARP1" or c == "VX_SOM_WARP2"), str(SePlayer.played))
	th.check("player released: no script input, not held, visible", not pl.use_script and pl.held_by == null and pl.visible)
	await _frames(100)
	th.check("frame ready again (state 1, not busy)", f0.state == 1 and not f0.busy)
	lamp.message(true, lever)
	await _frames(60)
	th.check("after the lamp swing frame 1 is active, frame 0 not, lever unlocked", f1.active and not f0.active and lever.locks == 0, str([f0.active, f1.active, lever.locks]))
	pl.position = Vector2(f1.floor_pt.x, f1.floor_pt.y)
	f1.use_pressed = func(): return true
	await _frames(70)
	th.check("sequence running: player captured", f1.state >= 2 and pl.use_script)
	f1.queue_free()
	await _frames(2)
	th.check("frame removed mid-sequence: player is freed", not pl.use_script and pl.held_by == null and pl.visible)
	th.finish()
