# Minotaur ("minoHD") per docs/enemies/minoHD.md (vtable 0x821e4800, Init 0x82336fb8, Think 0x82337a00, vt+0x6c 0x82337340, 11 states).
# Checklist pass 2026-10-31 (whole Think re-read from the decompile + listing): part 0 (0x822400e0) = the object position = frame pivot
# (64, 88) = Godot feet - 40; spawn = generic first-frame drop with the Init box moved 3 px down (StageObjects.EXE_DROP); anim 1 starts at
# (int((x + y) x 0.1) % 12 + 1) x 0.1 s; walk faces the player in frames 5..20 (0x82242a88) and the attack boxes open toward that facing
# (+0xf3f8), not the walk direction; boxes are tested from part 0 against the target point (+0x60) in the same room; one pick per walk loop
# (+0xf404); the ledge probe (0x8233af50, 5 px ray mode 3 at part 0 + (+-15, 36)) only resets the ramp; leap = anim 2, jump at tick 73,
# anim 3 + ONOFURI when anim 2 ends, landing CHAKUTI + 8 smoke puffs; the axe box stays on until the next walk frame.
# Effects: leap afterimage trail (0x82250a78 + 0x82233d28(0.4, 1.0, 0.1), colour 0x0000ff80), p_com00 smoke puffs 0x823397e8, death flames
# 0x8233b450 (MinoFlame), body fade darkens rgb with alpha (state 10). Sounds are recorded in `sounds` (cue ids) as well as played.
# Stage hooks: is_solid(p) point probe; `hit` (StageHit) for the exe rays / room ids when the stage provides it.
class_name EnemyMinotaur extends EnemyBase
## walls / ground are the base terrain probes of Init (BT-2); Init runs on the set.dat point, before the first-frame drop
func place_at(set_point: Vector2) -> void:
	super(set_point)
	init_pos = position   # Init (anim 1 start time) runs on the set.dat point, before the first-frame drop

# mino_hd frames use a canvas origin: Godot feet = canvas (64, 128) (lowest art row 127); the exe object position is the frame pivot (64, 88).
func _init() -> void:
	origin_shift = Vector2(-64, -128)
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame) on the exe point = part 0 (pivot (64, 88), 40 px above the feet)
	exe_pt = PART0
const S_SETUP := 0
const S_DORMANT := 1
const S_WALK := 2
# State table 0x821df1d0 (halfword offsets from 0x82337b84): 3 leap + swing, 4 thrust, 5 dig, 6 fire breath, 7 guard, 8 unused (Think exit),
# 9 death, 10 fade.
const S_JUMP := 3
const S_THRUST := 4
const S_DIG := 5
const S_BREATH := 6
const S_GUARD := 7
const S_8 := 8           # empty state, never entered
const S_DEATH := 9
const S_GONE := 10

const SE_CHAKUTI := 0x76
const SE_HORU := 0x77
const SE_JUMP := 0x78
const SE_ONOFURI := 0x79
const SE_ONOTSUKI := 0x7a
const SE_FIRE_OUT := 0xab
const SE_MINO_OUT := 0x74

