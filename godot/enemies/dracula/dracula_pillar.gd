# Dracula form 1 fire pillars: the controller (ctor 0x824bfa80, vtable 0x821eb6c0, mode update 0x824bfcc0, wallcast 0x824c0a90) and the pillar
# (ctor 0x824c0eb0, vtable 0x821eb630, update 0x824c11c0, region 0x824c20d0), docs/enemies/x1dr00.md "Fire-pillar controller" / "Pillar". Built 2026-11-10.
# Rule 9: NOT breakable (region flags 0x20100 carry no bit 8, no HP, vt+0x5c is an empty stub). Power = ATK x 1.25 (the controller copies it to every pillar).
# Draw 0x824c1838 (pass 4, CONFIRMED): base flames = p_com00 anim 0x40 looped (flame 0 at the base at once, flames 1 / 2 at +-8 px after 0.5 s, each scaling 0 -> 1 at 2 / s), the column =
# hibashira (48 x 128) tiled upward in 128 px steps, 48 w px wide, middle w of u, v scrolling 5 / s, additive, white; none without a ceiling within 1024 px. The fire SE (SE_GM_HIBASIRA_FIRE 0x114) follows flame 2 full + extra_delay (+0x1e4) and LOOPS from state 4 until state 5 or the pillar's removal (SePlayer.play_loop / stop, pass 7). INFERRED: a ceiling-less pillar region spans base - 1024 (pass 7: the region has no +0x1dc gate, it always spans to the stored top).
class_name DraculaPillarCtl extends Node2D

const SPACING_FAR := 192.0
const SE_WARN := 0x115   # SE_GM_HIBASIRA_WARNING 277
const SE_FIRE := 0x114   # SE_GM_HIBASIRA_FIRE 276

var boss: Node = null
var base := Vector2.ZERO          # B
var s := 1.0                      # direction sign
var type := 0                     # +0x1e0
var stored: Array = []            # stored target points
var atk := 0.0                    # ATK x 1.25
var room := 0
var is_solid: Callable = Callable()
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var mode := 1
var mt := 0.0
var spacing := SPACING_FAR
var covered := 0.0
var pillars: Array = []

func _ready() -> void:
	room = int(room_at.call(base)) if room_at.is_valid() else 0

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func wallcast(p: Vector2, sg: float, dist: float) -> Vector2:   # 0x824c0a90
	var x := p.x
	var steps := int(dist)
	for i in range(1, steps + 1):
		if _solid(Vector2(p.x + sg * i, p.y)):
			return Vector2(x, p.y)
		x = p.x + sg * i
	return Vector2(p.x + sg * dist, p.y)

func _pillar(at: Vector2) -> DraculaPillar:
	var d := DraculaPillar.new()
	d.boss = boss
	d.base_pt = at
	d.atk = atk
	d.is_solid = is_solid
	if spawn_shot.is_valid():
		spawn_shot.call(d)
	elif get_parent() != null:
		get_parent().add_child(d)
	d.start()
	pillars.append(d)
	return d

func _room(p: Vector2) -> int:
	return int(room_at.call(p)) if room_at.is_valid() else room

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
		for p in pillars:
			if is_instance_valid(p):
				p.queue_free()
		queue_free()
		return
	mt += dt
	match mode:
		1:
			mt = 0.0
			match type:
				1:
					spacing = 72.0
					mode = 2
				2:
					spacing = 72.0
					mode = 4
				3:
					spacing = 54.0
					mode = 4
				_:
					spacing = SPACING_FAR
					mode = 2
		2:
			if type == 1:
				if stored.is_empty():
					base = base + Vector2(72.0 * s, 0.0)
				else:
					base = Vector2(stored[0].x - 36.0 * s, stored[0].y)
			base = wallcast(base, s, 16.0)
			_pillar(base)
			var q := wallcast(base, s, spacing)
			_pillar(q)
			covered = absf(q.x - base.x)
			mode = 3
			mt = 0.0
		3:
			if mt >= 0.5:
				mode = 4
				mt = 0.0
		4:
			if mt >= 0.5:
				_row_or_extra()
				mode = 5
				mt = 0.0
		5:
			if mt >= 2.0:
				for p in pillars:
					if is_instance_valid(p):
						p.end()
				mode = 6
		6:
			pillars = pillars.filter(func(p): return is_instance_valid(p) and not p.dead)
			if pillars.is_empty():
				queue_free()

