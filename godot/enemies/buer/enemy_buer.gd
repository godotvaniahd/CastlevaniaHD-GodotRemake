# Buer ("buer") per docs/enemies/buer.md (vtable 0x821e2e70, Think 0x822c9c58, flames 0x822cb3d0, death roll 0x822cb5f8, OnDeath 0x822cb2c0, Draw 0x822cb098).
# A flame-wheel: a 48 px ball (OPD frame 0, 36 x 36 hurt + contact box) with five fire sprites (anim 0) on a 16 px circle round it, rolling along the floor
# at 30 px/s. When the player is ahead of it, within 128 px, it speeds up (state 2: 30 -> 120), rolls fast for 3 s (state 3, sparks at the floor), then
# brakes back to 30 (state 4). A wall reverses it with ten sparks. On death the ball is replaced by the "die" anim (frames 0..3) and keeps rolling to a
# stop while the five flames go out one by one (0.1 s .. 0.5 s apart, each with a fire puff); the wreck fades at 45 alpha / s.
# Position = the exe object point = the centre of the ball (frame 0 pivot (24, 24) = canvas centre); the first-frame drop probes 22 px below it.
# Exe angle convention: counter-clockwise positive (sprite matrix 0x823d69e0, FACTS "Sprite angle handedness"), Godot rotation = -angle (the wheel turns clockwise rolling right).
# Terrain (2026-11-15): the base mover vt+0x74 before Think and the base collision 0x82243ea8 after it through EnemyTerrain, with the Init probes
# foot (0, 22), walls (22, 0) and (14, 14), head (0, -22) (listing 0x822c97d8..0x822c9884); +0x115 (wall), +0x124 (slope) and +0x126 (airborne)
# come from it. Think's landing / slope block 0x822ca190..0x822ca924 (listing): see _slope().
# Hooks (stage_objects): hit (StageHit), is_solid (stage point probe, unit tests without a stage), staged (first-frame exe drop done there, EXE_DROP "buer" = 23).
class_name EnemyBuer extends EnemyBase

const S_WAIT := 0
const S_ROLL := 1
const S_ACCEL := 2
const S_FAST := 3
const S_BRAKE := 4
const S_DEATH := 5
const S_GONE := 6

