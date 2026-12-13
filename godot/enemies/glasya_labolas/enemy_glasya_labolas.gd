# Glasya Labolas ("grasha") per docs/enemies/grasha.md. Think 0x82320d70 (state +0xf3a4, sub +0xf3d0, timer +0xf3dc, loop count +0xf3e4), vt+0x6c 0x82320a40.
# States: 0 init, 1 idle, 3 turn, 4 hop forward, 5 slide back, 6 breath, 8 death, 9 death pieces (GlasyaDeath). OPD anims: 10 idle, 12 turn, 13 / 14 hop, 15 / 16 slide, 17 / 18 / 19 breath, 21 death.
# Feet-origin OPD (no shift).
class_name EnemyGlasyaLabolas extends EnemyBase
const S_INIT := 0
const S_IDLE := 1
const S_TURN := 3
const S_HOP := 4
const S_SLIDE := 5
const S_BREATH := 6
const S_DEAD := 8
const S_GONE := 9
const SEE_LEFT := 200.0        # 0x82322610: x in [x - 200, x + 180], y in [y - 100, y + 80], same room
const SEE_RIGHT := 180.0
const SEE_UP := 100.0
const SEE_DOWN := 80.0
const PATH := 76.0             # 0x82322e38: line test over 76 px (0x821dfc00) at y - 8 (0x821f8e40)
const WIND_LOOPS := 6          # six loops of the 8-tick wind-up anim before each move
const HOP_V := Vector2(90, -120)   # state 4: vel = (dir x 90, -120) (0x821dab1c, 0x821f98c0)
const SLIDE_V := -90.0         # state 5: vel.x = dir x -90 (0x821c379c), y 0
const BRAKE := 4.0             # sub 3: vel.x -= timer x dir x 4 per frame (hop) / += (slide) (0x821c070c)
const AIR_HOLD_TICK := 10      # in the air after anim tick 10 the anim holds
const SLIDE_SE_T := 0.3        # state 5 sub 3: one landing SE after 0.3 s (0x821c1240)
const BREATH_AT := Vector2(40, -30)   # emitter at the body + (dir x 40, -30) (0x821d8f34, 0x821f8c30; single 40 CONFIRMED from the listing 0x82320bb8..)
const BREATH_FRAMES := 100.0   # vt+0x6c sub 4: 60 dt per frame, > 100 -> stop (0x821c4464)
const DEATH_HOLD := 1.0        # death: after 1 s the body fades (0x82102fdc)
const DEATH_FADE := 960.0      # alpha per s (0x821038a0)
const SE_LAND := 0x4d          # SE_EN_GURA_CHAKUCHI
const SE_JUMP := 0x4e          # SE_EN_GURA_JUMP
const SE_OUT := 0x4f           # SE_EN_GURA_OUT
const SE_BARK := 0x51          # SE_EN_GURA_SMOKE_BARK
const DUST_X := [-23.0, -6.0, 10.0, 23.0]   # sub 3 puff x offsets: dir x (-23, -6, 10, 23) x dir (0x821da25c, 0x821dacec, 0x82103b00, 0x821037a8;
                               # listing 0x82321564..0x823215fc multiplies by +0xf3e0 twice, so they do not mirror)
const DUST_EVERY := 6          # counter +0xf3e4 % 6 == rand(2, 3) (= 2: b exclusive)
const DUST_PHASE := 2
const HOP_DUST_T := 0.2        # state 4: puffs once timer > 0.2 s (0x82103d38); state 5: > 0.3 s (0x821c1240, SLIDE_SE_T)

var sub := 0
var t := 0.0
var loops := 0
var seen := false
var fade := 0.0
var landed_se := false
var air := false
var breath: EnemyBubble = null
var death: GlasyaDeath = null   # death part +0xf8[0] and the 67 pieces
var dust_n := 0                # +0xf3e4 frame counter of sub 3
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame); the exe point is the feet (pivot (0, 0))

func _init_state() -> void:
	register_frame_box(27)   # Init 0x823205a0 -> 0x82243b08(this, 27); +0x11d = 1 (Init)
	play(10, true)
	state = S_IDLE
	sub = 0

func _pivot_x() -> float:   # the exe mirrors the part lists about the frame pivot (0, 0) = the object point (OPD px = py = 0), not the body box centre (DECISIONS 2026-10-18 superseded for this class, 2026-11-02)
	return 0.0

func _dir() -> int:   # +0xf3e0: +1 flipped (facing right), -1 otherwise
	return facing

func _tp() -> Vector2:   # target point +0x60 / +0x64 (the player's body centre), read by the check and the idle side tests
	return target.target_point() if target.has_method("target_point") else target.position

