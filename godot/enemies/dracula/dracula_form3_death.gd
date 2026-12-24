class_name DraculaForm3Death extends RefCounted
# Split out of DraculaForm3 (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: DraculaForm3

func _init(p_g: DraculaForm3) -> void:
	own = p_g

# ---- S12 death 0x82288018 (subs 0..7 read from the listing, RE pass 3)
func _fade_to(target_a: float, secs: float) -> void:   # the screen fader (white): 0x82470770 colour, vt+0x14 / +0x18 time, start
	if own.fader == null:
		own.fader_layer = CanvasLayer.new()
		own.fader_layer.layer = 100
		own.add_child(own.fader_layer)
		own.fader = ColorRect.new()
		own.fader.color = Color(1, 1, 1, 0)
		own.fader.set_anchors_preset(Control.PRESET_FULL_RECT)
		own.fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
		own.fader_layer.add_child(own.fader)
	own.fader_target = target_a
	own.fader_rate = absf(target_a - own.fader_a) / maxf(secs, 0.001)

func _fade_step(dt: float) -> void:
	if own.fader == null:
		return
	own.fader_a = move_toward(own.fader_a, own.fader_target, own.fader_rate * dt)
	own.fader.color = Color(1, 1, 1, own.fader_a)

func _fade_done() -> bool:
	return own.fader_a == own.fader_target

func _shake_cam(amp: Vector2, stop := false) -> void:   # 0x82598c40(-1, amp, 10, 0): restarted every frame
	var d := -1.0 if not stop else 0.0
	if own.shake_hook.is_valid():
		own.shake_hook.call(d, amp, 10)
		return
	var c := own.get_viewport().get_camera_2d() if own.is_inside_tree() else null
	if c is PlayerCamera:
		c.shake(d, amp, 10 if not stop else 0)

func _hide_body() -> void:
	for n in own.parts + [own.wing_l, own.wing_r, own.hand_l, own.hand_r] + own.claws:
		(n as Node2D).visible = false
	for row in own.beads:
		for b in row:
			(b as Node2D).visible = false
	for mk in own.markers:
		(mk as Node2D).visible = false
	own.mesh.visible = false
	own.markers_on = false

func _s_death(dt: float) -> void:
	own.t += dt
	_fade_step(dt)
	match own.sub:
		0:
			own.t = 0.0
			own.death_face = own._tpt().x > own.position.x   # frame part [2] faces the target (vt+0x70 2 = right)
			_cam_focus()
			# Victory voice (RE pass 7 V, listing 0x8228826c..0x822882c4): the killer (+0xf72c) says FINISH1 / FINISH2 = 0x10 | ((~r >> 8) & 1), 50 / 50, at its own point; a non-player killer: none.
			# The killer is not tracked per hit here, so the target (the local / hit player) stands in, as Puppet / Gergoth / Menace do.
			var vcue := 0x10 | (randi() & 1)
			own.killer_cue = vcue
			var killer: Node2D = own.target
			if killer != null and is_instance_valid(killer) and "def" in killer:
				SePlayer.voice(vcue, killer.position, killer)
			own.sub = 1
		1:
			if own.t > 1.0:
				own._cue("VX_DRA_OUT1")
				_music_fade_out()   # sound manager [0x8291d9d0]+0x24 = 1: the music manager fades the boss cue out (stop message 0xd, 1 s)
				_clear_non_boss()   # enemy manager [0x8291d8f4]+0x2b8 = 1: every enemy without the boss flag is made removable
				_fade_to(1.0, 2.0)   # fader 0 = white, fade to white over 2 s
				own.voice_t = 4.09
				own.sub = 2
		2:
			own.voice_t -= dt
			if _fade_done():
				own.sub = 3
		3:
			own.voice_t -= dt
			if own.voice_t < 0.0:   # +0xf710 = 1: claws home, the DRA3 parts gone, frame part [2] (p_x1dr00 frame 11) as the cell grid at floor - 73
				_hide_body()
				for k in 3:
					own.claw_tip[k] = own.claw_home[k]
				_place_on_floor()
				own.grid = DraculaCellGrid.new()
				own.grid.material = DraculaFx.mat1()
				own.grid.z_index = 3
				own.add_child(own.grid)
				own.grid.setup(DraculaFx.frames1(), 11, own.death_face, own.rng)
				_fade_to(0.0, 1.0)   # back from white over 1 s
				own.sub = 4
		4:
			if _fade_done():
				own.sub = 5
		5:
			if own.grid != null:
				own.grid.rgb = maxf(own.grid.rgb - dt, 0.0)   # white -> black over 1 s, alpha kept
				own.grid.queue_redraw()
			if own.grid == null or own.grid.rgb <= 0.0:
				own._cue("VX_DRA_OUT2")
				own.death_t2 = 0.0
				own.t = 0.0
				own.sub = 6
		6:
			own.death_t2 += dt
			if own.death_t2 <= 8.0:
				_shake_cam(Vector2(maxf(0.0, 4.0 - own.death_t2 * 0.5), maxf(0.0, 8.0 - own.death_t2 * 0.5)))
			elif not own.shake_stopped:
				own.shake_stopped = true
				_shake_cam(Vector2.ZERO, true)
			if own.grid != null:
				own.grid.step(dt)
			if own.t > 12.0:   # camera state 2 (follow on), back to the saved mode centred on the local player over 1 s; removable
				_cam_release()
				own.final_done = true
				own.removable = true
				own.sub = 7

