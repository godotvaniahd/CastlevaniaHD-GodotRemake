class_name AsyuDeath extends RefCounted
# Split out of EnemyAsyu (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyAsyu

func _init(p_g: EnemyAsyu) -> void:
	own = p_g

# ---- death 0x82265008 .. 0x82265d68 (docs/enemies/asyu.md Stage C2..C5)
func _s_death(dt: float) -> void:
	match own.state:
		own.S_D0:
			if own.ent:
				own.boss_music_stop.emit()   # [0x8291d9d0]+0x24 = 1
				own.finish_voice()   # 0x82265008
				own.pair(56, false)
				own.vel = Vector2.ZERO
				own.ent = false
			if own._wt(dt, 0.33):
				own._go(own.S_D1)
		own.S_D1:   # 0x82265148: die2 loop; a kirakira every 0.1 s for 1.05 s, then both parts freeze and the statue is shown
			if own.ent:
				own.pair(58, true)
				own._chip_t = 0.0
				own.ent = false
			own._chip_t += dt
			while own._chip_t >= 0.1:
				own._chip_t -= 0.1
				_kira()
			if own.t >= 1.05:
				own.spr.pause()
				own.spr2.pause()
				own.wall1.visible = true
				own._go(own.S_D2)
			else:
				own.t += dt
		own.S_D2:   # 0x82265478: wipe + reveal + strips; at 5.5 s the wall breaks
			if own.ent:
				own._se("VX_ASH_OUT")
				own._se("SE_BS_ASH_OUT")
				own._reveal = -1.0
				own._strip_acc = 0.0
				own._ia = 0
				own._ib = 0
				_grids()
				own.ent = false
			if own.t < 3.0:
				own._strip_acc += dt
				while own._strip_acc >= 0.02:
					own._strip_acc -= 0.02
					_strip()
			if own._reveal < 4.0:
				own._reveal += dt
			if own.t >= 5.5:   # the exe clock counts from this state's entry
				_break_wall()
				own._go(own.S_D3)
			else:
				own.t += dt
				_wipe()
		own.S_D3:
			if own.ent:
				own._se("SE_GM_KABE_KOWARERU")
				own.ent = false
			if own._wt(dt, 1.0):
				own._rel_i = 0
				own._rel_t = 0.0
				own._fade_t = 0.0
				own._go(own.S_D4)
		own.S_D4:   # 0x82265d68: one cell of 0x821dd7a8 every 0.05 s; after the 34th the clock fades every cell (255 x (1 - t / 3)), removed at 3 s
			if own._rel_i < own.RELEASE.size():
				own._rel_t += dt
				while own._rel_t >= 0.05 and own._rel_i < own.RELEASE.size():
					own._rel_t -= 0.05
					_release_cell(own.RELEASE[own._rel_i])
					own._rel_i += 1
			elif own._fade_t >= 3.0:
				own.removed = true
				own.visible = false
			else:
				own._fade_t += dt
				for c in own._shards:
					c.n.modulate.a = clampf(1.0 - own._fade_t / 3.0, 0.0, 1.0)
	_strip_update(dt)
	_shard_update(dt)
	_chip_update(dt)

func _local(world: Vector2) -> Vector2:
	return world - own.position

# 0x82265148: effect 0x82233840 (p_asyu anim 4 / 5) at P + (frand(-25, 25), frand(-40, 0)), acceleration (0, -300), life 0.7 s fading, layer 2, depth 15000
func _kira() -> void:
	AsyuFx.kira(own, Vector2(own.rng.randf_range(-25.0, 25.0), own.rng.randf_range(-40.0, 0.0)), own.KIRA_ACC, own.KIRA_LIFE, own.WALL_Z + 1, own.rng)

# 0x82265478 draw (Stage C2): body, cape and statue as 1 x 1 grids. Godot: Sprite2D copies of the frozen frames, cropped by region.
func _grids() -> void:
	own._gb = _grid_of(own.spr, 0)
	own._gc = _grid_of(own.spr2, -1)   # the cape grid draws all its cells (no layer passes in this state)
	own._gc.modulate.a = 128.0 / 255.0
	own._gb_pos = own._gb.position
	own._gc_pos = own._gc.position
	own.spr.visible = false
	own.spr2.visible = false
	own.cape0.visible = false
	own.cape1.visible = false

func _grid_of(a: AnimatedSprite2D, z: int) -> Sprite2D:
	var g := Sprite2D.new()
	g.texture = a.sprite_frames.get_frame_texture(a.animation, a.frame)
	g.centered = false
	g.material = own.spr.material
	g.position = a.position
	g.offset = a.offset
	g.flip_h = a.flip_h
	g.z_index = z
	own.add_child(g)
	return g

