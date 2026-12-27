class_name PuppetEntrance extends RefCounted
# Split out of EnemyPuppet (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyPuppet
const Rumble := preload("res://input/rumble.gd")

func _init(p_g: EnemyPuppet) -> void:
	own = p_g

func _enter_step(dt: float) -> void:
	own.ent_t = dt if own.sub == 0 else own.ent_t + dt
	match own.sub:
		0:   # camera-relative start: screen centre x, half a screen above the view; scale trunc(h x 0.005618 + 0.5); fall acceleration h x 0.5 x 12.5
			var v := own._view()
			var h := v.size.y
			own.position = Vector2(v.position.x + v.size.x * 0.5, v.position.y - h * 0.5)
			own.p1_scale = maxf(floorf(h * 0.005618 + 0.5), 1.0)
			own.scale = Vector2.ONE * own.p1_scale
			own.z_index = own.LAYER_Z + 1   # pass 1 depth + 5000 - 65.536 = 14934 in his layer 5: in front of its other enemies (10000 + index)
			own.fall_a = h * 0.5 * 12.5
			own.ent_vy = 0.0
			own.bounces = 0
			own.body_ang = 0.0
			own.strings = true
			own.parts_hidden = false
			own._reset_pose()
			own.t = 0.0
			own.sub = 1
		1:
			own.t += dt
			if own.t >= 0.4:   # DAT_821c06c4: head anim 1, parts shown, hands anim 4
				own.play(1, false)
				own.t = 0.0
				own.sub = 2
		2:   # accelerating fall; at 0.4 s TOUJOU1, shake 0.3 s, a hop up at 0.2 h, acceleration h
			own.t += dt
			own.ent_vy += own.fall_a * dt
			own.position.y += own.ent_vy * dt
			if own.t >= 0.4:
				own._se("SE_BS_PUPPET_TOUJOU1")
				own._shake(0.3, Vector2(6, 12), 6, 10)   # listing 0x822b03f0: 0x82598c40(0.3, (6, 12), 6, 10)
				Rumble.push(1.0, 0.5, Rumble.RIGHT, Rumble.FADE_OUT)   # 0x822b040c
				var h := own._view().size.y
				own.ent_vy = -0.2 * h
				own.fall_a = h
				own.t = 0.0
				own.sub = 3
		3:   # until the hop's apex (vy >= 1e-5): then swing (angular acceleration 9.8175) and fall toward the screen centre with a = (centre - y) x 3.125
			own.ent_vy += own.fall_a * dt
			own.position.y += own.ent_vy * dt
			if own.ent_vy >= 0.00001:
				own.fall_a = (own._centre_y() - own.position.y) * 3.125
				own.ang_v = 0.0
				own.ang_a = 9.8175
				own.t = 0.0
				own.sub = 4
		4:   # ropes pull the hands: target = hand + rot(-/+a) x axis x 70, a = clamp(1.25 t, 0, 1) x 3.316 - pi/2 (sign alternates per limb)
			own.t += dt
			own.body_ang += own.ang_v * dt
			own.ang_v += own.ang_a * dt
			own.ent_vy += own.fall_a * dt
			own.position.y += own.ent_vy * dt
			var a := clampf(own.t * 1.25, 0.0, 1.0) * 3.3161256 - PI * 0.5
			for i in 4:
				var ai := -a if i % 2 == 1 else a
				own.limbs[i].want = own.limbs[i].pos[2] + Vector2.DOWN.rotated(ai) * 70.0
			if own.t >= 0.8:   # DAT_821c497c: bounce x -0.4, TOUJOU2, shake 0.6 s, body angle reset, the hands start their decaying sway
				own.ent_vy = -own.ent_vy * 0.4
				own.bounces = 1
				own._se("SE_BS_PUPPET_TOUJOU2")
				own._shake(0.6, Vector2(10, 24), 8, 12)   # listing 0x822b0a78: 0x82598c40(0.6, (10, 24), 8, 12)
				Rumble.push(1.0, 1.0, Rumble.LEFT, Rumble.FADE_OUT)   # 0x822b0a8c
				own.body_ang = 0.0
				own.ang_v = 0.0
				own.ang_a = 0.0
				own.sway.clear()
				for i in 4:
					var l: Dictionary = own.limbs[i]
					var fa := Vector2.DOWN.angle_to(l.pos[2] - l.pos[1])
					own.sway.append([(PI * 0.5 if fa >= 0.0 else 4.712389) / 5.0, absf(fa)])
				own.t = 0.0
				own.sub = 5
		5:   # up to 4 bounces on the screen-centre line (vy x -0.4); hands sway: forearm angle = sin(5 phase) x A, A -= 0.1208 x 3 x dt (DAT_828f62c8, DAT_821be748)
			if own.bounces < 4:
				own.ent_vy += own.fall_a * dt
				own.position.y += own.ent_vy * dt
				if own.position.y >= own._centre_y() and own.ent_vy > 0.0:
					own.bounces += 1
					own.ent_vy = -own.ent_vy * 0.4
					if own.bounces >= 4:
						own.fall_a = 0.0
						own.ent_vy = 0.0
			var done := true
			for i in 4:
				var sw: Array = own.sway[i]
				sw[0] += dt
				var l: Dictionary = own.limbs[i]
				var ang: float = sin(fmod(sw[0] * 5.0, TAU)) * sw[1]
				l.want = l.pos[1] + Vector2.DOWN.rotated(ang) * 52.0   # 0x822b97d0: joint 2 on the forearm length 52 (table 0x829038f0)
				sw[1] = maxf(sw[1] - 0.1208305 * 3.0 * dt, 0.0)
				if sw[1] > 0.0:
					done = false
			if done:
				SePlayer.play_cue("VX_PAPET_ATK2")   # 0x82599468: no point, full level everywhere
				own.play(2, false)
				for i in 4:
					own.limbs[i].want = own.limbs[i].pos[2]
				own.t = 0.0
				own.sub = 6
		6:
			own.t += dt
			if own.t >= 1.4 and own.anim_finished():   # DAT_821c4a98
				own.play(3, false)
				own.sub = 7
		7:
			if own.ent_t >= 8.5 and own.anim_finished():   # DAT_821dc5e8 against the running time +0xf3d4 of the whole entrance (= the intro camera's hold): pass 0 on (+0xf3c8), growth rate = scale x 1.5
				own.play(0, true)
				own.p1_grow = own.p1_scale * 1.5
				_make_ghost()
				own.scale = Vector2.ONE
				own.z_index = own.LAYER_Z
				own.strings = false
				own.queue_redraw()
				own.t = 0.0
				own.sub = 8
		8:   # 0.5 s: the pass-1 copy grows by +0xf3f4 x dt and fades (alpha = 255 - 510 t)
			own.t += dt
			if own._ghost != null and is_instance_valid(own._ghost):
				own.p1_scale += own.p1_grow * dt
				own._ghost.scale = Vector2.ONE * own.p1_scale
				own._ghost.modulate.a = clampf(1.0 - own.t * 2.0, 0.0, 1.0)
			if own.t >= 0.5:
				if own._ghost != null and is_instance_valid(own._ghost):
					own._ghost.queue_free()
				own._ghost = null
				own.position = Vector2(own.spawn_pos.x, own._dst_y)   # sub 9: +0x58 = +0xf3cc / +0xf3d0
				own.armed = true
				own.target_ui_offset = Vector2(0.0, -53.4)   # sub 9 0x822b139c / 0x822b1400 (0x821f95b0): the Target label arrow 53.4 px above him
				own.atk_t = 0.0
				own.atk_iv = 0.0   # +0xf66c is 0 from the ctor and the entrance does not touch it: the first roll is the first chooser run after the entrance
				own._change(own.S_WAIT)
				own.rdy = true

