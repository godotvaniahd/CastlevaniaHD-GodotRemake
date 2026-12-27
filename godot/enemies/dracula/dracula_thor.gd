# Dracula form 3 S9 Hard "Thor's Hammer" (union object 0x8254b470, 0x1e0 bytes, vtable 0x821f0760, union id 5 = unionset record 149 (TU attack 50); Load 0x8254b6c8, update 0x8254b7f0) and
# its lightning bolts (class 0x8254c578, 10000 bytes, vtable 0x821f07f8; Load 0x8254ca20, update 0x8254ce38, chain 0x8254d568, region 0x8254cb40); docs/enemies/DRA3.md "RE pass 4" item U
# + fix list 7. Hammer: at the given point P + (0, -16), `+0x184` = 1 (kind 1: -1), delay `+0x188` = 1.0 (DRA3 sets 1.5 s), SE_WAZA_THUMMER1 at the first update; life > 3.0 s ends the bolts
# (`+0x214` = 1), > 4.0 s ends the object. After the delay: 4 bolts (bolt 0 fixed at the point; bolts 1..3 start at the point + (32 sign, 0), angles (i - 1) x 2.0944, spin pi rad/s, and
# circle about the x axis: RE pass 8 below), SE_WAZA_THUMMER2 + THUMMER3 once. Bolt: a tile ray from the bolt point in the facing direction (sign, 5000 px, mask 3); a hit ends it at the wall,
# length >> 5 = segment count (max 156) + length & 31 partial, no hit = 156 segments + 8; every 0.08 s at a wall hit, alternately, a spark at the end. REGION while w >= 0.25: the bolt point to the
# end, +-15 w px across. Power: p' = p + (p / 64 + 0.25) x ATK (the DRA3 caller applies it with p = DRA3's ATK). Rule 9: NOT breakable (union flags carry no bit 8).
# Draw (RE pass 5 + pass 8, 0x8254d800 x 3 + 0x8254e240): three additive quad strips along the local x axis (turned by pi facing left), 32 px segments, edges y_i +-24 w (pass C: +-48 w, sp05_01),
# UV = cell k of a 4 x 3 atlas + one partial segment and a cap triangle from the union point; RE pass 8 (2026-11-14, DraculaThorBolt below): every segment record has its own jitter clock,
# the three passes share one offset series (lane 1 = lane 0), alpha = 127.5 x frand(0.7, 0.9) per segment, the trail = a 5-deep FIFO of snapshots drawn with sp05_06.
class_name DraculaThor extends EnemyProjectile

var hammer_snd: AudioStreamPlayer2D = null
const SE_HAMMER := "SE_WAZA_THUMMER1"
const SE_BOLT_A := "SE_WAZA_THUMMER2"
const SE_BOLT_B := "SE_WAZA_THUMMER3"
const DELAY := 1.5
const BOLTS_END := 3.0
const LIFE_END := 4.0
const BOLT_R := 32.0
const BOLT_SPIN := PI

var boss: Node = null
# atk: the already-converted bolt power p'
var flags := 0x40000102
# harmful: the union object itself has no region
var kind := 0                # 0 / 1 (1 mirrored)
var sgn := 1.0               # +0x184
var delay := DELAY
var life := 0.0
var first := true
var fired := false
var bolts: Array = []
var hammer: DraculaThorHammer = null
var spawn_shot: Callable = Callable()
# The ball of lightning at the point (draw 0x8254c038 -> 0x8254c0d8, update 0x8254be40; read 2026-12-25): 48 x 48 px x size, sp05_02 drawn twice and sp05_03 once, additive, layer 3.
const BALL_HALF := 24.0
const BALL_CELL := 0.375             # 0x821f0614: cells (0, 0), (0.375, 0), (0, 0.375)
const BALL_TICK := [0.02, 0.04]
var ball_size := 0.0                 # +0x1c4 = 1 - delay while the delay runs, then it stays
var ball_alpha := 0.8                # +0x1a4: rand(0.7, 0.9) every update, a little up before, a little down after the last 0.5 s of the delay; sp05_03 + 0.1
var ball_cell := [0, 0]
var ball_t := [0.0, 0.0]
var _ball: Array = []

func _init() -> void:
	harmful = false   # until its own code switches it on

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO
	material = DraculaFx.add_material()
	_ball = [DraculaFx.tex("sp05_02"), DraculaFx.tex("sp05_03")]

