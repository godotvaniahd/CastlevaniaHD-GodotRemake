class_name DullahanDeath extends RefCounted
# Split out of EnemyDullahan (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyDullahan

func _init(p_g: EnemyDullahan) -> void:
	own = p_g

func _death(dt: float) -> void:   # 0x82305060
	match own.sub:
		0:
			own._play(own.A_DEATH, false)
			own.vel = Vector2.ZERO
			own.sword = false
			own.sub = 1
		1:
			if own._at_step(2):   # neck flame 0x823096a0 at pts4 record 8
				own._neck_flame()
				own._fire_t = 0.0
				own.sub = 2
		2:
			own._fire_t += dt
			if not own.jp.finished or own.hstate != own.H_GONE:
				if own._fire_t > own.FIRE_SE_T:
					own._fire_t -= own.FIRE_SE_T
					own._se(own.SE_FIRE)
				return
			_break_up()
			own._se(own.SE_BREAK)
			own.sub = 3
		3:
			if _pieces_think(dt):
				own.state = own.S_GONE
				own.visible = false
				own.removed = true

func _break_up() -> void:   # 20 pieces (0x82309ca8), one per joint with its own OPD frame and delay
	for e in own.PIECES:
		var j: int = e[0]
		var s: Sprite2D = own.jp.sprites[j]
		var fr: int = e[1]
		var c := Sprite2D.new()
		c.centered = false
		c.material = s.material
		if fr < own.jp.frames.size() and own.jp.frames[fr].tex != null:
			var f = own.jp.frames[fr]
			c.texture = f.tex
			c.flip_h = s.flip_h
			c.offset = Vector2(-f.ox - f.w if s.flip_h else f.ox, f.oy)
		c.position = own.jp.position + s.position
		c.position = Vector2(int(c.position.x + own.position.x), int(c.position.y + own.position.y)) - own.position
		c.rotation = s.rotation
		c.scale = s.scale
		c.flip_v = s.flip_v
		c.z_index = s.z_index
		own.add_child(c)
		own.jp.detached[j] = true
		own._pieces.append({"n": c, "world": own.position + c.position, "frame": fr, "delay": float(e[2]) * own.PIECE_T, "t": 0.0, "v": Vector2.ZERO, "falling": false, "g": own.PIECE_G, "landed": false, "done": false,
			"w": own._random_range(PI / 12.0, PI / 4.0) * (1.0 if c.rotation > 0.0 else -1.0)})
	for s in own.jp.sprites:
		s.visible = false

func _pieces_think(dt: float) -> bool:   # 0x82309e48 per piece; true when all are done
	var all_done := true
	for p in own._pieces:
		if p.done:
			continue
		all_done = false
		var c: Sprite2D = p.n
		p.t += dt
		if not p.falling:
			if p.t <= p.delay: continue
			p.falling = true
			p.t = 0.0
		p.v.y += p.g * dt
		p.world = p.get("world", own.position + c.position) + p.v * dt
		c.position = Vector2(int(p.world.x), int(p.world.y)) - own.position
		c.rotation += p.w * dt
		var world: Vector2 = p.world
		var bottom := _bottom(p)
		var solid := own.hit.tile_px(int(world.x), int(world.y) + bottom) != 0 if own.hit != null else own._solid(Vector2(int(world.x), int(world.y) + bottom))
		if solid:
			if not p.landed:
				p.landed = true   # piece smoke 0x82309bc0 (first floor touch)
				FxSprite.smoke(own._fx_parent(), own.position + c.position, own.SMOKE_LIFE, own.SMOKE_S0, own.SMOKE_S1, own.SMOKE_RISE, own.SMOKE_ALPHA)
				own.fx_n += 1
				p.t = 0.0
			p.v = Vector2(p.v.x * own.PIECE_BOUNCE.x, p.v.y * own.PIECE_BOUNCE.y)
			if absf(p.v.y) < own.PIECE_STOP:
				p.v = Vector2.ZERO
				p.g = 0.0
				p.w = 0.0
		if p.landed:
			if p.t >= own.PIECE_FADE:
				p.done = true
				c.visible = false
			else:
				c.modulate.a = 1.0 - p.t / own.PIECE_FADE
	return all_done

func _bottom(p: Dictionary) -> int:   # 0x8230a220: rotated first frame box, maximum y
	var f = own.jp.frames[int(p.frame)]
	if f.boxes.is_empty(): return 0
	var b = f.boxes[0]
	var c: Sprite2D = p.n
	var x := -float(b.x) - float(b.w) if c.flip_h else float(b.x)
	var y := float(b.y)
	var bottom := -INF
	for point in [Vector2(x, y), Vector2(x + b.w, y), Vector2(x, y + b.h), Vector2(x + b.w, y + b.h)]:
		bottom = maxf(bottom, point.rotated(-c.rotation).y)
	return int(bottom)
