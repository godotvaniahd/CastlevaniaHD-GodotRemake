# Fleaman ("nirus") per docs/enemies/nirus.md (vtable 0x821e4a08, Think 0x8233e558). States 0 setup, 1 crouch wait, 2 hop in place,
# 3 drop, 4 chase hops, 7 death, 8 gone. States 5/6 (knock-back) have no entry in the class (only ctor, Think, +0x84 -> 4, +0x88 -> 7
# write +0xf3a4; CONFIRMED 2026-10-18): dead code, not built.
# Sprite: Load 0x8233e180 hides the body sprite and makes the frame part `+0xf8[0]` = OPD frame 6 (0x82242c88(this, 6)); the code then selects the frame index
# 6..10 on it (CONFIRMED 2026-11-02: 0x82242c88 builds the part with vt+0x34(data, frame index)), p_nirus frames 6..10 = SEMUSHI_0..4: fixed frames.
# Every frame 6..19 has the pivot (75, 50) = the exe position (part 0); the body box (72, 43, 8 x 18) ends 11 px under it (Godot position = the feet).
# Stage hooks: hit (StageHit: mover + base resolve through EnemyTerrain), is_solid(p: Vector2) -> bool (only without a stage: unit tests), on_se(id, pos),
# room_at(p).
# Death (state 7, listing 0x8233f4c8..0x8233f7f8): SE 0xab, a p_com00 flame (scale 1.5, vel (0, -5), accel (0, -frand(100, 400))) at part 0, a burst emitter
# (radius 10, 0.2 s, 5 flames: vel (0, -10), accel (0, -frand(100, 400))) and a second one 0x8233fa10 (radius 5, 0.4 s, int(10 x scale) + 1 = 11 burn blobs
# 0x8233fb48: drift (0, -frand(0.2, 0.5)), damping frand(0.85, 0.95), 0xFFCC7F99, fade after 0.3 s); state 8 hides it.
class_name EnemyFleaman extends EnemyBase
const PIVOT_X := 75.0
const PIVOT_Y := 50.0
const FEET_BELOW := 11.0       # body box bottom canvas 61 - pivot 50
## the set.dat point is the exe position = the frame pivot (75, 50), 11 px above the feet; the class drops itself in state 0 (modes 0 / 1)
func place_at(set_point: Vector2) -> void:
	position = set_point + Vector2(0, FEET_BELOW)

func _init() -> void:
	origin_shift = Vector2(-PIVOT_X, -(PIVOT_Y + FEET_BELOW))

func _pivot_x() -> float:   # sprite and boxes mirror about the pivot (the exe position)
	return 0.0

func _pt() -> Vector2:   # +0x58 / part 0
	return position - Vector2(0.0, FEET_BELOW)

func _tp() -> Vector2:   # +0x60 target point
	if target == null:
		return _pt()
	return target.target_point() if target.has_method("target_point") else target.position
const S_SETUP := 0
const S_CROUCH := 1
const S_HOP := 2
const S_DROP := 3
const S_CHASE := 4
const S_DEATH := 7
const S_GONE := 8
const JUMPS := [Vector2(30, -100), Vector2(100, -300), Vector2(150, -450), Vector2(0, -100), Vector2(0, -300), Vector2(0, -450),
	Vector2(-30, -100), Vector2(-100, -300), Vector2(-150, -450)]   # 0x82903ab0 {vx, vy} px/s
const GRAVITY := 1500.0
const MAX_VY := 700.0          # cap of base vy + gravity sum
const HEAD_PROBE := Vector2(1, -17)   # 0x82243b90 head probe from frame 6 box 0: pivot + (1, -6), feet = pivot + 11
const FALL_CAP := 250.0        # then +0x84 clamped to 250 (0x821c4440), CONFIRMED 2026-10-18
const NOTICE := 200.0          # vt+0xb0 box 200,200,200,200
const BOX := [-3, -7, 5, 11]   # frame 6 box 0 about the pivot, handed to 0x82243b90 in state 0 (and state 3 when it starts)

