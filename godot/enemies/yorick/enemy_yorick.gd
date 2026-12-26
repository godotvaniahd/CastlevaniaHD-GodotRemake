# Yorick ("succ") per docs/enemies/succ.md. Think 0x82356ae0 (state +0xf3a4, sub +0xf414), vt+0x6c 0x82355e58, OnDeath 0x82358428.
# A headless skeleton that chases its own skull: walks to it at 35 px/s; at the skull it tosses it ahead (state 2) or, with a player near,
# kicks it at the player (state 3, 1 in 5) or turns (state 4). Feet-origin canvas frames (body box bottom, INFERRED shift).
class_name EnemyYorick extends EnemyBase
const S_INIT := 0
const S_WALK := 1
const S_TOSS := 2
const S_KICK := 3
const S_TURN := 4
const S_HEADLESS := 6
const S_DEAD := 7

const WALK := 35.0                    # 0x821d8ecc
const REACH := 12.0                   # strict radius around part 0 + PICKUP
const PICKUP := Vector2(0, 20)        # 0x821f8990
const SPAWN_AT := Vector2(-15, 20)    # Init 0x82355b48: the skull's start, for both facings
const NEAR := Vector2(200, 100)       # vt+0xb0 box (0x821d7aa4, 0x821c4464)
const REPICK := 0.5                   # 0x82103838
const TURN_LOCK := 1.0                # 0x82102fdc
const STEP_VY := -200.0               # 0x821c0694
# Skull placement = sprite part 0 (0x822400e0 = the object position = OPD pivot (69, 77) of the body frames, 19 px above our feet anchor at
# canvas y 96) + offset (vt+0x6c 0x82355e58, ppcd 0x823561a4 / 0x823567b8, CONFIRMED 2026-10-30).
const PART0 := Vector2(0, -19)
const TOSS_AT := Vector2(5, 10)       # (dir x 5 (0x821d8700), +10 (0x821f89d0))
const TOSS_V := Vector2(100, -50)     # 0x821c4464, 0x821f8bd0; launch mode 0
const KICK_AT := Vector2(0, 15)       # (0, +15 (0x821f8a70)): no x offset
const KICK_V := Vector2(200, -120)    # 0x821d7aa4, 0x821f98c0; launch mode 1 (harmful)
const HARD_V := Vector2(250, -170)    # state 4 (vt+0x6c 0x82355e58, 0x821c4440, 0x821f9250): launch mode 2
const KICK_TICK := 5                  # SE 0xaa + dust at anim tick > 5; the kick at tick >= 6
const SE_KICK := 0xaa
const SE_DEATH := 0xa8               # OnDeath 0x82358428: 0x82250ad8(0xa8, part 0) once
const FADE := 2.0                     # death: alpha -2 per frame
# State 6 (headless, Think 0x82356ae0 case 6, traced 2026-10-30): entered by vt+0x6c when the skull is gone (destroyed by player hits,
# enemy_yorick_skull.gd); there is no way back (a skull that still exists then is destroyed via its +0x201). sub 0: anim 2 looped, face the
# target (+0x60), hop vy = -1 x 35 x 5 = -175 (0x821f8a50, +0xf418, 0x821f8a10); sub 1: on each landing hop again until 3 more hops, then
# sub 2: anim 0 at x2 speed (vt+0xec(2.0)), walk vx = facing x 35 x 2 = 70 (0x821f8940); a side wall at part 0 + (facing x 25, 0)
# (0x823c2720 < 0, 0x821f89c0) turns it round. No edge check.
const HOP_VY := -175.0
const HOPS := 3
const BLIND_WALK := 70.0
const BLIND_PROBE := 10.0             # 0x821f89d0

var sub := 0
var t := 0.0                          # +0xf440 re-pick timer (counts while he walks)
var lock := 0.0                       # +0xf428: no turn while > 0
var walk_dir := -1                    # +0xf40c
var kicked := false                   # +0xf430
var hops := 0                         # state 6 hop counter +0xf430
var skull: EnemyYorickSkull = null
var alpha := 255.0
var spawn_shot: Callable = Callable()
var death: YorickDeath = null          # the five death parts (+0xf8[0], frame 20)
var _hit_power := 0.0                  # +0x1cc stand-in (as enemy_skeleton.gd)
var _hit_dir := Vector2.ZERO           # +0x1b4 stand-in

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame) on the exe point = part 0
	exe_pt = PART0

