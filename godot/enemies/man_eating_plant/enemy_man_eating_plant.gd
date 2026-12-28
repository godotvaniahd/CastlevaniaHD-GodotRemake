# Man-eating Plant ("syoku", EnemyParam row 13, sprites = the fu_he set) per docs/enemies/syoku.md. Think 0x8235ab50 runs a function-pointer
# state (+0xf3e4): 0x8235c268 init, 0x8235c380 wait, 0x8235c4e0 seed balls, 0x8235c698 Demonseed, 0x8235ca58 death; sway 0x8235d500,
# vt+0x6c 0x8235a6a0 (shots), damaged 0x8235abc8 (wakes it). A rooted plant: bulb (frame 0) at the root, 8 stem parts (frame 8) and the
# head (anims 0 / 1 / 2) swaying on a 3 s cycle.
class_name EnemyManEatingPlant extends EnemyBase
const S_INIT := 0
const S_WAIT := 1
const S_BALLS := 2
const S_SEEDS := 3
const S_DEAD := 4
const S_GONE := 5

const SWAY_T := 3.0            # +0xf3ac wraps at 3 s (0x821be748); phase = 2 pi t / 3
const SWAY_X := 20.0           # x = (20 sin(phase_i) k_i + 10 h_i - c_i) x dir (0x820f8cdc, 0x82103b00)
const SWAY_Y := 5.0            # y = -40 h_i - 5 k_i sin(2 phase_i) (0x821d833c, 0x821d8700)
const STEM_H := [0.15, 0.35, 0.5, 0.65, 0.75, 0.85, 0.9, 0.95]   # 0x821d8734 (also the phase lag)
const STEM_K := [0.05, 0.1, 0.2, 0.3, 0.4, 0.6, 0.8, 1.0]        # 0x821d8714
const STEM_C := [0.0, 0.0, 2.0, 4.0, 6.0, 8.0, 5.0, 3.0]         # 0x821d8754
const SEE_DX := 200.0          # 0x8235d820: |dx| < 200 (0x821d7aa4) ...
const SEE_DY := Vector2(-100, 50)   # ... -100 < dy < 50 (0x821d8780, 0x821c4524), same room as the head, player in front (0x8235d988)
const BALL_AT := 0.52          # 0x8235c4e0: shot at t > 0.52 (0x821d87a4) ...
const CYCLE := 1.29            # ... cycle 1.29 s (0x821d87a8)
const BALLS := 3
const BALL_DX := 40.0          # ball at the head + (dir x 40, 0) (0x821d8f34)
const SEED_DX := 10.0          # Demonseed spawn point = head + (dir x 10, 0) (0x82103b00; listing 0x8235a9ec..0x8235ab14)
const SENSOR := [-50.0, 90.0, -100.0, 30.0]   # 0x8235b8f8 sensor rect: x - 50 dir .. x + 90 dir, y - 100 .. y + 30 (listing 0x8235b9a4..)
const BODY := [-16.0, 42.0, -90.0, 0.0]       # closed body box (0x40000008): x - 16 dir .. x + 42 dir, y - 90 .. y (0x8235bb38..)
const BALL_SPEED := Vector2(20, 80)   # +0x188 = frand(20, 80) (0x820f8cdc, 0x821d64d0)
const SEED_AT := 1.0           # 0x8235c698: Demonseed at t > 1 (0x82102fdc), twice ...
const SEEDS := 2
const SEEDS_END := 3.0         # ... back to the balls at t >= 3 (0x821be748)
const DEATH_SHAKE := 1.5       # 0x821c67c8
const DEATH_END := 3.1         # removed after 3.1 s (0x828f7144)
const SE_OPEN := 0x66          # SE_EN_SHOKUJINBANA_HIRAKU
const SE_OUT := 0x6b           # SE_EN_SHOKUJINBANA_OUT
const BULB_AT := Vector2(0, -28)   # the bulb part's position: Init vt+0x38(0x82921234) = (0, -28) (static init 0x827e2f98); the head and stems get theirs from the sway
const CLOCK_WRAP := 5.0        # +0xf3b4 wraps at 5 s (0x821d8700); its reader is the bulb pulse of the draw 0x8235ac58
const PULSE_K := 0.2 * PI      # sin(clock x 0.2 x pi) (0x82103d38, 0x82103530): f = 2 (1 - sin)^2 + 0.5 (0x821d8f38, 0x82103838)
const PINCH_K := 1.3           # draw: A = clamp01(p x 1.3), B = clamp01(p x 1.3 - 0.3) (0x821da27c, 0x821c1240)
const DEATH_TINT_END := 1.5    # the tint runs white -> (255, 128, 0) over the first 1.5 s of the death (0x821c67c8, 1 - t x 2 / 3 at 0x821db770)
const HEAD_GONE := 2.0         # the head pinches 1.5..2.0, the stems follow from the top at 2.0 + 0.1 k, the bulb fades 2.8..3.1
const BULB_FADE := 2.8

