# LastBomb: Menace's floating mouths (docs/enemies/LastBomb.md, RE complete 2026-11-12; build 2026-11-12). Class vtable 0x821e31d8; Think 0x822d7050 with the
# states below (exe state numbers). Not placed by any set.dat: Menace creates 5 of them (0x8229ddb0 -> spawner 0x8224c478 "LastBomb") at (-100, -100) and launches
# one with 0x8229fdb0 -> 0x822d7eb0. The base Load takes Menace's sprite set (p_last.opd); there is no EnemyParam record "LastBomb": no stat setup, no drops,
# no bestiary count (ATK / DEF 0, max HP set by Menace: 1, Hard 20).
# Units: px, px/s, dt in seconds; "per update" factors (0.95 / 0.96 / 0.9, the scale step 0.06 x timer, the turn rate 0.06) are per physics step as in the exe.
class_name EnemyLastBomb extends EnemyBase

const S_INIT := 0         # case 0 (reset, then state 1)
const S_READY := 1        # in its slot, waiting for the launch (case 1: HP = max HP)
const S_APPEAR := 2       # swell (the launch 0x822d7eb0 sets it)
const S_OPEN := 3         # mouth opens
const S_CHASE := 4        # boxes registered in states 4..9 (0x822d81b8)
const S_TURN := 5
const S_HOVER := 6
const S_SWOOP_START := 7
const S_SWOOP := 8
const S_BRAKE := 9
const S_DYING := 10       # Kill 0x822d6be8 and OnDeath 0x822d8018 set it
const S_FADE := 12        # case 0xc, then state 0 again (the object is reused)

const ANIM_BOM := 5            # OPD anim "bom" (frame 37); Load 0x822d6df8 plays it
const ANIM_OPEN := 6           # "bom:open" (frames 37, 38, 39), 33 ticks
const ANIM_FLY := 7            # "bom:fly" (39, 40), 11 ticks
const ANIM_TURN := 8           # "bom:turn" (39, 41, 42), 45 ticks; frame 43 "bom:hahen" is in no anim
const HP_NORMAL := 1.0         # Menace 0x8229ddb0: bomb +0x9c = 1.0 (20.0 when the save flag +0xfc4 is set)
const HP_HARD := 20.0
const BOX_HALF := 10.0         # 0x822d81b8: quad centre +-10 (0x821f89d0), flags 0x40020009
const BOX_FLAGS := 0x40020009
const SE_LAUNCH := 0x160       # played by Menace at launch (0x8229fdb0 -> 0x822aafc8), not by the bomb
const SE_FIRE_OUT := 0xab      # SE_EN_FIRE_OUT: every 7th frame of the fade (case 0xc)
const HOME_POINT := Vector2(-100, -100)   # Menace's spawn point
const TURN_SNAP := 512.0       # 0x8224ee38 rate in state 4: larger than any difference = the heading snaps to the angle to the target
const SWOOP_TURN := 0.06       # state 8 turn rate (rad per update)
const SPEED_CAP := 50.0
const SPEED_CAP_HARD := 75.0
const SPEED_SWOOP_CAP := 250.0
const ACCEL := 400.0
const FIRE_BURST := [20.0, 0.8, 40]    # 0x822d8398: radius, duration, objects
const SMOKE_BURST := [20.0, 1.2, 20]