var param := 0
var mode := 0                  # +0xf3dc
var sub := 0                   # +0xf3b8 sub-state of states 2 / 4 (0 entry, 1 on the ground: pick a hop, 2 airborne)
var airborne := false          # sub == 2
var height_class := 0          # +0xf3d0
var counter := 0.0             # +0xf3bc, seconds (float += dt, int() taken for the twitch tests)
var last_jump := -1            # for tests
var jump_v := Vector2.ZERO     # +0xf3c0 / +0xf3c4: the hop's table speeds (the vy term is zeroed by a head bump)
var g_acc := 0.0               # +0xf3c8: 1500 x the air time, zeroed on landing
var grav := false              # +0x11d: base resolve gravity (states 2 / 3 / 4 clear it every update)
var terrain := EnemyTerrain.new()   # +0x58.. / probe lists +0x130..+0x1b0, +0x125, +0x126 (in_air)
var _prev_pt := Vector2.INF
var on_se: Callable = Callable()
const SE_JUMP := 0x9a          # SE_EN_NOMI_JUMP: on entering state 4 (sub 0) and on every state-4 landing
const SE_DEATH := 0xab         # SE_EN_FIRE_OUT

func _init_state() -> void:
	var lo := param & 0xf
	mode = 0 if lo == 0 else (1 if lo == 1 else 2)
	state = S_SETUP
	show_frame(6)

func _register() -> void:   # 0x82243b90(this, frame 6 box 0): head / feet / wall probe lists, +0x125 set
	terrain.register_rect(BOX[0], BOX[1], BOX[2], BOX[3])

# vt+0xb0 0x8233fc70(200, 200, 200, 200): Think copies the target point +0x60/+0x64 (player body centre) to +0xf3a8/+0xf3ac every frame;
# inside [part0 - 200, part0 + 200] on both axes AND the same room id (0x823c3150) at part 0 and at that point. CONFIRMED 2026-10-31.
func _player_near() -> bool:
	if target == null:
		return false
	var tp := _tp()
	var d := tp - _pt()
	if absf(d.x) > NOTICE or absf(d.y) > NOTICE:
		return false
	return hit == null or hit.room_px(_pt()) == hit.room_px(tp)

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

# Table entry as is: vx keeps its table sign, it is not taken along the facing (0x8233e9cc / 0x8233ee4c, CONFIRMED).
# The pick writes only +0xf3c0 / +0xf3c4 (jump_v) and the class; the base velocity +0x80 is written by the air step (sub 2).
func _jump(i: int, set_class := true) -> void:
	last_jump = i
	jump_v = JUMPS[i]
	if set_class:
		height_class = 2 if jump_v.y <= -450.0 else (1 if jump_v.y <= -300.0 else 0)

# State 4 sub 1 (0x8233ed90..0x8233f054, CONFIRMED): i = rand(0,9); normal mode (save +0xfc4 == 0) 1 in 3 -> rand(3,6) vertical.
# rand(0,3) == 0: turn the sprite toward the target (+0x60). rand(0,40) == 0: a hop against the old sprite facing is reversed.
# Room probe 0x8233f808(vx) false (target point outside the spawn room) -> rand(3,9) when vx > 0, else rand(0,6), class kept. Sprite flip 0 = art
# direction = left (INFERRED from art_dir). Then sub 2.
func _chase_jump() -> void:
	var i := rng.randi_range(0, 8)
	if not hard and rng.randi_range(0, 2) == 0:
		i = rng.randi_range(3, 5)
	_jump(i)
	var old := facing
	var turn := rng.randi_range(0, 2) == 0
	var dx := (_tp().x - _pt().x) if target else 0.0
	if turn and old < 0 and dx > 0.0: facing = 1
	elif turn and old > 0 and dx < 0.0: facing = -1
	var rev := rng.randi_range(0, 39) == 0
	if rev and ((old < 0 and jump_v.x > 0.0) or (old > 0 and jump_v.x < 0.0)):
		jump_v.x = -jump_v.x
	if _blocked_ahead(jump_v.x):
		var j := rng.randi_range(3, 8) if jump_v.x > 0.0 else rng.randi_range(0, 5)
		_jump(j, false)
	_set_sub(2)

func _set_sub(s: int) -> void:
	sub = s
	airborne = s == 2

func _enter_chase() -> void:   # state 1 notice / +0x84 damaged: state 4 with the sub kept (from state 1: sub 0 -> the jump SE next update)
	state = S_CHASE

# 0x82240348(this, 1, 0): with the probe lists set (+0x125) it returns +0x126, the in-air flag of the last base resolve; without them the floor
# probe 0x823c2d80 at the point + (0, 1) (>= 0 = in the air). Godot without a stage (unit tests): the feet row probe.
func _in_air() -> bool:
	if hit != null:
		if terrain.registered:
			return terrain.in_air
		return hit.floor_ofs(int(_pt().x), int(_pt().y) + 1, false, true) >= 0
	return not BodyProbe.on_floor(_solid, position)

