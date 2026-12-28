class_name FcDraculaMoves extends RefCounted
## DLL_FcDracula movement states: 0 scan, 1 appear, 2 teleport, 3 edge dash, 5 transform, 6 hops, 7 turn, 9 back leap, moved out of enemy_dll_fcdracula.gd (M10 P4).
## The state fields (+0x44c4..) stay on EnemyDllFcDracula and are read as own.x.

var own: EnemyDllFcDracula

func _init(o: EnemyDllFcDracula) -> void:
	own = o

func _st_scan() -> void:   # 0x8bf12b08: one 16 px tile probe per update, its result read on the next update
	if own.phase >= 2:
		own.scan_frames += 1
	var hit_now := own.scan_req and (own._solid(own.position + own.scan_pt) or own.scan_frames > 600)   # +0x274: the host's answer to the request of the last update (600: open test rooms)
	match own.phase:
		0:
			own._mode("head", 3)
			own.phase = 1
		1:
			if own.terrain.in_air:
				return   # +0x258: wait for the spawn drop to land
			own.scan_off = [-32, -32, 0, 0]
			own.scan_req = false
			own.phase = 2
		2, 3, 4, 5:
			var k: int = own.phase - 2
			if hit_now:
				own.scan_req = false
				match own.phase:
					2: own.bottom = float(EnemyDllFcDracula._t16(float(own.scan_off[0]) + own.position.y) * 16 - 1)
					3: own.top = float((EnemyDllFcDracula._t16(float(own.scan_off[1]) + own.position.y) + 1) * 16)
					4: own.left = float((EnemyDllFcDracula._t16(float(own.scan_off[2]) + own.position.x) + 1) * 16)
					5: own.right = float(EnemyDllFcDracula._t16(float(own.scan_off[3]) + own.position.x) * 16 - 1)
				own.phase += 1
				return
			own.scan_req = true
			own.scan_off[k] += 16 if (k == 0 or k == 3) else -16
			var mid := int((own.scan_off[0] + own.scan_off[1]) / 2.0)   # phases 4 / 5 probe at the middle of the down / up hit offsets
			own.scan_pt = Vector2(0.0, own.scan_off[k]) if k < 2 else Vector2(own.scan_off[k], mid)
		6:
			own.cols = EnemyDllFcDracula._t16(own.right - own.left + 15.0) + 1
			own.head_on = true
			own._mode("head", 1)
			own._end()
			own.pick_t = EnemyDllFcDracula.PICK_WAIT

func _st_appear(dt: float) -> void:   # 0x8bf12ea0: the head rises 44 px at 14.667 px/s, then the body blinks in 1.5 s
	match own.phase:
		0:
			own._set_vis("head", true)
			own.head_off = Vector2.ZERO
			own._head_layer(2)
			own.phase = 1
		1:
			own.head_off.y = maxf(own.head_off.y - EnemyDllFcDracula.HEAD_RISE_V * dt, -EnemyDllFcDracula.HEAD_RISE)
			own._place_parts()
			if own.head_off.y <= -EnemyDllFcDracula.HEAD_RISE:
				own._head_layer(3)
				own._cape_play("a001")
				own._blink_in("cape", 1.5)
				own.phase = 2
				own.timer = 0.0
		2:
			own.timer += dt
			if own.timer >= 1.5:
				own.form = 1
				own._end()

