# Mum ("mum", the Mummy) per docs/enemies/mum.md (factory 0x8233bd38, ctor 0x8233bb98, vtable 0x821e4910, Load 0x8233bd88, Init 0x8233be48, Aux 0x8233bf50,
# Think 0x8233c2b0 -> state function pointer +0xf3ac, Draw 0x8233c2c8, OnDeath 0x8233c6d8, boxes 0x8233c768, Reset 0x8233ca68). A bandaged walker placed in 00_04
# (DLC package 00: its stats row is in EnemyParam01.dat, HP 20, ATK 15, DEF 0).
# Position = the exe object point = the frame origin at the feet (OPD pivot (0, 0)), art faces LEFT (mode 0), mode 2 = mirrored = faces right.
# States (function pointer +0xf3ac): 0x8233cb68 spawn (anim 0, 2 s wipe in from the back edge), 0x8233cca0 main (walk 15 px/s on half-speed anim 1; every
# 2.5..3.5 s: player seen -> attack, else a new heading), 0x8233cfc0 attack (anims 2..6, the bandage ribbon shot is requested at 0.72 s), 0x8233d3f8 death.
# The ribbon shot (ctor 0x824ec878) is `MumRibbon` (built 2026-11-08): requested at 0.72 s (+0xf3c0), built by the Aux 0x8233bf50 at part 0 + (+-10, -32),
# aim mode from the target delta (MumRibbon.aim_mode_for); `shot_status` (+0xf3c4) = the shot's status 0 / 1 / 2, or 3 when the handle is gone.
class_name EnemyMum extends EnemyBase

const S_SPAWN := 0
const S_MAIN := 1
const S_ATTACK := 2
const S_DEATH := 3

const SPAWN_TIME := 2.0              # 0x821d8f38: state 0 ends when t > 2.0
const WIPE_STEP := 0.13333334        # 0x828f6e58 (8 ticks): one of the 15 grid columns per step (Draw 0x8233c2c8)
const WALK_SPEED := 15.0             # +-0x821f9350 / 0x821f8a70 lane 0
const WALK_ANIM_SPEED := 0.5         # 0x828f6e5c, part vt+0xec on the first switch to anim 1
const WAIT_MIN := 2.5                # frand(0x821d4ac4, 0x821ca2ac)
const WAIT_MAX := 3.5
const SEE_NEAR := 300.0              # 0x821d9470: different room -> the ray test only below this distance
const CHECK_DY := -21.0              # Aux: +0xf37c = (x, y + 0x821f9780 lane 0)
const LEDGE_AHEAD := 8.0             # 0x821c0328: probe x = x + dir 8
const LEDGE_DEPTH := 18.0            # 0x8224e7c0 length 0x12
const WALL_DY := -32.0               # 0x821f8d20 lane 0: wall ray at y - 32, length 8
const WALL_LEN := 8.0
const WINDUP := 0.72                 # 0x821d942c
const BACK_WAIT := 0.51              # 0x821dd6c0
const END_WAIT := 0.5                # 0x82103838
const ANIM_SPAWN := 0
const ANIM_WALK := 1
const ANIM_WINDUP := 2
const ANIM_HOLD := 3
const ANIM_THROW_END := 4
const ANIM_RECOIL := 5
const ANIM_WALK_BACK := 6
const ANIM_FX_WIND := 7
const ANIM_FX_BACK := 8
const ANIM_DIE := 9
const FLASH_TIME := 0.3              # 0x821c1240: palette steps 0..3 every 0.075 s (0x828f6e54)
const FLASH_STEP := 0.075
const DEATH_END := 0.9               # 0x821dfe98: sand mesh collapse and the piece spawner stop
const PIECE_RATE := 50.0             # pieces: count <= (t - 0.3) x 50 (0x821c4524)
const PIECE_LIFE := 0.3              # piece +0x68 (0x821c1240)
const PIECE_ALPHA := 178.5 / 255.0   # 0x821d948c x (1 - t / life)
const SAND_FRAME := 35               # sand mesh part (Load: 0x8233bd88 -> 0x82242c88(this, 0x23))
const SE_DEATH := "VX_MUMMY_OUT"     # 0x821e48fc

