# Dual Crush Thunder Cross (union index 4, ctor 0x8254f9c0, vtable 0x821f0ad8; child bolt ctor 0x82550558, vt 0x821f0b70; docs/attacks/union/thunder-cross.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet): SE 0x1c9 (cast), then after a 1.0 s charge (+0x184) four jagged lightning bolts stand in a +
# (angles i x pi/2, screen y-down -> right/down/left/up; +0x1b8 spin = 0, static). Each bolt (0x82550558) casts a tile ray to the first wall (5000 px, 64 px segments,
# max 78), re-seeds its jag every 0.12 s, draws additive strips (sp05, 2D flat — no 3D projection, spin 0), and sparks on a wall hit (DraculaThorSpark). The object
# lives by its OWN clock 3.5 s (+0x188 cap DAT_821ca2ac), NOT the player's o1a lock; a 0x1ca crackle repeats every 0.2 s. Region (base 0x824844b8) = the four bolts'
# swept quads (centre -> wall, +-15 px). Hit key +0x9f = 0x20 (one shared re-hit entry per target). Rule 9: not breakable (no hurt box; flags carry no bit 3 / 8).
# The exe child draw (0x82551120) is a 3-pass atlas strip + trail FIFO; here a clean 2D 2-pass jag + a small central flash (roadmap M5/14: exact strip geometry).
class_name UnionThunderCross extends UnionObject

const CHARGE := 1.0                 # 0x8254f9c0 ctor +0x184 = DAT_82102fdc: bolts spawn after this
const LIFE := 3.5                   # DAT_821ca2ac: parent +0x188 lifetime cap
const CRACKLE := 0.2                # DAT_82103d38: SE 0x1ca interval
const ANGLE_STEP := PI / 2.0        # DAT_829014e4 = 1.5708
const BOLTS := 4
const SE_CAST := 0x1c9              # SE_WAZA_TCROSS1
const SE_CRACKLE := 0x1ca           # SE_WAZA_TCROSS2
const FLASH_TICK := 0.04            # 0x8254fc00/0x8254fec8 central reseed (0.02 / 0.04); the visible flash flicker

var bolts: Array = []
var spawned := false
var crackle_t := 0.0
var flash_t := 0.0
var _flash_seed := 0

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = owner_player.target_point() if owner_player.has_method("target_point") else owner_player.position + Vector2(0.0, -20.0)
	life_max = LIFE   # the object's own 3.5 s clock, not o1a / 59.94

func _ready() -> void:
	super._ready()
	SePlayer.play(SE_CAST, position)

func _stage_hit() -> StageHit:
	return owner_player.get("hit") as StageHit if owner_player != null and is_instance_valid(owner_player) else null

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
	if crackle_t >= CRACKLE:
		crackle_t -= CRACKLE
		SePlayer.play(SE_CRACKLE, position)
	flash_t += dt
	if flash_t >= FLASH_TICK:
		flash_t -= FLASH_TICK
		_flash_seed = randi()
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

# A small central flash/glow (parent Draw 0x82550040 billboards): a flickering additive burst at the cross centre (2D approximation; roadmap M5/14).
func _draw() -> void:
	if not spawned or life >= LIFE:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _flash_seed
	var col := Color(0.75, 0.85, 1.0, 0.8)
	var r := 10.0 + rng.randf() * 4.0
	draw_circle(Vector2.ZERO, r, Color(col, 0.35))
	for i in 4:
		var a := rng.randf() * TAU
		var n := Vector2(cos(a), sin(a))
		draw_line(Vector2.ZERO, n * (r + 6.0 + rng.randf() * 6.0), Color(col, 0.7), 2.0)

