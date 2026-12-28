# Dead Warrior ("halfh") per docs/enemies/halfh.md (vtable 0x821e42e8, Think 0x82323778, pieces 0x82324570, OnDeath 0x82325678). A skeleton rider: it gallops
# back and forth about its spawn point (240 px/s, +-70 px), skids round with anim 2 (dust), and, only just after such a turn, may lunge at a player ahead
# (speed 200, jump -300, sword frames 14..16). On death the body drops into 13 frame pieces that fall and burn out on the floor.
# OPD anims: 0 (unused by the exe), 1 gallop, 2 skid. Frames 14..16 = the lunge pose (a frame part shown in place of the body anim), 17..29 = the 13 pieces.
# Position = the exe object point = the frame pivot (75, 67) of every frame; the art faces RIGHT and is mirrored about the pivot (so set.dat flag 0 = faces
# right / runs right, flag 1 = left: the stage passes the opposite of its usual facing, undone in `_init_state`).
# Hooks (stage_objects): is_solid (stage point probe), staged (first-frame exe drop done there).
class_name EnemyDeadWarrior extends EnemyBase

const PIVOT := Vector2(75, 67)
const FEET := 37.0                     # frame 0 body box bottom (canvas 104) below the pivot: the stage drop puts this on the floor
## the set.dat point is the exe position = the frame pivot (75, 67); Init 0x8232e910 -> 0x82243b08(this, 0) = body box 0 bottom - 1 -> EXE_DROP 37 (box bottom below the pivot)
func place_at(set_point: Vector2) -> void:
	position = set_point
	staged = true   # the stage runs the exe's first-frame drop (StageObjects.EXE_DROP)

func _init() -> void:
	origin_shift = -PIVOT
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame) on the exe point = the frame pivot = the position
	art_dir = 1
func _pivot_x() -> float:
	return 0.0

const S_SETUP := 0
const S_WALK := 1
const S_TURN := 2
const S_LUNGE := 3
const S_DEATH := 5
const S_GONE := 6

const SPEED := 240.0                   # 0x821f8d80
const RANGE := 70.0                    # turn when the part x passes home +- 70 (0x821f8b30)
const WALL_AHEAD := 70.0
const ATTACK_BOX := Vector2(200, 100)  # 0x8224f0f8(200, -100, 100): [0, 200] ahead x [-100, 100] about the part
const ATTACK_ROLL := 20                # rand(0, 20) == 0 per update
const ATTACK_WINDOW := 0.05            # timer must be below this (0x821bfa40)
const BRAKE := 12.0                    # skid: f -= 12 per update from 240 (0x821bf80c)
const ACCEL := 48.0                    # after the flip: f += 48 per update to 240 (0x821c0324)
const LUNGE_SPEED := 200.0             # 0x821f8c40
const LUNGE_WAIT := 0.2                # 0x82103d38
const LUNGE_VY := -300.0               # 0x821d82c0
const AIR_ACCEL := 5.0                 # Think tail: vy += 5 per update while not on the ground (0x821f8a10)
const DEATH_HOLD := 2.0                # 0x821d8f38
const SE_STEP := 0x62                  # SE_EN_D_TROOPER_UMAASHI
const SE_NEIGH := 0x61                 # SE_EN_D_TROOPER_UMA
const SE_DEATH_A := 0xa8               # SE_EN_SKEL_SMALL_OUT
const SE_DEATH_B := 0xab               # SE_EN_FIRE_OUT
const FRAME_LUNGE := 14                # 14 (<= 0.1 s), 15 (<= 0.2 s), 16
const FRAME_PIECE := 17                # 17..29
const PIECES := 13
const DEATH_BURSTS := [Vector2(10, 30), Vector2(30, 15), Vector2(50, -10)]   # x along the facing; radius 15, 0.5 s, 20 fire puffs each
const DUST_DY := 39.0                  # 0x821f98b0: skid dust 39 px below the part