func _st_teleport(dt: float) -> void:   # 0x8bf12f50
	var t_len := 1.0 if own.hard else 1.5
	match own.phase:
		0:
			own._set_vis("cape", false)
			own._set_vis("head", false)
			own.timer = 0.0
			own.vel.x = (own.target_x - own.position.x) / t_len
			own.phase = 1
		1:
			own.timer += dt
			var wall := (own.r_wall_r != 0) if own.vel.x > 0.0 else (own.r_wall_l != 0)
			if own.timer >= t_len or wall:
				own.vel.x = 0.0
				own.position = Vector2(own.target_x, own.bottom)   # also after a wall
				own._face(1.0 if own.dir_byte == 1 else -1.0)
				own.phase = 2
		2:   # the same timer runs on: after a wall he stays hidden for the rest of the time
			own.timer += dt
			if own.timer >= t_len:
				own._cape_play("a002")
				own.head_off = Vector2(0.0, -EnemyDllFcDracula.HEAD_RISE)
				own._blink_in("cape", 1.0, 2)   # teleport blink-in mode 4 for 1.0 s, next = 2 (the head box comes on)
				own._blink_in("head", 1.0, 2)
				own.phase = 3
		3:
			if own.mach.cape.mode != 4 and own.mach.head.mode != 4:
				own._end()

func _st_dash(dt: float) -> void:   # 0x8bf131b0
	match own.phase:
		0:
			own._cape_play("a002")
			own._set_vis("cape", true)
			own._set_vis("head", true)
			own.vel.x = EnemyDllFcDracula.SPEED_DASH if own.target_x > own.position.x else -EnemyDllFcDracula.SPEED_DASH
			own.phase = 1
		1:
			var wall := (own.r_wall_r != 0) if own.vel.x > 0.0 else (own.r_wall_l != 0)
			if (own.vel.x > 0.0 and own.position.x >= own.target_x) or (own.vel.x < 0.0 and own.position.x <= own.target_x) or wall:
				own.vel.x = 0.0
				own.position.x = own.target_x   # also after a wall
				own.timer = 0.0
				own.phase = 2
		2:
			own.timer += dt
			if own.timer >= 1.0:
				own._end()

func _st_transform(dt: float) -> void:   # 0x8bf135b8
	match own.phase:
		0:
			own.vel.x = 0.0
			own.timer = 0.0
			own.phase = 1
			if not own.head_on:
				own._head_loose()
			own.cape.pause()
			own._set_vis("cape", true)
		1:
			own.timer += dt
			if own.timer >= 1.5:
				own._set_vis("cape", false)   # the head is left alone: it bounces on until it settles
				own._anim(5, 1.0)
				own._blink_in("demon", 1.0, 2)   # the demon box comes on at the end of the blink-in (mode 2)
				own.sparkles.clear()
				for i in 6:
					var side := 1.0 if i % 2 == 1 else -1.0   # three pairs: (+-0.707 r, -0.707 r), (+-r, 0), (+-0.707 r, +0.707 r), the right-hand ones mirrored
					var dir := Vector2(side, 0.0) if i / 2 == 1 else Vector2(side, -1.0 if i / 2 == 0 else 1.0) * sqrt(0.5)
					var s := Sprite2D.new()
					s.texture = OpdLoader.held("res://assets/enemies_dlc/02/dll_fcdracula/fcdracula/frames/013.png")
					s.centered = false
					s.offset = Vector2(-8, -8)
					s.z_as_relative = false
					s.z_index = DrawOrder.FRONT   # layer 5 depth 25000
					s.flip_h = side > 0.0
					own.add_child(s)
					own.sparkles.append({"node": s, "dir": dir})
				own.sparkle_t = 0.0
				own.phase = 2
				own.timer = 0.0
		2:
			own.timer += dt
			own.sparkle_t += dt
			for s in own.sparkles:
				var rad := 20.0 + 200.0 * own.sparkle_t
				s.node.position = s.dir * rad + Vector2(0.0, -32.0)
			if own.sparkle_t >= 0.5:
				for s in own.sparkles:
					s.node.queue_free()
				own.sparkles.clear()
			if own.timer >= 0.5:   # the update after the sparkles are gone
				own.form = 2
				own._end()