var slot := 0                  # +0xf3f8: Menace's slot index (written at launch)
var power := 0                 # +0xf3f0 = int(Menace +0xa8 x 0.75): the box power (0x823c4c40 power arg), NOT a scale
var rehit := 1.0               # +0xf3f4 = Menace +0x208 (1.0 for every enemy): the box re-hit time
var scale_k := 0.0             # +0xf3cc: part scale (vt+0x50), 0 in state 0 / at launch, ramped to 1 in state 2
var t := 0.0                   # +0xf3e0 timer (seconds, or ticks in the states that add dt x 60)
var speed_k := 1.0             # +0xf3e8 = rand(90, 110) x 0.01
var target_pt := Vector2.ZERO  # +0xf3b4 / +0xf3b8 (aux update 0x822d6fb0 from 0x8224f358)
var swoop_pt := Vector2.ZERO   # +0xf3bc / +0xf3c0 (frozen in state 7)
var heading := 0.0             # +0xf3d0
var spd := 0.0                 # +0xf3d8
var death_flag := false        # +0xf3fc byte: Menace's death sets it; the aux update turns it into the fade
var gone := false              # +0x1d2 as the exe uses it for this class: no boxes (set by the aux update, cleared at launch); the base `removed` stays false (it would stop Think)
var flip := 0                  # part vt+0x70: 0 = as drawn (faces left), 2 = mirrored; toggled only by state 5, persists across reuse
var tint := Color.WHITE        # part vt+0x8c colour
var part_scale := 0.0          # part vt+0x50 as last set (state 0: 0, launch: 0, state 2: the value before its step)
var se_log: Array = []         # tests: SE ids played by the bomb
var bursts := 0                # tests: death burst pairs started
var _atick := 0.0              # anim time in ticks of the current anim (the part's advance result +0x4a)
var _adv := true               # part +0x4a: false on the update the anim reaches its end / loop point

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	# No EnemyParam record "LastBomb" (0x8224c478): HP / ATK / DEF / drops stay 0 from the ctor; Menace writes max HP right after creating it.
	stats = {}
	atk = 0.0
	def = 0.0
	base_atk = 0.0
	base_def = 0.0
	max_hp = HP_HARD if is_hard else HP_NORMAL
	hp = max_hp
	z_index = DrawOrder.FRONT   # Init 0x822d6ea8: draw layer 5
	_load()
	visible = false   # nothing is shown before the first launch (+0x15; scale 0 at (-100, -100))
	_apply_look()

func _load() -> void:   # vt+0x08 0x822d6df8
	play(ANIM_BOM, true)   # 0x8225cec0(part 0, anim 5, loop 1, force 0, speed 1)
	set_part_speed(1.0)
	atk *= 0.5   # +0xa8 *= 0.5 (0 x 0.5)
	def = 0.0    # +0xb0 = 0

func _init_state() -> void:   # vt+0x68 0x822d6ea8: draw layer 5 (setup), no floor drop, no facing, no gravity
	state = S_INIT

func _place_sprite() -> void:   # part vt+0x70: flip 2 = mirrored about the object point (frames 37..42 are centred on it)
	if spr == null or spr.sprite_frames == null or not sf.get_meta("offsets").has(spr.animation):
		return
	if spr.frame >= sf.get_meta("offsets")[spr.animation].size():
		return
	var o: Vector2 = sf.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o, flip == 2, 0.0)

func _apply_look() -> void:   # part scale / colour -> the node
	var k := maxf(part_scale, 0.001)   # scale 0 is hidden by the exe; a zero scale is not drawable in Godot
	scale = Vector2(k, k)
	spr.modulate = tint

func _anim_ticks(n: String) -> float:   # length of the anim in 60 Hz ticks
	var total := 0.0
	var spd_a := maxf(sf.get_animation_speed(n), 0.001)
	for k in sf.get_frame_count(n):
		total += roundf(sf.get_frame_duration(n, k) * 60.0 / spd_a)
	return maxf(total - 1.0, 1.0)   # 0x823d3330

func _play(anim: int) -> void:   # 0x8225cec0(0, part0, anim, loop 1, force 0, speed 1): restarts unless the same anim is running
	var n := "a%03d" % anim
	if spr.animation != n:
		_atick = 0.0
	play(anim, true)

func _step_anim(dt: float) -> void:   # the part update 0x8225c688: +0x4a = 0 on the update the anim reaches its loop point
	_adv = true
	var n := String(spr.animation)
	_atick += spr.speed_scale * dt * 60.0
	var total := _anim_ticks(n)
	if _atick >= total:
		_atick = fmod(_atick, total)
		_adv = false

