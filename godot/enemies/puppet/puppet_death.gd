class_name PuppetDeath extends RefCounted
# Split out of EnemyPuppet (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyPuppet

func _init(p_g: EnemyPuppet) -> void:
	own = p_g

# ---- state 8 death (0x822b48a0, simplified shatter)
func _death_step(dt: float) -> void:
	match own.sub:
		0:
			own.parts_hidden = true
			own.play(12, true)   # loops: the head shivers
			own._se("VX_PAPET_OUT")
			own.boss_music_stop.emit()   # [0x8291d9d0]+0x24 = 1
			var cue := 0x10 | (own.rng.randi() & 1)   # 0x825c09a8 -> vt+0x10: (~r >> 8) & 1 | 0x10 = FINISH1 / FINISH2
			if own.target != null:
				SePlayer.voice(cue, own.target.position, own.target)   # killer +0xfc34 (0x8245cce8 = local player); target stands in, as Gergoth
			own.player_voice.emit(cue)
			_cancel_dolls()
			own.t = 0.0
			own.sub = 1
		1:
			own.t += dt
			own._limbs_update(dt)   # the limbs flail (death follower)
			if own.t >= 1.0 and own.spr._walk.completed:   # 0x822b4fe8: 1.0 s (0x82102fdc) and the running pass of anim 12 has ended
				own.play(13, false)
				own.sub = 2
		2:
			own._limbs_update(dt)
			if own.anim_finished():
				own.play(14, true)   # loops until the pieces have landed
				for i in 4:
					own._se("SE_BS_PUPPET_CRACK")
					own.arms[i][2].visible = false   # the animated hand part is hidden, the cracked frame parts 40 / 41 / 42 show
					_set_frame(own.arms[i][0], 40)
					_set_frame(own.arms[i][1], 41)
					own.arms[i][3].visible = true
				own.sub = 3
				own.t = 0.0
		3:
			own.t += dt
			own._limbs_update(dt)
			if own.t >= 1.5:
				_shatter()
				own.sub = 4
				own.t = 0.0
		4:
			own.t += dt
			if (own.t >= 3.0 or _all_landed()) and own.spr._walk.completed:   # and at the end of a pass of anim 14
				own.spr.visible = false
				_burst_head()
				own._se("SE_BS_PUPPET_OUT")
				own.sub = 5
				own.t = 0.0
		5:
			own.t += dt
			if own.t >= 3.0:
				own.removed = true   # +0x1d3: enemy finished (the boss chest appears)
				own.visible = false

func _cancel_dolls() -> void:
	for d in own._dolls:
		if is_instance_valid(d):
			d.cancel()
	own._dolls.clear()

func _set_frame(s: Sprite2D, frame: int) -> void:
	var f = own.sf.get_meta("frames")[frame]
	s.texture = OpdLoader.held("%s/%s" % [own.asset_dir, f.png])
	s.offset = Vector2(f.ox, f.oy)

# Pieces of a frame part (OPD frame parts, <= 16 per part as in 0x822b48a0): each is the part's sub-rect of the baked frame, flung by 0x82247d00(spin, bounce, ...).
func _pieces(frame: int, holder: Node2D, spin_lo: float, spin_hi: float, bounce: float, v_len: float, grav: float, delay_max: float, sgn: float) -> void:
	var f = own.sf.get_meta("frames")[frame]
	var tex := OpdLoader.held("%s/%s" % [own.asset_dir, f.png]) as Texture2D
	var parts: Array = f.get("parts", [])
	for k in mini(parts.size(), 16):
		var p: Array = parts[k]
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(p[0], p[1], p[2], p[3])
		s.texture = at
		s.material = own.spr.material
		s.centered = true
		s.z_index = 30
		var local := Vector2(f.ox + p[0] + p[2] * 0.5, f.oy + p[1] + p[3] * 0.5)
		s.position = holder.position + (local * holder.scale).rotated(holder.rotation)
		s.rotation = holder.rotation
		s.scale.x = holder.scale.x
		own.add_child(s)
		var v := Vector2.ZERO
		if v_len > 0.0:
			v = local.normalized() * own.rng.randf_range(v_len - 50.0, v_len + 50.0)
		own._shards.append({"n": s, "v": v, "spin": own.rng.randf_range(spin_lo, spin_hi) * sgn, "delay": own.rng.randf_range(0.0, delay_max), "landed": false, "bounce": bounce, "g": grav})