const FEET := 22.0                     # floor probe (0, 22) of Init 0x822c97d8; box half 18
const WALL_X := 14.0                   # wall probe (14, 14) of Init; the other wall probe is (22, 0) (listing 0x822c9818: f1 = 22 still loaded)
const WALL_X0 := 22.0
const HEAD_Y := -22.0                  # head probe (0, -22) written inline (0x822c9850..0x822c9880)
const SLOPE_K := 0.8                   # 0x821f8c10 (both lanes): uphill roll speed x 0.8 (the 0.85 lanes at 0x821f8c08 are not used by this block)
const WAIT_MIN := 1.0                  # Init: f3b8 = frand(1.0, 4.0) (0x82102fdc, 0x821c070c)
const WAIT_MAX := 4.0
const SPEED_ROLL := 30.0               # 0x821bfa84
const SPEED_FAST := 120.0              # 0x821c3110
const SPIN_ROLL := 2.0                 # 0x821d8f38 (rad/s; state 1 uses 0x821c7a88 = -2)
const SPIN_FAST := 6.0                 # 0x821bd5bc (state 3 uses 0x821dacec = -6)
const ACCEL_V := 90.0                  # speed += t^2 x 90 per update in state 2 (0x821dab1c)
const ACCEL_W := 4.0                   # spin += t^2 x 4 per update in state 2 (0x821c070c)
const BRAKE_K := 0.05                  # state 4: both rates x 0.05 (0x821bfa40)
const FAST_TIME := 3.0                 # 0x821be748
const TRIGGER := 128.0                 # 0x821c0708: player ahead and nearer than this
const SPARK_FAST := 0.25               # state 3 spark period (0x82103a2c)
const SPARK_ACCEL := 0.1               # state 2 spark period (0x821037d8)
const SPARK_BRAKE := 0.05              # state 4 spark period (0x821bfa40)
const SPARK_Y := 22.0                  # sparks at (0, 22) below the centre (0x821f8ba0)
const WALL_SPARKS := 10
const WALL_SPARK_X := -22.0            # offset x = new dir x -22 (0x821daf38)
const FLAMES := 5
const FLAME_R := 16.0                  # offset (0, -16) (0x821f8e70) rotated by i x 2 pi / 5 (0x821dfae0 = 1.2566) - angle
const FLAME_STEP := 1.2566370964050293
const TILT_K := 0.25 / 120.0           # tilt = clamp(vx / 120 x 0.25, +-0.25) x pi, eased in over 1 s (0x821f8eb0, 0x821f8bb0, 0x821dd1cc, 0x82103a2c)
const TILT_MAX := 0.25
const DEATH_DECEL_V := 15.0 * 0.05     # death roll: speed -= t x 15 x 0.05 per update (0x821c4528, 0x821bfa40)
const DEATH_DECEL_W := 0.05            # spin -= t x 0.05 per update
const STOP_EPS := 0.1                  # 0x821037d8: |speed| below this (or sign change) = stopped
const FLAME_GAP := 0.1                 # flame k goes out when the timer > (k + 1) x 0.1, timer reset each time (0x82102fdc, 0x821037d8)
const FADE_RATE := 45.0                # wreck alpha 255 -> 0 at 45 / s (0x821d8028)
const SE_ROLL := "SE_EN_BUEL_KOROGARU"   # string 0x821e2e48, state 2 entry
const SE_WALL := "SE_HIT_NN"           # string 0x821e2e3c, wall reversal
const SE_FLAME := "SE_EN_FIRE_OUT"     # string 0x821e2e5c, each flame going out
const ANIM_FIRE := 0
const ANIM_HIBANA := 2
const ANIM_DIE := 3
const FRAME_BODY := 0

var dir := 1.0                         # +0xf3bc (+1 right / -1 left)
var angle := 0.0                       # +0xf3c0
var roll_on := false                   # +0xf3c4
var wait := 0.0                        # +0xf3b8
var speed := 0.0                       # +0xf3cc
var spin := SPIN_ROLL                  # +0xf3d4
var t := 0.0                           # +0xf3d0
var fast_t := 0.0                      # +0xf3c8
var spark_t := 0.0                     # +0xf3d8
var stopped := false                   # +0xf3dc
var alpha := 255.0                     # +0xf3e8
var flames_out := 0                    # +0xf3e4
var flame_t := 0.0                     # +0xf3e0
var rec: Array = []                    # 5 flame records {pos, rot, prev, w, on}
var grounded := false
var staged := false
var terrain := EnemyTerrain.new()      # probe lists +0x130..+0x1b0, +0x115 / +0x124 / +0x126
var air_latch := false                 # +0xf3ec: set while airborne, cleared on the first grounded update
var _prev_pt := Vector2.INF
var hit_flag := false