func _step_ball(dt: float) -> void:
	for i in 2:
		ball_t[i] += dt
		if ball_t[i] > BALL_TICK[i]:
			ball_t[i] = 0.0
			ball_cell[i] = randi() % 3
	ball_alpha = clampf(randf_range(0.7, 0.9) + (dt if delay > 0.5 else -dt), 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var h := BALL_HALF * ball_size
	for i in [0, 0, 1]:
		if i < _ball.size() and _ball[i] != null and h != 0.0:
			var c := Vector2(BALL_CELL if ball_cell[i] == 1 else 0.0, BALL_CELL if ball_cell[i] == 2 else 0.0)
			var uv := Rect2(c, Vector2(BALL_CELL, BALL_CELL))
			var a := Color(1, 1, 1, minf(ball_alpha + 0.1 * i, 1.0))
			draw_primitive(PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]), PackedColorArray([a, a, a, a]),
				PackedVector2Array([uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]), _ball[i])

func hit_rects() -> Array:
	return []

func _spawn(n: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

func _make_bolt(i: int) -> DraculaThorBolt:
	var b := DraculaThorBolt.new()
	b.boss = boss if is_instance_valid(boss) else null
	b.atk = atk
	b.flags = flags
	b.facing = sgn
	b.union_pt = position
	b.index = i
	b.is_solid = is_solid
	if i == 0:   # 0x8254bb68: at the point, angle 0, spin 0, flag r10 = 1 (fixed: w 1.5, trail grey 0.68)
		b.base = position
		b.fixed = true
	else:        # 0x8254bd00: start = the point + (32 x sign, 0), angle (i - 1) x 2.0944, spin pi, flag r10 = 0 (circling)
		b.base = position + Vector2(BOLT_R * sgn, 0.0)
		b.angle = float(i - 1) * 2.0944
		b.spin = BOLT_SPIN
	b.position = b.base
	_spawn(b)
	return b

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	life += dt
	_step_ball(dt)
	if life > BOLTS_END:
		for b in bolts:
			if is_instance_valid(b):
				b.ending = true
	if life > LIFE_END:
		dead = true
		queue_free()
		return
	if first:
		first = false
		hammer_snd = SePlayer.enemy_loop_cue(self, SE_HAMMER, position)   # handle +0x1bc; the cue has a loop point: it sounds until the bolts
		var h := DraculaThorHammer.new()   # the hammer object 0x82568508 at the point + (0, 24) + (5 x dir, 0)
		h.boss = boss if is_instance_valid(boss) else null
		h.position = position + Vector2(0.0, 24.0) + Vector2(5.0 * sgn, 0.0)
		h.set_union_power(atk)
		h.spawn_shot = spawn_shot
		_spawn(h)
		hammer = h
		return
	if delay > 0.0:
		delay -= dt
		ball_size = 1.0 - delay
		return
	if not fired:
		fired = true
		for i in 4:
			bolts.append(_make_bolt(i))
		SePlayer.enemy_play_cue(self, SE_BOLT_A, position)
		SePlayer.enemy_play_cue(self, SE_BOLT_B, position)
		SePlayer.stop(hammer_snd)   # 0x8254b7f0: stopped if it still plays
		hammer_snd = null

func _exit_tree() -> void:   # removed before the bolts: the loop must not stay
	SePlayer.stop(hammer_snd)
	hammer_snd = null

# ---- one lightning bolt (class 0x8254c578; RE pass 8 2026-11-14, docs/enemies/DRA3.md "Thor bolt (RE pass 8)")
# ctor 0x8254c578 (f1 facing sign, f2 angle +0x1b4, f3 spin +0x1b8, r6 the union point -> +0x1c8, r7 the start -> +0x1c0 / position, r10 the fixed flag +0x1e8):
# +0x1e0 w = 0.68 (fixed: 1.5), +0x1e4 trail grey = 0.68, depth +0x1d0 = +0x1dc = 2 x 65.536; 157 segment records of 0x3c bytes from +0x214 {k, lanes 0..2 offset, lanes 0..2 from,
# lanes 0..2 to, lanes 0..2 alpha, duration, remaining}: every lane offset = from = to = frand(-15, 15), alpha = frand(0.7, 0.9), duration = remaining = frand(0.03, 0.06), k = rand(0, 9).
# Update 0x8254ce38 per frame: angle += spin dt; not fixed: (x', y', z') = RotationX(angle) (0, 32, 0) = (0, 32 cos a, -32 sin a) (0x824b9ab0, row 0 = (1, 0, 0, 0)),
# position = (base.x + facing 0.5 z', base.y + y'), depth = +0x1d0 - z', w = clamp(w - 0.01 z', 0.5, 1) (per frame), +0x1e4 = 1.0; ending (+0x214): clock += dt, w = clamp(w - clock, 0, 1);
# aim 0x8254d568; spark clock > 0.08 s -> 0 and, at a wall, a spark on every second tick; per segment (lane 0; lane 1 = lane 0; lane 2 untouched): remaining -= dt, > 0: offset = lerp(from, to, u),
# u = clamp((dur - rem) / dur, 0, 1); else offset = to, from = offset, to = frand(-15, 15), dur = rem = frand(0.03, 0.06); then the trail FIFO (list +0x26e8, count +0x26ec): count < 5 ->
# push a snapshot {157 lane-0 offsets, position, n, partial, w, depth} and take its position / n / partial / w / depth for the trail; else pop the oldest into lane 2 + the trail fields.
# All passes and the trail are additive (layer 3), so the depth order (bolt 0 at 131.072, circling bolts 131.072 - z') changes nothing visible and is not modelled.
class DraculaThorBolt extends Node2D:
	const MAX_SEG := 156
	const RECS := 157
	const FIFO := 5
	var boss: Node = null
	var atk := 0.0
	var flags := 0x40000102
	var harmful := true
	var dead := false
	var facing := 1.0
	var base := Vector2.ZERO
	var union_pt := Vector2.ZERO   # +0x1c8: the cap triangle runs from here to the strip start
	var index := 0
	var angle := 0.0
	var spin := 0.0
	var fixed := false             # +0x1e8
	var is_solid: Callable = Callable()
	var ending := false
	var end_clock := 0.0           # +0x178
	var w := 0.68                  # +0x1e0
	var grey := 0.68               # +0x1e4
	var zp := 0.0                  # z' (depth = 131.072 - z')
	var off := PackedFloat32Array()     # lane 0 (= lane 1) offsets
	var from := PackedFloat32Array()
	var to := PackedFloat32Array()
	var dur := PackedFloat32Array()
	var rem := PackedFloat32Array()
	var alpha := PackedFloat32Array()   # lane 0 (= lane 1) alpha, frand(0.7, 0.9)
	var strips: Array = []              # k of records 0..157 (record 0 unused)
	var trail_off := PackedFloat32Array()   # lane 2
	var trail_pos := Vector2.ZERO
	var trail_n := 0
	var trail_part := 0.0
	var trail_w := 0.68
	var fifo: Array = []
	var seg_n := MAX_SEG
	var part := 8.0
	var end_pt := Vector2.ZERO
	var hit_wall := false
	var spark_t := 0.0
	var _toggle := false
	var _tex: Texture2D = null
	var _tex_c: Texture2D = null
	var _tex_t: Texture2D = null

	func _init() -> void:
		strips.append(0)
		for i in RECS:
			var v := randf_range(-15.0, 15.0)
			off.append(v)
			from.append(v)
			to.append(v)
			alpha.append(randf_range(0.7, 0.9))
			var d := randf_range(0.03, 0.06)
			dur.append(d)
			rem.append(d)
			strips.append(randi() % 9)
		trail_off = off.duplicate()

	func _ready() -> void:
		z_index = DrawOrder.EFFECT_ORTHO
		material = DraculaFx.add_material()
		_tex = DraculaFx.tex("sp05_00")
		_tex_c = DraculaFx.tex("sp05_01")
		_tex_t = DraculaFx.tex("sp05_06")
		w = 1.5 if fixed else 0.68
		grey = 0.68
		trail_pos = position
		trail_n = 0
		trail_part = 0.0
		trail_w = w
		_aim()

	func _solid(p: Vector2) -> bool:
		return is_solid.is_valid() and bool(is_solid.call(p))

	func _aim() -> void:   # 0x8254d568: a tile ray from the bolt point in the facing direction (5000 px); hit -> n = dist >> 5, partial = dist & 31 (n > 156 = no hit); no hit -> 156 + 8
		var o := position
		var d := Vector2(facing, 0.0)
		hit_wall = false
		var sh: Variant = boss.get("hit") if boss != null and is_instance_valid(boss) else null
		if sh is StageHit:   # 0x823c37d0 mode 3: every cell with a floor or wall bit (jump-through floors, whole slope cells) and room objects
			var h: Vector2 = (sh as StageHit).ray_cast(o, o + d * 5000.0, 3, true)
			hit_wall = h != Vector2.INF
			end_pt = Vector2(h.x, o.y) if hit_wall else o + d * 5000.0
		else:
			var dist := 0.0
			while dist < 5000.0:
				dist += 4.0
				if _solid(o + d * dist):
					hit_wall = true
					break
			end_pt = o + d * minf(dist, 5000.0)
		var length := int(absf(end_pt.x - o.x))
		if hit_wall and (length >> 5) <= MAX_SEG:
			seg_n = length >> 5
			part = float(length & 31)
		else:
			hit_wall = false
			seg_n = MAX_SEG
			part = 8.0

	func region() -> Rect2:   # 0x8254cb40 while w >= 0.25: the bolt point to the wall point, +-15 w px across
		if dead or w < 0.25:
			return Rect2()
		var x0 := minf(position.x, end_pt.x)
		return Rect2(x0, position.y - 15.0 * w, absf(end_pt.x - position.x), 30.0 * w)

	func hit_rects() -> Array:
		var r := region()
		return [] if r.size == Vector2.ZERO else [r]

	static func circle_offset(a: float) -> Vector3:   # RotationX(a) applied to (0, 32, 0)
		return Vector3(0.0, 32.0 * cos(a), -32.0 * sin(a))

	func step(dt: float) -> void:
		angle += spin * dt
		if not fixed:
			var v := circle_offset(angle)
			zp = v.z
			position = Vector2(base.x + facing * 0.5 * v.z, base.y + v.y)
			w = clampf(w - 0.01 * v.z, 0.5, 1.0)
			grey = 1.0
		if ending:
			end_clock += dt
			w = clampf(w - end_clock, 0.0, 1.0)
		_aim()
		spark_t += dt
		if spark_t > 0.08:
			spark_t = 0.0
			if hit_wall:
				var par := get_parent()
				if not _toggle and par != null:   # every second 0.08 s tick (+0x1b1): the wall spark object 0x8254ec18, harmless
					var sp := DraculaThorSpark.new()
					sp.boss = boss if is_instance_valid(boss) else null
					sp.position = end_pt
					par.add_child(sp)
				_toggle = not _toggle
		for r in RECS:
			rem[r] -= dt
			if rem[r] > 0.0:
				var u := clampf((dur[r] - rem[r]) / dur[r], 0.0, 1.0)
				off[r] = (1.0 - u) * from[r] + to[r] * u
			else:
				off[r] = to[r]
				to[r] = randf_range(-15.0, 15.0)
				from[r] = off[r]
				var d := randf_range(0.03, 0.06)
				dur[r] = d
				rem[r] = d
		if fifo.size() < FIFO:
			var snap := {"off": off.duplicate(), "pos": position, "n": seg_n, "part": part, "w": w}
			fifo.append(snap)
			trail_pos = snap.pos
			trail_n = snap.n
			trail_part = snap.part
			trail_w = snap.w
		else:
			var old: Dictionary = fifo.pop_front()
			trail_off = old.off
			trail_pos = old.pos
			trail_n = old.n
			trail_part = old.part
			trail_w = old.w

	func _physics_process(delta: float) -> void:
		var dt := minf(delta, Player.DT_MAX)
		if dead:
			return
		step(dt)
		harmful = w >= 0.25
		if ending and w <= 0.0 and trail_w <= 0.0:   # nothing drawn or hit any more (the exe object lingers, invisible, until its +0x16c flag)
			dead = true
			harmful = false
			queue_free()
			return
		queue_redraw()

	# ---- draw (0x8254d768 -> 0x8254d800 x 3 + 0x8254e240): strips along the local x axis, turned by pi facing left, additive, layer 3
	static func cell_uv(k: int) -> Rect2:   # cell k of the 4 x 3 atlas (table 0x821f0680)
		return Rect2(float(k % 4) / 4.0, float(k / 4) / 3.0, 0.25, 1.0 / 3.0)

	static func strip_half(width: float, pass_c: bool) -> float:   # edges at y +- 24 w (pass C: +- 48 w)
		return (48.0 if pass_c else 24.0) * width

	static func seg_alpha(a: float) -> float:   # vertex colour = 0xffffff00 | int(127.5 x a) (0x8254d800: -0x100 - int(a x -127.5))
		return float(int(127.5 * a)) / 255.0

	func partial_len() -> float:
		return part

	func _quad(tex: Texture2D, p: PackedVector2Array, k: int, u_scale: float, col: Color) -> void:
		var uv := cell_uv(k)
		var u1 := uv.end.x * u_scale   # the partial segment's right u = u1 x partial / 32 (the table's u1 scaled, not u0 + width x scale)
		draw_primitive(p, PackedColorArray([col, col, col, col]),
			PackedVector2Array([uv.position, Vector2(u1, uv.position.y), Vector2(u1, uv.end.y), Vector2(uv.position.x, uv.end.y)]), tex)

	# one strip: the cap triangle from cap (local) to (0, +-h) (cell k[1]), segments i = 0..n-1 from off[i - 1] (0 for i = 0) to off[i] over x 32 i .. 32 i + 32 (cell k[i + 1]),
	# the partial segment from off[n - 1] back to 0 over x 32 n .. 32 n + partial (cell k[pk + 1]). seg_a empty: one colour for every quad (the trail).
	func _strip(tex: Texture2D, o: PackedFloat32Array, n: int, partial: float, pk: int, h: float, cap: Vector2, seg_a: PackedFloat32Array, col: Color) -> void:
		var c := col
		if not seg_a.is_empty():
			c.a = seg_alpha(seg_a[0])
		_quad(tex, PackedVector2Array([cap, Vector2(0.0, -h), Vector2(0.0, h), cap]), int(strips[1]), 1.0, c)
		var prev := 0.0
		for i in n:
			var y := o[i]
			if not seg_a.is_empty():
				c.a = seg_alpha(seg_a[i])
			var x0 := 32.0 * float(i)
			_quad(tex, PackedVector2Array([Vector2(x0, prev - h), Vector2(x0 + 32.0, y - h), Vector2(x0 + 32.0, y + h), Vector2(x0, prev + h)]), int(strips[i + 1]), 1.0, c)
			prev = y
		if partial > 0.0:
			var x0 := 32.0 * float(n)
			_quad(tex, PackedVector2Array([Vector2(x0, prev - h), Vector2(x0 + partial, -h), Vector2(x0 + partial, h), Vector2(x0, prev + h)]), int(strips[pk + 1]), partial / 32.0, c)

	func _draw() -> void:
		if _tex == null or _tex_c == null:
			return
		var rot := PI if facing < 0.0 else 0.0
		var white := Color(1, 1, 1, 1)
		# trail 0x8254e240: from the snapshot origin, sp05_06, +-24 x snapshot w, colour (c, c, c, 0x80) with c = int(255 x +0x1e4); the partial's cell is the current n's
		if _tex_t != null and trail_w > 0.0:
			draw_set_transform(trail_pos - position, rot, Vector2.ONE)
			var cg := float(int(grey * 255.0)) / 255.0
			_strip(_tex_t, trail_off, trail_n, trail_part, seg_n, 24.0 * trail_w, (union_pt - trail_pos).rotated(-rot), PackedFloat32Array(), Color(cg, cg, cg, 128.0 / 255.0))
		if w <= 0.0:
			return
		draw_set_transform(Vector2.ZERO, rot, Vector2.ONE)
		var cap := (union_pt - position).rotated(-rot)
		_strip(_tex, off, seg_n, part, seg_n, strip_half(w, false), cap, alpha, white)    # pass A (depth d, sp05_00)
		_strip(_tex, off, seg_n, part, seg_n, strip_half(w, false), cap, alpha, white)    # pass B (d - 65.536): the same lane-0 offsets and alphas
		_strip(_tex_c, off, seg_n, part, seg_n, strip_half(w, true), cap, alpha, white)   # pass C (d + 65.536, sp05_01, x 2 wide): lane 1 = lane 0