const PART0 := Vector2(0, -40)     # 0x822400e0(this, 0, 0): +0x58 + part offset (0, never written) = pivot (64, 88) -> feet - 40
const BASE_SPEED := 10.0           # +0xf3ec = 0x82103b00
const RAMP_ACCEL := 120.0          # 0x821c3110 px/s^2
const STOP_SHORT := 100.0          # 0x821f8f10
const LEAP := Vector2(60, -400)    # 0x821c3000 / 0x821f98d0, x * facing
const AIR_EXTRA := 50.0            # 0x821c4524: Think start, vy += 50 dt in the air
const LEDGE_X := 15.0              # 0x821c4528
const LEDGE_Y := 36.0              # 0x821f9300
const LEDGE_LEN := 5               # 0x8224e7c0(p, 5, 1): ray p -> p + (0, 5), mode 3
const JUMP_TICK := 73              # state 3 sub 1 returns while tick < 0x49
const PUFF_Y := 39.0               # 0x821f98b0: puffs at part 0 y + 39 (= feet - 1)
const PUFF_BACK := 22.0            # 0x821c20a0: x - 22 facing
const PUFF_FRONT := 16.0           # 0x821bdd38: x + 16 facing
const LAND_BIAS := 0.3             # 0x821c1240: landing puff end-scale bias
const LAND_PUFF_FRAMES := 4        # +0xf3fc < 4: two puffs per frame
const TRAIL := Vector3(0.4, 1.0, 0.1)   # 0x82233d28(life 0x821c06c4, scale0 0x82102fdc, interval 0x821037d8)
const TRAIL_COLOUR := 0x0000ff80   # +0x68 (lis 0 / ori 0xff80, 0x82338b38)
const HEAD_Y := -65.0              # ceiling probe 0x822403e0 at +0x134 = Init box top (-29 + 3) + 1 -> feet - 40 - 25
const DEATH_FRAMES := 125          # 0x821e0120
const DIG_TICK := 100              # 0x821c4464: rocks while sprite tick > 100
const DIG_ROCKS := 6
const ROCK_AT := Vector2(30, 35)   # part 0 + (30 facing (0x821bfa84), 35 (0x821f89b0))
const BREATH_WAIT := 0.6           # 0x821c5144
const BREATH_FRAMES := 120.0       # 0x821c3110
const BREATH_TICK := 0x77
const BREATH_AT := Vector2(30, -5) # part 0 + (30 facing, -5 (0x821f9130))
const BREATH_ANGLE := PI / 4       # 0x828f6e08
const SPRAY_SPREAD := PI / 6       # 0x828f6e04
const SPRAY_RANGE := 80.0          # 0x821d64d0
const GUARD_TICK := 10             # 0x82103b00
const GUARD_HOLD := 2.0            # 0x821d8f38
const GUARD_END := 0x21            # exit when tick > 0x21
const AXE_FRAME := 92              # load 0x82336f00 -> 0x82242c88(this, 0x5c): frame part +0xf8[0]
const FLAME_AT := Vector2(0, 30)   # 0x821f8b50: part 0 + (0, 30)
const THRUST_TICK := 100           # 0x821c4464: hit + ONOTSUKI once sprite tick > 100
const THRUST_CAP := 60.0           # 0x821c3000
const THRUST_RAMP := 120.0         # 0x821c3110

var param := 0
var param_flag := 1           # +0xf406: always ends 1 (code quirk, param has no effect)
var init_pos := Vector2.INF   # set.dat position (Init runs before the first-frame drop; the anim 1 start time is taken from it)
var ramp := 0.0               # +0xf3f0
var base_speed := BASE_SPEED  # +0xf3ec
var walk_dir := Vector2.ZERO  # +0xf3e0 (state 0 writes (0, 0))
var timer := 0                # death / fade sound dedupe
var ft := 0.0                 # +0xf3f4 (breath s then frames, guard s, death frames)
var no_damage := false        # +0x221
var spray: EnemySpray = null  # +0xf40c, made in state 0 (0x8249a4c8)
var trail: AfterimageTrail = null   # +0xf414 (0x82250a78)
var rocks_n := 0              # +0xf3fc in state 5
var count := 0                # +0xf3fc in states 3 / 4 / 9 (puff frames, thrust frames, flames made)
var se_latch := false         # +0xf408
var pick_latch := false       # +0xf404: one attack pick per walk-anim pass
var walk_looped := false      # sprite +0x4a cleared: the walk anim reached its end at least once since play
var fade_n := 0.0             # +0xf400
var axe: Sprite2D = null      # frame part +0xf8[0] (death drop, vt+0xb0 0x82339940)
var axe_sub := 0              # +0xf3cc
var axe_t := 0.0              # +0xf3b8 frames
var axe_ang := 0.0            # +0xf3c0
var axe_spin := 0.0           # +0xf3c4
var axe_fade := 0.0           # +0xf3bc
var sub := 0                  # +0xf3e8
var hit_active := false       # +0xf405
var dead_flag := false        # +0xf407
var sounds: Array = []        # cue ids in order (tests / future audio hook)
var forced_pick := -1         # tests: force the attack pick (-1 = rand)
var spawn_shot: Callable = Callable()   # stage hook: rocks and the spray join the shot list
var thrust_u := 0.0           # +0xf3f0 in state 4: += 120 dt, capped at 60; vx = (60 - u) facing
var puff_n := 0               # smoke puffs made (tests)
var flame_n := 0              # death flames made (tests)