var body := Node2D.new()
var body_spr := StepSprite.new()
var flame_nodes: Array = []
var hib := Node2D.new()
var hib_spr := StepSprite.new()
var hib_mirror := false
var die := Node2D.new()
var die_spr := StepSprite.new()
## the set.dat point is the exe position = the ball centre (frame 0 pivot); Init 0x822c97d8 floor probe (0, 22) -> EXE_DROP 22
func place_at(set_point: Vector2) -> void:
	position = set_point
	staged = true   # the stage runs the exe's first-frame drop (StageObjects.EXE_DROP)

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	spr.visible = false
	_ensure_frame_anim(FRAME_BODY)
	body_spr.sprite_frames = sf
	body_spr.material = spr.material
	body_spr.centered = false
	body_spr.animation = "f%03d" % FRAME_BODY
	_attach(body_spr)
	_place(body_spr)
	body.add_child(body_spr)
	add_child(body)
	var glow := OpdLoader.make_material(dir_path, OpdLoader.BLEND_ADD)   # Init 0x822c97d8: anim parts 0 (flames) and 1 (spark flare) vt+0xb8(1)
	for i in FLAMES:
		var n := Node2D.new()
		var s := StepSprite.new()
		s.sprite_frames = sf
		s.material = glow
		s.centered = false
		_attach(s)
		n.add_child(s)
		add_child(n)
		s.animation = "a%03d" % ANIM_FIRE
		sf.set_animation_loop(s.animation, true)
		s.play()
		_place(s)
		flame_nodes.append({"node": n, "spr": s})
		rec.append({"pos": Vector2.ZERO, "rot": 0.0, "prev": 0.0, "w": 1.0, "on": true})
	hib_spr.sprite_frames = sf
	hib_spr.material = glow
	hib_spr.centered = false
	_attach(hib_spr)
	hib.add_child(hib_spr)
	add_child(hib)
	hib_spr.animation = "a%03d" % ANIM_HIBANA
	sf.set_animation_loop(hib_spr.animation, true)   # looped: Init's second 0x8225cec0 call reuses r5 = 1 (the leaf helper keeps r5..r7 / f1)
	hib_spr.play()
	_place(hib_spr)
	hib.visible = false
	die_spr.sprite_frames = sf
	die_spr.material = spr.material
	die_spr.centered = false
	_attach(die_spr)
	die.add_child(die_spr)
	add_child(die)
	die_spr.animation = "a%03d" % ANIM_DIE
	sf.set_animation_loop(die_spr.animation, false)
	_place(die_spr)
	die.visible = false
	move_child(hib, body.get_index() + 1)   # draw order of 0x822cb098: ball, spark flare, wreck, the five flames on top
	move_child(die, hib.get_index() + 1)

func _ensure_frame_anim(frame: int) -> String:
	var n := "f%03d" % frame
	if not sf.has_animation(n):
		var f = sf.get_meta("frames")[frame]
		sf.add_animation(n)
		sf.add_frame(n, OpdLoader.held(asset_dir + "/" + f.png) if f.png != null else null)
		sf.get_meta("offsets")[n] = [Vector2(f.ox, f.oy)]
		sf.get_meta("steps")[n] = [frame]
	return n

func _attach(s: AnimatedSprite2D) -> void:
	s.frame_changed.connect(func() -> void: _place(s))
	s.animation_changed.connect(func() -> void: _place(s))

# Frame placement: the OPD offset (ox, oy) from the part origin; the spark part is mirrored about its origin for dir > 0 (vt+0x70(2)).
func _place(s: AnimatedSprite2D) -> void:
	if s.sprite_frames == null or not sf.get_meta("offsets").has(s.animation):
		return
	var offs: Array = sf.get_meta("offsets")[s.animation]
	if s.frame >= offs.size():
		return
	SpriteFlip.place(s, offs[s.frame], s == hib_spr and hib_mirror, 0.0)

func _cue(n: String) -> void:
	SePlayer.play_cue(n, position)

# Init 0x822c97d8: f3bc = -1 when +0x78 < 0 else +1 (= the stage facing); wait frand(1, 4); five flame records; state 0. The base first-frame drop (no +0x11d
# write): probe (0, 22) -> EXE_DROP 23.
func _init_state() -> void:
	terrain.clear()
	terrain.add_foot(Vector2(0.0, FEET))
	terrain.add_wall(Vector2(WALL_X0, 0.0))
	terrain.add_wall(Vector2(WALL_X, WALL_X))
	terrain.heads[0] = Vector2(0.0, HEAD_Y)
	terrain.n_heads = 1
	terrain.registered = true
	air_latch = false
	_prev_pt = Vector2.INF
	dir = 1.0 if facing >= 0 else -1.0
	wait = rng.randf_range(WAIT_MIN, WAIT_MAX)
	speed = 0.0
	spin = SPIN_ROLL
	if not staged:
		position.y = BodyProbe.drop_to_floor(_solid, position + Vector2(0, FEET)) - FEET
	state = S_WAIT
	_update_flames(0.0)
	_apply_view()

