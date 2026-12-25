# Witch ("majo") per docs/enemies/majo.md. Think 0x822e7fd0: a requested state +0xf3a8 is applied by 0x822e8028, then 0x822e8900 runs it.
# Floats in place; every 1 s, when a player is within 320 px, flies to a point beside them (accelerating 80 -> 120 px/s, braking inside
# 24 px) and, in about half the cases, casts Charlotte's Energy Flow orb at them. After she is hurt she may drop Charlotte's Heal zone
# on the floor below instead.
class_name EnemyWitch extends EnemyBase

const S_IDLE := 0
const S_MOVE := 1        # fly to the point, then idle
const S_HEAL := 2
const S_CAST := 3        # fly to the point, then cast
const S_DEATH := 4
const S_GONE := 5

const TICK := 1.0              # 0x82102fdc
const AWARE_DIST := 320.0      # 0x821db778
const V0 := 80.0               # 0x821d64d0: start speed and acceleration
const VMAX := 120.0            # 0x821c3110
const BRAKE := 120.0           # 0x828f67c4
const ARRIVE := 24.0           # 0x821cba90
const CHARGE := 1.4            # 0x821c4a98: the cast anim holds its first frame
const CAST_FRAME := 19         # 0x13: the orb leaves on this OPD frame
const HEAL_WAIT := 2.0         # 0x821d8f38
const FLOOR_STEP := 7.0        # 0x821d87bc
const FLOOR_MAX := 200.0       # 0x821d7aa4
const SE_DEATH := 0x7c
const SE_SLIDE := 0xaf         # death slide, every frand(0.5, 1) s
const DEATH_MAX := 10.0        # 0x82103b00: death clock limit -> state 5
const TRAIL_DT := 0.1          # 0x821037d8: broom sparkle interval
const DEATH_G := 600.0        # 0x821c6d4c, plus 0.4 T^2 per frame (0x821c497c 0.8 x 0.5)
const HEAL_AMOUNT := 30.0      # Load 0x82506480: power -30 for an owner that is not a player ([0x821d49a4], CONFIRMED)

var sub := 0                   # +0xf3ac
var tick_t := TICK             # +0xf3d8
var aware := false             # +0xf3b0
var want_heal := false         # +0xf3ec: set by vt+0x84 when a hit did damage
var goal := Vector2.ZERO       # +0xf3c0
var heading := Vector2.ZERO    # +0xf3c8
var speed := 0.0               # +0xf3d4
var t := 0.0                   # +0xf3dc
var casts := 0
var heals := 0
var spawn_shot: Callable = Callable()
var players_fn: Callable = Callable()   # targets of the orb (players); default [target]
var enemies_fn: Callable = Callable()   # what the heal zone heals; default [self]
var sounds: Array = []
var on_se: Callable = Callable()
var tp := Vector2.ZERO         # +0xf3b8: the target point (+0x60, the player's body centre) copied by the aware check
var death_t := 0.0             # +0xf3d0
var trail_t := 0.0             # +0xf3e0
var sparkles := 0
var slide_se_t := 0.0          # +0xf3e4
var smokes := 0

# Init 0x822e7df0: anim 0; part vt+0x78 = per-instance draw depth (u16 +6) x c + 0x82920298 (not applied); part vt+0xb0(5) = render layer 5
# (SRN2D_FRONT), in front of the players. Set here, after EnemyBase.setup, which resets z_index to the enemy band.
func _init_state() -> void:
	z_index = DrawOrder.FRONT
	facing = -1   # Init 0x822e7df0 writes no facing: the part flags stay at the ctor default 0 (art faces left) whatever the set.dat flip is; only the turn block of 0x822e8028 changes it
	_enter(S_IDLE)

# The exe mirrors the sprite and boxes about the part point = the OPD frame pivot (every p_majo frame pivot is (0, 0)), not the body box
# centre (base 0x82245af8 draws each box at the part point + frame box, unmirrored; the mirror is the part point). Same as axe_am.
func _pivot_x() -> float:
	return 0.0

func _cue(name: String) -> void:
	sounds.append(name)
	SePlayer.play_cue(name, position)   # cues by name; on_se only carries numeric ids

func _se(id: int) -> void:
	sounds.append(id)
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