var t := 0.0                   # +0xf3a4
var sway := 0.0                # +0xf3ac
var shots := 0                 # +0xf3f4
var seen := false              # +0xf3c8
var fired := false             # flag bit 2 of +0xf3ec
var entry := false             # flag bit 1 of +0xf3ec: the state's entry block runs on its next update (state change 0x8235c380 / 0x8235c4e0 / 0x8235c698 set it)
var awake := false             # +0xf3d0: a player touches the front sensor (INFERRED box)
var death_t := 0.0
var fx_done := 0               # death effect steps already spawned (0 head, 1..8 stem parts from the top, 9 bulb)
var parity := 0
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var head: PlantPart = null     # the head (anims 0 / 1 / 2): spr plays the anim, this node draws the frame
var parts: Array[PlantPart] = []   # list +0xf8: 0 = bulb (frame 0), 1..8 = stem parts (frame 8)
var frames_data: Array = []
var clock := 0.0               # +0xf3b4: bulb pulse clock
var head_off := Vector2.ZERO
var stem_off: Array[Vector2] = []

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-5: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (the root)

func _init_state() -> void:
	z_index = DrawOrder.FRONT   # Init 0x8235a178: vt+0xb0(5) on the head and all 9 parts = render layer 5 (SRN2D_FRONT), in front of the players
	art_dir = 1   # the plant art faces right: the exe mirrors the parts (anim mode 2) when the set.dat facing x <= 0 (Init), i.e. for facing -1
	origin_shift = Vector2.ZERO
	if head == null:
		sf = OpdLoader.load_object(asset_dir, true)   # frames about their OPD pivot (object.json px / py; vt+0xc draw 0x823d2648, as the Fire Demon)
		spr.sprite_frames = sf
		spr.visible = false   # spr only plays the head anim (frame boxes, anim end); the head part draws the frame
		var data = JsonCache.read(asset_dir + "/object.json")
		frames_data = data.frames
		for i in 9:   # list +0xf8 (load 0x8235a078): the bulb (frame 0) then 8 stem parts (frame 8), drawn back to front (depth rises by 0.001 per part)
			parts.append(_make_part(0 if i == 0 else 8))
		head = _make_part(-1)
		head.z_index = 1   # the head is the front-most (depth: stems = head - 0.001 ...)
	stem_off.resize(8)
	exe_terrain.clear()
	var bulb := _frame_box(0)   # Init 0x8235a178: the bulb part's frame box 0 with top / bottom + (0, -28) -> 0x82243b90; +0x11d stays 1
	exe_terrain.register_frame_box({"x": bulb.position.x, "y": bulb.position.y, "w": bulb.size.x, "h": bulb.size.y}, -28, -28)
	_start(1)
	state = S_WAIT
	sway = 0.0
	_sway(rng.randf_range(0.0, SWAY_T))   # Init 0x8235a4e0..0x8235a4ec: sway(frand(0, 3)) = a random start phase per plant
	clock = 0.0
	_clock(rng.randf_range(0.0, SWAY_T))  # Init 0x8235a4f0..0x8235a514: +0xf3b4 += frand(0, 3), wrapped at 5 s

