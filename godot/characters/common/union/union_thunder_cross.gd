# Dual Crush Thunder Cross (union index 4, ctor 0x8254f9c0, vtable 0x821f0ad8; child bolt ctor 0x82550558, vt 0x821f0b70; docs/attacks/union/thunder-cross.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet): SE 0x1c9 (cast) and a ball of lightning (draw 0x825500b8: two 48 x 48 px quads, sp04_02 and sp04_03); after a 1.0 s charge
# (+0x184) four bolts stand in a + (angles i x pi/2, +0x1b8 spin = 0, static) until 3.5 s (+0x188, DAT_821ca2ac; not the player's o1a lock); a 0x1ca crackle repeats every 0.2 s. Each bolt
# (0x82550558) runs to the first tile or room object that has a floor or wall bit (line probe 0x823c37d0 mode 3, 5000 px: jump-through floors stop it too, whole cells count), in 64 px pieces of
# the lightning strips sp04_00 (drawn twice) and sp04_01, 32 px high; the joints jump +-20 px every 0.06 s, the pictures change every 0.12 s, the sp04_01 pass shows the step before. Every 0.12 s a
# spark (0x825518f0, sp04_04 / sp04_05) where it ends on something. Region: the bolts' quads (centre -> end, +-15 px). Hit key +0x9f = 0x20 (one shared re-hit entry per target). Not breakable (rule 9).
class_name UnionThunderCross extends UnionObject

const CHARGE := 1.0                 # 0x8254f9c0 ctor +0x184 = DAT_82102fdc: bolts spawn after this
const LIFE := 3.5                   # DAT_821ca2ac: parent +0x188 lifetime cap
const CRACKLE := 0.2                # DAT_82103d38: SE 0x1ca interval
const ANGLE_STEP := PI / 2.0        # DAT_829014e4 = 1.5708
const BOLTS := 4
const SE_CAST := 0x1c9              # SE_WAZA_TCROSS1
const SE_CRACKLE := 0x1ca           # SE_WAZA_TCROSS2
const BALL_TICK := [0.02, 0.04]     # the ball's two pictures change (0x8254fec8)
const BALL_CELL := 0.375            # 0x821f0614: cells (0, 0), (0.375, 0), (0, 0.375)
const BALL_HALF := 24.0

const NET_SKIP := ["bolts"]   # online replica (NetVisuals): not read by _draw
var bolts: Array = []
var spawned := false
var crackle_t := 0.0
var ball_t := [0.0, 0.0]
var ball_cell := [0, 0]
var ball_alpha := 0.8               # +0x1a4: rand(0.7, 0.9) every update, first picture only
var _ball: Array = []
var cast_snd: AudioStreamPlayer2D = null

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	life_max = LIFE   # the object's own 3.5 s clock, not o1a / 59.94

func _ready() -> void:
	super._ready()
	material = DraculaFx.add_material()
	_ball = [DraculaFx.tex("sp04_02"), DraculaFx.tex("sp04_03")]
	cast_snd = SePlayer.play_loop(SE_CAST, position)   # 0x8254fd68: handle +0x198, a looping cue

func _stage_hit() -> StageHit:
	return _owner_hit()

func regions() -> Array:
	var out := []
	for b in bolts:
		if is_instance_valid(b) and not b.dead:
			out.append_array(b.shapes())
	return out

func _spawn_bolts() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var hit := _stage_hit()
	for i in BOLTS:
		var b := UnionThunderCross.Bolt.new()
		b.boss = owner_player
		b.stage_hit = hit
		b.angle = float(i) * ANGLE_STEP
		b.key = flags
		b.position = position
		b.harmful = false            # the union object carries the region; the bolt only draws / marches
		b.z_index = DrawOrder.EFFECT_ORTHO
		parent.add_child(b)
		b.set_physics_process(false)   # stepped by this object
		bolts.append(b)

