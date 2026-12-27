# Aliorumnas's spell object 0x82230150 (vtable 0x821e0c60; update 0x82230300, grid 0x822308d8, draw 0x82230818 / 0x822311b8, flight
# init 0x82231388, flight 0x82230a00, return 0x82231650 / 0x82231000, learn at the state 5 end) per docs/enemies/maze.md "Spell object"
# (listing, 2026-10-31). A 32 x 32 glyph frame (p_glyph00 frame = kind: 0 Ignis, 1 Grando, 2 Fulgur) drawn as a 4 x 4 mesh whose 5 x 5
# corners are particles. About 0.8 s after the cast (after the triangle child's 0.6 s grow) it decides once: a player who absorbs
# glyphs (Shanoa in state 0x21, Player.absorbs_glyphs()) within 400 px -> the particles fly to her (result 2, then 3 = taken: the maze
# loses that spell, the player may learn the glyph); nobody -> result 4 at once and the maze casts. Self-running stage node: it finishes
# (and frees itself) even when the maze dies.
class_name EnemyMazeSpell extends Node2D

const GLYPH_DIR := "res://assets/fx/glyph/glyph00"
const COM_DIR := "res://assets/fx/common/com00"
const SIZE := 32.0                 # table 0x821de314 (all kinds)
const T_TRIANGLE := 0.2            # state 0 (0x82103d38)
const NO_TARGET_T := 0.2           # +0x654
const FLIGHT_T := 2.5              # +0x65c: after it every particle finishes in exactly 0.2 s
const LEARN_T := 0.5               # state 5
const GOAL_UP := 12.0              # goal = player body centre - (0, 12) (0x821f8a00)
const SE_LEARN := 0x181            # SE_PL_GRIFF_LEARN (loop) during the flight
const SE_GET := 0x180              # SE_PL_GRIFF_GET on arrival
const ITEM_BASE := 0x80d           # learn item 2061 + kind (glyph category 9: Ignis, Grando, Fulgur)
const RARITY := [1, 1, 2, 3]       # glyphset rows 0..3 record +0x38 (3 = Nitesco, the Nova Skeleton's kind-3 glyph)
const NET_SKIP := ["target", "tri", "se_loop", "_mat"]   # online replica (NetVisuals): variables its _draw does not read

var kind := 0
var flip := false
var state := 0                     # +0x644
var t := 0.0                       # +0x650 / +0x658
var result := 1                    # +0x670: 1 running, 2 absorbing, 3 taken, 4 done
var target: Node2D = null          # +0x684 (written by the maze each frame)
var abort := false                 # +0x664
var goal := Vector2.ZERO           # +0x67c (world)
var fclock := 0.0                  # +0x660
var blink := 0                     # +0x66c: palette 0 / 2
var seed := 0                      # +0x640
var killed := false                # +0x35
var learned := -1                  # item given (tests)
var parts: Array = []              # 25 x {off, home, dir, v, w, k, delay, acc, arrived}
var tri: MazeSpellTriangle = null  # +0x688
var se_loop: AudioStreamPlayer2D = null
var tex: Texture2D
var _mat: ShaderMaterial

static var _gsf: SpriteFrames = null

static func spawn(parent: Node, at: Vector2, p_kind: int, p_flip: bool, p_seed: int) -> EnemyMazeSpell:
	var s := EnemyMazeSpell.new()
	s.kind = p_kind
	s.flip = p_flip
	s.seed = p_seed & 0x7fffffff
	s.position = at
	s.z_index = DrawOrder.EFFECT
	parent.add_child(s)
	return s

func _ready() -> void:
	if FileAccess.file_exists(GLYPH_DIR + "/object.json"):
		if _gsf == null:
			_gsf = OpdLoader.load_object(GLYPH_DIR)
		tex = _gsf.get_frame_texture("a%03d" % kind, 0)
		_mat = OpdLoader.make_material(GLYPH_DIR)
		material = _mat
	for r in 5:   # grid 0x822308d8: offset = home = (c x 0.25 S - 0.5 S, r x 0.25 S - 0.5 S)
		for c in 5:
			var h := Vector2(c * 0.25 * SIZE - 0.5 * SIZE, r * 0.25 * SIZE - 0.5 * SIZE)
			parts.append({"off": h, "home": h, "dir": Vector2.ZERO, "v": 0.0, "w": 0.0, "k": 0.0, "delay": 0.0, "acc": 0.0, "arrived": false})
	if not has_meta(NetVisuals.REPLICA):   # a copy on another console (NetVisuals replica) draws the glyph only: no effects of its own
		MazeSpellStreaks.spawn(get_parent(), position)   # 0x82231808: 20 streaks implode from a 42 px ring