func _init_state() -> void:   # Init 0x82336fb8 (the drop itself is the base first-frame drop, StageObjects.EXE_DROP)
	register_frame_box(0, 3, 3)   # Init 0x82336fb8: frame 0 box 0 moved 3 px down -> 0x82243b90 (vt+0xe4 fails: 0x82243b08(this, 0))
	param_flag = 1
	var p := init_pos if init_pos != Vector2.INF else position
	_play_from(1, float(int((p.x + p.y) * 0.1) % 12 + 1) * 0.1)
	timer = 0
	state = S_SETUP
	if not spr.animation_looped.is_connected(_on_looped):
		spr.animation_looped.connect(_on_looped)

func _on_looped() -> void:
	walk_looped = true

# FUN_8225cec0(t, sprite, anim, ...): the anim starts at time t (s): frame and progress from the OPD tick durations (60 / s).
func _play_from(anim: int, t: float) -> void:
	play(anim, true)
	var n := "a%03d" % anim
	var total := 0.0
	for i in sf.get_frame_count(n):
		total += sf.get_frame_duration(n, i)
	total -= 1.0   # 0x823d3330
	var ticks := fmod(t * 60.0, total) if total > 0.0 else 0.0   # a looping anim wraps
	for i in sf.get_frame_count(n):
		var d := sf.get_frame_duration(n, i)
		if ticks < d:
			spr.set_frame_and_progress(i, ticks / d)
			return
		ticks -= d

func _play(anim: int) -> void:   # every exe call restarts the anim; the states leave at its first end (+0x4a clear)
	var n := "a%03d" % anim
	sf.set_animation_loop(n, anim == 0)
	spr.speed_scale = 1.0
	spr.stop()
	spr.play(n)
	_place_sprite()
	walk_looped = false

func _se(id: int) -> void:
	sounds.append(id)
	SePlayer.play(id, position)

func _on_floor() -> bool:   # 0x82240348(this, +-1, 0) = +0x126 (the base collision's airborne flag; +0x125 is set by the Init probes)
	return not exe_terrain.in_air

func part0() -> Vector2:
	return position + PART0

func _tp() -> Vector2:   # +0x60 copied to +0xf3d0: the target player's body middle
	return target.target_point() if target.has_method("target_point") else target.position

func _same_room(tp: Vector2) -> bool:   # 0x8224eeb8 with r9 = 1: also the same room id (0x823c3150)
	return hit == null or hit.room_px(part0()) == hit.room_px(tp)

# 0x8224eeb8(x0, y0, x1, y1, part 0, target, room): target point inside part 0 + [x0, x1] x [y0, y1], same room.
func _in_box(x0: float, x1: float, y0: float, y1: float) -> bool:
	if target == null:
		return false
	var tp := _tp()
	var d := tp - part0()
	return d.x >= x0 and d.x <= x1 and d.y >= y0 and d.y <= y1 and _same_room(tp)

# Sprite tick of the current anim (sprite +0x14): OPD duration ticks from the anim (loop) start.
func anim_tick() -> int:
	var t := 0.0
	for i in spr.frame:
		t += sf.get_frame_duration(spr.animation, i)
	return int(t + spr.frame_progress * sf.get_frame_duration(spr.animation, spr.frame))