func _st_hops(dt: float) -> void:   # 0x8bf13888
	match own.phase:
		0:
			own.hop_bits = EnemyDllFcDracula.HOP_TABLE[own.hop_i]
			own._face(1.0 if own.dir_byte == 1 else -1.0)   # 0x8bf14fa8(+0x44e8, 2)
			own.sub = 0
			_hop_windup()
		1:
			_hop_windup()
		2:   # anim 6 (once) to its end, on the ground
			own.timer += dt
			if own.timer >= 44.0 / 60.0:
				var back := (own.hop_bits & 3) == 2
				own.move_sign = -own.facing_f if back else own.facing_f
				own.p_floor = true
				own.p_floor_ofs = Vector2(0.0, 4.0)
				own.vel = Vector2(own.move_sign * (50.0 if back else 80.0), -200.0)
				own.phase = 3
		3:   # up
			_jump_wall()
			if own.vel.y >= 0.0:
				own.phase = 4
		4:   # down to the floor probe
			_jump_wall()
			if own.r_floor != 0:
				own.position = Vector2(float(int(own.position.x)), own.bottom)
				own.vel = Vector2.ZERO
				own._anim(8, 1.0)
				own.timer = 0.0
				own.phase = 5
		5:
			own.timer += dt
			if own.timer >= 0.2:
				own._anim(5, 1.0)
				own.hop_bits >>= 2
				if (own.hop_bits & 3) != 0:
					own.phase = 1
				else:
					own._end()

func _hop_windup() -> void:
	var code := own.hop_bits & 3
	if code != 1 and code != 2:
		own._end()
		return
	own.sf.set_animation_loop("a006", false)
	own.spr.play("a006")
	own.spr.set_frame_and_progress(0, 0.0)
	own.timer = 0.0
	own.phase = 2

const JUMP_VX := 120.0   # DAT_8bf01ec4
const JUMP_VY := -300.0  # DAT_8bf01eb4
const JUMP_APEX_WAIT := 0.5   # DAT_8bf01d34
const JUMP_LAND_WAIT := 0.4   # DAT_8bf01efc

# State 7 = act_2ndJumpLarge (0x8bf13b78): the large jump. Phases (own.phase): 0 face + anim 6 once, 1 wait the anim-6 end (44 ticks; the doc's phase 2), 2 airborne rising (doc phase 3),
# 3 apex wait 0.5 s (doc 4), 4 fall to the floor (doc 5), 5 land wait 0.4 s (doc 6). The landing spec / region record (0x8bf17e80) is not read (docs/enemies/DLL_FcDracula.md).
func _st_turn(dt: float) -> void:
	match own.phase:
		0:
			own._face(1.0 if own.dir_byte == 1 else -1.0)
			own.sf.set_animation_loop("a006", false)
			own.spr.play("a006")
			own.spr.set_frame_and_progress(0, 0.0)
			own.timer = 0.0
			own.phase = 1
		1:
			own.timer += dt
			if own.timer >= 44.0 / 60.0:
				own.p_floor = true
				own.p_floor_ofs = Vector2(0.0, 4.0)
				own.move_sign = own.facing_f
				own.vel = Vector2(own.move_sign * JUMP_VX, JUMP_VY)
				own.set_gravity(true)
				own.phase = 2
		2:
			_jump_wall()
			if own.vel.y >= 0.0:
				own._anim(7, 1.0)
				own.origin_shift = Vector2(1.0, -15.0)
				own._place_sprite()
				own.timer = 0.0
				own.phase = 3
		3:
			_jump_wall()
			own.timer += dt
			if own.timer >= JUMP_APEX_WAIT:
				own._anim(10, 1.0)
				own.origin_shift = Vector2.ZERO
				own._place_sprite()
				own.phase = 4
		4:
			_jump_wall()
			if own.r_floor != 0:
				own.position.x = float(int(own.position.x))
				own.position.y = own.bottom
				own.vel = Vector2.ZERO
				own._anim(8, 1.0)
				SePlayer.play_cue("VX_EN_FC_DRACULA_LAND", own.position)   # PS3-FcDracula-4: the DLL sound vector +0xfc request at the landing (name at 0x8bf01cc0)
				own.timer = 0.0
				own.phase = 5
		5:
			own.timer += dt
			if own.timer >= JUMP_LAND_WAIT:
				own._anim(5, 1.0)
				own._end()