## The maze's per-frame drive (Think state 4 sub 3): a new target while running / absorbing; switching away mid-absorb aborts.
func set_target(tgt: Node2D) -> void:
	if tgt != target and (result == 1 or result == 2):
		if result == 2 and target != null and not abort:
			abort = true
		target = tgt

func remove() -> void:   # vt+0x14: only the kill flag; honoured in state 7
	killed = true

func _physics_process(dt: float) -> void:
	match state:
		0:
			t += dt
			if t >= T_TRIANGLE:
				t = NO_TARGET_T
				tri = MazeSpellTriangle.spawn(get_parent(), position, flip, z_index - 1)
				state = 1
		1:
			t += dt
			if not is_instance_valid(tri):
				state = 7
			elif tri.ready_flag:
				state = 2
		2:
			if target != null and is_instance_valid(target):
				goal = _target_point(target) - Vector2(0, GOAL_UP)
				_flight_init()
				result = 2
				state = 3
			else:
				t += dt
				if t >= NO_TARGET_T:
					if is_instance_valid(tri):
						tri.set_mode(2)
						result = 4
						state = 6
					else:
						state = 7
		3:
			if abort:
				_se_stop()
				_return_init()
				state = 4
			else:
				if se_loop == null:
					_se_start()
				if _flight(dt):
					_se_stop()
					SePlayer.enemy_play(self, SE_GET, goal)
					if is_instance_valid(tri):
						tri.set_mode(1)
						MazeSpellRing.spawn(get_parent(), goal, z_index + 1)
						result = 3
						t = 0.0
						state = 5
					else:
						state = 7
		4:
			if _return(dt):
				abort = false
				state = 2
		5:
			_se_stop()
			t += dt
			if t >= LEARN_T:
				_learn()
				queue_free()
				return
		6:
			state = 7
		7:
			_se_stop()
			if killed:
				queue_free()
				return
	if state != 5:   # blink 0x822307a8: palette 0, 2, 0, 2 ...
		blink ^= 1
		if _mat != null: _mat.set_shader_parameter("palette_offset", 2 * blink)
	elif _mat != null:
		_mat.set_shader_parameter("palette_offset", 237)
	queue_redraw()

func _target_point(n: Node2D) -> Vector2:   # 0x82448730: the player's body centre (+0x60)
	return n.target_point() if n.has_method("target_point") else n.global_position + Vector2(0, -20.5)

# Flight init 0x82231388: per particle dir = unit(G - P), d = |G - P|, u = rank by d, k = 400 / d, w = clamp(1 - u, 0.2, 1),
# delay = (1.99 u + 0.01)^2 s.
func _flight_init() -> void:
	var dmin := INF
	var dmax := -INF
	var ds: Array = []
	for p in parts:
		var d: float = (goal - (position + p.off)).length()
		ds.append(d)
		dmin = minf(dmin, d)
		dmax = maxf(dmax, d)
	for i in parts.size():
		var p: Dictionary = parts[i]
		var d: float = ds[i]
		var u := 0.0 if dmax - dmin < 0.00001 else (d - dmin) / (dmax - dmin)
		p.dir = (goal - (position + p.off)).normalized()
		p.v = 0.0
		p.k = 400.0 / maxf(d, 0.001)
		p.w = clampf(1.0 - u, 0.2, 1.0)
		p.delay = pow(1.99 * u + 0.01, 2.0)
		p.acc = 0.0
		p.arrived = false
	fclock = 0.0