# 0x822403e0: head probe count (+0x1a8) > 0 and the ceiling probe 0x823c29c8 > 0 at int(point + head probe).
func _head_in_ceiling() -> bool:
	if terrain.n_heads <= 0:
		return false
	var hp: Vector2 = _pt() + terrain.heads[0]
	if hit != null:
		return hit.ceil_ofs(int(hp.x), int(hp.y), true) > 0
	return _solid(hp)

# Air step of states 2 / 4, sub 2 (listing 0x8233e76c..0x8233e990 / 0x8233eb3c..0x8233ed8c, 2026-11-08):
#   g += 1500 dt (+0xf3c8); +0x80 = (vx term, min(vy term + g, 700)); +0x84 > 250 -> 250; head in a ceiling -> vy term (+0xf3c4) = 0;
#   frame from +0x84 (rising with class 1/2 -> 8, vy > 20 with class 1/2 -> 10, else 9); 0x82240348 says on the ground and +0x84 >= 0 -> landed:
#   +0x84 = 0, sub 1, g = 0; the head test runs once more. The move itself is the base mover vt+0x74 (before Think) and the push-out the base
#   resolve 0x82243ea8 (after Think, gravity off: +0x11d = 0), both in _physics_process. Returns true on landing.
func _air(dt: float) -> bool:
	g_acc += GRAVITY * dt
	vel = Vector2(jump_v.x, minf(g_acc + jump_v.y, MAX_VY))
	if vel.y > FALL_CAP:
		vel.y = FALL_CAP
	if _head_in_ceiling():
		jump_v.y = 0.0
	show_frame(8 if vel.y < 0.0 and height_class != 0 else (10 if vel.y > 20.0 and height_class != 0 else 9))
	var landed := false
	if not _in_air() and vel.y >= 0.0:
		landed = true
		vel.y = 0.0
		_set_sub(1)
		g_acc = 0.0
	if _head_in_ceiling():
		jump_v.y = 0.0
	return landed

# Probe 0x8233f808(vx) (listing 2026-10-30, the decompile drops the call): NOT a wall / edge test. It asks the stage room map
# (0x823c3150) for the room at part 0 + (vx, 0) (vx = the hop's whole x speed in px, 100..150, not 16 px; y offset 0x821f8ad0 = 0) and
# compares it with the room id stored at spawn (+0xe4); false = the hop would land outside its spawn room -> table pick rerolled.
# Part 0 = the pivot (CONFIRMED: position +0x58). Without the room hook nothing is blocked.
var room_at: Callable = Callable()
var spawn_room := -999
func _blocked_ahead(vx: float) -> bool:
	if not room_at.is_valid():
		return false
	if spawn_room == -999:
		spawn_room = room_at.call(_pt())
	return room_at.call(_pt() + Vector2(vx, 0)) != spawn_room

func _think(dt: float) -> void:
	match state:
		S_SETUP:   # 0x8233e5c8: modes 0 / 1 register frame 6 box 0 (0x82243b90) and set +0x11d = 1 (base first-update drop); mode 2: +0x11d = 0
			if mode == 0:
				_first_drop(); _register(); grav = true; state = S_HOP
			elif mode == 1:
				_first_drop(); _register(); grav = true; state = S_CROUCH
			else:
				grav = false; state = S_DROP
		S_CROUCH:   # 0x8233e684: int(+0xf3bc) % 60 == 0 -> frame 6, else % 30 == 0 -> frame 7; then +0xf3bc += dt (seconds); notice -> state 4, counter 0
			var c := int(counter)
			if c % 60 == 0: show_frame(6)
			elif c % 30 == 0: show_frame(7)
			counter += dt
			if _player_near():
				_enter_chase()
				counter = 0.0
		S_HOP:   # 0x8233e744 (+0x11d = 0): sub 0 -> 1; sub 1: vertical hop rand(3,6), notice -> state 4 (counter 0), sub 2 either way; sub 2: air step
			grav = false
			if sub == 0:
				_set_sub(1)
			elif sub == 1:
				_jump(rng.randi_range(3, 5))
				if _player_near():
					state = S_CHASE
					counter = 0.0
				_set_sub(2)
			else:
				_air(dt)
		S_DROP:   # 0x8233eac0 (mode 2): waits while 0x82240348(this, 1, 0) says the point is inside a floor; then registers frame 6 box 0, state 2
			if _in_air():
				_register()
				state = S_HOP
		S_CHASE:   # 0x8233eb14 (+0x11d = 0): sub 0 plays SE 0x9a, sub 1; sub 1 picks a hop (sub 2); sub 2 air step, every landing plays SE 0x9a
			grav = false
			if sub == 0:
				_set_sub(1)
				_se(SE_JUMP)
			elif sub == 1:
				_chase_jump()
			elif _air(dt):
				_se(SE_JUMP)
		S_GONE:
			removed = true
			visible = false