func _enter(s: int) -> void:   # 0x822e8028
	state = s
	sub = 0
	t = 0.0
	match s:
		S_IDLE:
			tick_t = TICK
			vel = Vector2.ZERO
			speed = 0.0
			play(0, true)
		S_HEAL:
			vel = Vector2.ZERO
			speed = 0.0
			play(0, true)
		S_MOVE, S_CAST:
			_pick_goal()
		S_DEATH:   # p_com00 smoke burst at part 0 (0x8222dd18), VX_MAJO_OUT, SE 0x7c; heading = (facing, 0)
			_cue("VX_MAJO_OUT")
			_se(SE_DEATH)
			_smoke(position, 1.1, 1.5, 1.5, 2.0)
			vel = Vector2.ZERO
			heading = Vector2(facing, 0.0)
			speed = 0.0
			death_t = 0.0
			play(3, false)

# Goal = the target point +0xf3b8 (copied by the last aware check, the same frame) + (s x (48 + frand(-24, 12)), -(24 + frand(-12, 24))),
# s = -1 when she is right of it (0x822e8028 listing:
# she crosses over). The heading is normalize(goal - body) taken once here. She faces left when she is right of the player and right
# otherwise (not the goal side; a tie faces right); she turns first (anim 2) when that differs from her facing.
func _pick_goal() -> void:
	var s := -1.0 if position.x - tp.x > 0.0 else 1.0
	goal = tp + Vector2(s * (48.0 + rng.randf_range(-24.0, 12.0)), -(24.0 + rng.randf_range(-12.0, 24.0)))
	heading = (goal - position).normalized()
	speed = 0.0
	var want := -1 if position.x - tp.x > 0.0 else 1
	if want != facing:
		facing = want
		play(2, false)   # turn
		sub = 2
	else:
		sub = 3

# 0x822e98e8: the target point +0x60 (the player's body centre, not the feet) is copied to +0xf3b8; aware when it is not (0, 0) (a lane
# > 1e-5) and within 320 px (Euclid 0x822e7968) of part 0 (= the position). No room test.
func _update_aware() -> void:
	aware = false
	if target == null:
		return
	tp = target.target_point() if target.has_method("target_point") else target.position
	if tp.x <= 0.00001 and tp.y <= 0.00001:
		return
	aware = position.distance_to(tp) < AWARE_DIST

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	match state:
		S_IDLE:
			tick_t -= dt
			if tick_t < 0.0:
				_decide()
		S_HEAL:
			_heal(dt)
		S_MOVE, S_CAST:
			_fly(dt)
		S_DEATH:
			_death(dt)
	if state < S_DEATH:
		vel = heading * speed   # every frame: v = heading x speed
	_trail(dt)

# 0x822e8900 tail: while the anim (+0xf3b4) is not 2 or 3, a broom sparkle (EnemyWitchSparkle) every 0.1 s (+0xf3e0) behind her.
func _trail(dt: float) -> void:
	if spr.animation == "a002" or spr.animation == "a003":
		return
	trail_t += dt
	if trail_t <= TRAIL_DT:
		return
	trail_t = 0.0
	var ox := -float(facing) * (rng.randf_range(0.0, 8.0) + 16.0)
	var oy := rng.randf_range(-4.0, 8.0) - 12.0
	_add(EnemyWitchSparkle.make(position + Vector2(ox, oy), vel, rng))
	sparkles += 1

func _decide() -> void:   # 0x822e8d90
	tick_t = TICK
	var r := rng.randi_range(-10, 9)   # the exe's rand(-10, 10) excludes 10
	if want_heal:
		if r < 1:
			tick_t *= 0.5
			want_heal = false
		else:
			_enter(S_HEAL)
		return
	_update_aware()
	if not aware:
		return
	_enter(S_MOVE if r < 1 else S_CAST)