# Flight 0x82230a00: phase 1 (t < 2.5) speed += (t >= delay) (200 - k L) dt, floor 12, offset += dir speed w dt; phase 2: acc =
# 50 (|G - P| - 0.2 speed) once, then speed += acc dt, offset += dir speed dt. Arrived when passed (dot < 0) or within 2 px.
func _flight(dt: float) -> bool:
	fclock += dt
	var n := 0
	for p in parts:
		if p.arrived:
			n += 1
			continue
		if fclock < FLIGHT_T:
			var l: float = (p.off - p.home).length()
			p.v = maxf(p.v + (1.0 if fclock >= p.delay else 0.0) * (200.0 - p.k * l) * dt, 12.0)
			p.off += p.dir * p.v * p.w * dt
		else:
			if absf(p.acc) <= 0.00001:
				p.acc = 50.0 * ((goal - (position + p.off)).length() - 0.2 * p.v)
			p.v += p.acc * dt
			p.off += p.dir * p.v * dt
		var r: Vector2 = goal - (position + p.off)
		if p.dir.dot(r) < 0.0 or r.length() < 2.0:
			p.off = goal - position
			p.v = 0.0
			p.arrived = true
			n += 1
	return n >= parts.size()

func _return_init() -> void:   # 0x82231650
	for p in parts:
		var d: Vector2 = p.home - p.off
		p.dir = d.normalized()
		p.v = 0.0
		p.acc = 50.0 * d.length()
		p.arrived = false
	fclock = 0.0

func _return(dt: float) -> bool:   # 0x82231000: home in exactly 0.2 s
	fclock += dt
	for p in parts:
		if fclock >= 0.2:
			p.off = p.home
			p.arrived = true
		else:
			p.v += p.acc * dt
			p.off += p.dir * p.v * dt
	return fclock >= 0.2

# State 5 end: item 2061 + kind if seed % 10000 < base(rarity) x 5 + 10 x LCK (0x823ca1e8), sent as collect message 0x104.
# Online (V-OBSERVED 2026-12-03: a guest's Shanoa learns the glyph on her own console): the host sends GLYPH [slot, kind, seed] to the target's console (StageObjects.net_learn),
# which runs the same roll with its player (`learn_for`). The spell itself ends on the host as before.
func _learn() -> void:
	if target == null or not is_instance_valid(target):
		return
	var objs := get_parent() as StageObjects
	if objs != null and objs.net_learn.is_valid():
		var slot := objs.players.find(target)
		if slot >= 0 and slot != objs.session.local_slot:
			objs.net_learn.call(slot, kind, seed)
			return
	learned = learn_for(target, kind, seed)

## The roll and the save: returns the item learned, -1 when the roll fails.
static func learn_for(player: Node, p_kind: int, p_seed: int) -> int:
	var lck := (int(player.lck) if "lck" in player else 0) + (int(player.lck_bonus) if "lck_bonus" in player else 0)
	if p_seed % 10000 >= LearnRoll.BASE[mini(RARITY[p_kind], 5)] * 5 + 10 * lck:
		return -1
	var sv = player.get("save")
	if sv != null and sv.has_method("acquire"):
		sv.acquire(ITEM_BASE + p_kind, 1)   # the player handler of 0x104 (0x82460f40) for glyphs is not traced: added like a pickup
	if Pickup.on_collect.is_valid():   # 0x104 -> 0x82459050: Item Score +100
		Pickup.on_collect.call(ITEM_BASE + p_kind, player)
	return ITEM_BASE + p_kind

func _se_start() -> void:
	SePlayer.played.append(SePlayer.cue(SE_LEARN))
	if not SePlayer.enabled:
		se_loop = AudioStreamPlayer2D.new()   # placeholder handle so the start runs once
		return
	var s := SePlayer.loop_stream(SePlayer.cue(SE_LEARN))
	se_loop = AudioStreamPlayer2D.new()
	if s != null:
		se_loop.stream = s
		se_loop.playback_type = AudioServer.PLAYBACK_TYPE_STREAM   # web "Sample" playback ignores loop points (BgmPlayer.create)
	se_loop.position = goal - position
	se_loop.max_distance = SePlayer.DIST_MAX
	se_loop.attenuation = 0.0   # the level carries the exe distance curves (SePlayer.level_db)
	se_loop.volume_db = SePlayer.level_db(SePlayer.cue(SE_LEARN), goal)
	add_child(se_loop)
	if s != null: se_loop.play()

func _se_stop() -> void:
	if se_loop != null and is_instance_valid(se_loop):
		se_loop.queue_free()
	se_loop = null