func _shatter() -> void:   # 0x822b48a0 sub 3: 12 parts, each piece delayed rand(0, 1.5) s, spin rand(0.94, 2.2) rad/s (sign flips per part), bounce 0.3, gravity 300, start velocity 0 (0x82931880)
	var k := 0
	for i in 4:
		for n in [0, 1, 3]:
			var holder: Node2D = own.arms[i][n]
			var fr := 40 if n == 0 else (41 if n == 1 else own.FR_HAND)
			_pieces(fr, holder, 0.9424778, 2.1991148, 0.3, 0.0, 300.0, 1.5, -1.0 if k % 2 == 1 else 1.0)
			holder.visible = false
			k += 1
	own._pieces_active = true

func _all_landed() -> bool:
	for s in own._shards:
		if not s.landed:
			return false
	return true

func _update_shards(dt: float) -> void:
	for s in own._shards:
		if s.delay > 0.0:
			s.delay -= dt
			continue
		if s.landed:
			continue
		s.v.y += s.g * dt
		s.n.position += s.v * dt
		s.n.rotation += s.spin * dt
		var w: Vector2 = s.n.position + own.position
		var hit := own._solid(w) if own.is_solid.is_valid() else w.y > own._dst_y + 40.0
		if hit:
			s.n.position -= s.v * dt
			if not s.get("noise_done", false):
				s["noise_done"] = true   # first contact: SE_BS_PUPPET_PARTS_FALL at the body (flag +0xfa28 per piece, 0x822af238)
				own._se("SE_BS_PUPPET_PARTS_FALL")
			s["contacts"] = int(s.get("contacts", 0)) + 1
			# vt+0xa4 0x822af688 on every contact: before the burst (+0xf726 clear) or after 3 contacts the piece is removed in a smoke puff
			# (0x822b7bb0: smoke 0x8222dd18, scale rand(1.5, 2)) and counted as landed (+0xfaec); otherwise it bounces (x bounce factor)
			if not own.burst_on or s.contacts > 2:
				s.landed = true
				s.n.visible = false
				_smoke(w)
			elif s.v.length() * s.bounce < 1.0:   # 0x82247fd0: restitution x |v| < 1 -> at rest
				s.v = Vector2.ZERO
				s.spin = 0.0
			else:   # reflected on the probe that pushed it out (wall: x, floor / ceiling: y), x restitution
				var wall := own.is_solid.is_valid() and not own._solid(w - Vector2(s.v.x * dt, 0.0)) and own._solid(w - Vector2(0.0, s.v.y * dt))
				s.v = Vector2(-s.v.x, s.v.y) * s.bounce if wall else Vector2(s.v.x, -s.v.y) * s.bounce
				s.spin *= s.bounce

func _smoke(at: Vector2) -> void:
	if own.get_parent() != null:
		PuppetFx.shard_smoke(own.get_parent(), at)   # 0x822b7bb0


func _burst_head() -> void:   # part 15 (frame 39): pieces fly outward along their own offset at rand(550, 650) px/s, spin +-9.42 rad/s, bounce 0.75, gravity 600; + fire / smoke at the body
	own.burst_on = true   # +0xf726
	var holder := Node2D.new()
	_pieces(39, holder, -9.42477, 9.42477, 0.75, 600.0, 600.0, 0.0, 1.0)
	holder.free()
	if own.get_parent() != null:
		PuppetFx.death_burst(own.get_parent(), own.position)   # 0x822b7d40