func _make_part(frame: int) -> PlantPart:
	var p := PlantPart.new()
	p.material = spr.material
	if frame >= 0:
		var f = frames_data[frame]
		p.tex = OpdLoader.held(asset_dir + "/" + f.png)
		p.origin = Vector2(float(f.ox) - float(f.get("px", 0)), float(f.oy) - float(f.get("py", 0)))
	add_child(p)
	return p

func _clock(dt: float) -> void:   # +0xf3b4 += dt, minus 5 above 5 s (every state function and Init)
	clock += dt
	if clock > CLOCK_WRAP:
		clock -= CLOCK_WRAP

func _start(anim: int) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, true)
	spr.stop()
	spr.play(n)

func _sway(dt: float) -> void:   # 0x8235d500
	sway = fposmod(sway + dt, SWAY_T)
	var ph := TAU * sway / SWAY_T
	head_off = Vector2((sin(ph) * SWAY_X + 10.0) * facing, -40.0 - SWAY_Y * sin(2.0 * ph))   # head y = -40 - 5 sin(2 phase) (listing 0x8235d5b0..)
	for i in 8:
		var p: float = TAU * (sway / SWAY_T + 1.0 - STEM_H[i])
		stem_off[i] = Vector2((sin(p) * STEM_K[i] * SWAY_X + STEM_H[i] * 10.0 - STEM_C[i]) * facing, STEM_H[i] * -40.0 - sin(2.0 * p) * STEM_K[i] * SWAY_Y)
	_place_parts()

# Draw 0x8235ac58: parts mirrored about their point when the facing is left; the head (vt+0xc) and the bulb (mesh vt+0x14) are drawn at the integer
# point (owner + part offset) (0x8225ba80 / 0x8225bc58), the stems through the quad batch 0x8235d090 at the float point (corners x facing, UV fixed).
func _place_parts() -> void:
	if head == null:
		return
	var m := facing != art_dir
	head.position = _snap(head_off)
	head.mirror = m
	_place_sprite()
	parts[0].position = _snap(BULB_AT)
	parts[0].mirror = m
	for i in 8:
		parts[i + 1].position = stem_off[i]
		parts[i + 1].mirror = m
	_draw_state()

func _snap(local: Vector2) -> Vector2:   # (int)(owner + part offset), toward zero
	var w := position + local
	return Vector2(float(int(w.x)), float(int(w.y))) - position

func _place_sprite() -> void:   # the head anim stepped: the head part shows the new frame
	if head != null and spr.sprite_frames != null and sf.get_meta("offsets").has(spr.animation) and spr.frame < sf.get_meta("offsets")[spr.animation].size():
		head.tex = sf.get_frame_texture(spr.animation, spr.frame)
		head.origin = sf.get_meta("offsets")[spr.animation][spr.frame]
		head.queue_redraw()

func _pivot_x() -> float:   # frames are mirrored about the part point (the pivot), not the body box centre
	return 0.0