func _row_or_extra() -> void:
	if type >= 2:
		var step := spacing * (0.75 if type == 3 else 1.0)
		for i in 8:
			var at := base + Vector2(float(i) * step * s, 0.0)
			if _room(at) == room and not _solid(at):
				_pillar(at)
	elif stored.is_empty():
		_pillar(wallcast(base, s, spacing / 2.0))
	else:
		for j in stored.size():
			var pt: Vector2 = stored[j]
			if (pt.x - base.x) * s > 0.0 and pt.distance_to(base) < covered:   # in front and the 2D distance from B below `covered`
				_pillar(pt)
			else:
				_pillar(base + Vector2(covered / float(stored.size() + 1) * s, 0.0))


# ---- one pillar
class DraculaPillar extends Node2D:
	var boss: Node = null
	var base_pt := Vector2.ZERO
	var top := Vector2.ZERO
	var atk := 0.0
	var flags := 0x40020100
	var player_rehit := 2.0   # 0x824c23fc
	var harmful := false
	var dead := false
	var state := 0
	var has_ceiling := false   # +0x1dc: the ceiling ray found a ceiling within 1024 px (the column is drawn only then)
	var extra_delay := 0.0     # +0x1e4: extra warning after flame 2 is full (DRA3's short pillars 0.5)
	var flames: Array = []     # 3 x {pt, delay, on, k, node}: base flames (p_com00 anim 0x40, looped)
	var w := 0.0               # width factor +0x1c8
	var al := 0.0              # alpha factor +0x1d4 (not used by the draw)
	var scroll := 0.0
	var life := 0.0
	var life_max := 15.0       # +0x1e8 set (DRA3's short pillars): 0.5 s after the fire starts
	var is_solid: Callable = Callable()
	var tex_h := 128.0
	var fire_loop: AudioStreamPlayer2D = null   # the looping SE_GM_HIBASIRA_FIRE handle (state 4 .. state 5)

	func _ready() -> void:
		z_index = DrawOrder.FRONT
		material = DraculaFx.add_material()
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

	func start() -> void:
		var p := base_pt
		for i in 256:   # the base is snapped to the floor: tile ray 256 px down
			if is_solid.is_valid() and is_solid.call(p):
				break
			p.y += 1.0
		base_pt = p if is_solid.is_valid() and is_solid.call(p) else base_pt
		state = 1
		scroll = randf()

	func end() -> void:
		if state < 5:
			state = 5
			_stop_fire()

	func _stop_fire() -> void:
		if fire_loop != null:
			SePlayer.stop(fire_loop)
			fire_loop = null

	func _exit_tree() -> void:
		_stop_fire()

	func region() -> Rect2:   # 0x824c20d0, only while w >= 0.5
		if w < 0.5:
			return Rect2()
		return Rect2(Vector2(top.x - 16.0 * w, top.y), Vector2(32.0 * w, base_pt.y - top.y))

	func hit_rects() -> Array:
		var r := region()
		return [] if r.size == Vector2.ZERO else [r]

	func _reset_flames() -> void:   # state 1: flame 0 at the base (delay 0), flames 1 / 2 at base + (+-8, 0) (delay 0.5 s), scale 0
		for f in flames:
			if is_instance_valid(f.node):
				f.node.queue_free()
		flames.clear()
		var offs := [0.0, 8.0, -8.0]
		for i in 3:
			var at := base_pt + Vector2(offs[i], 0.0)
			var n := FxSprite.spawn(self, 0x40, at, true)
			if n != null:
				n.z_index = DrawOrder.FRONT
				n.visible = false
				n.scale = Vector2.ZERO
			flames.append({"pt": at, "delay": 0.0 if i == 0 else 0.5, "on": false, "k": 0.0, "node": n})

	func _sync_flames() -> void:
		for f in flames:
			var n: Node2D = f.node
			if is_instance_valid(n):
				n.visible = f.on
				n.scale = Vector2.ONE * f.k

	func column_tiles() -> int:   # 128 px tiles of the column (whole ones + one partial for the rest)
		return int(ceil(maxf(base_pt.y - top.y, 0.0) / tex_h))

	func column_width() -> float:   # drawn width 48 w (the hit region is 32 w)
		return 48.0 * w

	func _physics_process(delta: float) -> void:
		var dt := minf(delta, Player.DT_MAX)
		if dead:
			return
		if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
			dead = true
			_stop_fire()
			queue_free()
			return
		match state:
			1:   # ceiling ray from the base up to base.y - 1024 (INFERRED: no ceiling -> the region spans base - 1024, no column)
				top = Vector2(base_pt.x, base_pt.y - 1024.0)
				has_ceiling = false
				for i in range(1, 1025):
					if is_solid.is_valid() and is_solid.call(Vector2(base_pt.x, base_pt.y - i)):
						top = Vector2(base_pt.x, base_pt.y - i)
						has_ceiling = true
						break
				_reset_flames()
				state = 2
			2:   # flame 0 on, the warning sound
				if not flames.is_empty():
					flames[0].on = true
				SePlayer.enemy_play(self, DraculaPillarCtl.SE_WARN, base_pt)
				state = 3
			3:   # flames: off ones count their delay down and switch on, on ones grow 0 -> 1 at 2 / s; flame 2 full -> extra delay -> the fire
				for f in flames:
					if not f.on:
						f.delay -= dt
						if f.delay <= 0.0:
							f.on = true
					if f.on:
						f.k = minf(f.k + 2.0 * dt, 1.0)
				if flames.is_empty() or flames[2].k >= 1.0:
					extra_delay -= dt
					if extra_delay <= 0.0:
						state = 4
						harmful = true
						fire_loop = SePlayer.enemy_loop(self, DraculaPillarCtl.SE_FIRE, base_pt)
			4:
				w = minf(w + 2.0 * dt, 1.0)
				al = minf(al + 2.0 * dt, 1.0)
				scroll = fposmod(scroll + 5.0 * dt, 1.0)
				life += dt
				if life > life_max:
					state = 5
					_stop_fire()
			5:
				w = maxf(w - 2.0 * dt, 0.0)
				al = maxf(al - 2.0 * dt, 0.0)
				if w <= 0.0:
					_stop_fire()
					state = 6
					harmful = false
					dead = true
					queue_free()
					return
		harmful = state >= 4 and w >= 0.5
		queue_redraw()

	func _draw() -> void:
		_sync_flames()
		if state < 4 or not has_ceiling or w <= 0.0:
			return
		var t := DraculaFx.tex("hibashira")
		if t == null:
			return
		var hw := 24.0 * w
		var u0 := 0.5 - 0.5 * w
		var u1 := 0.5 + 0.5 * w
		var y := base_pt.y
		var total := base_pt.y - top.y
		var done := 0.0
		while done < total:
			var seg := minf(tex_h, total - done)
			var q := PackedVector2Array([Vector2(base_pt.x - hw, y - seg), Vector2(base_pt.x + hw, y - seg), Vector2(base_pt.x + hw, y), Vector2(base_pt.x - hw, y)])
			var uv := PackedVector2Array([Vector2(u0, -scroll), Vector2(u1, -scroll), Vector2(u1, seg / tex_h - scroll), Vector2(u0, seg / tex_h - scroll)])
			draw_polygon(q, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uv, t)
			y -= seg
			done += seg