var shot_status := 3                 # +0xf3c4: 3 = no shot object
var shot_requests := 0               # +0xf3c0 raised
var ribbon: MumRibbon = null         # +0xf3bc handle
var spawn_shot: Callable = Callable()
var enter := true                    # +0xf3b0 bit 0
var t := 0.0                         # +0xf3a4
var wait := 3.0                      # +0xf3b4
var sub := 0                         # +0xf3b8
var dying := false                   # +0xf3c9
var piece_count := 0                 # +0xf3c8
var fx: AnimatedSprite2D = null      # part 1 (+0x108[1], anim 7 / 8)
var reveal: Polygon2D = null         # the spawn wipe: part 0 drawn as a 1 x 15 grid (vt+0x14 -> 0x823d46c8), frame 0
var sand: Polygon2D = null           # the death mesh (frame 35)
var pieces: Array = []               # {node, vy, w, t}
var on_se: Callable = Callable()
var mat0: Material = null            # palette 0 for the sand parts (their own parts in the exe: the body flash does not reach them)

const WIPE_COLS := 15

func _init() -> void:
	art_dir = -1
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (frame origin at the feet)
	zone_wait_from_kill = true   # the exe's death state never frees the object: +0x1d2 is set at the kill and the zone wait (3..5 s) counts from there

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	fx = StepSprite.new()
	fx.sprite_frames = sf
	fx.material = spr.material
	fx.centered = false
	fx.visible = false
	add_child(fx)
	fx.frame_changed.connect(_place_fx)
	fx.animation_changed.connect(_place_fx)
	reveal = Polygon2D.new()
	reveal.material = spr.material
	reveal.visible = false
	add_child(reveal)
	mat0 = OpdLoader.make_material(dir)
	sand = Polygon2D.new()
	sand.material = mat0
	sand.visible = false
	add_child(sand)

func _play_fx(anim: int) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, false)
	fx.play(n)
	fx.visible = true
	_place_fx()

func _place_fx() -> void:
	var n := fx.animation
	if fx.sprite_frames == null or not sf.get_meta("offsets").has(n) or fx.frame >= sf.get_meta("offsets")[n].size():
		return
	SpriteFlip.place(fx, sf.get_meta("offsets")[n][fx.frame], facing != art_dir, _pivot_x())

func _place_sprite() -> void:
	super._place_sprite()
	if fx != null:
		_place_fx()

# Init 0x8233be48: probes from frame 1 box 0 (stage_objects EXE_DROP), facing from the set.dat flip (+0x78 >= 0 -> mode 2 = right).
func _init_state() -> void:
	exe_terrain.clear()
	register_frame_box(1)   # Init 0x8233be48: 0x82243b90 from frame 1 box 0; +0x11d stays 1 (mum.md "no gravity" was wrong)
	_enter_spawn()

func _enter_spawn() -> void:
	state = S_SPAWN
	enter = true
	dying = false
	vel = Vector2.ZERO

# ---- Think 0x8233c2b0: runs the state function +0xf3ac
func _think(dt: float) -> void:
	if dying:
		_death(dt)
		return
	match state:
		S_SPAWN: _spawn(dt)
		S_MAIN: _main(dt)
		S_ATTACK: _attack(dt)

# 0x8233cb68: anim 0, t = 0; t += dt; mesh wipe (Draw 0x8233c2c8); t > 2.0 -> main.
func _spawn(dt: float) -> void:
	if enter:
		enter = false
		play(ANIM_SPAWN, true)
		t = 0.0
		spr.visible = false
	t += dt
	_wipe(t)
	if t > SPAWN_TIME:
		reveal.visible = false
		spr.visible = true
		state = S_MAIN
		enter = true