# What the draw does per update (0x8235ac58): alive: head plain, stems plain, bulb the pulsing 3 x 3 mesh. Dead (state function 0x8235ca58): tint, then by
# the death time t: <= 2.0 all parts plain and the head a 1 x 1 mesh (left / right edges pinch from 1.5); 2.0 .. 2.8 the part 8 - int((t - 2) x 10) pinches
# top / bottom, the parts below stay plain, those above are gone, the head is gone; 2.8 .. 3.1 only the bulb as a 1 x 1 mesh that slides down and fades;
# the bulb pulse mesh is drawn on top until 2.8.
func _draw_state() -> void:
	if head == null:
		return
	var dead := state >= S_DEAD
	var tint := Color.WHITE
	if dead:
		var d := maxf(0.0, 1.0 - death_t * (1.0 / DEATH_TINT_END)) if death_t <= DEATH_TINT_END else 0.0
		tint = Color(1.0, float(128 + int(127.0 * d)) / 255.0, float(int(255.0 * d)) / 255.0)
	head.tint = tint
	head.visible = true
	head.mode = PlantPart.Mode.PLAIN
	var pulse := (1.0 - sin(clock * PULSE_K))
	pulse = pulse * pulse * 2.0 + 0.5
	for i in 9:
		var p := parts[i]
		p.tint = tint
		p.visible = true
		p.mode = PlantPart.Mode.PLAIN
		p.under = false
	if not dead:
		parts[0].mode = PlantPart.Mode.PULSE
		parts[0].pulse = pulse
	else:
		var t := death_t
		if t <= HEAD_GONE:
			head.mode = PlantPart.Mode.PINCH_SIDES
			var pr := maxf(0.0, (t - DEATH_SHAKE) * 2.0)
			head.edge_a = clampf(pr * PINCH_K, 0.0, 1.0)
			head.edge_b = clampf(pr * PINCH_K - 0.3, 0.0, 1.0)
		else:
			head.visible = false
			if t <= BULB_FADE:
				var k := int((t - HEAD_GONE) * 10.0)
				var n := 8 - k
				for i in range(n + 1, 9):
					parts[i].visible = false
				if n >= 0:
					var pn := parts[n]
					var pr := (t - HEAD_GONE - 0.1 * float(k)) * 10.0
					pn.mode = PlantPart.Mode.PINCH_ENDS
					pn.edge_a = clampf(pr * PINCH_K, 0.0, 1.0)
					pn.edge_b = clampf(pr * PINCH_K - 0.3, 0.0, 1.0)
			else:
				for i in range(1, 9):
					parts[i].visible = false
				var pr := (t - BULB_FADE) * (1.0 / 0.3)
				parts[0].mode = PlantPart.Mode.FADE_BULB
				parts[0].edge_a = clampf(pr * PINCH_K, 0.0, 1.0)
				parts[0].edge_b = clampf(pr * PINCH_K - 0.3, 0.0, 1.0)
		if t <= BULB_FADE:
			if parts[0].mode == PlantPart.Mode.PLAIN:
				parts[0].mode = PlantPart.Mode.PULSE   # the part loop draws the plain bulb too (under), then the pulse mesh on top
				parts[0].under = true
				parts[0].pulse = pulse
	head.refresh()
	for p in parts:
		p.refresh()

func head_world() -> Vector2:
	return position + head_off

func _frame_box(frame: int) -> Rect2:   # box 0 of an OPD frame about its pivot, mirrored with the part
	var f = frames_data[frame]
	var b = f.boxes[0]
	var x: float = float(b.x) - float(f.get("px", 0))
	var y: float = float(b.y) - float(f.get("py", 0))
	if facing != art_dir:
		x = -x - float(b.w)
	return Rect2(x, y, float(b.w), float(b.h))

func boxes() -> Array:   # head frame boxes at the head point (the part's float world point, vt+0x48)
	_ensure_init()
	var out := []
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, head_world(), facing != art_dir, 0.0, Vector2.ZERO))
	return out

func _part_box(i: int) -> Rect2:   # list +0xf8 part i: the bulb (frame 0, at the root + (0, -28)) or a stem part (frame 8)
	var fb := _frame_box(0 if i == 0 else 8)
	var at := position + (BULB_AT if i == 0 else stem_off[i - 1])
	return Rect2(at + fb.position, fb.size)

func _side_rect(r: Array) -> Rect2:   # [back, front, top, bottom] relative to the root, x mirrored by the facing
	var x0: float = position.x + (r[0] if facing > 0 else -r[1])
	var x1: float = position.x + (r[1] if facing > 0 else -r[0])
	return Rect2(x0, position.y + r[2], x1 - x0, r[3] - r[2])

# 0x8235b8f8: open (+0xf3d0): the head box 0 and, of the list +0xf8 (bulb, 8 stem parts), the parts at the alternating index parity (+0xf3cc, flipped each
# registration), all flags 0x40000009 = hurt + contact at ATK; closed: the 0x40000008 body box (hurt only).
func _open_boxes() -> Array:
	var out := boxes().slice(0, 1)
	for i in range(parity, 9, 2):
		out.append(_part_box(i))
	return out