var sub := 0                           # +0xf594
var dir := Vector2.RIGHT               # +0xf58c
var home := Vector2.ZERO               # +0xf584
var timer := 0.0                       # +0xf5a0
var speed_f := 0.0                     # +0xf598
var counter := 0                       # +0xf5a4
var step_a := false                    # +0xf5b9
var step_b := false                    # +0xf5ba
var armed := false                     # +0xf5bb: set when a skid finished
var hit_flag := false                  # +0xf5b0: written by vt+0x84, read nowhere
var staged := false
var death_vel := Vector2.ZERO          # +0xf58c/90 copy of the velocity at death
var fp := StepSprite.new()       # frame part 0 (frames 14..16)
var fp_frame := -1
var fp_on := false
var pieces: Array = []                 # {st, pos, ang, angv, vy, mul, node}

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	fp.sprite_frames = sf
	fp.material = spr.material
	fp.centered = false
	fp.visible = false
	add_child(fp)
	var fr: Array = sf.get_meta("frames")
	for i in PIECES:
		var f: Dictionary = fr[FRAME_PIECE + i]
		var node := Node2D.new()
		node.visible = false
		var s := StepSprite.new()
		s.sprite_frames = sf
		s.material = spr.material
		s.centered = true
		_ensure_frame_anim(FRAME_PIECE + i)
		s.animation = "f%03d" % (FRAME_PIECE + i)
		node.add_child(s)
		add_child(node)
		pieces.append({"st": 0, "pos": Vector2.ZERO, "ang": 0.0, "angv": 0.0, "vy": 0.0, "mul": 1.0, "node": node, "spr": s,
			"c": Vector2(float(f.ox) + float(f.w) * 0.5, float(f.oy) + float(f.h) * 0.5) - PIVOT})

func _ensure_frame_anim(frame: int) -> String:
	var n := "f%03d" % frame
	if not sf.has_animation(n):
		var f = sf.get_meta("frames")[frame]
		sf.add_animation(n)
		sf.add_frame(n, OpdLoader.held(asset_dir + "/" + f.png) if f.png != null else null)
		sf.get_meta("offsets")[n] = [Vector2(f.ox, f.oy)]
		sf.get_meta("steps")[n] = [frame]
	return n

func _se(id: int) -> void:
	SePlayer.play(id, position)

# Init 0x8232e910: both sprite lists mirrored by +0x78 (< 0 unmirrored = faces right). The stage passes the usual facing (flag 1 = +1); the exe's
# +0x78 is the same vector, so flag 1 -> mirrored -> faces left. Godot facing = +1 right: invert. Then the base first-frame drop (stage / _snap_floor).
func _init_state() -> void:
	facing = -facing
	if not staged:
		position.y = BodyProbe.drop_to_floor(_solid, position + Vector2(0, FEET)) - FEET
	state = S_SETUP
	exe_terrain.clear()
	register_frame_box(0)   # Init 0x8232e910: 0x82243b08(this, 0), frame 0 box 0; +0x11d stays 1

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH else boxes().slice(0, 1)

func contact_boxes() -> Array:
	if state >= S_DEATH:
		return []
	var bs := boxes()
	return bs if bs.size() <= 1 else bs.slice(1, 2)

# Boxes of the shown part: the body anim frame, or frame part 0 during the lunge (82325b20 walks both lists, hidden parts skipped).
func boxes() -> Array:
	if state >= S_DEATH:
		return []
	var out := []
	var mirror := facing != art_dir
	if fp_on:
		var f = sf.get_meta("frames")[fp_frame]
		for b in f.boxes:
			out.append(SpriteFlip.box(b, position, mirror, 0.0, origin_shift))
		return out
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, position, mirror, 0.0, origin_shift))
	return out

func look_sprite() -> AnimatedSprite2D:   # the lunge hides the animated part
	return fp if fp_on else spr

func _show_part(frame: int) -> void:
	var n := _ensure_frame_anim(frame)
	fp.animation = n
	fp_frame = frame
	var o: Vector2 = sf.get_meta("offsets")[n][0]
	SpriteFlip.place(fp, o + origin_shift, facing != art_dir, 0.0)

func _set_lunge_view(on: bool) -> void:   # body anim part hidden, frame part 0 shown (vt+0x20)
	fp_on = on
	fp.visible = on
	spr.visible = not on

func _place_sprite() -> void:
	super._place_sprite()
	if fp_on and fp_frame >= 0:
		_show_part(fp_frame)

# Target point inside the box ahead of the part (0x8224f0f8(X, y0, y1, part, target, flip)): [0, X] along the facing x [y0, y1], same room.
func in_box(x: float, y0: float, y1: float) -> bool:
	if target == null:
		return false
	var p := _tp()
	var d := p - position
	var room := hit == null or hit.room_px(position) == hit.room_px(p)
	var d_ahead := d.x * float(1 if dir.x >= 0.0 else -1)
	return d_ahead >= 0.0 and d_ahead <= x and d.y >= y0 and d.y <= y1 and room