# Menace's launch call 0x8229fdb0 -> 0x822d7eb0(bomb, point, Menace +0x2c); does nothing unless the bomb is in state 1. Returns true when launched.
func launch(point: Vector2, p_target: Node2D) -> bool:
	if state != S_READY:
		return false
	hp = max_hp          # param_1[0x26] = param_1[0x27]
	scale_k = 0.0        # +0xf3cc = 0
	part_scale = 0.0     # part vt+0x50(0)
	t = 0.0
	set_part_speed(1.0)   # part vt+0xec(1.0)
	visible = true       # +0x15 = 1
	spr.visible = true   # part vt+0x20(1)
	position = point     # +0x58 / +0x5c
	gone = false         # +0x1d2 = 0
	target = p_target    # +0xf3a8 = Menace +0x2c
	state = S_APPEAR
	tint = Color.WHITE   # part vt+0x8c(0xffffffff)
	_apply_look()
	return true          # the velocity is not reset: it keeps the state-0 value

func _aux_update() -> void:   # vt+0x6c 0x822d6fb0
	if target != null and is_instance_valid(target):
		target_pt = target.target_point() if target.has_method("target_point") else target.position   # 0x8224f358: the player's body middle
	if death_flag and not gone:
		gone = true       # +0x1d2 = 1, then state 0xc (the fade without the bursts)
		state = S_FADE

func _ang(p: Vector2) -> float:   # 0x822d8080: angle of (p - object point), screen space
	var d := p - position
	return atan2(d.y, d.x)

func _turn(cur: float, goal: float, rate: float) -> float:   # 0x8224ee38
	var diff := goal - cur
	if absf(diff) <= PI:
		return goal if absf(diff) < rate else cur + (rate if diff > 0.0 else -rate)
	return goal if TAU - absf(diff) < rate else cur - (rate if diff > 0.0 else -rate)

func _behind() -> bool:   # the target is behind: flip 0 (faces left) and T.x > x, or flip 2 (faces right) and x > T.x
	return (flip == 0 and target_pt.x > position.x) or (flip == 2 and position.x > target_pt.x)

func _think(dt: float) -> void:   # vt+0x70 0x822d7050: switch on state
	_aux_update()
	_step_anim(dt)
	match state:
		S_INIT: _s0_init()
		S_READY: _s1_ready()
		S_APPEAR: _s2_appear(dt)
		S_OPEN: _s3_open(dt)
		S_CHASE: _s4_chase(dt)
		S_TURN: _s5_turn(dt)
		S_HOVER: _s6_hover(dt)
		S_SWOOP_START: _s7_swoop_start()
		S_SWOOP: _s8_swoop(dt)
		S_BRAKE: _s9_brake(dt)
		S_DYING: _s10_dying()
		S_FADE: _s12_fade(dt)
	_apply_look()

func _s0_init() -> void:   # case 0 (reset)
	scale_k = 0.0
	part_scale = 0.0
	t = 0.0
	vel = Vector2(rng.randf_range(10.0, 20.0), rng.randf_range(10.0, 20.0))   # two rolls, x first
	speed_k = float(rng.randi_range(90, 109)) * 0.01   # rand(90, 110) x 0.01, b exclusive
	state = S_READY

func _s1_ready() -> void:   # case 1: HP = max HP (the base Move keeps integrating the state-0 velocity)
	hp = max_hp

func _s2_appear(dt: float) -> void:   # case 2: swell
	t += dt
	part_scale = scale_k   # the part gets the value from before this update's step
	if scale_k >= 1.0:
		scale_k = 1.0
	else:
		scale_k += t * 0.06   # per update
	vel *= 0.95
	if scale_k < 1.0 or t <= 1.0:
		return
	_play(ANIM_OPEN)
	t = 0.0
	state = S_OPEN

func _s3_open(dt: float) -> void:   # case 3: mouth opens (anim 6 lasts 33 ticks, left after 20)
	vel *= 0.95
	t += dt * 60.0
	if not _adv or t <= 19.0:
		return
	_play(ANIM_FLY)
	heading = _ang(target_pt)
	t = 0.0
	spd = 5.0
	state = S_CHASE

func _steer(dt: float) -> void:   # state 4 steer: speed up to the cap, home straight on the target
	var cap := SPEED_CAP_HARD if hard else SPEED_CAP
	if spd < cap:
		spd += dt * ACCEL
	t += dt
	heading = _turn(heading, _ang(target_pt), TURN_SNAP)
	vel = Vector2(cos(heading), sin(heading)) * spd