# Draw 0x8233c2c8 (spawn branch, read 2026-11-15): part 0 goes through the grid builder vt+0x14(1 row, 15 columns) (FACTS "Part grid draw": whole-frame UVs,
# columns in screen order, a mirrored part's u runs 1 -> 0) and the draw then edits the vertex x / u: with n = floor(t / 0.1333) (0x828f6e58) and k = 14 - n,
# columns 0..k-1 collapse to zero width (unmirrored: the left x takes the right x; mirrored (part flip 2): the right x takes the left x), column k is partial
# with f = t / 0.1333 - n: unmirrored its left edge = right - f x column width and that edge's u = f; mirrored its right edge = left + f x width and that
# edge's u = f (u is a whole-frame coordinate, so the partial column shows the frame squeezed between its builder u and f); columns > k are whole.
func _wipe(time: float) -> void:
	var f = sf.get_meta("frames")[0]
	var tex := OpdLoader.held("%s/frames/000.png" % asset_dir) as Texture2D
	if tex == null:
		return
	var w := float(f.w)
	var h := float(f.h)
	var cw := w / float(WIPE_COLS)
	var n := int(time / WIPE_STEP)
	var k := WIPE_COLS - 1 - n
	var frac := time / WIPE_STEP - float(n)
	var mirror := facing != art_dir
	var left := SpriteFlip.mirror_x(float(f.ox), w, mirror, _pivot_x())
	var y0 := float(f.oy)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var polys: Array = []
	for c in WIPE_COLS:
		var x0 := left + c * cw
		var x1 := x0 + cw
		var u0 := w - c * cw if mirror else c * cw          # texture pixels (u x w)
		var u1 := w - (c + 1) * cw if mirror else (c + 1) * cw
		if c < k:
			if mirror:
				x1 = x0
			else:
				x0 = x1
		elif c == k:
			if mirror:
				x1 = x0 + frac * cw
				u1 = frac * w
			else:
				x0 = x1 - frac * cw
				u0 = frac * w
		if x1 - x0 <= 0.0:
			continue
		var b := pts.size()
		pts.append_array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y0 + h), Vector2(x0, y0 + h)])
		uvs.append_array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, h), Vector2(u0, h)])
		polys.append(PackedInt32Array([b, b + 1, b + 2, b + 3]))
	reveal.texture = tex
	reveal.polygon = pts
	reveal.uv = uvs
	reveal.polygons = polys
	reveal.visible = not polys.is_empty()

func _same_room(p: Vector2, q: Vector2) -> bool:
	return hit == null or hit.room_px(p) == hit.room_px(q)

# 0x8233d788(dist, delta, target point): same room as the check point (+0xf37c) -> seen; else only within 300 px and with a clear ray (mode 3).
func _can_see() -> bool:
	if target == null:
		return false
	var tp := _tp()
	var me := position + Vector2(0.0, CHECK_DY)
	if _same_room(tp, me):
		return true
	if position.distance_to(tp) < SEE_NEAR:
		if hit == null:
			return true
		return not hit.ray_hit(me, tp, 3)
	return false

# 0x8233d8e8: only while standing (0x82240348(this, 1, 0)): a ledge 8 px ahead (no floor within 18 px, 0x8224e7c0) or a wall ray at y - 32 turns it round.
func _blocked() -> bool:
	if hit == null:
		return false
	if exe_terrain.in_air:   # 0x82240348(this, 1, 0): only while standing
		return false
	var d := float(facing)
	var p := position + Vector2(d * LEDGE_AHEAD, 0.0)
	if not hit.ray_hit(p, p + Vector2(0.0, LEDGE_DEPTH), 3):
		return true
	var q := position + Vector2(0.0, WALL_DY)
	return hit.ray_hit(q, q + Vector2(d * WALL_LEN, 0.0), 2)

func _face_toward_seen() -> void:
	# 0x8233cca0 entry: seen -> toward the player (dx < 0 left, else right); not seen -> a random bit of the RNG draw picks the side.
	if _can_see():
		facing = -1 if _tp().x - position.x < 0.0 else 1
	else:
		facing = 1 if rng.randi() % 2 == 1 else -1

# 0x8233cca0
func _main(dt: float) -> void:
	if enter:
		if String(spr.animation) != "a%03d" % ANIM_WALK:   # 0x8233cca0: only a switch to anim 1 restarts it (and sets the 0.5 speed)
			play(ANIM_WALK, true, WALK_ANIM_SPEED)
		t = 0.0
		wait = rng.randf_range(WAIT_MIN, WAIT_MAX)
		_face_toward_seen()
		enter = false
	t += dt
	if _blocked():
		facing = -facing
	vel = Vector2(WALK_SPEED * facing, 0.0)
	if wait < t:
		enter = true
		state = S_ATTACK if _can_see() else S_MAIN