func _heal(dt: float) -> void:   # 0x822e8c18: the floor below, 7 px steps, within 200 px
	match sub:
		0:
			var d := 0.0
			while d <= FLOOR_MAX:   # the exe probes 0, 7, ..., 196 and gives up when the offset after a step exceeds 200 (last probe d = 196)
				var lift := 0
				if hit != null:   # 0x823c2d80: a negative lift inside a floor cell lifts the point to the surface (found when != 0)
					lift = hit.floor_ofs(int(position.x), int(position.y + d), false, true)
				if (hit != null and lift != 0) or (hit == null and _solid(position + Vector2(0, d))):
					var pt := position + Vector2(0, d + FLOOR_STEP + float(lift))   # the exe does y += 7 before the probe result counts, then adds the lift (0x822e8c18)
					var h := CharlotteHeal.new()
					CharlotteBound.tag(h, self, 1863)   # BS-C2: Heal
					h.setup_spell(-HEAL_AMOUNT, pt, false)   # an enemy owner: no +30 player offset (heal load 0x82506480)
					h.on_zone = _heal_zone.bind({})   # its own once-per-target list
					_add(h)
					heals += 1
					_cue("VX_MAJO_TAME")
					sub = 1
					return
				d += FLOOR_STEP
			_enter(S_IDLE)
		1:
			t += dt
			if t >= HEAL_WAIT:
				_enter(S_IDLE)

## One frame of the zone's hold (its regions exist in state 1 only): every enemy in it gains 30 HP once, no DEF, x 2 when petrified, and so does this console's player
## (0x80000004 and 0x40000004 copies; re-hit 92 f is longer than the hold).
func _heal_zone(z: CharlotteHeal, healed: Dictionary) -> void:
	var zone := z.zone()
	for e in _heal_targets():
		if not is_instance_valid(e) or e.removed or e.hp <= 0.0 or healed.has(e) or HitCheck.first(e.hurt_boxes(), zone) == null:
			continue
		healed[e] = true
		var a := HEAL_AMOUNT * (2.0 if e.petrified else 1.0)
		e.hp = minf(e.hp + a, e.max_hp)
		DamageNumber.spawn_hit(z.get_parent(), (HitCheck.first(e.hurt_boxes(), zone) as Rect2).get_center(), int(a), DamageNumber.ROW_HEAL, 1.0)
		e.heal_look()
	var p: Node = target
	if get_parent() is StageObjects and (get_parent() as StageObjects).local_player() != null:
		p = (get_parent() as StageObjects).local_player()
	if p is Player and not p.dead and not healed.has(p) and HitCheck.overlap(p.body_rect(), zone):
		healed[p] = true
		p.hp = minf(p.hp + HEAL_AMOUNT, p.max_hp)
		DamageNumber.spawn_player(p, int(HEAL_AMOUNT), DamageNumber.ROW_HEAL)

func _heal_targets() -> Array:
	var list: Array = [self]
	if enemies_fn.is_valid():
		list = enemies_fn.call()
	elif get_parent() != null and get_parent().has_method("all_enemies"):   # StageObjects: every live enemy
		list = get_parent().all_enemies()
	return list

func _fly(dt: float) -> void:   # 0x822e8e78
	match sub:
		2:
			if anim_finished():
				play(0, true)
				sub = 3
		3, 4:   # state 3 sets the start speed and falls into 4 in the same frame; the heading stays the one taken at the pick
			if sub == 3:
				speed = V0
			speed = minf(speed + V0 * dt, VMAX)
			sub = 4
			if position.distance_to(goal) >= ARRIVE:
				return
			sub = 5
			_brake(dt)
		5:
			_brake(dt)
		6:
			t += dt
			if t >= CHARGE:
				spr.play()
				sub = 7
		7:
			if sf.get_meta("steps")[spr.animation][spr.frame] == CAST_FRAME:
				_cast()
				sub = 8
		8:
			if anim_finished():
				_enter(S_IDLE)

func _brake(dt: float) -> void:
	speed -= BRAKE * dt
	if speed <= 0.0:
		speed = 0.0
		if state == S_MOVE:
			_enter(S_IDLE)
		else:
			sub = 6
			t = 0.0
			play(1, false)
			spr.pause()   # sprite +0x4c = 0: the cast anim holds its first frame
			_cue("VX_MAJO_TAME")

func _cast() -> void:   # vt+0x6c +0xf3f9: Charlotte's Energy Flow 0x82507830(8, 0x14) from the body
	var me := self
	var tf := func() -> Array:
		if me.players_fn.is_valid():
			return me.players_fn.call()
		return [me.target] if me.target != null else []
	var o := EnemyEnergyFlow.make_enemy(facing, atk, position, tf)
	CharlotteBound.tag(o, self)   # BS-C2: Energy Flow 1881
	casts += 1
	_add(o)

