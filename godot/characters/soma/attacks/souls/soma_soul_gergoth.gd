# Soma's Gergoth soul (soulset 14, local index 1; boss chest only): dispatcher 0x82488ae8 case 1 -> 0x1050-byte object, ctor 0x824b0cf8
# (vtable 0x821eb0c8, sprite p_es10 + textures es10_00..04 / es10_mask), the class Gergoth itself uses as its charge companion.
# Player branch (CONFIRMED 2026-10-23, re/xe_decompiled.c + ppcd listing of 0x824b22b0; SOULS.md "Per soul"):
# - Dispatcher: pos = cast point (+0x184 / +0xff4), dir +0x170 = (-1, 0) facing left / (+1, 0) facing right (0x821f8a50 / 0x821f8ab0), +0x9e = type,
#   +0x9f = slot kind (re-hit key). The ctor has no owner branch; the player branch is in Init vt+8 0x824b1018: owner flag bit 1 (player) ->
#   +0x1b7 = 1, power +0x110 = 0x82533878(0, 1, owner, type) (soul damage), re-hit +0x114 = 0x82533c60(0, 1, 0) = o2e 30 / 59.94 = 0.5 s,
#   width cap +0x180 = min(1, (type x 0.125 + 1) x 0.5) (0x821dc450, 0x82103838): level 1 0.5 ... level 9 1.0.
# - Follow (vt+0x14 0x824b18b8, player-owned, state != 7): origin = cast point 0x82448730 + (0, -16) + 32 x dir (0x821f8e70, 0x821f8ec0), every frame.
#   The beam ends early (state 6) when the owner is blocked (+0xffd: DLL vt+0x9c / 0x82451df8, CONFIRMED: a hit on Soma, untouchable, or death) or the origin is
#   inside terrain (0x823c2d80).
# - States +0x164 (0x824b22b0): 0 start (SE_BS_GEGOS_VACUUM) -> 1 charge (width += dt up to the cap; +0x1a8 += dt twice per update, 0x824b2428 and 0x824b7af0; > 2.5, 0x821d4ac4: 1.25 s) -> 2
#   (stop the charge SE, SE_BS_GEGOS_NORMALBEAM) -> 3 grow (width += dt; > cap -> 4) -> 4 fire (counter advances twice per update) -> 5 shrink
#   (width -= 2 dt; < 0 -> 6) -> 6 linger (+0x1a4 > 2.0 s) -> 7 removed. The beam (tracer 0x824b2b60) is built in states 3, 4, 5 only, as the
#   band origin +- 24 x width (0x821d62b0 / 0x821cba90) along dir; vt+0x78 0x824b2020 registers each traced box with power int(+0x110) and the
#   0.5 s re-hit time. Passes through enemies (no hit response).
# Tracer 0x824b2b60 (read 2026-10-31, constants from default.pe): horizontal only (|dir.y| >= 1e-5 -> no beam). The band corners origin
# +- 24 x width are clipped first: top pushed down out of the ceiling (0x823c29c8), bottom up out of the floor (0x823c2d80), empty -> no beam.
# Then rows from the top down in 8 px steps (0x821f8980) while row <= bottom: each row casts a horizontal line probe 0x824b6058
# (0x823c37d0 mode 3, 8192 px 0x821c84ac; hit point moved to the cell face by 0x823c2720 / 0x823c2468: StageHit.beam_row). A new box starts
# when a row's length differs from the previous row's by more than 15 px (0x821c4528) and the open box is more than 1 px high; the closed box
# takes the previous row's length; the last box runs to the bottom with the last row's length; at most 32 boxes (0x1f). So the beam's end
# follows the wall / slope outline in 8 px rows. The guard-box stop (0x824b6270) runs only for owner flag bit 2, or bit 1 in play mode
# +0xfb8 = 2 (Survival, COOP.md): not in normal play, not built.
# INFERRED: the band clip uses the pixel solid test (the probes' slope / one-way handling not ported); movers (0x823c3f30 / room boxes) are
# not part of the row probe in Godot. Not drawn from the es10 textures: a plain band per box (visual GAP); the +0x5d4 edge points, sparks
# (0x824b28e8, every 0.1 s along the beam) and the charge glow are not built.
class_name SomaSoulGergoth extends Node2D
const DASH_ACC := 90.0   # 0x821f9330 (0x824b7500): brake of the after-glow dashes
const OFFSET := Vector2(32, -16)
const CHARGE := 2.5            # of the doubled counter
const PARTICLES := 0.625       # same counter: no new charge particle after this (+0xffc cleared, 0x824b2470; boss mode 2.5)
const FIRE_LIMIT: float = 2.0
const BOSS_FIRE_LIMIT: float = 10.0
const SHRINK_RATE := 2.0
const LINGER := 2.0
const HALF_H := 24.0
const MAX_LEN := 8192.0
const ROW := 8.0          # 0x821f8980
const STEP_JUMP := 15.0   # 0x821c4528
const MAX_BOXES := 32     # 0x1f