func _make_ghost() -> void:   # the last pass-1 frame, left at the same place to grow and fade (pass 1 keeps drawing in sub 8)
	if own.get_parent() == null:
		return
	own._ghost = Node2D.new()
	own._ghost.position = own.position
	own._ghost.rotation = own.rotation
	own._ghost.scale = own.scale
	own._ghost.z_index = own.z_index
	own._ghost.z_as_relative = false
	for c in own.get_children():
		if c is Sprite2D and c.visible:
			var s := Sprite2D.new()
			s.texture = c.texture
			s.material = c.material
			s.centered = c.centered
			s.offset = c.offset
			s.transform = c.transform
			s.z_index = c.z_index
			own._ghost.add_child(s)
		elif c is AnimatedSprite2D and c.visible and c.sprite_frames != null:
			var s := Sprite2D.new()
			s.texture = c.sprite_frames.get_frame_texture(c.animation, c.frame)
			s.material = c.material
			s.centered = c.centered
			s.offset = c.offset
			s.transform = c.transform
			s.flip_h = c.flip_h
			s.z_index = c.z_index
			own._ghost.add_child(s)
	for i in 4:   # the pass-1 strings fade with it (alpha +0xf3f8 x 0.784)
		var ln := Line2D.new()
		var hp: Vector2 = own.limbs[i].pos[2] - own.position
		ln.points = PackedVector2Array([hp, Vector2(hp.x, -own.position.y / maxf(own.scale.y, 0.01))])
		ln.width = 1.0
		ln.gradient = Gradient.new()
		ln.gradient.offsets = PackedFloat32Array([0.0, 1.0])
		ln.gradient.colors = PackedColorArray(own.STRING_COLS)
		own._ghost.add_child(ln)
	own.get_parent().add_child(own._ghost)