# ---- death camera 0x82596ee8(time, point, mode) + camera state +4 (DRA3.md "Death camera"): mode 1 = 2x centred on P over 0.5 s (0x82288018: the HD flag [0x8291d94e], fIsHiDef, picks the mode; 0 = Actual Size only on an SD TV)
func _camera() -> PlayerCamera:
	var c := own.get_viewport().get_camera_2d() if own.is_inside_tree() else null
	return c as PlayerCamera

func _cam_focus() -> void:
	var cam := _camera()
	own.cam_mode_saved = cam.current_mode() if cam != null else 0
	if own.focus_hook.is_valid():
		own.focus_hook.call(own.position, PlayerCamera.X2, 0.5)
	elif cam != null:
		cam.focus(own.position, PlayerCamera.X2, 0.5)

func _cam_release() -> void:
	if own.release_hook.is_valid():
		own.release_hook.call(own.cam_mode_saved, 1.0)
		return
	var cam := _camera()
	if cam != null:
		cam.release(own.cam_mode_saved, 1.0)

## Sub 1 at 1 s: the boss cue fades out (BgmPlayer.stop_music = message 0xd, 1 s) - the stage's BgmPlayer is found by group, the signal stays for a connected listener.
func _music_fade_out() -> void:
	own.boss_music_stop.emit()
	if own.is_inside_tree():
		for b in own.get_tree().get_nodes_in_group("bgm"):
			if b.has_method("stop_music"):
				b.stop_music()

## Sub 1 at 1 s: every enemy without the boss flag (+0xec) is made removable (+0x17 = 1); bosses stay.
func _clear_non_boss() -> void:
	var list: Array = []
	if own.clear_hook.is_valid():
		list = own.clear_hook.call()
	elif own.get_parent() != null and own.get_parent().has_method("all_enemies"):
		list = own.get_parent().all_enemies()
	for e in list:
		if e == own or not is_instance_valid(e) or bool(e.get("boss")):
			continue
		e.removed = true
		e.visible = false
		e.active = false
		own.cleared_count += 1
	# 0x8224c2b0 part 2: every zone object is removable and the zone vector (+0x298) is emptied, so no zone member comes back (RE pass 7 Z)
	if own.zone_clear_hook.is_valid():
		own.zone_clear_hook.call()
	elif own.get_parent() != null and own.get_parent().has_method("clear_zones"):
		own.get_parent().clear_zones()

func _place_on_floor() -> void:   # death sub 3 0x8224ecc8(73): the exe writes nothing on a miss
	var fl: Variant = own._floor_below(own.position)
	if fl != null:
		own.position = Vector2(fl.x, fl.y - 73.0)