var facing := 1
var level := 1
var power := 0.0
var state := 0            # +0x164
var width := 0.0          # +0x17c
var width_max := 0.5      # +0x180
var charge_t := 0.0       # +0x1a8
var fire_t: float = 0.0
var linger_t := 0.0       # +0x1a4
var length := 0.0         # longest traced box this frame (0 = no beam)
var boxes: Array = []     # traced boxes this frame (world Rect2), the +0x1c0 list
var dead := false
var follow: Callable = Callable()       # -> Soma's cast point
var owner_gone: Callable = Callable()   # -> true when the owner blocks the beam (+0xffd)
var is_solid: Callable = Callable()     # stage point query (StageHit.point)
var face_ceil: Callable = Callable()    # (x, y) -> push offset (StageHit.ceil_ofs); box split y
var face_floor: Callable = Callable()   # (x, y) -> push offset (StageHit.floor_ofs)
var band_floor: Callable = Callable()   # (x, y) -> floor push offset with one-way cells skipped (StageHit.floor_ofs(x, y, true)): the band-bottom clip
var rims: Array = []                    # step rims of the last trace
var beam_row: Callable = Callable()     # (x0, y, dir) -> row length (StageHit.beam_row); set by CharacterSpells._add_shot
var guard_regions: Callable = Callable()   # Survival only (RP-4): -> Array of Rect2, the shield guard regions of the other players; set by SomaSoulAttack._push
var fired_at := -1.0                    # age when state 3 began (tests)
var age := 0.0
# Boss mode (+0x1b4 = 1, set by Gergoth's state 6 through 0x8228f3b8): power ATK x 1.5, width cap 1.0 (+0x180), the charge ends on the owner's
# start flag (+0x1b5) and the fire on its stop flag (+0x1b6); EnemyGergothHBeam drives it.
const BOSS_CHARGE_CAP := 10.0
var boss := false
var start_flag := false
var stop_flag := false
var boss_removed: bool = false

# ---- draw (docs/attacks/soul/gergoth.md "Draw", gap pass 4; SO-G20). Quads are built each step from the traced boxes (local to the origin, y down)
# into `quads` ({p: pass, tex, x0, x1, y0, y1, u0, u1, v0, v1, a}); the layer nodes only draw that list.
const TEX := "res://assets/fx/es10/"
const SPR := "res://assets/fx/skill/es/es10"
const MASK_SHADER := preload("res://characters/soma/attacks/souls/gergoth_soul_mask.gdshader")
const SPARK_EVERY := 0.1
var rng := RandomNumberGenerator.new()
var quads: Array = []
var ph := 0.0               # +0x1a0 streak scroll phase, -= 5 k dt wrapped to [0, 1)
var streaks_ready := false  # +0x168 = 3: set by the first update with boxes
var c := 0.0                # +0xff0 charge scale (state 1)
var parts: Array = []       # 32 charge particles (+0x5f0)
var dashes: Array = []      # after-glow records (+0x1004)
var sparks: Array = []      # wall sparks (class 0x824b8fa8)
var spark_t := 0.0          # +0x1ac
var _last_box0 := Rect2()
var _has_box0 := false
var _tex := {}
var _front: Node2D
var _muzzle: Node2D
var _plow: Node2D
var _pfront: Node2D
var _start_spr: AnimatedSprite2D
var _sf_glow: SpriteFrames
var _mat_add: Material
var _mat_norm: Material
var _p_tex: Texture2D
var _p_off := Vector2.ZERO