func boxes() -> Array:
	if state >= S_DEATH:
		return []
	var f = sf.get_meta("frames")[FRAME_BODY]
	var out := []
	for b in f.boxes:
		out.append(Rect2(position + Vector2(float(b.x), float(b.y)), Vector2(b.w, b.h)))
	return out

# ---- Think 0x822c9c58
func _think(dt: float) -> void:
	if state != S_GONE:
		# wall block: the base collision flag +0x115 -> turn round (f3bc and vel.x negated); in states 2 / 3 the spark part flips and the flames ease again
		if roll_on and state < S_DEATH and _blocked():   # +0x1d2 (dead) skips it
			_reverse()
		# trigger: player ahead (same side as the travel) within 128 px of the object point (0x822c9d58 region)
		if roll_on and (state == S_WAIT or state == S_ROLL):
			var d := _tp() - position
			if ((d.x > 0.0 and vel.x > 0.0) or (d.x < 0.0 and vel.x < 0.0)) and d.length() < TRIGGER:
				state = S_ACCEL
				hib.visible = true
				hib_mirror = dir > 0.0
				_place(hib_spr)
				t = 0.0
				_cue(SE_ROLL)
		_slope()
		_update_flames(dt)
		match state:
			S_WAIT:
				wait -= dt
				if wait < 0.0:
					state = S_ROLL
					roll_on = true
					speed = SPEED_ROLL
					vel.x = dir * SPEED_ROLL
			S_ROLL:
				angle += dir * dt * -2.0
			S_ACCEL: _accel(dt)
			S_FAST: _fast(dt)
			S_BRAKE: _brake(dt)
			S_DEATH: _death(dt)
		hib.position = Vector2.ZERO
		die.position = Vector2.ZERO
	else:
		removed = true
		visible = false
		return
	if hit == null:   # unit tests without a stage: the old point-probe mover
		_move(dt)
	_apply_view()

func _blocked() -> bool:   # base flag +0x115 (the last resolve)
	return terrain.wall_hit if hit != null else blocked_x

# Landing / slope block of Think (listing 0x822ca190..0x822ca924, CONFIRMED 2026-11-15). Airborne (0x82240348(this, 1, 0) = +0x126): latch on.
# Grounded: a set latch is cleared and, on a slope (+0x124), the tile t at (int x, int(y + 22)) decides: slope bits 0xc0 with bit 4 and vx > 0, or
# slope bits without bit 4 and vx < 0 -> dir and vel.x negated (it turns round when it lands going the wrong way). Then, in states 1 and 3 on a
# slope: slope bits with bit 4 and vx > 0, or without bit 4 and vx <= 0 -> vel = unit(vel) x (30 | 120) x 0.8 (0x821f8b50 / 0x821f8eb0, 0x821f8c10).
func _slope() -> void:
	if hit == null:
		return
	if terrain.in_air:
		air_latch = true
		return
	if air_latch:
		air_latch = false
		if terrain.slope:
			var t := hit.tile_px(int(position.x), int(position.y + FEET))
			if (t & 0xc0) != 0 and (t & 4) != 0:
				if vel.x > 0.0:
					dir = -dir
					vel.x = -vel.x
			elif (t & 0xc0) != 0 and vel.x < 0.0:
				dir = -dir
				vel.x = -vel.x
	if (state == S_ROLL or state == S_FAST) and terrain.slope:
		var t := hit.tile_px(int(position.x), int(position.y + FEET))
		if (t & 0xc0) == 0:
			return
		var up := vel.x > 0.0 if (t & 4) != 0 else vel.x <= 0.0
		if up:
			var base := SPEED_ROLL if state == S_ROLL else SPEED_FAST
			vel = vel.normalized() * base * SLOPE_K

func look_sprite() -> AnimatedSprite2D:
	return body_spr