func _init_state() -> void:   # Init 0x82355b48: the skull at the spawn point
	origin_shift = Vector2(-69, -96)   # the frame pivot (69, 77) on the exe point PART0, 19 px above the feet
	register_frame_box(0, 3, 3)   # box 0 top / bottom + 3 -> 0x82243b90 (else 0x82243b08(this, 0)); +0x11d = 1 (Init)
	if skull == null or not is_instance_valid(skull):
		skull = EnemyYorickSkull.new()
		skull.position = position + PART0 + SPAWN_AT
		skull.atk = atk
		skull.hit = hit
		if is_solid.is_valid():
			skull.is_solid = is_solid
		if spawn_shot.is_valid():
			spawn_shot.call(skull)
		elif get_parent():
			get_parent().add_child.call_deferred(skull)
	play(0, true)
	state = S_WALK

func _start(anim: int, loop := false) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	spr.stop()
	spr.play(n)

# Kick dust 0x82358960(this, at): one p_com00 smoke object 0x8222dd18 (the Glasya Labolas puff class, GlasyaDeath.puff) with {life frand(0.2, 0.8)
# (0x82103d38, 0x821c497c), start scale frand(0.1, 0.4), end scale frand(0.6, 1.0), colour 0xffffff80, rise frand(5, 10) (0x821d8700, 0x82103b00), type 2}
# at part 0 + (dir x 10, 20) (0x82103b00, 0x821f8990); added to the effect list, so it outlives Yorick and frees itself.
func _kick_dust() -> void:
	var at := position + PART0 + Vector2(facing * 10.0, 20.0)
	var life := rng.randf_range(0.2, 0.8)
	var s0 := rng.randf_range(0.1, 0.4)
	var s1 := rng.randf_range(0.6, 1.0)
	var rise := rng.randf_range(5.0, 10.0)
	var s := FxSprite.spawn(get_parent(), 0x21, at, true)
	if s == null:
		return
	s.life = life
	s.scale = Vector2.ONE * s0
	s.grow = (s1 - s0) / life
	s.alpha = 128.0 / 255.0
	s.fade_out = true
	s.modulate.a = s.alpha
	s.vel = Vector2(0.0, -rise)
	s.z_index = DrawOrder.EFFECT_ORTHO + 1

func _skull_ok() -> bool:
	return skull != null and is_instance_valid(skull) and not skull.dead

func _face(p: Vector2) -> void:
	if p.x != position.x:
		facing = 1 if p.x > position.x else -1

func _player_near() -> bool:
	if target == null:
		return false
	var tp: Vector2 = target.target_point() if target.has_method("target_point") else target.position
	var d := tp - (position + PART0)   # 0x82358150: body centre about part 0, same room
	return absf(d.x) <= NEAR.x and absf(d.y) <= NEAR.y and (hit == null or hit.room_px(tp) == hit.room_px(position + PART0))

func _grounded() -> bool:
	return not exe_terrain.in_air