# 0x8233cfc0: the attack. Entry: anim 2 once (part 1 anim 7), face the player when seen (else right), stop.
# Aux 0x8233bf50: build the ribbon at part 0 + (+-10, -32); status = the shot's +0x194, or 3 with no live handle.
func _aux_shot() -> void:
	var left := facing < 0
	var at := position + Vector2(10.0 * float(facing), -32.0)
	var fr = sf.get_meta("frames")[25]
	var ptex := OpdLoader.held(asset_dir + "/" + fr.png) as Texture2D
	var r := MumRibbon.make(at, MumRibbon.aim_mode_for(_tp() - position), left, atk, ptex, spr.material)
	r.on_se = func(id: int, p: Vector2) -> void: SePlayer.play(id, p)
	ribbon = r
	if spawn_shot.is_valid():
		spawn_shot.call(r)
	elif get_parent() != null:
		get_parent().add_child(r)
	_poll_shot()

func _poll_shot() -> void:
	shot_status = ribbon.status if ribbon != null and is_instance_valid(ribbon) and not ribbon.dead else 3

func _attack(dt: float) -> void:
	_poll_shot()
	if enter:
		play(ANIM_WINDUP, false, 1.0)
		_play_fx(ANIM_FX_WIND)
		if _can_see():
			facing = -1 if _tp().x - position.x < 0.0 else 1
		else:
			facing = 1
		t = 0.0
		sub = 0
		enter = false
		vel = Vector2.ZERO
	t += dt
	match sub:
		0:
			if t > WINDUP:
				t = 0.0
				shot_requests += 1   # +0xf3c0 raised; the Aux update (0x8233bf50) builds the shot
				_aux_shot()
				play(ANIM_HOLD, true)
				fx.visible = false
				sub = 1
		1:
			if shot_status == 3 or shot_status == 1:
				t = 0.0
				play(ANIM_THROW_END, true)
				sub = 2
		2:
			if shot_status == 3 or shot_status == 2:
				t = 0.0
				play(ANIM_RECOIL, false)
				_play_fx(ANIM_FX_BACK)
				sub = 3
		3:
			if t > BACK_WAIT:
				t = 0.0
				play(ANIM_WALK_BACK, false)
				fx.visible = false
				sub = 4
		_:
			if t > END_WAIT:
				enter = true
				state = S_MAIN

# OnDeath 0x8233c6d8 (+ base 0x82247990): part 1 hidden, state = 0x8233d3f8.
func _on_death() -> void:
	vel = Vector2.ZERO
	if dying:
		return
	dying = true
	enter = true
	if fx != null:
		fx.visible = false
	if reveal != null:
		reveal.visible = false

func _set_palette(v: int) -> void:
	var m := spr.material
	if m is ShaderMaterial:
		m.set_shader_parameter("palette_offset", v)

# 0x8233d3f8: anim 9, SE; t < 0.3: palette 0..3 every 0.075 s; 0.3..0.9: part 0 hidden, the sand mesh collapses (Draw 0x8233c2c8) and a piece is spawned
# whenever count <= (t - 0.3) x 50. Nothing is left after the last piece fades (0.9 + 0.3 s).
func _death(dt: float) -> void:
	if enter:
		enter = false
		play(ANIM_DIE, true)
		spr.visible = true
		t = 0.0
		piece_count = 0
		vel = Vector2.ZERO
		if on_se.is_valid():
			on_se.call(410, position)   # sound id of SE_DEATH (on_se takes ids)
		else:
			SePlayer.play_cue(SE_DEATH, position)
	t += dt
	if t < FLASH_TIME:
		var idx := int(t / FLASH_STEP)
		if idx < 4:
			_set_palette(idx)
	elif t < DEATH_END:
		if spr.visible:
			spr.visible = false
			_start_sand()
		if float(piece_count) <= (t - FLASH_TIME) * PIECE_RATE:
			_spawn_piece()
			piece_count += 1
		_collapse(t - FLASH_TIME)
	else:
		sand.visible = false
	_tick_pieces(dt)
	if t >= DEATH_END + PIECE_LIFE and pieces.is_empty():
		removed = true
		visible = false