func _s4_chase(dt: float) -> void:   # case 4
	var d := position.distance_to(target_pt)
	if d < speed_k * 150.0 and spd >= 50.0:
		state = S_HOVER
		return
	if not _adv:   # the loop-point update of the fly anim steers without the turn test
		_steer(dt)
	elif _behind():
		_play(ANIM_TURN)
		t = 0.0
		state = S_TURN
	else:
		_steer(dt)

func _s5_turn(dt: float) -> void:   # case 5
	vel *= 0.9 if hard else 0.95
	t += dt * 60.0
	if not _adv or t <= 30.0:
		return
	_play(ANIM_FLY)
	flip = 2 if flip == 0 else 0   # part vt+0x70
	_place_sprite()
	heading = _ang(target_pt)
	t = 0.0
	spd = 5.0
	state = S_CHASE

func _s6_hover(dt: float) -> void:   # case 6
	if _behind():
		_play(ANIM_TURN)
		t = 0.0
		state = S_TURN
		return
	vel *= 0.9 if hard else 0.95
	t += dt * 60.0
	if t > float(rng.randi_range(0, 199)) * 0.1 + (20.0 if hard else 60.0):   # the rand is rolled again every update
		t = 0.0
		state = S_SWOOP_START

func _s7_swoop_start() -> void:   # case 7 (one update)
	state = S_SWOOP
	heading = _ang(target_pt) + PI / 2.0   # 0x828f6548: clockwise on screen
	t = 0.0
	swoop_pt = target_pt
	spd = 50.0

func _s8_swoop(dt: float) -> void:   # case 8
	t += dt
	if spd < SPEED_SWOOP_CAP:
		spd += dt * ACCEL
	heading = _turn(heading, _ang(swoop_pt), SWOOP_TURN)
	vel = Vector2(cos(heading), sin(heading)) * spd
	if position.distance_to(swoop_pt) < 60.0 or t > 1.0:
		t = 0.0
		state = S_BRAKE

func _s9_brake(dt: float) -> void:   # case 9
	t += dt * 60.0
	vel *= 0.96
	if t <= (150.0 if hard else speed_k * 150.0):
		return
	if position.distance_to(target_pt) < 150.0:
		t = 0.0
		state = S_HOVER
	else:
		heading = _ang(target_pt)
		t = 0.0
		spd = 5.0
		state = S_CHASE

func _s10_dying() -> void:   # case 10 (one update): bursts at the object point, then the fade
	state = S_FADE
	t = 0.0
	_play(ANIM_FLY)   # not forced: a running fly anim continues
	_death_bursts(position)

func _s12_fade(dt: float) -> void:   # case 0xc
	if int(t * 0.5) % 7 == 0:
		_se(SE_FIRE_OUT, Vector2(int(position.x), int(position.y)))   # 0x82250ad8
	t += dt * 120.0
	vel = Vector2.ZERO
	set_part_speed(2.0)   # vt+0xec(2.0)
	if 255.0 - t > 0.0:
		var c := maxf(255.0 - 2.0 * t, 0.0) / 255.0
		tint = Color(c, c, c, (255.0 - t) / 255.0)   # R = G = B = max(255 - 2t, 0), A = 255 - t
	else:
		spr.visible = false   # vt+0x20(0)
		state = S_INIT        # reset, then idle in state 1: the object is reused

func _se(id: int, at: Vector2) -> void:
	se_log.append(id)
	SePlayer.play(id, at)