func player_near() -> bool:   # 0x82322610 (CONFIRMED): target point vs part 0; room id at part 0 + (0, -20) (listing 0x82322850..0x82322908) and at the point
	if target == null:
		return false
	var p := _tp()
	if p.x < position.x - SEE_LEFT or p.x > position.x + SEE_RIGHT or p.y < position.y - SEE_UP or p.y > position.y + SEE_DOWN:
		return false
	if room_at.is_valid():
		return room_at.call(position + Vector2(0, -20)) == room_at.call(p)
	return true

# Boxes vt+0x9c 0x82322f80 (listing 0x8232303c..0x823234c4): frame box 0 and box 1 of the body part, both registered with 0x40000009
# (hurt + contact, no part flags; the base 0x82245af8 splits 2 boxes into 0x40000008 / 0x40000001). So the head box and the body box both take hits and hurt.
func hurt_boxes() -> Array:
	return boxes().slice(0, 2)

func contact_boxes() -> Array:
	return boxes().slice(0, 2)

func path_clear(side: int) -> bool:   # 0x82322e38(this, side): 1 forward, 0 backward; line test 0x8224eaf8 over 76 px at y - 8
	var s := float(facing) * (1.0 if side == 1 else -1.0)
	return _walk_ray_clear(position + Vector2(0, -8), s * PATH)

func _grounded() -> bool:
	return not exe_terrain.in_air   # +0x126 of the base collision

func _loop_end() -> bool:   # OPD loop byte +0x4a: the anim passed its end (INFERRED from the frame wrap)
	var ended := spr.frame == 0 and _last_frame != 0
	return ended

var _last_frame := 0
func _wind_up(next_anim: int) -> bool:   # count WIND_LOOPS loops of the current anim, then play next_anim
	if _loop_end():
		loops += 1
	if loops < WIND_LOOPS:
		return false
	loops = 0
	play(next_anim, false)
	return true

func _think(dt: float) -> void:
	var dir := _dir()
	match state:
		S_IDLE:
			if not seen and player_near():
				seen = true
			if seen and _loop_end():
				# x-only side tests of 0x82320d70 (vcmpgtfp128 / vcmpgefp128 at 0x82321050..0x823212ac; body part 0 x = position.x INFERRED)
				var dx := _tp().x - position.x if target != null else 0.0   # param_2[0x18] = +0x60
				if target != null and player_near() and dx * dir < 0.0:   # strictly behind and in the check box -> turn
					state = S_TURN; sub = 0
				elif target != null:
					var r := rng.randi_range(0, 9999) % 3   # rand(0, 10000) % 3 (b exclusive)
					var front := dx > 0.0 if dir > 0 else dx <= 0.0
					var behind := dx < 0.0 if dir > 0 else dx >= 0.0
					if r == 0 and front and path_clear(1):
						state = S_HOP; sub = 0; t = 0.0
					elif r == 1 and behind and path_clear(0):   # slide back away from a player behind (outside the check box)
						state = S_SLIDE; sub = 0; t = 0.0
					elif r == 2 and front:
						state = S_BREATH; sub = 0; t = 0.0; loops = 0
		S_TURN:
			if sub == 0:
				vel.x = 0.0
				play(12, false)
				sub = 1
			elif anim_finished():
				if target != null:   # 0x82242a88 (base face toward the target point)
					facing = 1 if _tp().x >= position.x else -1
				play(10, true)
				sub = 0
				state = S_IDLE
			t = 0.0
		S_HOP, S_SLIDE:
			_move(dt, dir, state == S_HOP)
		S_BREATH:
			match sub:
				0:
					vel.x = 0.0
					play(17, true)
					loops = 0
					sub = 1
				1:
					if _wind_up(18):
						sub = 2
				2:
					if anim_finished():
						play(19, true)
						sub = 3
				3:   # vt+0x6c: place and start the emitter (one for life: built the first time, its bubble timer and cue counter carry over)
					if breath == null or not is_instance_valid(breath):
						breath = EnemyBubble.make_breath(position, dir, atk, func(b) -> void:
							if is_solid.is_valid(): b.is_solid = is_solid
							CharlotteBound.tag(b, self)   # BS-C2: Acidic Bubbles 1866
							_add_shot(b))
						_add_shot(breath)
					breath.position = position + Vector2(BREATH_AT.x * dir, BREATH_AT.y)
					breath.dir = dir
					breath.on = true
					t = 0.0
					sub = 4
				4:
					t += dt * 60.0
					if t > BREATH_FRAMES:
						_breath_off()
						play(10, true)
						t = 0.0
						sub = 0
						state = S_IDLE
		S_DEAD:   # 0x82320d70 case 8 (listing 0x82321f24..0x823222d4)
			vel = Vector2.ZERO
			if sub == 0:
				play(21, false)
				SePlayer.play(SE_BARK, position)
				sub = 1
			elif sub == 1:
				if t > DEATH_HOLD:   # death part shown, colour 0xffffffff, mirrored like the body; fade += 960 dt
					if death == null:
						death = GlasyaDeath.make(self, facing != art_dir, _pivot_x())
						death.tile_hit = _tile_hit
					death.visible = true
					fade += DEATH_FADE * dt
				t += dt
				var a := maxi(int(255.0 - fade), 0)   # fctiwz, negative -> 0
				if a > 0:
					var k := float(a) / 255.0
					spr.modulate = Color(k, k, k, k)   # body colour (a, a, a, a): darkens as it fades
				else:
					t = 0.0
					sub = 2
					spr.visible = false   # body vt+0x20(0)
					SePlayer.play(SE_OUT, position)
			elif sub == 2:   # pieces on, state 9
				spr.visible = false
				if death != null:
					death.start()
				state = S_GONE
		S_GONE:   # case 9: pieces start falling; removed once all 67 burnt
			vel = Vector2.ZERO
			if death != null:
				death.start_falls()
				if death.burnt >= GlasyaDeath.N:
					visible = false   # +0x15 = 0, vt+0x44(0)
					removed = true
					_stop_breath()   # removal runs the destructor 0x823203b8: the emitter is dropped
					death.queue_free()
					death = null
	if death != null and death.started:   # piece update after the switch (+0xf3ed)
		death.step(dt, position)
	_last_frame = spr.frame