# EnemyAimPoint (AIM-3, 0x8235a6a0): own aim point = the head part point + (10 x facing, 0) every update (the Demonseed point), asleep too.
func aim_point() -> Vector2:
	return head_world() + Vector2(10.0 * float(facing), 0.0)

func hurt_boxes() -> Array:
	if not awake:
		return [_side_rect(BODY)]
	return _open_boxes()

func contact_boxes() -> Array:
	if not awake or state >= S_DEAD:
		return []
	return _open_boxes()

func _on_hit_alive() -> void:   # damaged 0x8235abc8: +0xf3c8 = 1
	seen = true

func _tp() -> Vector2:   # target point +0x60 / +0x64 (the player's body centre)
	return target.target_point() if target.has_method("target_point") else target.position

# 0x8235d758: p = target point, d = p - root (listing + vmx128 overlay 0x8235d758..0x8235d818); 0x8235d988: d.x on the facing side (strict);
# 0x8235d820: |d.x| < 200, -100 < d.y < 50 and the room id at p equal to the room id at +0xf37c (the Demonseed point, head + (dir 10, 0),
# kept by vt+0x6c since load sets +0xf378). Re-read 2026-10-31 (Godot used the feet and the head point).
func _sees() -> bool:
	if target == null:
		return false
	var p := _tp()
	var d := p - position
	if signf(d.x) != float(facing) or absf(d.x) >= SEE_DX or d.y <= SEE_DY.x or d.y >= SEE_DY.y:
		return false
	if room_at.is_valid():
		return room_at.call(p) == room_at.call(head_world() + Vector2(SEED_DX * facing, 0.0))
	return true

# 0x8235a538 (Think head, skipped while the state is the flinch): +0xf3d0, recomputed every update (EnemyBase.touch_switch); the sensor is the front box +0xf3d4.
func _sensor() -> bool:
	return touch_switch(awake, _side_rect(SENSOR))

func _clear_on_side_foot() -> void:   # 0x8235ab50 after the state function: the last resolve found ground with a side foot (+0x114) -> +0x125 = 0, counts 0
	if exe_terrain.edge:
		exe_terrain.clear()

func _think(dt: float) -> void:
	_clear_on_side_foot()
	if state != S_GONE:
		awake = _sensor()   # 0x8235a538 runs before every state function, the death state included
		if awake:
			parity ^= 1   # +0xf3cc ^= 1 at the end of the open registration 0x8235b8f8
	match state:
		S_INIT:
			state = S_WAIT
		S_WAIT:
			_sway(dt)
			_clock(dt)
			t += dt
			if not seen and _sees():
				seen = true
			if seen:
				state = S_BALLS
				entry = true
		S_BALLS:
			if entry:
				entry = false
				_enter_balls()
			_sway(dt)
			_clock(dt)
			t += dt
			if shots < BALLS:
				if not fired and t > BALL_AT:
					fired = true
					_ball()
				if t >= CYCLE:
					t = 0.0
					_start(0)
					fired = false
			elif t >= CYCLE:
				state = S_SEEDS
				entry = true
		S_SEEDS:
			if entry:   # 0x8235c698 entry: head anim 2, SE 0x66 at the position, t 0, count 0
				entry = false
				_start(2)
				SePlayer.play(SE_OPEN, position)
				t = 0.0
				shots = 0
				fired = false
			_sway(dt)
			_clock(dt)
			t += dt
			if shots >= SEEDS:
				if t >= SEEDS_END:
					state = S_BALLS
					entry = true
			else:
				if not fired and t > SEED_AT:
					fired = true
					_seeds()
				if t >= CYCLE:
					t = 0.0
					fired = false
		S_DEAD:
			_death(dt)

func _enter_balls() -> void:   # 0x8235c4e0 entry: head anim 0, t 0, count 0
	_start(0)
	t = 0.0
	shots = 0
	fired = false

func _ball() -> void:   # vt+0x6c, +0xf3f5
	var at := head_world() + Vector2(BALL_DX * facing, 0.0)
	var b := EnemySeedBall.make(at, facing, rng.randf_range(BALL_SPEED.x, BALL_SPEED.y), atk)
	if is_solid.is_valid():
		b.is_solid = is_solid
	_add_shot(b)
	shots += 1