static func width_for(type: int) -> float:
	return minf(1.0, (float(type) * 0.125 + 1.0) * 0.5)

func setup_soul(p_level: int, p_facing: int, dmg: float) -> void:
	level = p_level
	facing = p_facing
	power = floorf(dmg)   # registered as int (0x824b2020: fctiwz of +0x110)
	width_max = width_for(level - 1)
	z_index = DrawOrder.SHOT   # shot band (draw_order.gd); the beam's own layer/depth (made with flags 3, 0x82481d60) INFERRED the same

func place(cast_point: Vector2) -> void:
	position = cast_point + Vector2(OFFSET.x * facing, OFFSET.y)

func _init() -> void:
	for n in ["es10_00", "es10_01", "es10_02", "es10_03", "es10_04", "es10_05", "es10_mask"]:
		_tex[n] = OpdLoader.held(TEX + n + ".png") if ResourceLoader.exists(TEX + n + ".png") else null
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_front = _layer(DrawOrder.FRONT, add, _draw_front)
	var mm := ShaderMaterial.new()
	mm.shader = MASK_SHADER
	mm.set_shader_parameter("streaks", _tex["es10_03"])
	_muzzle = _layer(DrawOrder.FRONT, mm, _draw_muzzle)
	_plow = _layer(DrawOrder.ENEMY_LOW, null, _draw_parts.bind(false))
	_pfront = _layer(DrawOrder.FRONT, null, _draw_parts.bind(true))

func _layer(z: int, mat: Material, cb: Callable) -> Node2D:
	var n := Node2D.new()
	n.z_as_relative = false
	n.z_index = z
	n.material = mat
	n.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	n.draw.connect(cb)
	add_child(n)
	return n

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

# Row length without a stage grid (tests): 16 px steps like the line probe, then the cell face is taken as the first solid pixel.
func _row_len(y: float) -> float:
	var l := _terrain_len(y)
	if guard_regions.is_valid():   # Survival, RP-4 (0x824b6270: the guard-box stop): a row meeting another player's shield guard region ends at its near edge (INFERRED: the exe's hit point on the region is not read)
		for g in guard_regions.call():
			var r: Rect2 = g
			if y >= r.position.y and y < r.end.y:
				var near := (r.position.x - position.x) if facing > 0 else (position.x - r.end.x)
				if near >= 0.0 and near < l:
					l = near
	return l

func _terrain_len(y: float) -> float:
	if beam_row.is_valid():
		return beam_row.call(position.x, y, facing)
	var x0 := int(position.x)
	var yy := float(int(y))
	var d := 0
	while d <= int(MAX_LEN):
		if _solid(Vector2(x0 + d * facing, yy)):
			var k := maxi(d - 15, 0)
			while k < d and not _solid(Vector2(x0 + k * facing, yy)):
				k += 1
			return float(k - 1)   # the pixel before the face either way (0x823c2720: -1 - (x & 15); 0x823c2468: 16 - (x & 15))
		d += 16
	return MAX_LEN

func _box(y0: float, y1: float, l: float) -> void:
	if boxes.size() >= MAX_BOXES:
		return
	var w := maxf(l, 0.0)
	boxes.append(Rect2(Vector2(position.x if facing > 0 else position.x - w, y0), Vector2(w, y1 - y0)))
	length = maxf(length, w)

## Cell-face offsets of the split rows (StageHit.ceil_ofs / floor_ofs, 0x823c29c8 / 0x823c2d80); no grid (tests) = 0, the row y.
func _face_ceil(x: float, y: float) -> float:
	return float(face_ceil.call(int(x), int(y))) if face_ceil.is_valid() else 0.0

func _face_floor(x: float, y: float) -> float:
	return float(face_floor.call(int(x), int(y))) if face_floor.is_valid() else 0.0

## Step rim record of the tracer list +0x5d8: lengths from the origin l0..l1, y0..y1 world, flag 1 = v 0 at the top (the lower box sticks out), 0 = v 1 at the top.
func _rim(l0: float, l1: float, y0: float, y1: float, flag: int) -> void:
	rims.append({"l0": l0, "l1": l1, "y0": y0, "y1": y1, "flag": flag})