func _life_step(dt: float) -> bool:
	# the crackle SE runs the whole life (parent slot26), independent of the charge
	crackle_t += dt
	if crackle_t > CRACKLE:
		crackle_t = 0.0
		SePlayer.play(SE_CRACKLE, position)
	ball_alpha = randf_range(0.7, 0.9)
	for i in 2:
		ball_t[i] += dt
		if ball_t[i] > BALL_TICK[i]:
			ball_t[i] = 0.0
			ball_cell[i] = randi() % 3
	queue_redraw()
	if not spawned and life >= CHARGE:   # the +0x184 charge countdown
		spawned = true
		_spawn_bolts()
	for b in bolts:
		if is_instance_valid(b):
			b.step(dt)
	bolts = bolts.filter(func(b): return is_instance_valid(b) and not b.dead)
	return life >= LIFE

func _clear() -> void:
	for b in bolts:
		if is_instance_valid(b):
			b.queue_free()
	bolts.clear()

func finish() -> void:
	_clear()
	super.finish()

func _exit_tree() -> void:
	_clear()
	SePlayer.stop(cast_snd)   # dtor 0x8254fb60
	cast_snd = null

func request_release() -> void:   # +0x16d: the cross ends at once
	finish()

func _draw() -> void:   # 0x82550040: the ball, from the cast on
	if life >= LIFE:
		return
	for i in 2:
		if i < _ball.size() and _ball[i] != null:
			var c := Vector2(BALL_CELL if ball_cell[i] == 1 else 0.0, BALL_CELL if ball_cell[i] == 2 else 0.0)
			var sz: Vector2 = _ball[i].get_size()
			draw_texture_rect_region(_ball[i], Rect2(-BALL_HALF, -BALL_HALF, 2.0 * BALL_HALF, 2.0 * BALL_HALF), Rect2(c * sz, Vector2(BALL_CELL, BALL_CELL) * sz), Color(1, 1, 1, ball_alpha if i == 0 else 1.0))