func _seeds() -> void:   # vt+0x6c, +0xf3f6: Demonseed spawner 0x824f9d60 at the head + (dir x 10, 0), type 0 = 3 seeds
	var at := head_world() + Vector2(SEED_DX * facing, 0.0)
	var cast := at - Vector2(CharlotteDemonseed.OFFSET.x * facing, CharlotteDemonseed.OFFSET.y)
	for s in CharlotteDemonseed.make_cast(facing, atk, cast, 0, EnemyDemonseed):
		s.atk = atk
		CharlotteBound.tag(s, self)   # BS-C2: Demonseed 1871
		if is_solid.is_valid():
			s.is_solid = is_solid
		_add_shot(s)
	shots += 1

func _add_shot(s: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent():
		get_parent().add_child(s)

# 0x8235ca58 (listing 0x8235cb90..0x8235cc00, re-read 2026-10-31; decompile re-read 2026-11-02): entry (one update after OnDeath): head anim 0 restarted, SE 0x6b at the
# position, t = 0, burst counter 9. Each update: t += dt; the bulb clock eases toward 2.5 (c += (2.5 - c) dt, 0x821d4ac4); before 1.5 s the head rotation (vt+0x64)
# = sin(t x 2 pi x 5) x dir x pi / 4 (0x822d2870 = sin, 0x82921230 = pi / 2 x 0.5 by the static initializer 0x827e2f78; after 1.5 s it is NOT written again, the
# head keeps its last angle) and the sway runs at dt x 7 (0x821d87bc), after 1.5 s at dt x 2 (0x821d8f38); the parts' draw by time is _draw_state. Removed at 3.1 s.
# The exe angle is y-up (Godot y-down: sign flipped, INFERRED as matan0).
const SHAKE_HZ := 5.0
const SHAKE_AMP := PI / 4.0
const SWAY_SHAKE := 7.0
const SWAY_AFTER := 2.0
const CLOCK_EASE_TO := 2.5
func _death(dt: float) -> void:
	if entry:
		entry = false
		_start(0)
		SePlayer.play(SE_OUT, position)
		death_t = 0.0
		fx_done = 0
	death_t += dt
	clock += (CLOCK_EASE_TO - clock) * dt
	if death_t < DEATH_SHAKE:
		head.rotation = -sin(death_t * TAU * SHAKE_HZ) * float(facing) * SHAKE_AMP
	_sway(dt * (SWAY_AFTER if death_t >= DEATH_SHAKE else SWAY_SHAKE))
	_death_fx()
	if death_t > DEATH_END:
		visible = false
		removed = true
		state = S_GONE

# Part effects 0x8235e3b8 (CONFIRMED listing 0x8235cc5c..0x8235cebc; the part pinch / fade of the draw runs over the same windows, 0x8235ac58): rect emitter 0x8222b9b8
# over the part's box (x0, y0, x1, y1): centre x, top y, half width, moving down height / duration, objects at +-half width x +-5 (0x821d8700). Head at t >= 1.5 s:
# 50 puffs over 0.5 s (0x82103838); stem parts 8 .. 1 at t = 2.0 + 0.1 k (int((t - 2) x 10), 0x821c123c): 7 puffs over 0.1 s (0x821037d8); the bulb at t > 2.8 s
# (0x821c63c0): 40 over 0.3 s (0x821c1240). Puff 0x8235e580 = 0x8222de38 type 1 / 2 (p_com00 anim 0x35 / 0x36), white, scale rand(0.6, 1), direction angle a =
# rand(-pi / 4, pi / 4), speed rand(30, 200), velocity (cos a x dir, -sin a) x speed, acceleration (0, 100), rotation -(pi / 4 - a) x dir, dir = +-1 (random flip).
func _death_fx() -> void:
	var par := get_parent()
	if par == null:
		return
	while fx_done <= 9:
		var rc := Rect2()
		var n := 0
		var dur := 0.0
		if fx_done == 0:
			if death_t < DEATH_SHAKE:
				return
			rc = _head_rect()
			n = 50
			dur = 0.5
		elif fx_done <= 8:
			if death_t < 2.0 + 0.1 * float(fx_done - 1):
				return
			rc = _part_box(9 - fx_done)   # 0x8235da40: the part's frame box (vt+0x84) + its world point
			n = 7
			dur = 0.1
		else:
			if death_t <= 2.8:
				return
			rc = _part_box(0)
			n = 40
			dur = 0.3
		fx_done += 1
		FxBurst.start_rect(par, Vector2(rc.get_center().x, rc.position.y), rc.size.x * 0.5, rc.size.y / dur, dur, n, _puff)

# 0x8235def0: the head's frame box (vt+0xe4) corners turned by the head angle (0x8236e4f8), their bounding rect + the head's world point.
func _head_rect() -> Rect2:
	var hb := boxes()
	if hb.is_empty():
		return Rect2(head_world() - Vector2(16, 16), Vector2(32, 32))
	var b: Rect2 = hb[0]
	var at := head_world()
	var rot := Transform2D(head.rotation, Vector2.ZERO)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]:
		var q: Vector2 = rot * (c - at) + at
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	return Rect2(lo, hi - lo)