func _trace() -> void:
	length = 0.0
	boxes = []
	rims = []
	var h := HALF_H * width
	var top := position.y - h
	var bot := position.y + h
	if face_ceil.is_valid() and band_floor.is_valid():   # SO-P7-5: head of 0x824b2b60: one ceiling probe (bit-0x02 cells) and one floor probe (one-way cells skipped), no pixel loop
		var y_a := top
		var y_b := bot
		top = y_a + float(face_ceil.call(int(position.x), int(y_a)))
		if y_b < top:
			return
		bot = y_b + float(band_floor.call(int(position.x), int(y_b)))
		if bot < y_a:
			return
	else:   # no stage grid (tests): the 1 px solid loops of up to 48 px
		var n := 0
		while n < 48 and top <= bot and _solid(Vector2(position.x, top)):
			top += 1.0
			n += 1
		n = 0
		while n < 48 and bot >= top and _solid(Vector2(position.x, bot)):
			bot -= 1.0
			n += 1
		if top > bot:
			return
	var y := top
	var run_y := top
	var prev := MAX_LEN
	var prev_y := top
	var h8 := 8.0 * width
	while y <= bot and boxes.size() < MAX_BOXES:
		var l := _row_len(y)
		if absf(prev - l) > STEP_JUMP and y - run_y > 1.0:
			if l > prev:   # wall ends going down: the face = the underside of the solid the previous row hit (0x823c29c8)
				var face := prev_y + _face_ceil(position.x + facing * (prev + 8.0), prev_y)
				_box(run_y, face, prev)
				run_y = face
				_rim(prev, l, face - h8, face, 1)
			else:          # wall starts: the face = the top of the solid this row hit (0x823c2d80)
				var face2 := y + _face_floor(position.x + facing * (l + 8.0), y)
				_box(run_y, face2, prev)
				run_y = face2
				_rim(l, prev, face2, face2 + h8, 0)
		prev = l
		prev_y = y
		y += ROW
	if bot > run_y:
		# the band-bottom row, same 15 px test (after the loop)
		var lb := _row_len(bot)
		if absf(prev - lb) > STEP_JUMP and bot - run_y > 1.0 and boxes.size() < MAX_BOXES:
			if lb > prev:   # longer: a new last box, no step rim
				var face3 := prev_y + _face_ceil(position.x + facing * (prev + 8.0), prev_y)
				_box(run_y, face3, prev)
				_box(face3, bot, lb)
			else:           # shorter: the closed box gets a rim along its whole bottom
				var face4 := bot + _face_floor(position.x + facing * (lb + 8.0), bot)
				_box(run_y, face4, prev)
				_rim(0.0, prev, face4, face4 + h8, 0)
				_box(face4, bot, lb)
		else:
			_box(run_y, bot, prev)
	if not boxes.is_empty():
		_last_box0 = boxes[0]
		_has_box0 = true

func step(dt: float) -> void:
	if dead:
		return
	age += dt
	var prev_state := state
	if follow.is_valid() and state != 7:
		place(follow.call())
	length = 0.0
	boxes = []
	if state < 6 and (boss_removed or (owner_gone.is_valid() and owner_gone.call()) or _solid(position)):
		width = 0.0
		state = 6
		_loop_end()   # state 6 stops a handle that still plays
	match state:
		0:
			width = 0.0
			charge_t = 0.0
			state = 1
			_loop_start(SE_CHARGE, position)
		1:
			width = minf(width + dt, width_max)
			charge_t += 2.0 * dt
			if charge_t > (BOSS_CHARGE_CAP if boss else CHARGE) or (boss and start_flag):   # boss mode +0x1b4: 10 (5 s) or the owner's start flag +0x1b5
				state = 2
		2:
			state = 3
			fired_at = age
			_loop_start(SE_BEAM, null)   # 0x82599468: no point, full level everywhere
		3:
			width += dt
			if width > width_max:
				width = width_max
				fire_t = 0.0
				state = 4
			_trace()
		4:
			# updateLaser advances the counter on entry and again in fire.
			fire_t += dt
			fire_t += dt
			if (boss and stop_flag) or fire_t > (BOSS_FIRE_LIMIT if boss else FIRE_LIMIT):
				fire_t = 0.0
				state = 5
			_trace()
		5:
			width -= SHRINK_RATE * dt
			if width < 0.0:
				width = 0.0
				state = 6
				_loop_end()
			_trace()
		6:
			linger_t += dt
			if linger_t > LINGER:
				state = 7
		7:
			dead = true
			queue_free()
	_update_fx(dt, prev_state)