func _start_sand() -> void:
	var f = sf.get_meta("frames")[SAND_FRAME]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, SAND_FRAME]) as Texture2D
	if tex == null:
		return
	sand.texture = tex
	sand.uv = PackedVector2Array([Vector2(0, 0), Vector2(f.w, 0), Vector2(f.w, f.h), Vector2(0, f.h)])
	sand.visible = true
	_collapse(0.0)

# Draw 0x8233c2c8 (death branch, y up in the exe): with d = t - 0.3 the top edge sinks by max(0, 225 d^2 - 50 d) (0x82103c28 / 0x821c4524 x 0.5 d^2) until it meets
# the bottom, and the bottom corners spread by +-(75 d^2 + 20 d) (0x821c4468 / 0x820f8cdc).
func _collapse(d: float) -> void:
	var f = sf.get_meta("frames")[SAND_FRAME]
	var sink := maxf(0.0, 225.0 * d * d - 50.0 * d)
	var spread := 75.0 * d * d + 20.0 * d
	var x0 := float(f.ox)
	var x1 := float(f.ox + f.w)
	var yt := float(f.oy)
	var yb := float(f.oy + f.h)
	yt = minf(yt + sink, yb)
	var mirror := facing != art_dir
	var px := _pivot_x()
	var pts := [Vector2(x0, yt), Vector2(x1, yt), Vector2(x1 + spread, yb), Vector2(x0 - spread, yb)]
	if mirror:
		for i in 4:
			pts[i].x = 2.0 * px - pts[i].x
	sand.polygon = PackedVector2Array(pts)

# 0x8233dcd0: a sand sprite (frame 26 + rand % 4) at (frand(x - 32, x + 32), y - 5), rising 30..90 px/s, spinning +-pi rad/s, 0.3 s, alpha 0.7 -> 0.
func _spawn_piece() -> void:
	var fi := 26 + rng.randi() % 4
	var f = sf.get_meta("frames")[fi]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, fi]) as Texture2D
	if tex == null or f.png == null:
		return
	var n := Node2D.new()
	n.position = Vector2(rng.randf_range(-32.0, 32.0), -5.0)
	var s := Sprite2D.new()
	s.texture = tex
	s.material = mat0
	s.centered = false
	s.position = Vector2(f.ox, f.oy)
	n.add_child(s)
	add_child(n)
	pieces.append({"node": n, "vy": rng.randf_range(-90.0, -30.0), "w": rng.randf_range(-PI, PI), "t": 0.0})

func _tick_pieces(dt: float) -> void:
	var keep: Array = []
	for p in pieces:
		p.t += dt
		if p.t >= PIECE_LIFE:
			p.node.queue_free()
			continue
		p.node.position.y += p.vy * dt
		p.node.rotation += p.w * dt
		p.node.modulate.a = (1.0 - p.t / PIECE_LIFE) * PIECE_ALPHA
		keep.append(p)
	pieces = keep

# Reset 0x8233ca68: parts back, palette 0, state 0.
func _reset() -> void:
	dying = false
	t = 0.0
	sub = 0
	piece_count = 0
	for p in pieces:
		p.node.queue_free()
	pieces.clear()
	if sand != null:
		sand.visible = false
	if reveal != null:
		reveal.visible = false
	if fx != null:
		fx.visible = false
	spr.visible = true
	_set_palette(0)
	_enter_spawn()

# vt+0x9c 0x8233c768: only the first box of the frame, registered as hit + attack (0x40000009), whatever the box count.
func hurt_boxes() -> Array:
	return [] if dying else boxes().slice(0, 1)

func contact_boxes() -> Array:
	return [] if dying else boxes().slice(0, 1)

# EnemyAimPoint (AIM-2, 0x8233bf50): P + (0, -21) (CHECK_DY).
func aim_point() -> Vector2:
	return position + Vector2(0.0, CHECK_DY)