func _add(n: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent():
		get_parent().add_child(n)

func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

# p_com00 smoke 0x8222dd18 (ani_smoke02): life frand(0.1, 1.2), scales frand(s0) / frand(s1), colour -1 (alpha byte 0xff), rise
# frand(0, 10), type 2 (0x822e8028). Frees itself; outlives the owner.
func _smoke(at: Vector2, s0_lo: float, s0_hi: float, s1_lo: float, s1_hi: float) -> void:
	if FxSprite.smoke(_fx_parent(), at, rng.randf_range(0.1, 1.2), rng.randf_range(s0_lo, s0_hi), rng.randf_range(s1_lo, s1_hi), rng.randf_range(0.0, 10.0), 255) != null:
		smokes += 1

func _on_hit_alive() -> void:   # vt+0x84 0x822e9878: a damaging hit asks for a heal
	want_heal = true

# 0x822e9158 (state 4): death clock +0xf3d0; past 10 s -> state 5. Sub 9 falls: vy += 600 dt + 0.4 T^2 per frame (T = +0xf3dc; the
# +0xe8 gravity scale is 1); the floor probe 0x823c2d80 at part 0 (= the position: the majo frames are drawn around
# the feet, no pivot) -> sub 10: snapped onto the floor, speed 80, slides along it in the heading set at entry (her facing) with SE 0xaf
# every frand(0.5, 1) s; no floor under her -> sub 9 again (T = 0, vy = 0); a wall 8 px ahead at y - 8 (0x823c2468 / 0x823c2720) ->
# state 5. The slide speed uses the raw slope bits at part 0 before the floor snap.
func _death(dt: float) -> void:
	death_t += dt
	t += dt
	if death_t > DEATH_MAX:
		_vanish()
		return
	if sub == 0:
		vel.x = 0.0
		vel.y += DEATH_G * dt + 0.4 * t * t
		if not is_solid.is_valid() or _solid(position + Vector2(0, vel.y * dt + 1.0)):
			if is_solid.is_valid():
				position.y = BodyProbe.drop_to_floor(_solid, position + Vector2(0, -4.0), 16, 16)
			speed = V0
			vel = Vector2(heading.x * speed, 2.0)   # sub 10 entry: vy = 2.0, stays 2 while sliding (0x822e9158)
			slide_se_t = rng.randf_range(0.5, 1.0)
			sub = 1
			if not is_solid.is_valid():
				_vanish()   # no stage: nothing to slide on
		return
	var tile: int = hit.type_at(int(position.x) >> 4, int(position.y) >> 4) if hit != null else 0
	vel = Vector2(heading.x * speed * (0.7 if tile & 0xc0 else 1.0), 2.0)
	if not BodyProbe.on_floor(_solid, position):
		sub = 0
		t = 0.0
		vel = Vector2.ZERO
		return
	position.y = BodyProbe.drop_to_floor(_solid, position, 2)   # the exe re-snaps part 0 to the floor surface every frame (0x823c2d80), so the vy 2 never sinks her past the surface row
	slide_se_t -= dt
	if slide_se_t < 0.0:
		slide_se_t = rng.randf_range(0.5, 1.0)
		_se(SE_SLIDE)
	if _solid(position + Vector2(8.0 * signf(heading.x), -8.0)):
		_vanish()

# State 5 (0x822e8028): a p_com00 smoke burst at part 0 - (12, 12) (0x8222dd18) and SE 0x7c, hidden, removed (vt+0x44).
func _vanish() -> void:
	_smoke(position - Vector2(12.0, 12.0), 0.6, 1.0, 1.0, 1.5)
	_se(SE_DEATH)
	vel = Vector2.ZERO
	state = S_GONE
	visible = false
	removed = true

func _on_death() -> void:   # 0x822e98a0
	if state >= S_DEATH:
		return
	_enter(S_DEATH)

func _reset() -> void:
	modulate.a = 1.0
	want_heal = false
	sounds.clear()
	smokes = 0
	facing = -1   # a respawn is a new spawn: the exe Init never reads the set.dat flip
	position = spawn_pos
	_enter(S_IDLE)