# 0x822d8398(this, point): a fire burst (emitter 0x821e0810 radius 20, 0.8 s, 40 objects of factory 0x8222e170 = p_com00 fire anims 6..9 once) and a smoke burst
# (emitter 0x82228780 radius 20, 1.2 s, 20 objects of factory 0x822d85a0 = ani_smoke02 with palette row 2). They free themselves; they do not follow the bomb.
func _death_bursts(p: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	bursts += 1
	FxBurst.start(par, p, FIRE_BURST[0], FIRE_BURST[1], FIRE_BURST[2], func(at: Vector2) -> void: FxSprite.spawn(par, 6 + rng.randi_range(0, 3), at))
	FxBurst.start(par, p, SMOKE_BURST[0], SMOKE_BURST[1], SMOKE_BURST[2], func(at: Vector2) -> void: _smoke_puff(par, at))

# 0x822d85a0: the Moldy Corpse cap smoke (MoldPart.smoke_puff, byte for byte) plus the effect's palette row 2 (renderer +0x54 = 2).
func _smoke_puff(par: Node, at: Vector2) -> void:
	var s := MoldPart.smoke_puff(par, at)
	if s != null and s.material is ShaderMaterial:
		var m := (s.material as ShaderMaterial).duplicate() as ShaderMaterial
		m.set_shader_parameter("palette_offset", 2)
		m.set_shader_parameter("shift_all", true)
		s.material = m

func _on_death() -> void:   # vt+0x88 0x822d8018 (after the base 0x82247990): state 10 unless +0xf3fc is set
	if not death_flag:
		state = S_DYING

func kill() -> void:   # vt+0x5c Kill 0x822d6be8 (Menace's destructor) and the hit path's death (vt+0x98 -> OnDeath): state 10; no drops / died signal (no EnemyParam record)
	hp = 0.0
	# A copy may first learn of the death during fade or reset. Keep the received state.
	if not puppet:
		state = S_DYING

# vt+0x9c 0x822d81b8: one 20 x 20 box (flags 0x40020009) centred on the bomb, in states 4..9 only and never while +0x1d2 is set
func boxes() -> Array:
	if state < S_CHASE or state > S_BRAKE or gone or not visible:
		return []
	return [Rect2(position - Vector2(BOX_HALF, BOX_HALF), Vector2(BOX_HALF, BOX_HALF) * 2.0)]

# The box power is the int Menace gave the bomb (+0xf3f0), not the bomb's own ATK (0).
func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags := BOX_FLAGS) -> float:
	if hp <= 0.0 or not visible or not HitCheck.any(contact_shapes(), player_rect):
		return 0.0
	return CvDamage.enemy_hits_player(float(power), flags, player_def, player_mnd, player_max_hp, p_resist)

# ---- online copy (M5/34): Menace's AI launches the bombs on the host; a copy takes state / anim / visible from the snapshot and these fields (part scale, mirror,
# tint, no-box flag, box power: all set by the host's think only). Layout INFERRED, ours (exe layout M5/30). The death bursts are local effects: the copy starts them
# when it sees the kill (the host's think does the same in state 10).
var _p_bursted := false

func net_extra() -> Array:
	return [part_scale, flip, tint.to_rgba32(), gone, power]

func net_apply_extra(a: Array) -> void:
	part_scale = float(a[0])
	flip = int(a[1])
	tint = Color.hex(int(a[2]))
	gone = bool(a[3])
	power = int(a[4])
	_apply_look()
	_place_sprite()

var _p_fade_t := -1.0   # copy: the fade's own clock (60 Hz ticks) while the host's state is S_FADE; -1 = not fading

func _puppet_step(dt: float) -> void:
	var start: bool = _net_dead and not _p_bursted
	_p_bursted = _net_dead
	if start:
		_death_bursts(position)
	_puppet_fade_se(dt)

# The fade SE (0xab, every 7th frame of state 0xc, 19 times) on a copy: the host's think plays it at the bomb; the copy runs the same schedule from its own clock
# while the snapshot says S_FADE (INFERRED, ours: the exe's online sound rule is M5/30; the other enemy sounds on copies also play locally).
func _puppet_fade_se(dt: float) -> void:
	if state != S_FADE:
		_p_fade_t = -1.0
		return
	if _p_fade_t < 0.0:
		_p_fade_t = 0.0
	if int(_p_fade_t * 0.5) % 7 == 0 and _p_fade_t < 255.0:
		_se(SE_FIRE_OUT, Vector2(int(position.x), int(position.y)))
	_p_fade_t += dt * 120.0