func _move(dt: float, dir: int, hop: bool) -> void:   # states 4 / 5
	match sub:
		0:
			vel.x = 0.0
			play(13 if hop else 15, true)
			loops = 0
			sub = 1
		1:
			if _wind_up(14 if hop else 16):
				SePlayer.play(SE_JUMP, position)
				if hop:
					vel = Vector2(HOP_V.x * dir, HOP_V.y)
				else:
					vel = Vector2(SLIDE_V * dir, 0.0)
				air = hop
				sub = 2
				t = 0.0
				dust_n = 0
				landed_se = false
		2:
			if not hop or (vel.y >= 0.0 and _grounded()):
				spr.play()
				if hop:
					SePlayer.play(SE_LAND, position)
				sub = 3
			elif _tick() > AIR_HOLD_TICK:
				spr.pause()
		3:
			# vel = (vel.x -+ timer x dir x 4, 0) per frame, no clamp at 0 (listing 0x82321648.., 0x823219ac..); the anim end stops it
			if not hop:
				vel.x += t * dir * BRAKE * dt * 60.0
				if not landed_se and t > SLIDE_SE_T:
					landed_se = true
					SePlayer.play(SE_LAND, position)
			if t > (HOP_DUST_T if hop else SLIDE_SE_T) and dust_n % DUST_EVERY == DUST_PHASE:   # four puffs 0x823229a8(0, feet + (x, 0))
				for x in DUST_X:
					GlasyaDeath.puff(get_parent(), Vector2(position.x + x, position.y), 0.0, rng)
			if hop:
				vel.x -= t * dir * BRAKE * dt * 60.0
			t += dt
			dust_n += 1
			if anim_finished():
				vel.x = 0.0
				play(10, true)
				sub = 0
				t = 0.0
				state = S_IDLE

func _breath_off() -> void:   # emitter off (+0x17c = 0), not freed
	if breath != null and is_instance_valid(breath):
		breath.on = false

func _stop_breath() -> void:   # dropped (+0x17 = 1): petrified, destructor
	if breath != null and is_instance_valid(breath):
		breath.on = false
		breath.dead = true
		breath.queue_free()
	breath = null

func _add_shot(s: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent():
		get_parent().add_child(s)

# vt+0x84 0x82316670 (shared with frank): a hit latches "seen" (+0xf3f4 = 1), so the idle picks start even outside the check box.
func _on_hit_alive() -> void:
	seen = true

# Driver 0x823208d0: base driver, then while petrified (+0x220) the breath emitter +0xfebc is dropped.
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified:
		_stop_breath()

func _exit_tree() -> void:   # destructor 0x823203b8: drops the emitter (+0x17 = 1) and frees the piece records
	_stop_breath()

func _on_death() -> void:   # OnDeath 0x82322930: rewards, emitter off, state 8 (sub 0, timer 0); sub 0 zeroes the counter +0xf3e4
	_breath_off()
	state = S_DEAD
	sub = 0
	t = 0.0
	fade = 0.0

func _tile_hit(x: int, y: int) -> bool:   # 0x823c31d8(stage, x, y) != 0: any collision type (outside the map = 3)
	if hit != null:
		return hit.type_at(x >> 4, y >> 4) != 0
	return _solid(Vector2(x, y))

func _reset() -> void:
	if death != null and is_instance_valid(death):
		death.queue_free()
	death = null
	spr.modulate = Color.WHITE
	spr.visible = true
	fade = 0.0
	seen = false
	position = spawn_pos
	_init_state()