func _puff(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var f := FxSprite.front(FxSprite.spawn(par, 0x35 + rng.randi_range(0, 1), at))   # emitter 0x8235e3b8: layer 5
	if f == null:
		return
	f.material = FxSprite._shifted_material(3)   # +0x58 / sprite +0x54 = 3 (0x8235e7b0): green
	var dir := -1.0 if rng.randi_range(0, 1) == 1 else 1.0
	var a := rng.randf_range(-PI * 0.25, PI * 0.25)
	var sp := rng.randf_range(30.0, 200.0)
	f.vel = Vector2(cos(a) * dir, -sin(a)) * sp
	f.accel = Vector2(0.0, 100.0)
	f.rotation = -(PI * 0.25 - a) * dir
	f.scale = Vector2.ONE * rng.randf_range(0.6, 1.0)

func _on_death() -> void:   # OnDeath 0x8235abe0
	state = S_DEAD
	entry = true   # the death state's entry block (anim 0, SE 0x6b, t = 0) runs on its first update

func _reset() -> void:
	seen = false
	_puppet_dead = false
	entry = false
	death_t = 0.0
	fx_done = 0
	if head != null:
		head.rotation = 0.0
	position = spawn_pos
	_init_state()

# ---- online copy (M5/34, COOP.md): the host's think moves the parts; a puppet takes state / facing / head anim from the snapshot and runs the draw clocks itself.
# net_extra: awake (the open boxes a client's attack tests), the sway / bulb clocks at 0.5 s steps (the copy corrects a drift above 0.75 s; INFERRED, ours: exe layout M5/30).
var _puppet_dead := false     # the copy has started its death run (timer, effects)

func net_extra() -> Array:
	return [awake, snappedf(sway, 0.5), snappedf(clock, 0.5)]

func net_apply_extra(a: Array) -> void:
	_puppet_ready()
	awake = bool(a[0])
	if absf(wrapf(float(a[1]) - sway, -SWAY_T * 0.5, SWAY_T * 0.5)) > 0.75:
		sway = float(a[1])
	if state < S_DEAD and absf(wrapf(float(a[2]) - clock, -CLOCK_WRAP * 0.5, CLOCK_WRAP * 0.5)) > 0.75:
		clock = float(a[2])

func _puppet_ready() -> void:   # the copy never ran Init (the session clears _first): the head and the nine parts exist from the first snapshot on
	if head == null:
		var st := state
		_init_state()
		state = st

func _puppet_step(dt: float) -> void:
	_puppet_ready()
	if state == S_DEAD:
		if not _puppet_dead:
			_puppet_dead = true
			entry = true   # the death entry block: anim 0, SE 0x6b, t = 0
		_death(dt)
	elif state < S_DEAD:
		_sway(dt)
		_clock(dt)
		if awake:
			parity ^= 1   # the open registration flips it every update (0x8235b8f8)