func _think(dt: float) -> void:
	# Think start: in the air vy += 50 dt (0x821c4524), on top of the base fall gravity (+0x11d = 1, EnemyTerrain.resolve).
	var air := not _on_floor() and state < S_DEATH   # V 2026-10-25: a dormant minotaur falls too (the floor under the 00_00 shaft pair collapses)
	if air:
		vel.y += AIR_EXTRA * dt
	match state:
		S_SETUP:
			walk_dir = Vector2.ZERO   # vt+0x6c state 0: +0xf3e0 = (0, 0)
			_make_spray()
			_make_trail()
			state = S_DORMANT
		S_DORMANT:
			vel.x = 0.0
			if _in_box(-200, 200, -200, 200):   # 0x821c0694 / 0x821d7aa4
				_wake()
		S_WALK:
			_walk(dt)
		S_JUMP:
			_leap_state(air)
		S_THRUST:
			if sub == 0:
				vel.x = 0.0
				_play(10)
				sub = 1
				thrust_u = 0.0   # +0xf3f0 = the anim call's f1 return (0)
				count = 0
				return
			if anim_tick() > THRUST_TICK:   # 0x82338cd0
				hit_active = true
				if not se_latch:
					se_latch = true
					_se(SE_ONOTSUKI)
				thrust_u += THRUST_RAMP * dt
				if thrust_u <= THRUST_CAP:
					if count % 6 == rng.randi_range(2, 2):   # rand(2, 3) excludes 3 = always 2
						_puff(part0() + Vector2(-PUFF_BACK * facing, PUFF_Y), 0.0)
						_puff(part0() + Vector2(PUFF_FRONT * facing, PUFF_Y), 0.0)
				else:
					thrust_u = THRUST_CAP
				count += 1
				vel.x = (THRUST_CAP - thrust_u) * facing
			if anim_finished():
				se_latch = false
				ramp = 0.0
				_back_to_walk()
			ft += dt
		S_DIG:   # 0x82339078
			if sub == 0:
				vel.x = 0.0
				_play(8)
				sub = 1
				rocks_n = 0
				return
			if anim_tick() > DIG_TICK and rocks_n < DIG_ROCKS:
				if not se_latch:
					se_latch = true
					_se(SE_HORU)
				_rock()   # +0xf409 -> vt+0x6c the same frame
			if anim_finished():
				se_latch = false
				_back_to_walk()
			ft += dt
		S_BREATH:   # 0x823391e0 + vt+0x6c state 6
			if sub == 0:
				vel.x = 0.0
				ft = 0.0
				_play(4)
				sub = 1
			elif sub == 1:   # vt+0x6c
				if ft > BREATH_WAIT:
					_spray_on()
					sub = 2
				ft += dt
			elif sub == 2:
				ft += 60.0 * dt
				_spray_follow()
				if anim_tick() > BREATH_TICK or ft >= BREATH_FRAMES:
					ft = 0.0
					sub = 3
			else:   # vt+0x6c
				_spray_off()
				_back_to_walk()
		S_GUARD:   # 0x82339288
			if sub == 0:
				vel.x = 0.0
				_play(9)
				sub = 1
				return
			var tk := anim_tick()
			if tk > GUARD_TICK:
				no_damage = true
				spr.pause()   # sprite +0x4c = 0
			if ft > GUARD_HOLD:
				spr.play()    # +0x4c = 1
				no_damage = false
			if tk > GUARD_END:
				_back_to_walk()
			ft += dt
		S_DEATH:   # 0x82339388
			if sub == 0:
				_se(SE_MINO_OUT)
				no_damage = false
				count = 0
				vel.x = 0.0
				_play(18)
				ft = 0.0
				dead_flag = true   # +0xf407: boxes off
				if trail != null:
					trail.stop()   # +0x54 / +0x55 = 0: the ghosts live out their time
				timer = -1
				sub = 1
			else:
				_flame()
				if int(ft) % 8 == 0 and int(ft) != timer:   # FIRE_OUT every 8 frames
					_se(SE_FIRE_OUT)
				timer = int(ft)
				if not air and vel.y >= 0.0:
					vel.x = 0.0
				_axe_drop(dt)
				ft += 60.0 * dt
				if anim_tick() > 124 or ft >= DEATH_FRAMES:
					spr.pause()   # sprite +0x4c = 0: holds the last pose
					ft = 0.0
					fade_n = 0.0
					state = S_GONE
		S_GONE:   # 0x823395e8: colour (v, v, v, v), v = 255 - fade, fade += 240 / s; removed at 0
			if int(ft) % 8 == 0 and ft > 1.0 and int(ft) != timer:
				_se(SE_FIRE_OUT)
			timer = int(ft)
			if 255.0 - fade_n <= 0.0:
				removed = true
				visible = false
			else:
				var v := (255.0 - fade_n) / 255.0
				spr.modulate = Color(v, v, v, v)
			ft += 60.0 * dt
			fade_n += 240.0 * dt
	if trail != null and trail.shown:   # the trail object follows part 0 (vt+0x18) and records a sample each frame
		trail.record(global_position + origin_shift, facing != art_dir, _pivot_x() - origin_shift.x)