# Exe order (base update 0x82241300 / tick 0x822417e0): the mover vt+0x74 (pos += +0x80 dt, step capped at 8 px per 1/60 s) before Think, the
# resolve 0x82243ea8 (tile push-out through the registered lists; gravity only while +0x11d is set) after it. The terrain works on the exe point
# (_pt(), the pivot); the Godot position is the feet 11 px below. Without a stage (unit tests) the mover is pos += v dt with a feet-row landing.
func _physics_process(dt: float) -> void:
	own_move = true
	var d := minf(dt, Player.DT_MAX)
	var run := not removed and not puppet and active and not petrified and state != S_GONE
	if run:
		_ensure_init()
		if hit != null:
			terrain.pos = _pt()
			terrain.vel = vel
			terrain.movable = true
			terrain.move(d)
			position = terrain.pos + Vector2(0.0, FEET_BELOW)
		else:
			var np := position + vel * d
			if vel.y > 0.0:
				var r := BodyProbe.land_row(_solid, np.x, int(floor(position.y)), int(floor(np.y)))
				if r >= 0:
					np.y = r
			position = np
	super(dt)
	if run and not removed and state != S_GONE:
		_terrain_step(d)

func _terrain_step(dt: float) -> void:
	if _prev_pt == Vector2.INF:
		_prev_pt = _pt()
	if hit != null and terrain.registered:
		terrain.pos = _pt()
		terrain.prev = _prev_pt
		terrain.vel = vel
		terrain.gravity_on = grav
		terrain.air_t = fall_t
		terrain.resolve(hit, dt)
		position = terrain.pos + Vector2(0.0, FEET_BELOW)
		vel = terrain.vel
		fall_t = terrain.air_t
	_prev_pt = _pt()

# No hitboxes while waiting in mode 2 (state 3).
func boxes() -> Array:
	return [] if state == S_DROP or state >= S_DEATH else super.boxes()

func _on_hit_alive() -> void:   # +0x84 0x8233ff78: state 1 or 2 -> 4 (the sub is not touched)
	if state == S_CROUCH or state == S_HOP:
		_enter_chase()

# State 0 (modes 0 / 1): 0x82243b90 with the frame part's box 0 (no +3 shift: probe = box bottom - 1) and `+0x11d` = 1 -> the base first-update drop:
# 100 px ray from the part-0 point, probe point on the surface (Godot feet = box bottom = pivot + 11 -> EXE_DROP 0).
func _first_drop() -> void:
	if hit != null:
		position.y = BodyProbe.exe_drop(hit, _pt(), 0.0)
	else:
		_snap_floor()

func _on_death() -> void:   # state 7 (one update): SE 0xab, flame + two emitters at part 0, state 8
	_se(SE_DEATH)
	_death_effects()
	vel = Vector2.ZERO
	state = S_GONE
	removed = true
	visible = false

func _reset() -> void:
	_set_sub(0)
	g_acc = 0.0
	jump_v = Vector2.ZERO
	terrain.clear()
	_prev_pt = Vector2.INF
	state = S_SETUP

func _death_effects() -> void:   # Think state 7, listing 0x8233f4c8..0x8233f7f8
	var par := get_parent()
	if par == null:
		return
	var at := _pt()
	var r := rng
	var big := FxSprite.spark(par, 0, at)   # 0x8222d4d0 type 0, scale 1.5 (0x821c67c8)
	if big != null:
		big.scale = Vector2.ONE * 1.5
		big.vel = Vector2(0.0, -5.0)
		big.accel = Vector2(0.0, -r.randf_range(100.0, 400.0))
	FxBurst.start(par, at, 10.0, 0.2, 5, func(p: Vector2) -> void:   # factory 0x8233f928
		var f := FxSprite.spark(par, 0, p)
		if f != null:
			f.vel = Vector2(0.0, -10.0)
			f.accel = Vector2(0.0, -r.randf_range(100.0, 400.0)))
	FxBurst.start(par, at, 5.0, 0.4, 11, func(p: Vector2) -> void:   # 0x8233fa10 / factory 0x8233fb48
		FxBlob.spawn(par, p, Vector2(0.0, -r.randf_range(0.2, 0.5)), Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.3))