# handle +0x1b0: the charge cue, then the beam cue (it has a loop point), stopped by 0x82591ab8
const SE_CHARGE := 0x152   # SE_BS_GEGOS_VACUUM
const SE_BEAM := 0x14b     # SE_BS_GEGOS_NORMALBEAM
var loop_se: AudioStreamPlayer2D = null

func _loop_start(id: int, at: Variant) -> void:
	_loop_end()
	loop_se = Player.attack_loop(self, id, at)

func _loop_end() -> void:
	Player.attack_loop_stop(loop_se)
	loop_se = null

func _exit_tree() -> void:
	_loop_end()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func harmful() -> bool:
	return state >= 3 and state <= 5 and width > 0.0 and length > 0.0 and not boxes.is_empty()

func hit_rects() -> Array:
	if dead or not harmful():
		return []
	return boxes.duplicate()

func remove() -> void:
	pass   # passes through enemies



# ---------------------------------------------------------------- draw / effects (SO-G20)
func _k() -> float:
	return -1.0 if facing < 0 else 1.0

func _update_fx(dt: float, prev_state: int) -> void:
	var k := _k()
	if state == 6 and prev_state != 6:
		_make_dashes()
	if not boxes.is_empty():
		streaks_ready = true
	if streaks_ready:
		ph = fposmod(ph - 5.0 * k * dt, 1.0)   # 0x824b1a78
	_dash_step(dt)
	_spark_step(dt)
	_charge_step(dt)
	_build_quads()
	for n in [_front, _muzzle, _plow, _pfront]:
		n.queue_redraw()

# ---- after-glow 0x824b7500: es10_04 dashes along box 0 of the last trace
func _make_dashes() -> void:
	dashes = []
	if not _has_box0:
		return
	var k := _k()
	var n := int(_last_box0.size.x / 32.0)
	var p := position - Vector2(32.0 * k, 0.0)
	for i in n:
		var t := float(i) / float(n)
		var life := t + 0.5
		dashes.append({"pos": p, "vel": Vector2(k * rng.randf_range(0.25, 0.5) * 480.0, 0.0), "acc": Vector2(-k * DASH_ACC * t, 0.0),
			"sc": 2.0 * t, "life": life, "age": 0.0, "a": 255.0})
		p += Vector2(32.0 * k, 0.0)

func _dash_step(dt: float) -> void:
	var alive := false
	for d in dashes:
		if d.age <= d.life:
			d.pos += d.vel * dt
			d.vel += d.acc * dt
			d.age += dt
			d.a = float(int(255.0 * (d.life - d.age) / d.life))
			if d.age <= d.life:
				alive = true
	if not alive:
		dashes = []

# ---- wall sparks 0x824b28e8 / class 0x824b8fa8
func _spark_step(dt: float) -> void:
	for sp in sparks:
		sp.age += dt
		sp.sc += 5.0 * dt
		var f: float = sp.age / sp.life
		var a := 255.0
		if f < 0.25:
			a = 255.0 * f / 0.25
		elif f > 0.75:
			a = 255.0 * (1.0 - f) / 0.25
		sp.a = clampf(a, 0.0, 255.0)
	sparks = sparks.filter(func(sp): return sp.age <= sp.life)
	if state == 7 or dead:
		return
	spark_t += dt
	if spark_t > SPARK_EVERY:
		if not boxes.is_empty():
			spark_t = 0.0   # SO-P5-9: 0x824b28e8 resets +0x1ac in the box loop (leftover dropped)
		for b in boxes:
			var r: Rect2 = b
			var far := r.end.x if facing > 0 else r.position.x
			var pt := Vector2(far + rng.randf_range(-4.0, 4.0), r.position.y)
			for i in int(r.size.y / 16.0 + 1.0):
				sparks.append({"pos": pt, "life": rng.randf_range(0.2, 0.4), "age": 0.0, "sc": 1.0, "a": 0.0})
				pt += Vector2(rng.randf_range(-4.0, 4.0), 16.0)

# ---- charge (state 1 only) 0x824b79c8 / 0x824b7aa8 / glow 0x824b83b8
func _rand_sign() -> float:
	return -1.0 if rng.randi_range(0, 9) > 4 else 1.0