# State 3 (0x82338390): sub 0 anim 2; sub 1 at tick 73 the axe box, trail (anim 2), SE JUMP, vel (60 facing, -400); sub 2 lands (vel 0)
# -> 3, anim 2 ended -> anim 3 + ONOFURI (trail anim 3) -> 3; sub 3 on the floor: CHAKUTI once, vel 0, trail hidden; head bump: vy 0;
# vel == 0: two puffs per frame for 4 frames; anim ended -> walk.
func _leap_state(air: bool) -> void:
	if sub == 0:
		vel.x = 0.0
		_play(2)
		sub = 1
		count = 0
		return
	if sub == 1:
		if anim_tick() < JUMP_TICK:
			return
		hit_active = true
		if trail != null:
			trail.set_anim(2)
			trail.start(TRAIL.x, TRAIL.y, TRAIL.z)
		_se(SE_JUMP)
		vel = Vector2(LEAP.x * facing, LEAP.y)
		sub = 2
		return
	if sub == 2:
		if not air and vel.y >= 0.0:
			vel = Vector2.ZERO
			sub = 3
		if not anim_finished():
			return
		_play(3)
		_se(SE_ONOFURI)
		if trail != null:
			trail.set_anim(3)
		sub = 3
		return
	if not air:
		if not se_latch:
			_se(SE_CHAKUTI)
			se_latch = true
		vel = Vector2.ZERO
		if trail != null:
			trail.stop()
	if vel.y < 0.0 and _head_bump():
		vel.y = 0.0
	if vel == Vector2.ZERO and count < LAND_PUFF_FRAMES:
		_puff(part0() + Vector2(-PUFF_BACK * facing + rng.randf_range(-5.0, 5.0), PUFF_Y), LAND_BIAS)
		_puff(part0() + Vector2(PUFF_FRONT * facing + rng.randf_range(-5.0, 5.0), PUFF_Y), LAND_BIAS)
		count += 1
	if anim_finished():
		se_latch = false
		count = 0
		ft = 0.0
		if trail != null:
			trail.stop()
		_back_to_walk()

func _head_bump() -> bool:   # 0x822403e0: ceiling probe 0x823c29c8 at the top probe point > 0
	var p := position + Vector2(0, HEAD_Y)
	if hit != null:
		return hit.ceil_ofs(int(p.x), int(p.y), true) > 0
	return _solid(p)

# Smoke puff 0x823397e8 (p_com00 smoke 0x8222dd18): life frand(0.2, 0.8), scale frand(0.1, 0.4) -> frand(b + 0.4, b + 0.8),
# colour 0xffffff80, rise frand(16, 24) px/s, depth 65535.
func _puff(at: Vector2, bias: float) -> void:
	var life := rng.randf_range(0.2, 0.8)
	var s0 := rng.randf_range(0.1, 0.4)
	var s1 := rng.randf_range(bias + 0.4, bias + 0.8)
	var rise := rng.randf_range(16.0, 24.0)
	if FxSprite.smoke(get_parent(), at, life, s0, s1, rise) != null:
		puff_n += 1

func _flame() -> void:   # 0x8233b450: one flame per frame at part 0 + (0, 30), anim rand(0, 3)
	var anim := rng.randi_range(0, 2)
	count += 1
	if MinoFlame.spawn(get_parent(), part0() + FLAME_AT, anim) != null:
		flame_n += 1