func _jump_wall() -> void:   # 0x8bf15020 in the move direction: flips vx and the move sign
	if _leap_wall():
		own.vel.x = -own.vel.x
		own.move_sign = -own.move_sign

const GLIDE_V := 800.0
const GLIDE_SLOW_FROM := 160.0
const GLIDE_DROP_AT := 80.0

func _leap_wall() -> bool:   # 0x8bf15020
	return (own.move_sign < 0.0 and own.r_wall_l != 0) or (own.move_sign > 0.0 and own.r_wall_r != 0)

func _leap_room() -> float:   # distance to the room edge on the move side
	return (own.right - own.position.x) if own.move_sign > 0.0 else (own.position.x - own.left)

# State 9 (0x8bf14100): back leap, wait, glide dash with gravity off, drop, land (docs/ENEMY_AI.md BT-8 item 1). Phases 0..8; contact power atk x 2 in phases 4..7.
func _st_leap(dt: float) -> void:
	if own.phase == 0:
		own._face(1.0 if own.dir_byte == 1 else -1.0)
		own._anim(11, 1.0)
		own.spr.set_frame_and_progress(0, 0.0)
		own.timer = 0.0
		own.phase = 1
	match own.phase:
		1:
			own.p_floor = true
			own.p_floor_ofs = Vector2(0.0, 4.0)
			own.move_sign = -own.facing_f
			own.vel = Vector2(-own.facing_f * 120.0, -150.0)
			own.phase = 2
		2:
			if _leap_wall():
				own.vel.x = 0.0
			if own.vel.y >= 0.0:
				own.phase = 3
		3:
			if _leap_wall():
				own.vel.x = 0.0
			if own.r_floor != 0:
				own.vel = Vector2.ZERO
				own.position.x = float(int(own.position.x))
				own.position.y = own.bottom
				own.timer = 0.2 if own.hard else 0.4
				own.phase = 4
		4:
			_leap_wait(dt)
		5:
			_leap_glide(dt)
		6:
			_leap_land()
		7:
			own.timer += dt
			if own.timer >= 0.5:
				own.contact_scale = 1.0
				own._anim(5, 1.0)
				own.spr.set_frame_and_progress(0, 0.0)
				own.phase = 8
				own._end()

func _leap_wait(dt: float) -> void:
	own.timer -= dt
	if own.timer > 0.0:
		return
	own.set_gravity(false)
	own.contact_scale = 2.0
	own.move_sign = -own.move_sign
	own.leap_d0 = _leap_room()
	own.leap_speed = 0.0
	own.leap_climb = 0.0
	own.vel = Vector2.ZERO
	own.timer = 0.0
	own.phase = 5

func _leap_glide(dt: float) -> void:
	var r := _leap_room()
	if r >= GLIDE_SLOW_FROM:
		own.leap_speed = GLIDE_V
	else:
		own.leap_speed = 250.0 + (r - GLIDE_DROP_AT) * 0.0125 * 550.0
	if r < 0.6 * own.leap_d0:
		own.leap_climb = minf(own.leap_climb + 300.0 * dt, 200.0)
		own.vel.y = -own.leap_climb
	own.vel.x = own.move_sign * own.leap_speed
	if r < GLIDE_DROP_AT:
		own.vel.x *= 0.4
		own.vel.y *= 0.9
		own.set_gravity(true)
		own.sf.set_animation_loop(own.spr.animation, false)
		own.timer = 0.0
		own.phase = 6

func _leap_land() -> void:
	var landed: bool = own.r_floor != 0
	if landed:
		own.vel.y = 0.0
		own.timer = 0.0
		own.position.y = own.bottom
		own.phase = 7
	if _leap_wall() or landed:
		own.vel.x = 0.0
		own.position.x = float(int(own.position.x))