# Exe order (base update 0x82241300 / tick 0x822417e0, as the Fleaman): the mover vt+0x74 (step capped at 8 px per 1/60 s) before Think, the resolve
# 0x82243ea8 after it. The object point is the ball centre (the Godot position).
func _physics_process(dt: float) -> void:
	own_move = hit != null
	var d := minf(dt, Player.DT_MAX)
	var run := hit != null and not removed and not puppet and active and not petrified and state != S_GONE
	if run:
		_ensure_init()
		terrain.pos = position
		terrain.vel = vel
		terrain.movable = true
		terrain.move(d)
		position = terrain.pos
	super(dt)
	if run and not removed and state != S_GONE:
		if _prev_pt == Vector2.INF:
			_prev_pt = position
		terrain.pos = position
		terrain.prev = _prev_pt
		terrain.vel = vel
		terrain.gravity_on = true
		terrain.air_t = fall_t
		terrain.resolve(hit, d)
		position = terrain.pos
		vel = terrain.vel
		fall_t = terrain.air_t
		grounded = not terrain.in_air
		_prev_pt = position

func _reverse() -> void:
	dir = -dir
	vel.x = -vel.x
	if state == S_ACCEL or state == S_FAST:
		hib_mirror = dir > 0.0
		_place(hib_spr)
		for r in rec:
			r.prev = r.rot
			r.w = 0.0
	for i in WALL_SPARKS:
		_spark(Vector2(dir * WALL_SPARK_X, 0.0), Vector2(-dir, -1.0))
	_cue(SE_WALL)

func _accel(dt: float) -> void:
	t += dt
	speed += t * t * ACCEL_V
	spin += t * t * ACCEL_W
	if speed > SPEED_FAST:
		speed = SPEED_FAST
		spin = SPIN_FAST
		state = S_FAST
		t = 0.0
	vel.x = dir * speed
	angle += -(dir * spin * dt)
	spark_t += dt
	if spark_t > SPARK_ACCEL:
		spark_t = 0.0
		_spark(Vector2(0.0, SPARK_Y), Vector2(-dir, -1.0))

func _fast(dt: float) -> void:
	fast_t += dt
	angle += dir * dt * -SPIN_FAST
	if fast_t > FAST_TIME:
		fast_t = 0.0
		state = S_BRAKE
		hib.visible = false
	spark_t += dt
	if spark_t > SPARK_FAST:
		spark_t = 0.0
		_spark(Vector2(0.0, SPARK_Y), Vector2(-dir, -1.0))

func _brake(dt: float) -> void:
	t += dt
	speed -= t * t * ACCEL_V * BRAKE_K
	spin -= t * t * ACCEL_W * BRAKE_K
	if speed < SPEED_ROLL:
		state = S_ROLL
		speed = SPEED_ROLL
		spin = SPIN_ROLL
		t = 0.0
	vel.x = dir * speed
	angle += -(dir * spin * dt)
	spark_t += dt
	if spark_t > SPARK_BRAKE:
		spark_t = 0.0
		_spark(Vector2(0.0, SPARK_Y), Vector2(dir, -1.0))

# ---- state 5 0x822cb5f8: the ball rolls on while speed and spin shrink (quadratic in t, per update), then stands still; the flames go out one by one,
# the wreck fades; removed once every flame is out and the alpha is 0.
func _death(dt: float) -> void:
	if not stopped:
		t += dt
		spin -= t * DEATH_DECEL_W
		var old := speed
		speed -= t * DEATH_DECEL_V
		var crossed := (old > 0.0 and speed < 0.0) or (old < 0.0 and speed > 0.0)
		if absf(speed) < STOP_EPS or crossed:
			speed = 0.0
			spin = 0.0
			t = 0.0
			stopped = true
			vel = Vector2.ZERO
			fall_t = 0.0
		else:
			vel.x = dir * speed
			angle += -(dir * spin * dt)
	if flames_out < FLAMES:
		flame_t += dt
		if flame_t > (float(flames_out) + 1.0) * FLAME_GAP:
			flame_t = 0.0
			rec[flames_out].on = false
			_puff(rec[flames_out].pos)
			_cue(SE_FLAME)
			flames_out += 1
	elif state != S_GONE and alpha < 0.00001:
		state = S_GONE
	alpha -= dt * FADE_RATE
	if alpha < 0.0:
		alpha = 0.0