# crop: rows [top k0 .. k1] of the texture stay (top v = k0: the image is cut away, not squashed)
func _crop(g: Sprite2D, base: Vector2, k0: float, k1: float) -> void:
	if g == null or g.texture == null:
		return
	var w := float(g.texture.get_width())
	var h := float(g.texture.get_height())
	var y0 := clampf(k0, 0.0, 1.0) * h
	var y1 := clampf(k1, 0.0, 1.0) * h
	g.region_enabled = true
	g.region_rect = Rect2(0.0, y0, w, maxf(y1 - y0, 0.0))
	g.position = base + Vector2(0.0, y0)
	g.visible = y1 > y0

func _wipe() -> void:
	_crop(own._gb, own._gb_pos, clampf(own.t / 3.0, 0.0, 1.0), 1.0)                       # body: 0x821df680 = 1/3
	_crop(own._gc, own._gc_pos, clampf((own.t - 1.2) * 0.952381, 0.0, 1.0), 1.0)          # cape: 1.2 .. 2.25 s
	own._hold_walls()
	_crop(own.wall1, own.wall1.position, 0.0, clampf(own._reveal / 3.0, 0.0, 1.0))        # statue revealed from the top, t = 1 .. 4 s

func _statue_pt() -> Vector2:   # the statue object's point (Init: x + facing x 6, y - 20)
	return own._home + Vector2(6.0 * float(own.facing), -20.0)

# 0x82266de8 strip (Stage C4): from her wipe line into the statue in 1 s
func _strip() -> void:
	var tt := own.t / 3.0
	if own._ia < own.STRIP_ROW_A.size() - 1 and own.STRIP_ROW_A[own._ia][2] < tt:
		own._ia += 1
	if own._ib < own.STRIP_ROW_B.size() - 1 and own.STRIP_ROW_B[own._ib][2] < tt:
		own._ib += 1
	var k := clampf(1.0 - tt, 0.0, 1.0)
	var wa := own.rng.randf_range(own.STRIP_ROW_A[own._ia][0], own.STRIP_ROW_A[own._ia][1])
	var wb := own.rng.randf_range(own.STRIP_ROW_B[own._ib][0], own.STRIP_ROW_B[own._ib][1])
	var a := Vector2(own.position.x + float(own.facing) * wa, own.position.y - 56.0 * k)
	var sp := _statue_pt()
	var sg := 1.0 if own.wall1.flip_h else -1.0
	var b := Vector2(sp.x + sg * wb, sp.y - 80.0 * k)
	var v0 := Vector2(own.rng.randf_range(-400.0, 400.0), own.rng.randf_range(-400.0, 0.0))
	var n := FxSprite.spawn_from(own, AsyuFx.frames(), AsyuFx.material(), 4 if (own.rng.randi() & 0xff) <= 127 else 5, _local(a), true)
	if n == null:
		return
	n.vel = v0
	n.accel = 2.0 * (b - a - v0)   # 0x821f8940 = 2: pos += v dt, v += a dt lands on B at 1 s
	n.z_as_relative = false
	n.z_index = DrawOrder.layer_depth(5, 15001.001)
	n.set_meta("a", a)
	n.set_meta("b", b)
	n.set_meta("v0", v0)
	own._strips.append({"n": n, "t": 0.0, "first": true})

func _strip_update(dt: float) -> void:
	var i := own._strips.size() - 1
	while i >= 0:
		var s = own._strips[i]
		if not is_instance_valid(s.n):
			own._strips.remove_at(i)
			i -= 1
			continue
		if s.first:
			s.first = false
			AsyuFx.ComSpark.spawn(own, s.n.position, DrawOrder.layer_depth(5, 15000.001) - 1)
		s.t += dt
		if s.t >= 1.0:   # life +0x94
			AsyuFx.ComSpark.spawn(own, s.n.position, DrawOrder.layer_depth(5, 15000.001) - 1)
			s.n.queue_free()
			own._strips.remove_at(i)
		i -= 1

# 5.5 s (Stage C5): her point moves to the wall point; the cracked wall (frame 2) replaces wall + statue; every cell is registered (0x82247d00) and gets
# a falling chip 0x822673d0 with one smoke puff.
func _break_wall() -> void:
	for g in [own._gb, own._gc]:
		if g != null:
			g.visible = false
	own.spr.visible = false
	own.spr2.visible = false
	own.wall0.visible = false
	own.wall1.visible = false
	own.exe_terrain.clear()   # 0x822659a4: +0x125 = 0 and the probe counts 0 (no more base collision)
	own._wall_pt = own._home + Vector2(0.0, 2.0)
	own.position = own._wall_pt
	own._hold_walls()
	var fr = own.sf.get_meta("frames")[own.BREAK_FRAME]
	var parts: Array = fr.get("parts", [])
	for i in parts.size():
		var pt = parts[i]
		var c := own._wall_pt + Vector2(float(fr.ox) + float(pt[0]) + float(pt[2]) * 0.5, float(fr.oy) + float(pt[1]) + float(pt[3]) * 0.5)
		var path := "%s/frames/%03d_p%d.png" % [own.asset_dir, own.BREAK_FRAME, i]
		var n := Sprite2D.new()
		if ResourceLoader.exists(path):
			n.texture = load(path)
		n.material = own.spr.material
		n.centered = true
		n.position = _local(c)
		n.z_as_relative = false
		n.z_index = own.WALL_Z
		own.add_child(n)
		own._shards.append({"n": n, "c": c, "v": Vector2.ZERO, "spin": 0.0, "go": false, "stop": false})
		_chip_at(c)