func _think(dt: float) -> void:
	lock -= dt   # vt+0x6c 0x82355e80, every update
	if _skull_ok() and skull.hit == null and hit != null:   # zone enemies get `hit` after setup()
		skull.hit = hit
	if state < S_HEADLESS and not _skull_ok():   # vt+0x6c: no skull -> headless state 6
		state = S_HEADLESS
		sub = 0
	match state:
		S_INIT:
			walk_dir = -1   # 0x82357d40
			state = S_WALK
		S_WALK:
			_walk(dt)
		S_TOSS:   # vt+0x6c state 2: the skull tossed ahead; Think 0x823575a4 leaves the velocity alone, two updates
			if not kicked:
				kicked = true
				skull.position = position + PART0 + Vector2(TOSS_AT.x * facing, TOSS_AT.y)
				skull.launch(Vector2(TOSS_V.x * facing, TOSS_V.y), EnemyYorickSkull.M_TOSS)
			else:
				state = S_WALK
		S_KICK, S_TURN:
			vel.x = 0.0
			if sub == 0:
				_start(1)
				sub = 1
			elif not kicked and _tick() > KICK_TICK:   # state 3 mode 1 kick, state 4 mode 2 hard kick (vt+0x6c; SE 0xaa + dust 0x82358960)
				kicked = true
				SePlayer.play(SE_KICK, position)
				_kick_dust()
				skull.position = position + PART0 + Vector2(KICK_AT.x * facing, KICK_AT.y)
				if state == S_KICK:
					skull.launch(Vector2(KICK_V.x * facing, KICK_V.y), EnemyYorickSkull.M_KICK)
				else:
					skull.launch(Vector2(HARD_V.x * facing, HARD_V.y), 2)
			elif not spr.is_playing():
				play(0, true)
				walk_dir = 1 if skull.position.x >= position.x else -1   # 0x82357514 / 0x823571bc
				sub = 0
				state = S_WALK
		S_HEADLESS:   # state 6 (see HOP_VY)
			match sub:
				0:
					_start(2, true)
					if target != null:
						_face(target.position)
					vel = Vector2(0, HOP_VY)
					hops = 0
					sub = 1
				1:
					vel.x = 0.0
					if vel.y < 0.0 or not _grounded():   # 0x82240348: still in the air
						pass
					elif hops >= HOPS:
						play(0, true, 2.0)
						sub = 2
					else:
						hops += 1
						vel.y = HOP_VY
				2:
					if is_solid.is_valid() and is_solid.call(position + PART0 + Vector2(facing * BLIND_PROBE, 0)):
						facing = -facing
					vel.x = facing * BLIND_WALK
		S_DEAD:   # Think death branch 0x82357d54: the five parts fall (YorickDeath), alpha -2 per update, then removed
			vel = Vector2.ZERO
			if death == null or not death.step(dt):
				visible = false
				removed = true

# State 1, 0x82357628: always 35 px/s along +0xf40c, also at the skull; a turn needs both timers out.
func _walk(dt: float) -> void:
	var dx := skull.position.x - position.x
	if _grounded() and vel.y >= 0.0 and _step_ahead():
		vel.y = STEP_VY
	if skull.position.distance_squared_to(position + PART0 + PICKUP) < REACH * REACH and _grounded() and t <= 0.0:
		t = REPICK
		lock = TURN_LOCK
		sub = 0
		kicked = false
		if _player_near() and rng.randi_range(0, 2) != 0:
			state = S_KICK if rng.randi_range(0, 4) == 0 else S_TURN
			_face(target.position)
		else:
			state = S_TOSS
		return
	vel.x = walk_dir * WALK
	if spr.animation != &"a000":
		play(0, true)
	if lock <= 0.0 and dx * vel.x < 0.0:   # walking away from it
		if t <= 0.0:
			walk_dir = 1 if dx >= 0.0 else -1
		lock = TURN_LOCK
	facing = 1 if vel.x > 0.0 else -1   # 0x82242960
	t -= dt
	lock -= dt   # a second time in this state

# 0x82359460: a solid cell (type 1..3) 10 px ahead at part 0 + 15 with an empty one at + 5; not from a slope cell (0x41..0xc5) underfoot.
func _step_ahead() -> bool:
	if hit == null:
		return false
	var p := position + PART0
	var x := int(p.x + 10.0 * facing)
	var low := hit.tile_px(x, int(p.y + 15.0))
	if low < 1 or low > 3:
		return false
	var own := hit.tile_px(int(p.x), int(p.y + 16.0))
	return (own < 0x41 or own > 0xc5) and hit.tile_px(x, int(p.y + 5.0)) == 0

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	_hit_power = maxf(power, 0.0)
	_hit_dir = Vector2(1.0 if target == null or position.x >= target.position.x else -1.0, 0.0)
	if target != null and is_instance_valid(target) and target.position != position:
		_hit_dir = (position - target.position).normalized()
	return super(power, flags, dragon_helm, berserker)

func _on_death() -> void:   # OnDeath 0x82358428
	state = S_DEAD
	vel = Vector2.ZERO
	spr.visible = false   # body sprite vt+0x20(0), frame 20 parts shown
	if death != null and is_instance_valid(death):
		death.queue_free()
	death = YorickDeath.make(self, facing != art_dir, PART0, _hit_dir, _hit_power)
	SePlayer.play(SE_DEATH, position + PART0)
	if _skull_ok():
		skull.dead = true
		skull.queue_free()

func _reset() -> void:
	if death != null and is_instance_valid(death):
		death.queue_free()
	death = null
	spr.visible = true
	modulate.a = 1.0
	alpha = 255.0
	position = spawn_pos
	_init_state()