# 0x822cb910: a p_com00 effect (anim 4 ani_fire04, palette row 2, additive, render layer 5: the 5 of the old reading) at the flame, full alpha until the last 0.1 s (PS3-buer-1)
func _puff(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	FxSprite.contact_puff(par, at, 4, 2)

# Flame records 0x822cb3d0: position = centre + (0, -16) turned by i x 2 pi / 5 - angle; tilt eased to pi x clamp(vx x 22 / 400, +-0.25).
func _update_flames(dt: float) -> void:
	for i in FLAMES:
		var r: Dictionary = rec[i]
		if r.w < 1.0:
			r.w += dt
		if r.w > 1.0:
			r.w = 1.0
		r.pos = position + Vector2(0.0, -FLAME_R).rotated(float(i) * FLAME_STEP - angle)
		var k := clampf(vel.x * TILT_K, -TILT_MAX, TILT_MAX)
		r.rot = (1.0 - r.w) * r.prev + r.w * k * PI

# Spark emitter 0x822cba88: pos + offset, direction (x, -1): two ribbon particles each, a 20 degree cone (ribbon class 0x82236468, read 2026-11-09). One roll per call picks the
# render layer of both strips (PS3-buer-2).
func _spark(offset: Vector2, d: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var layer := BuerSpark.roll_layer(rng)
	for i in 2:
		BuerSpark.spawn(par, position + offset, d, rng, layer)

func _move(dt: float) -> void:
	blocked_x = false
	if not (grounded and vel.y >= 0.0):
		fall_t += dt
		vel.y = EnemyBase.fall_step(vel.y, fall_t, dt)
	var np := position + vel * dt
	if vel.x != 0.0:
		var sx := signf(vel.x) * WALL_X
		if _solid(np + Vector2(sx, 0)) or _solid(np + Vector2(sx, 14)):
			np.x = position.x
			blocked_x = true
	if vel.y >= 0.0:
		var r := BodyProbe.land_row(_solid, np.x, int(floor(position.y + FEET)), int(floor(np.y + FEET)))
		if r >= 0:
			np.y = float(r) - FEET
			vel.y = 0.0
			fall_t = 0.0
	position = np
	grounded = BodyProbe.on_floor(_solid, position + Vector2(0, FEET))
	if grounded and vel.y > 0.0:
		vel.y = 0.0
		fall_t = 0.0

func _apply_view() -> void:
	var dying := state >= S_DEATH
	body.visible = not dying
	body.rotation = -angle
	die.visible = dying
	die.rotation = -angle
	if dying:
		die_spr.modulate.a = alpha / 255.0
	for i in FLAMES:
		var n: Node2D = flame_nodes[i].node
		n.visible = rec[i].on and not petrified and state != S_GONE
		n.position = rec[i].pos - position
		n.rotation = -rec[i].rot
	hib.visible = hib.visible and not petrified

func _on_hit_alive() -> void:   # vt+0x84 0x822cb278: speed and spin x 0.5, timer 0
	speed *= 0.5
	spin *= 0.5
	t = 0.0
	hit_flag = true

# OnDeath 0x822cb2c0: state 5, timer 0, body hidden, die part shown (anim 3, once), flames shown, spark part hidden.
func _on_death() -> void:
	state = S_DEATH
	t = 0.0
	hib.visible = false
	die.visible = true
	die_spr.play("a%03d" % ANIM_DIE)
	sf.set_animation_loop("a%03d" % ANIM_DIE, false)
	_apply_view()

func _reset() -> void:
	state = S_WAIT
	roll_on = false
	speed = 0.0
	spin = SPIN_ROLL
	angle = 0.0
	t = 0.0
	stopped = false
	alpha = 255.0
	flames_out = 0
	flame_t = 0.0
	vel = Vector2.ZERO
	air_latch = false
	_prev_pt = Vector2.INF
	for r in rec:
		r.on = true
		r.w = 1.0
		r.prev = 0.0
	_first = true