func _draw() -> void:
	if tex == null or state < 2:
		return
	if state == 5:   # whole glyph at the goal, scale 1 -> 2, alpha 255 (1 - 2t)
		var s := minf(2.0 * t, 1.0)
		var sz := Vector2(SIZE, SIZE) * (1.0 + s)
		var r := Rect2(goal - position - sz * 0.5, sz)
		if flip:
			draw_set_transform(Vector2(2.0 * (goal - position).x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(tex, r, false, Color(1, 1, 1, 1.0 - s))
		draw_set_transform(Vector2.ZERO)
		return
	for r in 4:   # 0x822311b8: quad (c, r) = particles k, k + 1, k + 6, k + 5 (k = 5 r + c); corner (c, r) = texel (8c, 8r)
		for c in 4:
			var k := 5 * r + c
			var pts := PackedVector2Array([parts[k].off, parts[k + 1].off, parts[k + 6].off, parts[k + 5].off])
			var u0 := float(c) / 4.0
			var u1 := float(c + 1) / 4.0
			if flip:
				u0 = 1.0 - u0
				u1 = 1.0 - u1
			var v0 := float(r) / 4.0
			var v1 := float(r + 1) / 4.0
			draw_colored_polygon(pts, Color.WHITE, PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]), tex)

func _exit_tree() -> void:
	_se_stop()


# Triangle child 0x82231a78 (vtable 0x821e0ca8; update 0x82231b90, draw 0x82231e30): p_com00 frame 387, palette shift 0xff, alpha 0xa0,
# spins 200 deg/s (+ unflipped), grows over 0.6 s to 1.7; mode 1 (taken): scale 1.7 + 3.25 t, alpha 160 (1 - 2.5 t), 0.4 s; mode 2
# (cast): alpha 255 - 425 t, 0.6 s; then gone. Afterimage (read 2026-11-09): the start slot 0x82231e80 runs 0x82233d28(0.4, 1.0, 0.16) on its
# trail component (+0x64, vtable 0x821e0cec); the p_com00 effect draw 0x82234418 draws the ghosts (0x82233de8) before the object and records a
# sample {clock, angle +0x28, frame 0x183, position, colour +0x54, flip, scale} (0x822341c8) every frame. Ghosts at clock - 0.16 k inside the
# 0.4 s life (two: f = 0.6 and 0.2), angle / scale interpolated between the samples around that time, scale x ((1 - 1.0) f + 1.0) = as
# recorded, alpha x f (tint 0xffffff00 from the component ctor 0x8222ff60: rgb kept; corrected 2026-11-09), as AfterimageTrail. Godot: `MazeSpellTriangleTrail`, a sibling drawn just behind.
class MazeSpellTriangle extends Sprite2D:
	const TRAIL_LIFE := 0.4
	const TRAIL_INTERVAL := 0.16
	const TRAIL_SCALE0 := 1.0
	var trail_clock := 0.0
	var samples: Array = []        # {t, rot, s, a}
	var trail: Node2D = null
	var st := 0
	var tt := 0.0
	var mode := 0                  # +0x98
	var ready_flag := false        # +0x8d
	var flip := false
	static func spawn(parent: Node, at: Vector2, p_flip: bool, z: int) -> MazeSpellTriangle:
		var s := MazeSpellTriangle.new()
		NetVisuals.tag_inner(s, EnemyMazeSpell)
		s.position = at
		s.flip = p_flip
		s.z_index = z
		parent.add_child(s)
		return s
	func _ready() -> void:
		var f := "res://assets/fx/common/com00/frames/387.png"
		if ResourceLoader.exists(f):
			texture = load(f)
			var m := OpdLoader.make_material("res://assets/fx/common/com00")
			m.set_shader_parameter("palette_offset", 0xff)
			m.set_shader_parameter("shift_all", true)
			material = m
		centered = false
		offset = Vector2(-20, -11)
		flip_h = flip
		if flip: offset.x = -offset.x - 40.0
		modulate.a = 160.0 / 255.0
		scale = Vector2.ZERO
		var tr := MazeSpellTriangleTrail.new()
		NetVisuals.tag_inner(tr, EnemyMazeSpell)
		tr.tri = self
		tr.position = position
		tr.material = material
		tr.z_index = z_index - 1
		trail = tr
		get_parent().add_child.call_deferred(tr)
	func _exit_tree() -> void:
		if trail != null and is_instance_valid(trail):
			trail.queue_free()
	func ghosts() -> Array:   # [{rot, s, a, f}] newest first (0x82233de8)
		var out: Array = []
		if samples.size() < 2:
			return out
		var tmin := trail_clock - TRAIL_LIFE
		var tg := trail_clock - TRAIL_INTERVAL
		var i := samples.size() - 1
		while tg >= samples[0].t and tg >= tmin:
			while i > 0 and samples[i - 1].t > tg:
				i -= 1
			if i == 0:
				break
			var a: Dictionary = samples[i - 1]
			var b: Dictionary = samples[i]
			var u := 0.5 if absf(b.t - a.t) < 0.00001 else clampf((tg - a.t) / (b.t - a.t), 0.0, 1.0)
			var f := clampf((tg - tmin) / TRAIL_LIFE, 0.0, 1.0)
			out.append({"rot": lerp_angle(a.rot, b.rot, u), "s": lerpf(a.s, b.s, u) * ((1.0 - TRAIL_SCALE0) * f + TRAIL_SCALE0), "a": a.a, "f": f})
			tg -= TRAIL_INTERVAL
		return out
	func set_mode(m: int) -> void:
		if mode == 0: mode = m
	func _physics_process(dt: float) -> void:
		trail_clock += dt
		samples.append({"t": trail_clock, "rot": rotation, "s": scale.x, "a": modulate.a})   # 0x822341c8 (record after the ghosts are drawn)
		while not samples.is_empty() and samples[0].t < trail_clock - TRAIL_LIFE:   # 0x82234278
			samples.pop_front()
		rotation = wrapf(rotation - (3.49066 if not flip else -3.49066) * dt, 0.0, TAU)   # 0x82231b90: angle += unflipped, counter-clockwise
		tt += dt
		match st:
			0:
				scale = Vector2.ONE * minf(2.8333 * tt, 1.7)
				if tt >= 0.6:
					scale = Vector2.ONE * 1.7
					st = 1
					tt = 0.0
			1:
				ready_flag = true
				if mode == 1: st = 2; tt = 0.0
				elif mode == 2: st = 3; tt = 0.0
			2:
				scale = Vector2.ONE * (1.7 + 3.25 * tt)
				modulate.a = maxf(160.0 * (1.0 - 2.5 * tt), 0.0) / 255.0
				if tt >= 0.4: queue_free()
			3:
				modulate.a = maxf(255.0 - 425.0 * tt, 0.0) / 255.0
				if tt >= 0.6: queue_free()