func _wake() -> void:
	_play(0)
	state = S_WALK
	sub = 0

func _back_to_walk() -> void:
	_play(0)
	sub = 0
	ft = 0.0
	count = 0
	state = S_WALK

func _rock() -> void:   # vt+0x6c state 5: class 0x824ee250
	rocks_n += 1
	var r := EnemyMinoShot.new()
	var vx := rng.randf_range(5.0, 100.0)
	var vy := rng.randf_range(0.0, 100.0)
	r.launch(part0() + Vector2(ROCK_AT.x * facing, ROCK_AT.y), Vector2(facing * vx, vy - 300.0), atk)
	r.is_solid = is_solid
	r.stage_hit = hit   # PC-O3
	if spawn_shot.is_valid():
		spawn_shot.call(r)
	else:
		r.free()

func _make_trail() -> void:   # state 0: 0x82250a78 from the own sprite set, handle +0xf414
	if trail != null:
		return
	trail = AfterimageTrail.new()
	trail.setup(sf, 2, spr.material)
	trail.colour = Color8((TRAIL_COLOUR >> 24) & 0xff, (TRAIL_COLOUR >> 16) & 0xff, (TRAIL_COLOUR >> 8) & 0xff, TRAIL_COLOUR & 0xff)
	trail.z_index = -1   # vt+4(-65.536): behind the body
	add_child(trail)

func _make_spray() -> void:   # vt+0x6c state 0: 0x8249a4c8(spread pi/6, range 80, owner, part 0, dir +0xf3e0 = 0)
	if spray != null:
		return
	spray = EnemySpray.new()
	CharlotteBound.tag(spray, self)   # BS-C2: the particles copy it (Raging Fire 1865)
	spray.spread = SPRAY_SPREAD
	spray.range_px = SPRAY_RANGE
	spray.interval_frames = 2.0   # ctor default (+0x198); the breath also sets +0x190 = 2 (not traced)
	spray.lifetime = INF          # the 1 s limit applies to player owners only
	spray.atk = atk
	spray.is_solid = is_solid
	spray.hit = hit               # particle wall push-out 0x8249b160
	if spawn_shot.is_valid():
		spray.spawn_particle = func(p) -> void: spawn_shot.call(p)
		spawn_shot.call(spray)
	elif get_parent():
		get_parent().add_child.call_deferred(spray)

func _spray_on() -> void:   # sub 1 -> 2: dir = normalize(facing cos 45, sin 45), launched (+0x170 = 1)
	if spray == null or not is_instance_valid(spray):
		return
	spray.atk = atk
	spray.dir = Vector2(facing * cos(BREATH_ANGLE), sin(BREATH_ANGLE)).normalized()
	_spray_follow()
	spray.launch()

func _spray_follow() -> void:
	if spray != null and is_instance_valid(spray):
		spray.global_position = to_global(PART0 + Vector2(BREATH_AT.x * facing, BREATH_AT.y))

func _spray_off() -> void:   # sub 3 / OnDeath: +0x170 = 0
	if spray != null and is_instance_valid(spray):
		spray.launched = false