# ---- one lightning bolt (0x82550558, vt 0x821f0b70)
class Bolt extends Node2D:
	const SEG := 64.0          # 0x82550e50: dist >> 6
	const MAX_SEG := 78        # 0x4e
	const NO_HIT_PART := 8.0   # nothing in reach -> 78 segs + 8
	const REACH := 5000.0
	const RECS := 79           # the ctor builds 79 records
	const HALF := 15.0         # 0x82550948: region +-15 px (DAT_821c4528)
	const STRIP_HALF := 16.0
	const JIT := 20.0          # frand(-20, 20): sideways offset of a joint
	const TICK := 0.06         # DAT_821c4cc8: joints move; every other time a spark
	const RESEED := 0.12       # DAT_821c5bf0: other pictures

	var boss: Node2D = null
	var stage_hit: StageHit = null
	var angle := 0.0           # +0x1b4, static (spin +0x1b8 = 0)
	var key := 0
	var harmful := false
	var dead := false
	var end_pt := Vector2.ZERO
	var seg_n := MAX_SEG
	var partial := NO_HIT_PART
	var hit_wall := false
	var off := [PackedFloat32Array(), PackedFloat32Array()]   # joint offsets: now / one step ago
	var look := [PackedInt32Array(), PackedInt32Array()]      # picture 0..3 | 4 = mirrored | 8 = upside down: now / one step ago
	var alpha := [PackedFloat32Array(), PackedFloat32Array()] # frand(0.8, 1.0), fixed
	var tick_t := 0.0
	var reseed_t := 0.0
	var _toggle := false
	var _tex: Array = []

	func _init() -> void:
		for k in 2:
			_roll_joints()
			_roll_looks()
			for _i in RECS:
				alpha[k].append(randf_range(0.8, 1.0))

	func _roll_joints() -> void:
		off[1] = off[0]
		var n := PackedFloat32Array()
		for _i in RECS:
			n.append(randf_range(-JIT, JIT))
		off[0] = n

	func _roll_looks() -> void:
		look[1] = look[0]
		var n := PackedInt32Array()
		for _i in RECS:
			n.append(randi() % 16)
		look[0] = n

	func _ready() -> void:
		z_index = DrawOrder.EFFECT_ORTHO
		material = DraculaFx.add_material()
		_tex = [DraculaFx.tex("sp04_00"), DraculaFx.tex("sp04_01")]
		_aim()

	func dir() -> Vector2:
		return Vector2(cos(angle), sin(angle))

	func _aim() -> void:   # 0x82550e50
		var d := dir()
		hit_wall = false
		if stage_hit != null:
			var h := stage_hit.ray_cast(position, position + d * REACH, 3, true)
			if h != Vector2.INF:
				var dist := int(position.floor().distance_to(h))
				if dist >> 6 <= MAX_SEG:
					hit_wall = true
					seg_n = dist >> 6
					partial = float(dist & 0x3f)
		if not hit_wall:
			seg_n = MAX_SEG
			partial = NO_HIT_PART
		end_pt = position + d * (float(seg_n) * SEG + partial)

	# 0x82550948: the swept quad centre -> wall end, perpendicular +-15 px.
	func shapes() -> Array:
		if dead or end_pt == position:
			return []
		var perp := Vector2(-sin(angle), cos(angle)) * HALF   # perp = (cos(a+pi/2), sin(a+pi/2)) x 15
		return [HitQuad.new(PackedVector2Array([position + perp, end_pt + perp, end_pt - perp, position - perp]))]

	func step(dt: float) -> void:
		if dead:
			return
		if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
			dead = true
			queue_free()
			return
		if tick_t > TICK:   # 0x82550c68
			tick_t = 0.0
			if hit_wall:
				if not _toggle and get_parent() != null:
					var sp := DraculaThorSpark.new()
					sp.boss = boss
					sp.pictures = ["sp04_04", "sp04_05"]
					sp.position = end_pt
					get_parent().add_child(sp)
				_toggle = not _toggle
			_roll_joints()
		tick_t += dt   # 0x82550d68
		reseed_t += dt
		_aim()
		if reseed_t > RESEED:
			reseed_t = 0.0
			_roll_looks()
		queue_redraw()

	func _physics_process(delta: float) -> void:
		step(minf(delta, Player.DT_MAX))

	## One additive strip (0x82551120) in the local frame turned to `angle`: 64 px pieces between the joints, then the partial piece back on the axis. k: 0 = now, 1 = one step ago.
	func _strip(k: int) -> void:
		var tex: Texture2D = _tex[k]
		if tex == null:
			return
		var prev := 0.0
		for i in seg_n + 1:
			var last := i == seg_n
			var w := partial if last else SEG
			if w <= 0.0 or i >= RECS:
				break
			var y: float = 0.0 if last else off[k][i]
			var c := Color(1, 1, 1, 0.5 * alpha[k][maxi(i - 1, 0) if last else i])
			var l: int = look[k][i]
			var u0 := 0.5 * float(l & 1)
			var u1 := u0 + 0.5
			if (l & 4) != 0:
				var u := u0
				u0 = u1
				u1 = u
			if last:
				u1 *= w / SEG
			var v0 := float((l >> 1) & 1) / 3.0
			var v1 := v0 + 1.0 / 3.0
			if (l & 8) != 0:
				var v := v0
				v0 = v1
				v1 = v
			var x := SEG * i
			draw_primitive(PackedVector2Array([Vector2(x, prev - STRIP_HALF), Vector2(x + w, y - STRIP_HALF), Vector2(x + w, y + STRIP_HALF), Vector2(x, prev + STRIP_HALF)]), PackedColorArray([c, c, c, c]),
				PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]), tex)
			prev = y

	func _draw() -> void:
		if dead or _tex.is_empty():
			return
		draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
		_strip(1)
		_strip(0)
		_strip(0)