func _load_charge_assets() -> void:
	if _start_spr != null or not FileAccess.file_exists(SPR + "/object.json"):
		return
	_mat_norm = OpdLoader.make_material(SPR)
	_mat_add = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
	_sf_glow = OpdLoader.load_object(SPR)
	var sf := OpdLoader.load_object(SPR)
	_p_tex = sf.get_frame_texture("a000", 2)   # frame 6 (anim 0 = frames 4, 5, 6)
	_p_off = sf.get_meta("offsets")["a000"][2]
	_plow.material = _mat_norm
	_pfront.material = _mat_norm
	_start_spr = StepSprite.new()
	_start_spr.sprite_frames = sf
	_start_spr.material = _mat_norm
	_start_spr.centered = false
	_start_spr.z_as_relative = false
	_start_spr.z_index = DrawOrder.ENEMY_LOW   # layer 3, depth slot x 0.001 + 65.536 + 5000
	_start_spr.visible = false
	_start_spr.frame_changed.connect(func(): _start_spr.offset = sf.get_meta("offsets")["a000"][_start_spr.frame])
	add_child(_start_spr)
	_start_spr.play("a000")
	_start_spr.offset = sf.get_meta("offsets")["a000"][0]

func _charge_start() -> void:   # 0x824b79c8
	c = 0.0
	parts = []
	for i in 32:
		parts.append({"on": false, "done": false, "hit": false, "wait": rng.randf_range(0.0, 0.5), "age": 0.0, "f": 1.0, "o": Vector2.ZERO,
			"ang": Vector3.ZERO, "pos": Vector2.ZERO, "a": 0.0, "sc": 0.0, "front": true})

func _charge_step(dt: float) -> void:
	if state != 1:
		if not parts.is_empty():
			parts = []
		if _start_spr != null:
			_start_spr.visible = false
		return
	if parts.is_empty():
		_charge_start()
	_load_charge_assets()
	var cap := minf(width_max, 1.0)
	var top := 0.5 if boss else 0.0   # +0x1b7 player-owned: 0, else 0.5
	var q := position
	for p in parts:
		if not p.on:
			p.wait -= dt
			if p.wait < 0.0 and not p.done and charge_t <= (CHARGE if boss else PARTICLES):
				p.on = true
				p.age = 0.0
				p.o = Vector2(_rand_sign() * rng.randf_range(50.0, 200.0), _rand_sign() * rng.randf_range(50.0, 200.0))
				p.pos = q + p.o
				p.ang = Vector3(rng.randf_range(-PI, PI), rng.randf_range(-PI, PI), rng.randf_range(-PI, PI))
				p.f = rng.randf_range(1.0, 2.0)
				p.a = 0.0
			continue
		if p.done:
			continue
		p.age += dt
		var a := minf(510.0 * p.age, 255.0)
		var kk: float = p.f * p.age
		if not p.hit and (p.pos - q).length() < 8.0:
			p.hit = true
			if c == 0.0:
				c = 0.1
			c = minf(c + 1.0 / 32.0, 1.0)
		if kk > 1.0:
			p.done = true
			p.on = false
			continue
		var st := dt * PI * 0.5
		p.ang = Vector3(wrapf(p.ang.x + st, -PI, PI), wrapf(p.ang.y + st, -PI, PI), wrapf(p.ang.z + st, -PI, PI))
		var w := (1.0 - kk) * (1.0 - kk)
		var r := _rot(p.ang, Vector3(p.o.x * w, p.o.y * w, 0.0))
		p.pos = q + Vector2(r.x, r.y)
		var z := r.z / 100.0
		if z < -0.4:
			z = -0.4
			p.front = false
		elif z > top:   # SO-P7-6: the layer word is written only below -0.4 (3) and above the top (5); in between the slot keeps its last value (ctor 5)
			p.front = true
			z = top
		p.sc = (1.0 - kk * 0.5) * (z + 0.4)
		p.a = a
	c = minf(c, cap)
	if _start_spr != null:
		_start_spr.visible = true
		_start_spr.position = Vector2.ZERO
		_start_spr.scale = Vector2.ONE * c
	if _sf_glow != null and get_parent() != null:   # 0x824b83b8: every draw of state 1
		var g := AttackFx.fx_sprite_from(get_parent(), _sf_glow, _mat_add, 0, q, true)
		if g != null:
			g.rotation = rng.randf_range(-PI / 4.0, PI / 4.0)
			g.scale = Vector2.ONE * c
			g.life = rng.randf_range(0.125, 0.3)
			g.fade_out = true
			g.z_as_relative = false
			g.z_index = DrawOrder.FRONT