# 0x822673d0: p_asyu FRAME 3 + rand(0, 3), scale frand(0.3, 0.7), velocity (frand(-20, 20), 0), gravity 350, angle / spin frand(-3, 3); layer 3, depth 15000.035;
# first update one p_com00 smoke {scale frand(0.6, 1) -> frand(0.8, 1.2), life frand(1.8, 2.2), colour 0xdd990090, rise frand(20, 40)}; removed on a solid tile
func _chip_at(c: Vector2) -> void:
	var fid := 3 + own.rng.randi_range(0, 3)
	var f = own.sf.get_meta("frames")[fid]
	var s := Sprite2D.new()
	s.texture = OpdLoader.held("%s/%s" % [own.asset_dir, f.png])
	s.material = own.spr.material
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)
	s.position = _local(c)
	s.scale = Vector2.ONE * own.rng.randf_range(0.3, 0.7)
	s.rotation = own.rng.randf_range(-3.0, 3.0)
	s.z_as_relative = false
	s.z_index = DrawOrder.layer_depth(3, 15000.035)
	own.add_child(s)
	own._chips.append({"n": s, "p": c, "v": Vector2(own.rng.randf_range(-20.0, 20.0), 0.0), "spin": own.rng.randf_range(-3.0, 3.0), "smoke": true})

func _chip_update(dt: float) -> void:
	var i := own._chips.size() - 1
	while i >= 0:
		var c = own._chips[i]
		if c.smoke:
			c.smoke = false
			var sm := FxSprite.smoke(own, c.n.position, own.rng.randf_range(1.8, 2.2), own.rng.randf_range(0.6, 1.0), own.rng.randf_range(0.8, 1.2), own.rng.randf_range(20.0, 40.0), 0x90)
			if sm != null:
				sm.modulate = Color8(0xdd, 0x99, 0x00, 0x90)
				sm.z_as_relative = false
		c.p += c.v * dt
		c.v.y += 350.0 * dt   # 0x821dc8dc
		c.n.rotation += c.spin * dt
		c.n.position = _local(c.p)
		if own._solid(c.p):
			c.n.queue_free()
			own._chips.remove_at(i)
		i -= 1

func _release_cell(k: int) -> void:
	if k >= own._shards.size():
		return
	var s = own._shards[k]
	s.go = true
	s.v = Vector2(own.rng.randf_range(-25.0, 25.0), 0.0)
	s.spin = own.rng.randf_range(-TAU, TAU)

# base part integrator 0x82247fd0 (vt+0xac; the DLL wrapper's copy is 0x82259fe8): pos += v dt, angle += spin dt, released cells fall (vy += 400 dt); a cell
# on a solid tile is pushed out (bounce 0) and calls the class hook vt+0xa4 `0x82266050`, see _cell_contact
func _shard_update(dt: float) -> void:
	for s in own._shards:
		if not s.go or s.stop:
			continue
		s.v.y += 400.0 * dt
		var nc: Vector2 = s.c + s.v * dt
		if own._solid(nc):
			_cell_contact(s)
			continue
		s.c = nc
		s.n.rotation = wrapf(s.n.rotation + s.spin * dt, -PI, PI)
		s.n.position = _local(s.c)

# part-contact hook 0x82266050 (PH-4): the slot goes off (the cell stays where it is), one p_com00 smoke 0x8222dd18 {life 0.8, scale frand(0.8, 1.2) ->
# frand(1.8, 2.2), colour 0xdd990090, rise frand(20, 40), type 2, depth 65535} at the cell and the cue SE_GM_IWA_CHAKUTI at her point
func _cell_contact(s: Dictionary) -> void:
	s.stop = true
	var sm := FxSprite.smoke(own, s.n.position, 0.8, own.rng.randf_range(0.8, 1.2), own.rng.randf_range(1.8, 2.2), own.rng.randf_range(20.0, 40.0), 0x90)
	if sm != null:
		sm.modulate = Color8(0xdd, 0x99, 0x00, 0x90)
		sm.z_as_relative = false
	own._se("SE_GM_IWA_CHAKUTI")