class MazeSpellTriangleTrail extends Node2D:
	const NET_SKIP := ["tri"]   # online replica: its _draw reads only the copies below
	var tri: MazeSpellTriangle = null
	var view: Array = []        # the triangle's ghosts, texture, flip and offset copied each frame, so a replica draws without the triangle
	var tex: Texture2D = null
	var flip := false
	var at := Vector2.ZERO      # triangle position relative to this node
	func _process(_dt: float) -> void:
		if tri == null or not is_instance_valid(tri):
			queue_free()
			return
		view = tri.ghosts()
		tex = tri.texture
		flip = tri.flip
		at = tri.position - position
		queue_redraw()
	func _draw() -> void:
		if tex == null:
			return
		var sz := tex.get_size()
		for g in view:
			var f: float = g.f
			draw_set_transform(at, g.rot, Vector2(-g.s if flip else g.s, g.s))
			draw_texture_rect(tex, Rect2(Vector2(-20, -11), sz), false, Color(1.0, 1.0, 1.0, g.a * f))   # tint 0xffffff00 (0x8222ff60): rgb kept, alpha x f
		draw_set_transform(Vector2.ZERO)


# Streak implosion 0x82231808 (emitter 0x8222b708): 20 p_com00 anim 11 objects over 0.2 s on a 42 px ring at random angles, facing the
# centre, accelerating inward at 300 px/s^2 until they pass it; stretched (1 - 0.8 s, 1 + 1.5 s) with s = clamp(5 age, 0, 1);
# palette shift 0xc3, alpha 0xa0.
class MazeSpellStreaks extends Node2D:
	var tt := 0.0
	var made := 0
	var objs: Array = []
	var rng := RandomNumberGenerator.new()
	var sf: SpriteFrames
	var mat: ShaderMaterial
	static func spawn(parent: Node, at: Vector2) -> MazeSpellStreaks:
		var s := MazeSpellStreaks.new()
		NetVisuals.tag_inner(s, EnemyMazeSpell)
		s.position = at
		s.z_index = DrawOrder.EFFECT + 1
		parent.add_child.call_deferred(s)   # called from the spell object's _ready, while the parent is still adding it (add_child failed: no streaks)
		return s
	func _ready() -> void:
		rng.randomize()
		if FileAccess.file_exists("res://assets/fx/common/com00/object.json"):
			sf = OpdLoader.load_object("res://assets/fx/common/com00", true)
			mat = OpdLoader.make_material("res://assets/fx/common/com00")
			mat.set_shader_parameter("palette_offset", 0xc3)
			mat.set_shader_parameter("shift_all", true)
	func _physics_process(dt: float) -> void:
		tt += dt
		while made < 20 and (made == 0 or tt >= 0.2 * made / 19.0):
			_make()
		var alive := 0
		for o in objs:
			if not is_instance_valid(o.n):
				continue
			var p: Vector2 = o.n.position
			var to_c := -p
			if to_c.length() >= 1.0 and o.v.dot(to_c) >= 0.0:
				o.v = to_c.normalized() * (o.v.length() + 300.0 * dt)
				o.n.position += o.v * dt
				o.age += dt
				var s := clampf(o.age * 5.0, 0.0, 1.0)
				o.n.scale = Vector2(1.0 + 1.5 * s, 1.0 - 0.8 * s)
				alive += 1
			else:
				o.n.queue_free()
		if made >= 20 and alive == 0:
			queue_free()
	func _make() -> void:
		made += 1
		if sf == null:
			return
		var a := rng.randf_range(0.0, TAU)
		var n := StepSprite.new()
		n.sprite_frames = sf
		n.material = mat
		n.centered = false
		n.position = Vector2(cos(a), sin(a)) * 42.0
		n.rotation = (-n.position).angle()
		n.modulate.a = 160.0 / 255.0
		n.flip_h = rng.randi() % 100 < 51
		sf.set_animation_loop("a011", true)
		n.play("a011")
		n.offset = sf.get_meta("offsets")["a011"][0]
		add_child(n)
		objs.append({"n": n, "v": Vector2.ZERO, "age": 0.0})