func _think(dt: float) -> void:
	match state:
		S_SETUP:
			dir = Vector2(float(facing), 0.0)
			home = position
			state = S_WALK
			play(1, true)
		S_WALK: _walk(dt)
		S_TURN: _turn(dt)
		S_LUNGE: _lunge(dt)
		S_DEATH: _death(dt)
		S_GONE:
			removed = true
			visible = false
	if state != S_GONE:
		if exe_terrain.in_air:
			vel.y += AIR_ACCEL * dt * 60.0   # Think tail 0x82324498: airborne -> vy += 5

# ---- 1 gallop 0x82323778: footsteps at anim ticks 10 and 20 of the 30 tick cycle, vel.x = 240 dir, turn at home +- 70 or a wall 70 px ahead,
# 1/20 per update lunge when the player is in the box and the skid just ended (timer < 0.05).
func _walk(dt: float) -> void:
	timer += dt
	var t := _tick()
	if not step_a and t > 9 and t < 20:
		_se(SE_STEP)
		step_a = true
		step_b = false
	elif not step_b and t > 19:
		_se(SE_STEP)
		step_a = false
		step_b = true
	vel.x = SPEED * dir.x
	if dir.x > 0.0 and position.x > home.x + RANGE:
		state = S_TURN
	elif dir.x < 0.0 and position.x < home.x - RANGE:
		state = S_TURN
	if _solid(Vector2(WALL_AHEAD * dir.x + position.x, position.y)):   # 0x823c2720 < 0: a wall cell 70 px ahead at the part height
		state = S_TURN
	if rng.randi_range(0, ATTACK_ROLL - 1) == 0 and timer < ATTACK_WINDOW and armed and in_box(ATTACK_BOX.x, -ATTACK_BOX.y, ATTACK_BOX.y):
		state = S_LUNGE
		timer = 0.0
		sub = 0
		play(0, true)   # 0x823243d8: the lance levelled; the landing starts no anim, so it stays until the next skid

# ---- 2 skid: anim 2 (20 ticks); speed 240 -> 0 in steps of 12 per update with dust, then the facing flips, anim 1, speed 0 -> 240 in steps of 48.
func _turn(dt: float) -> void:
	match sub:
		0:
			step_a = false
			step_b = false
			play(2, false)
			speed_f = SPEED
			sub = 1
		1:
			if rng.randi_range(2, 4) == counter % 3:
				_dust()
			counter += 1
			vel = Vector2(dir.x * speed_f, 0.0)
			if speed_f <= 0.0:
				play(1, true)
				facing = -facing
				dir.x = float(facing)
				sub = 2
				counter = 0
			else:
				speed_f -= BRAKE
		2:
			vel = Vector2(dir.x * speed_f, 0.0)
			if speed_f >= SPEED:
				state = S_WALK
				timer = 0.0
				sub = 0
				armed = true
			else:
				speed_f += ACCEL

# vt+0xb4 0x82324ef0: a p_com00 smoke puff (0x8222dd18) 39 px below the part, +-3 px: life rand(0.2, 0.8), scale rand(0.1, 0.4) -> rand(0.6, 1), rise rand(16, 24)
func _dust() -> void:
	var par := get_parent()
	if par == null:
		return
	var at := position + Vector2(rng.randf_range(-3.0, 3.0), DUST_DY + rng.randf_range(-3.0, 3.0))
	FxSprite.smoke(par, at, rng.randf_range(0.2, 0.8), rng.randf_range(0.1, 0.4), rng.randf_range(0.6, 1.0), rng.randf_range(16.0, 24.0), 0x80)

# ---- 3 lunge: 0.2 s at 200, then jump (-300) with the neigh; frame part 0 replaces the body (14 / 15 / 16 by the timer); ends on landing.
func _lunge(dt: float) -> void:
	match sub:
		0:
			step_a = false
			step_b = false
			timer += dt
			vel = Vector2(dir.x * LUNGE_SPEED, 0.0)
			if timer > LUNGE_WAIT:
				sub = 1
		1:
			vel.y = LUNGE_VY

			sub = 2
			_se(SE_NEIGH)
			timer = 0.0
		2:
			if not fp_on:
				_set_lunge_view(true)
			timer += dt
			var fr := FRAME_LUNGE + 2
			if timer <= 0.2:
				fr = FRAME_LUNGE + 1 if timer > 0.1 else FRAME_LUNGE
			_show_part(fr)
			if not exe_terrain.in_air and vel.y >= 0.0:
				_set_lunge_view(false)
				dir.y = 0.0
				state = S_WALK
				sub = 0

func _on_hit_alive() -> void:   # vt+0x84 0x82325660: one flag byte (+0xf5b0), never read
	hit_flag = true