# ---- one lightning bolt (0x82550558, vt 0x821f0b70): a flat 2D ray from the centre along `angle` to the first wall, a re-seeded jag, +-15 px hit band.
# Reuses the sp05 lightning atlas / additive material of dracula_thor.gd (DraculaThorBolt) where it matches; the exe 3-pass + trail draw is a clean 2-pass here.
class Bolt extends Node2D:
	const SEG := 64.0          # 0x82550e50: dist >> 6
	const MAX_SEG := 78        # 0x4e
	const NO_HIT_PART := 8.0   # no wall -> 78 segs + 8
	const RECS := 79           # the ctor builds 79 jag records
	const HALF := 15.0         # 0x82550948: region +-15 px (DAT_821c4528)
	const JIT := 20.0          # ctor frand(-20, 20): perpendicular jag
	const RESEED := 0.12       # DAT_821c5bf0: re-roll the jag
	const SPARK := 0.06        # DAT_821c4cc8: spark cadence on a wall hit
	const H_CORE := 11.0       # 2D draw half-height (approximation)
	const H_GLOW := 22.0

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
	var off := PackedFloat32Array()   # perpendicular jag offset per record
	var cells := PackedInt32Array()   # sp05 atlas cell per segment (rand 0..3)
	var alpha := PackedFloat32Array() # per-segment alpha, frand(0.8, 1.0)
	var reseed_t := 0.0
	var spark_t := 0.0
	var _toggle := false
	var _tex: Texture2D = null
	var _tex_glow: Texture2D = null

	func _init() -> void:
		_reseed()

	func _reseed() -> void:
		off = PackedFloat32Array()
		cells = PackedInt32Array()
		alpha = PackedFloat32Array()
		for _i in RECS:
			off.append(randf_range(-JIT, JIT))
			cells.append(randi() % 4)
			alpha.append(randf_range(0.8, 1.0))

	func _ready() -> void:
		z_index = DrawOrder.EFFECT_ORTHO
		material = DraculaFx.add_material()
		_tex = DraculaFx.tex("sp05_00")
		_tex_glow = DraculaFx.tex("sp05_01")
		_aim()

	func dir() -> Vector2:
		return Vector2(cos(angle), sin(angle))

	# 0x82550e50: cast a tile ray from the centre along `angle` (5000 px); hit -> n = dist >> 6, partial = dist & 63 (n > 78 = no hit); no hit -> 78 + 8.
	func _aim() -> void:
		var d := dir()
		hit_wall = false
		var dist := 0.0
		if stage_hit != null:
			while dist < 5000.0:
				dist += 4.0
				var p := position + d * dist
				if stage_hit.solid(int(p.x), int(p.y)):
					hit_wall = true
					break
		else:
			dist = 5000.0
		if hit_wall:
			var n := int(dist) >> 6
			if n <= MAX_SEG:
				seg_n = n
				partial = float(int(dist) & 0x3f)
			else:
				hit_wall = false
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
		reseed_t += dt
		if reseed_t >= RESEED:   # 0x82550d68: re-roll the jag records
			reseed_t -= RESEED
			_reseed()
		_aim()
		spark_t += dt
		if spark_t >= SPARK:     # 0x82550c68: every other 0.06 s tick, a wall spark
			spark_t -= SPARK
			if hit_wall:
				if not _toggle:
					var par := get_parent()
					if par != null:
						var sp := DraculaThorSpark.new()
						sp.boss = boss
						sp.position = end_pt
						par.add_child(sp)
				_toggle = not _toggle
		queue_redraw()

	func _physics_process(delta: float) -> void:
		step(minf(delta, Player.DT_MAX))

	static func cell_uv(k: int) -> Rect2:   # cell k of the 4 x 3 sp05 atlas (dracula_thor.gd)
		return Rect2(float(k % 4) / 4.0, float(k / 4) / 3.0, 0.25, 1.0 / 3.0)

	# one additive jagged strip: segments 0..n-1 of 64 px with perpendicular jag off[i], then the partial segment, in the local frame turned to `angle`.
	func _strip(tex: Texture2D, h: float, with_alpha: bool) -> void:
		var prev := 0.0
		for i in seg_n:
			var y := off[i]
			var c := Color(1, 1, 1, float(int(255.0 * alpha[i])) / 255.0 if with_alpha else 0.75)
			var uv := cell_uv(cells[i])
			var x0 := SEG * float(i)
			draw_primitive(
				PackedVector2Array([Vector2(x0, prev - h), Vector2(x0 + SEG, y - h), Vector2(x0 + SEG, y + h), Vector2(x0, prev + h)]),
				PackedColorArray([c, c, c, c]),
				PackedVector2Array([uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]), tex)
			prev = y
		if partial > 0.0 and seg_n < RECS:
			var c := Color(1, 1, 1, float(int(255.0 * alpha[seg_n])) / 255.0 if with_alpha else 0.75)
			var uv := cell_uv(cells[seg_n])
			var x0 := SEG * float(seg_n)
			var u1 := uv.position.x + uv.size.x * (partial / SEG)
			draw_primitive(
				PackedVector2Array([Vector2(x0, prev - h), Vector2(x0 + partial, -h), Vector2(x0 + partial, h), Vector2(x0, prev + h)]),
				PackedColorArray([c, c, c, c]),
				PackedVector2Array([uv.position, Vector2(u1, uv.position.y), Vector2(u1, uv.end.y), Vector2(uv.position.x, uv.end.y)]), tex)

	func _draw() -> void:
		if dead or _tex == null:
			return
		draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
		if _tex_glow != null:
			_strip(_tex_glow, H_GLOW, false)   # wide additive glow (sp05_01)
		_strip(_tex, H_CORE, true)             # core jag (sp05_00)