# Ring at the goal 0x82231928 (class 0x8224ff80): r = 30 + 120 t - 120 t^2 for 0.5 s; envelope e = 1 - t / 0.05 (t < 0.05) else
# t / 0.45, clamped; alpha factor 1 - e; band width fraction 0.5 (1 - e) + 0.7 e of r; edges white alpha 200 x a / 0xcccccc alpha 0
# (which edge is white INFERRED: outer).
class MazeSpellRing extends Node2D:
	var tt := 0.0
	static func spawn(parent: Node, at: Vector2, z: int) -> MazeSpellRing:
		var s := MazeSpellRing.new()
		NetVisuals.tag_inner(s, EnemyMazeSpell)
		s.position = at
		s.z_index = z
		parent.add_child(s)
		return s
	func _physics_process(dt: float) -> void:
		tt += dt
		if tt >= 0.5:
			queue_free()
			return
		queue_redraw()
	func _draw() -> void:
		var r := 30.0 + 120.0 * tt - 120.0 * tt * tt
		var e := clampf(1.0 - tt / 0.05 if tt < 0.05 else tt / 0.45, 0.0, 1.0)
		var a := 1.0 - e
		var wf := 0.5 * (1.0 - e) + 0.7 * e
		var ri := r * (1.0 - wf)
		var n := 32
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var pts := PackedVector2Array([Vector2(cos(a0), sin(a0)) * r, Vector2(cos(a1), sin(a1)) * r, Vector2(cos(a1), sin(a1)) * ri, Vector2(cos(a0), sin(a0)) * ri])
			var cw := Color(1, 1, 1, 200.0 / 255.0 * a)
			var cg := Color(0.8, 0.8, 0.8, 0.0)
			draw_polygon(pts, PackedColorArray([cw, cw, cg, cg]))