# Death axe (vt+0xb0 0x82339940, every frame of death sub 1): frame 92 (pivot (0, 0): art at (-19, -48), 32 x 90) at part 0 - (15, 5),
# mirrored when facing right, angle -pi/2 x facing; moves 5 px per frame up less 0.2 x T (T frames), spins -0.45 x facing rad per frame;
# lands when the floor probe 0x823c2d80 at the tip (40 px out along angle - (20 facing - 90) deg) is < 0 (inside the ground) while falling
# faster than 6 px per frame; then fades 360 / s (colour 0xffffffAA).
func _axe_drop(dt: float) -> void:
	if axe_sub == 0:
		if axe == null:
			var f = sf.get_meta("frames")[AXE_FRAME]
			axe = Sprite2D.new()
			if f.png != null:
				axe.texture = OpdLoader.held(asset_dir + "/" + f.png)
			axe.material = spr.material
			axe.centered = false
			axe.z_index = spr.z_index
			add_child(axe)
		var fr = sf.get_meta("frames")[AXE_FRAME]
		axe.position = PART0 - Vector2(15, 5)
		axe.flip_h = facing > 0
		axe.offset = Vector2(-float(fr.ox) - float(fr.w), float(fr.oy)) if axe.flip_h else Vector2(fr.ox, fr.oy)
		axe_ang = facing * -PI / 2
		axe_spin = facing * -0.45
		axe_t = 0.0
		axe.rotation = -axe_ang   # counter-clockwise part angle
		axe.visible = true
		axe_sub = 1
	elif axe_sub == 1:
		axe.position.y += -5.0 + axe_t * 0.2
		axe_ang += axe_spin * dt * 60.0
		axe.rotation = -axe_ang
		axe_t += dt * 60.0
		var a := axe_ang - deg_to_rad(facing * 20.0 - 90.0)
		var tip := global_position + axe.position + Vector2(cos(a), -sin(a)) * 40.0
		var inside := hit.floor_ofs(int(tip.x), int(tip.y), false, true) < 0 if hit != null else _solid(tip)
		if inside and -5.0 + axe_t * 0.2 > 6.0:
			axe_sub = 2
	else:
		axe_fade += 360.0 * dt
		axe.modulate.a = maxf(255.0 - axe_fade, 0.0) / 255.0
		if axe_fade >= 255.0:
			axe.visible = false

# State 2 walk (0x82337ca0..0x8233838c): +0xf405 = 0, base speed 10; goal = target x -+ 100 at part 0 y; on the floor vel = dir x (10 + ramp)
# (|dx| > 10), x |dx| / 10 (1 < |dx| <= 10), else vx 0; ramp 0 in tick 5..20 / 44..60 else += 120 dt; the latch clears once the walk anim
# ended; ticks 5..20: face the target (0x82242a88), dir = normalize(dx, 0), pick an attack; then the ledge probe.
func _walk(dt: float) -> void:
	hit_active = false
	base_speed = BASE_SPEED
	if target == null:
		vel.x = 0.0
		return
	var tp := _tp()
	var p0 := part0()
	var goal_x := tp.x + STOP_SHORT if tp.x <= p0.x else tp.x - STOP_SHORT
	var dx := goal_x - p0.x
	if _on_floor():
		var adx := absf(dx)
		if adx > 10.0:
			vel.x = walk_dir.x * (base_speed + ramp)
		elif adx > 1.0:
			vel.x = walk_dir.x * (base_speed + ramp) * adx * 0.1
		else:
			vel.x = 0.0
	var tk := anim_tick()
	if (tk >= 5 and tk <= 20) or (tk >= 44 and tk <= 60):
		ramp = 0.0
	else:
		ramp += RAMP_ACCEL * dt
	if walk_looped:
		pick_latch = false
	if tk >= 5 and tk <= 20:
		var face := facing   # +0xf3f8: read from the sprite at the top of Think, before this frame's turn
		_face(tp)
		walk_dir = Vector2(signf(dx), 0.0)
		if not pick_latch and _pick_attack(face):
			pick_latch = true
	if not _ledge_ok():   # 0x8233af50 failed: base speed and ramp 0 (the velocity of this frame stays)
		base_speed = 0.0
		ramp = 0.0

func _face(tp: Vector2) -> void:   # 0x82242a88: normalize(p - +0x58).x > 1e-5 -> right, < -1e-5 -> left, else unchanged
	var d := tp - part0()
	if d.length() < 0.00001:
		return
	var nx := d.normalized().x
	if nx > 0.00001:
		facing = 1
	elif nx < -0.00001:
		facing = -1