# ---- OnDeath 0x82325678: state 5, the velocity is kept for the pieces, three fire bursts ahead of the body
func _on_death() -> void:
	sub = 0
	counter = 0
	state = S_DEATH
	timer = 0.0
	death_vel = vel
	var par := get_parent()
	for p in pieces:
		p.st = 0
		p.pos = Vector2.ZERO
		p.ang = 0.0
		p.vy = 0.0
	if par == null:
		return
	var d := float(facing)
	for b in DEATH_BURSTS:
		var at := position + Vector2(b.x * d, b.y)
		FxBurst.start(par, at, 15.0, 0.5, 20, func(p: Vector2) -> void:
			FxSprite.spawn(par, 6 + rng.randi_range(0, 3), p))

func _death(dt: float) -> void:
	if sub == 0:
		_se(SE_DEATH_A)
		_se(SE_DEATH_B)
		sub = 1
		return
	exe_terrain.air_t = 0.0   # +0x120 = 0
	vel = Vector2.ZERO
	spr.visible = false
	fp.visible = false
	fp_on = false
	for i in PIECES:
		_piece(i, dt)
	timer += dt
	if timer > DEATH_HOLD:
		state = S_GONE

# 0x82324570: 0 pick the speed factor rand(5, 15) x 0.1 and the spin rand(10, 50) x 0.1; 1 show, spin, fall (vy += 5 per update) with the death velocity x factor,
# a floor probe 5 px below rec + (bx, by) ends it; 2 puffs there; 3 hidden. Read 2026-11-15: (bx, by) = part vt+0x9c `0x8225c4c0` = the centre of the
# frame's image part relative to the pivot (x negated for flip 2); vt+0xa0 sets the draw offset (-m bx, -by), so the image centre sits on the part point
# (it turns about it); the part point (vt+0x38) is the record offset rec (ctor (0, 0)) when mirrored and rec - m x 2 x bx = rec + (2 cxp, 0) unmirrored
# (listing 0x82324dc4..0x82324e64, 2 = 0x821d8f38): the pieces burst from the object point, not from their frame spots. Spin sign: angle += angvel x m x dt.
func _piece(i: int, dt: float) -> void:
	var p: Dictionary = pieces[i]
	var mir := facing != art_dir
	var m := 1.0 if mir else -1.0
	var c: Vector2 = p.c
	if mir:
		c.x = -c.x
	match int(p.st):
		0:
			p.node.visible = false
			p.mul = float(rng.randi_range(5, 14)) * 0.1
			p.angv = float(rng.randi_range(10, 49)) * 0.1
			p.st = 1
		1:
			p.node.visible = true
			p.vy += 5.0 * dt * 60.0
			p.ang += p.angv * m * dt
			p.pos += Vector2(death_vel.x * p.mul, death_vel.y * p.mul + p.vy) * dt
			if is_solid.is_valid() and _solid(position + c + p.pos + Vector2(0, 5)):
				p.st = 2
		2:
			_piece_puffs(position + c + p.pos)
			p.st = 3
		3:
			p.node.visible = false
	p.node.position = (Vector2.ZERO if mir else Vector2(2.0 * float(p.c.x), 0.0)) + p.pos
	p.node.rotation = -p.ang   # part angles are counter-clockwise
	p.spr.flip_h = mir

# 3 p_com00 sparks (anim 0, vel (0, -5), accel (0, -rand(100, 400))) and 2 flame blobs, radius 3 over 0.1 s each (0x82228780 + factories 0x82325398 / 0x82325568)
func _piece_puffs(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	FxBurst.start(par, at, 3.0, 0.1, 3, func(q: Vector2) -> void:
		var f := FxSprite.front(FxSprite.spark(par, 0, q))   # emitter 0x82324570: layer 5 (the blobs' 0x82325480: layer 3)
		if f != null:
			f.vel = Vector2(0.0, -5.0)
			f.accel = Vector2(0.0, -rng.randf_range(100.0, 400.0)))
	FxBurst.start(par, at, 3.0, 0.1, 2, func(q: Vector2) -> void:
		FxBlob.spawn(par, q, Vector2(rng.randf_range(-1.0, 1.0), -rng.randf_range(1.0, 3.0)), Vector2.ONE, FxBlob.COLOR, 0.0, 204.0))

func _reset() -> void:
	state = S_SETUP
	exe_terrain.clear()
	register_frame_box(0)   # Init 0x8232e910: 0x82243b08(this, 0), frame 0 box 0; +0x11d stays 1
	sub = 0
	armed = false
	timer = 0.0
	fp_on = false
	fp.visible = false
	spr.visible = true
	for p in pieces:
		p.node.visible = false