# Rx Rz Ry as the boss's chain (EnemyGergothBeam._rot; composite order and handedness INFERRED there)
static func _rot(an: Vector3, o: Vector3) -> Vector3:
	var cy := cos(an.y)
	var sy := sin(an.y)
	var p := Vector3(cy * o.x + sy * o.z, o.y, -sy * o.x + cy * o.z)
	var cz := cos(an.z)
	var sz := sin(an.z)
	p = Vector3(cz * p.x - sz * p.y, sz * p.x + cz * p.y, p.z)
	var cx := cos(an.x)
	var sx := sin(an.x)
	return Vector3(p.x, cx * p.y - sx * p.z, sx * p.y + cx * p.z)

# ---- quads. Local frame: origin O at (0, 0), world y down. x0 = near end, x1 = far end (the sign follows the facing).
func _q(pass_: String, tex: String, x0: float, x1: float, y0: float, y1: float, u0: float, u1: float, v0: float, v1: float, a := 255.0) -> void:
	quads.append({"p": pass_, "tex": tex, "x0": x0, "x1": x1, "y0": y0, "y1": y1, "u0": u0, "u1": u1, "v0": v0, "v1": v1, "a": a})

func _snap(x: float) -> float:
	return 0.0 if absf(x) < 1.0 else x

func count_quads(pass_: String) -> int:
	var n := 0
	for q in quads:
		if q.p == pass_:
			n += 1
	return n

func quads_of(pass_: String) -> Array:
	return quads.filter(func(q): return q.p == pass_)