# 0x8233af50(vel.x): s = -1 if dir.x < 0 else 1; point = part 0 + (15 s, 36) when vel.x > 0, part 0 + (-15 s, 36) otherwise (so walking
# left it looks 15 px BEHIND, as decompiled and in the listing); ray 5 px down (0x8224e7c0, mode 3); no hit -> 0 (ledge).
func _ledge_ok() -> bool:
	var s := -1.0 if walk_dir.x < 0.0 else 1.0
	var x := LEDGE_X * s if vel.x > 0.0 else -LEDGE_X * s
	var p := part0() + Vector2(x, LEDGE_Y)
	if hit != null:
		return hit.ray_cast(p, p + Vector2(0, LEDGE_LEN), 3, true) != Vector2.INF
	for i in LEDGE_LEN + 1:
		if _solid(p + Vector2(0, i)):
			return true
	return false

# Attack pick 0x823380e0..0x82338364 (ticks 5..20, once per walk-anim pass): player in the +-200 box; a = rand(0, 10000) % 3,
# b = rand(0, 10000) % 5; only a == 0 attacks; b picks ONE box, open only on the facing side (+0xf3f8: x from -X (facing < 0) or 0 to
# X (facing > 0) or 0): b 0 x 100, y +-50 -> 4 thrust; b 1 (on the floor) x 100, y -200..100 -> 5 dig; b 2 x 130, y +-100 -> 6 breath;
# b 3 x 70, y +-100 -> 7 guard; b 4 x 170, y +-100 -> 3 leap. Boxes about part 0, target point, same room.
func _facing_box(face: int, x: float, y0: float, y1: float) -> bool:
	return _in_box(-x if face < 0 else 0.0, x if face > 0 else 0.0, y0, y1)

func _pick_attack(face: int) -> bool:
	var pick := forced_pick
	if pick < 0:
		if not _in_box(-200, 200, -200, 200):
			return false
		var a := rng.randi_range(0, 9999) % 3
		var b := rng.randi_range(0, 9999) % 5
		if a != 0:
			return false
		if b == 0 and _facing_box(face, 100, -50, 50): pick = S_THRUST
		elif b == 1 and _on_floor() and _facing_box(face, 100, -200, 100): pick = S_DIG
		elif b == 2 and _facing_box(face, 130, -100, 100): pick = S_BREATH
		elif b == 3 and _facing_box(face, 70, -100, 100): pick = S_GUARD
		elif b == 4 and _facing_box(face, 170, -100, 100): pick = S_JUMP
		else: return false
	forced_pick = -1
	sub = 0
	ramp = 0.0
	ft = 0.0
	state = pick
	return true

func _on_hit_alive() -> void:   # +0x84: only wakes it from state 1
	if state == S_DORMANT:
		_wake()

func _on_death() -> void:   # OnDeath 0x82339770: spray off, state 9, sub 0, +0xf3f4 = 0
	_spray_off()
	vel.x = 0.0
	hit_active = false
	state = S_DEATH
	sub = 0
	timer = 0
	ft = 0.0

func boxes() -> Array:
	return [] if state >= S_DEATH else super.boxes()

func hurt_boxes() -> Array:
	return boxes().slice(0, 1)

func contact_boxes() -> Array:   # 0x8233a008: box 0 is 0x40000009 (contact too); box 1 0x40000001 only while +0xf405
	var bs := boxes()
	return bs.slice(0, 2) if hit_active else bs.slice(0, 1)

# Guard (+0x221): the hit handler 0x82246df0 does no damage: 0x82228d38 mode 2 = GUARD text, guard spark, SE 0x31.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if no_damage and not removed and hp > 0.0:
		_armor_feedback(_refused_hit_point())
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

func _exit_tree() -> void:   # dtor 0x82336dd0 / driver 0x823372e0 (+0x220): the emitter is marked removed
	if spray != null and is_instance_valid(spray):
		spray.queue_free()

func _reset() -> void:
	ramp = 0.0
	sounds.clear()
	sub = 0
	no_damage = false
	dead_flag = false
	pick_latch = false
	se_latch = false
	spr.modulate = Color(1, 1, 1, 1)
	axe_sub = 0
	axe_fade = 0.0
	if axe != null:
		axe.visible = false
		axe.modulate.a = 1.0
	if trail != null:
		trail.hide_trail()
	_spray_off()
	state = S_SETUP
	_init_state()