func _build_quads() -> void:
	quads = []
	var k := _k()
	var o := position
	if not boxes.is_empty():
		var rim_h := 8.0 * width
		var cap_h := 32.0 * width
		var rows: Array = []   # [near, far, y0, y1] local
		for b in boxes:
			var r: Rect2 = b
			var near := (r.position.x if facing > 0 else r.end.x) - o.x
			var far := (r.end.x if facing > 0 else r.position.x) - o.x
			rows.append([_snap(near), _snap(far), r.position.y - o.y, r.end.y - o.y])
		# pass 1 (alpha 255): cap, body per box, rims
		_q("cap1", "es10_00", 0.0, -32.0 * k, -cap_h, cap_h, 1.0, 0.0, 0.0, 1.0)
		for row in rows:
			_q("body1", "es10_01", row[0], row[1], row[2], row[3], 0.0, absf(row[1] - row[0]) / 16.0, 0.0, 1.0)
		var first: Array = rows[0]
		_q("rim", "es10_02", first[0], first[0] + absf(first[1] - first[0]) * k, first[2] - rim_h, first[2], 0.0, absf(first[1] - first[0]) / 16.0, 0.0, 1.0)
		var last: Array = rows[rows.size() - 1]
		_q("rim", "es10_02", last[0], last[0] + absf(last[1] - last[0]) * k, last[3], last[3] + rim_h, 0.0, absf(last[1] - last[0]) / 16.0, 1.0, 0.0)
		for r in rims:   # step faces at the cell face (AT-P1-2): v 1 at the body edge
			var x0: float = float(r.l0) * k
			var x1: float = float(r.l1) * k
			var rl := absf(x1 - x0)
			if r.flag == 1:
				_q("rim", "es10_02", x0, x1, float(r.y0) - o.y, float(r.y1) - o.y, 0.0, rl / 16.0, 0.0, 1.0)
			else:
				_q("rim", "es10_02", x0, x1, float(r.y0) - o.y, float(r.y1) - o.y, 0.0, rl / 16.0, 1.0, 0.0)
		# pass 2 (alpha 0x40): cap + body on the whole-pixel origin
		var sn := Vector2(float(int(o.x)) - o.x, float(int(o.y)) - o.y)
		_q("cap2", "es10_00", sn.x, sn.x - 32.0 * k, sn.y - cap_h, sn.y + cap_h, 1.0, 0.0, 0.0, 1.0, 64.0)
		for row in rows:
			_q("body2", "es10_01", row[0] + sn.x, row[1] + sn.x, row[2] + sn.y, row[3] + sn.y, 0.0, absf(row[1] - row[0]) / 16.0, 0.0, 1.0, 64.0)
		# streaks 0x824b65f0 (AT-P3-1): u near = 1 - ph (k >= 0) or -ph (k < 0), far = near - k; remainder quad; v top advances only after a box that drew quads
		if streaks_ready:
			var hw: float = (rows[rows.size() - 1][3] - rows[0][2]) * 0.5
			_q("patch", "es10_mask", 0.0, -64.0 * k, -hw, hw, 0.2, 1.0, 1.0, 0.0)
			var vtop := 0.5 - hw / 64.0
			var vbot := vtop
			var un: float = (1.0 - ph) if k >= 0.0 else -ph
			var uf: float = un - k
			for row in rows:
				var h: float = absf(row[3] - row[2])
				vbot = minf(vbot + h / 64.0, 1.0)
				var len_i := int(absf(row[1] - row[0]))
				var nfull := len_i / 64
				var rem := len_i % 64
				for i in nfull:
					_q("streak", "es10_03", row[0] + 64.0 * k * i, row[0] + 64.0 * k * (i + 1), row[2], row[3], un, uf, vtop, vbot)
				if rem != 0:
					_q("streak", "es10_03", row[0] + 64.0 * k * nfull, row[0] + 64.0 * k * nfull + float(rem) * k, row[2], row[3], un, uf, vtop, vbot)
				if nfull > 0 or rem != 0:
					vtop = vbot
	# after-glow dashes (es10_04, 64 x 16): u 1 at the point -> 0 at the far end
	for d in dashes:
		if d.age > d.life:
			continue
		var p: Vector2 = d.pos - o
		var hh: float = d.sc * 16.0 * 0.5
		_q("dash", "es10_04", p.x, p.x + 64.0 * k, p.y - hh, p.y + hh, 1.0, 0.0, 0.0, 1.0, d.a)
	for sp in sparks:   # es10_05: 24 x 24 centred, scaled (x extent INFERRED)
		var p2: Vector2 = sp.pos - o
		var h2: float = 12.0 * sp.sc
		_q("spark", "es10_05", p2.x - h2, p2.x + h2, p2.y - h2, p2.y + h2, 0.0, 1.0, 0.0, 1.0, sp.a)

func _draw_quad(ci: CanvasItem, q: Dictionary) -> void:
	var tex: Texture2D = _tex.get(q.tex)
	if tex == null:
		return
	var pts := PackedVector2Array([Vector2(q.x0, q.y0), Vector2(q.x1, q.y0), Vector2(q.x1, q.y1), Vector2(q.x0, q.y1)])
	var uvs := PackedVector2Array([Vector2(q.u0, q.v0), Vector2(q.u1, q.v0), Vector2(q.u1, q.v1), Vector2(q.u0, q.v1)])
	var col := Color(1, 1, 1, q.a / 255.0)
	ci.draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs, tex)

func _draw_front() -> void:
	for q in quads:
		if q.p != "patch":
			_draw_quad(_front, q)

func _draw_muzzle() -> void:
	for q in quads:
		if q.p == "patch":
			(_muzzle.material as ShaderMaterial).set_shader_parameter("ph", ph)
			(_muzzle.material as ShaderMaterial).set_shader_parameter("k", _k())
			(_muzzle.material as ShaderMaterial).set_shader_parameter("hw", absf(q.y1))
			_draw_quad(_muzzle, q)

func _draw_parts(front: bool) -> void:
	var ci: Node2D = _pfront if front else _plow
	if state != 1 or _p_tex == null:
		return
	for p in parts:
		if not p.on or p.front != front:
			continue
		var s: float = maxf(p.sc, 0.0)
		for sc in [maxf(0.0, s - 0.05), s]:   # drawn twice: scale s - 0.05, then s
			ci.draw_set_transform(p.pos - position, 0.0, Vector2(sc, sc))
			ci.draw_texture(_p_tex, _p_off, Color(1, 1, 1, p.a / 255.0))
