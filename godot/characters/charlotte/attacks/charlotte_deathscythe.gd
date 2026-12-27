## Charlotte's Deathscythe (learningset local 16, global 1877), CHARLOTTE.md 3b. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrapper 0x8248ce98: spawner 0x824f0e90 (vtable 0x821ecfe8, base 0x82534a18(.., 8, 0x10, ..) = its row) at cast point + (24 x dir, 0) (0x821cba90);
## - spawner update 0x824f11a8 / 0x824f1008: a scythe each time its timer passes 0.08 s (0x821c5f20), at spawner + (8 x dir, 0) (0x821c0328), heading
##   (dir x cos a, sin a) with a random in [-pi/4, pi/4] (0x825c0958(-0.785, 0.785)) and a random spin side (+0x1a4); ends after type + 5 scythes (type capped at 8);
## - scythe 0x824efe18 (vtable 0x821ecf58, sprite data/opd/skill/gs/p_gs16.opd, variant +0x16c = 0), update 0x824f0360: appear = anim 3 on a second part
##   (29 t, no box), sound 0x178; then frame 16 (box 16 x 16 centred) spins in place for 1.0 s (0x82102fdc), then flies at 96 px/s (0x821f9290) along its
##   heading for 5 s (0x821d8700), then anim 3 again and removed; the spin adds `w` rad per frame to the sprite, w += 0.5 x dt up to 0.4 (0x82103838, 0x821c06c4),
##   minus on the flipped side; the tile callback (vt+0x6c 0x824f09b8, corrected 2026-12-25: `rlwinm. 0x80000000`, `beq` out) stops a PLAYER's scythe of variants 0 / 1: the end anim, hit off; the hurt-box callback
##   (vt+0x84 0x824f08e8 -> 0x824f0a80) breaks a player scythe on its first enemy hit (effect, cue 0x177, removed); damage / re-hit of the spawner's row (8, 0x10).
## CONFIRMED 2026-11-19 (DS-V1): the end anim plays anim 3 backwards (0x8225cec0 mode 2) and the per-scythe coin-flip spin side. The break effect (0x824f0a80, CONFIRMED + PS3 ShotSmallSickle::createEffect) = the p_com00 fire spark 0x8222d4d0 type 0 (anim 0), scale 1.0, default palette / blend (AttackFx.spark), SE 0x177. The box does not rotate with the sprite.
class_name CharlotteDeathscythe extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/gs/gs16"
const ANIM_APPEAR := 3
const FRAME_SPIN := 16
const OFFSET := 24.0               # 0x821cba90
const SIDE := 8.0                  # 0x821c0328
const EVERY := 0.08                # 0x821c5f20
const SPREAD := PI / 4.0
const BOX := Rect2(-8, -8, 16, 16) # p_gs16 frame 16
const SPIN_ACC := 0.5              # 0x82103838 (rad per frame, per second)
const SPIN_MAX := 0.4              # 0x821c06c4
const WAIT := 1.0                  # 0x82102fdc
const SPEED := 96.0                # 0x821f9290
const FLY := 5.0                   # 0x821d8700
const APPEAR_T := 29.0             # anim 3: 2+2+3+2+4+5+5+5+1 ticks
const SE_APPEAR := 0x178
const SE_BREAK := 0x177

## Spawner state (when this node is the spawner).
var spawner := false
var count := 5
var made := 0
var timer := 0.0
var on_shot: Callable = Callable()
## Scythe state.
var heading := Vector2.RIGHT
var flipped := false
var state := 0                     # 0 appear, 1 spin, 2 fly, 3 vanish
var t := 0.0
var w := 0.0
var vel := Vector2.ZERO
var part_anim: Dictionary = {}
var part_spin: Dictionary = {}
var spin_spr: Sprite2D = null
## Variant 1 (Death soul, 0x824eff68 with the flag set; docs/attacks/soul/death.md DS-2): after the 1.0 s spin it homes on `target_pt` for 3.0 s, speed 0 += 48 / s up to 96.
var variant := 0
var owner_node: Node = null            # the throwing player (struck_by_player ignores its own attacks)
var target_pt: Callable = Callable()   # -> Vector2 or null (no target: no turn)
var speed := 0.0
var is_solid := Callable()             # StageHit.point
var launch_room := -1                  # +0x15f: the room of the first update
var home_t := 0.0
const HOME_TIME := 3.0             # variant 1 (2.0 s for the Death boss)
const ACCEL := 48.0                # 48 dt, cap 96 (death.md)
const LIFE_V1 := 5.0

static func make_spawner(facing: int, dmg: float, cast_point: Vector2, type: int, shot_cb: Callable) -> CharlotteDeathscythe:
	var s := CharlotteDeathscythe.new()
	s.spawner = true
	s.harmful = false
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.count = mini(type, 8) + 5
	s.position = cast_point + Vector2(OFFSET * s.dir, 0.0)
	s.on_shot = shot_cb
	return s

func _ready() -> void:
	if spawner:
		return
	z_index = DrawOrder.SHOT   # the player variant (p_gs16) stays on layer 3 at the shot base depth (0x824efe18)
	part_anim = make_part(SPR, ANIM_APPEAR, false)
	flip_part(part_anim, flipped)
	part_spin = make_part(SPR, ANIM_APPEAR, false)
	part_spin.t = APPEAR_T     # parked on the last step = frame 16
	_show(part_spin, APPEAR_T)
	flip_part(part_spin, flipped)
	part_spin.spr.visible = false
	Player.attack_se(self, SE_APPEAR, position)

func _make_scythe() -> void:
	var a := randf_range(-SPREAD, SPREAD)
	var c := CharlotteDeathscythe.new()
	c.dir = dir
	c.power = power
	c.heading = Vector2(dir * cos(a), sin(a)).normalized()
	c.flipped = randi() % 2 == 1
	c.position = position + Vector2(SIDE * dir, 0.0)
	if on_shot.is_valid():
		on_shot.call(c)
	made += 1

## vt+0x84 0x824f08e8 -> 0x824f0a80: broken by its first enemy hit.
func on_hit(_e: Node2D) -> void:
	if spawner or state >= 4:   # DS-6: the Death soul scythe bursts on its first enemy / breakable shot / guard contact too (the hit already landed)
		return
	state = 4
	harmful = false
	Player.attack_se(self, SE_BREAK, position)
	if get_parent() != null:
		AttackFx.spark_back(get_parent(), 0, position)

func hit_rects() -> Array:
	if spawner or dead or state == 0 or state >= 3:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func step(dt: float) -> void:
	if spawner:
		timer += dt
		if timer > EVERY:
			timer = 0.0
			_make_scythe()
		if made >= count:
			dead = true
		return
	if launch_room < 0 and is_solid.get_object() is StageHit:
		launch_room = (is_solid.get_object() as StageHit).room_px(position)
	if state >= 1 and state <= 3:
		w = minf(w + SPIN_ACC * dt, SPIN_MAX)
		var r := w * dt * 60.0 * (-1.0 if flipped else 1.0)
		spin_spr = part_spin.spr
		spin_spr.rotation -= r   # ROT-1
		part_anim.spr.rotation -= r
	match state:
		0:
			tick_part(part_anim, dt)
			if part_anim.t >= APPEAR_T - 1.0:
				part_anim.spr.visible = false
				part_spin.spr.visible = true
				state = 1
		1:
			t += dt
			if t > WAIT:
				t = 0.0
				state = 2
				vel = heading * SPEED if variant == 0 else Vector2.ZERO
		2:
			t += dt
			if variant == 1:
				_home(dt)
			position += vel * dt
			if _wall():
				_vanish()
				vel = Vector2.ZERO   # only the tile slot 0x824f09b8 stops it; at the end of the flight time it drifts on
			elif t > FLY:
				_vanish()
		3:
			position += vel * dt
			part_anim.t += dt * OpdLoader.TICK_RATE
			_show(part_anim, maxf(APPEAR_T - 1.0 - part_anim.t, 0.0))
			if part_anim.t >= APPEAR_T - 1.0:
				dead = true
		4:
			dead = true

## Tile contact at the scythe's point with the forward room trace (ctor 0x824efe18 / 0x824eff68: +0x15e = 1 for a player's, no wall effect: +0x15b = 0).
func _wall() -> bool:
	return ShotTileHit.touch(is_solid, position) != 0 and ShotTileHit.trace(is_solid, position, vel, launch_room)

func _vanish() -> void:   # state 3: the appear anim backwards, no hit
	state = 3
	part_anim.spr.visible = true
	part_spin.spr.visible = false
	part_anim.t = 0.0

## Variant 1 state 2 (0x824f0360, turn 0x824f0b68): for the first 3.0 s the heading turns toward the target point by signed_angle x dt per frame
## (rate 1 / s; the sign is toward the target, CONFIRMED 2026-11-22: 0x825c0d50 = signed angle target -> heading, rotated by -(s dt), death.md "Homing turn sign"); speed += 48 dt up to 96 px/s, velocity = heading x speed.
func _home(dt: float) -> void:
	if t < HOME_TIME and target_pt.is_valid():
		var tp: Variant = target_pt.call()
		if tp != null:
			var want: Vector2 = (tp as Vector2) - position
			if want.length() > 0.001:
				heading = heading.rotated(heading.angle_to(want.normalized()) * dt).normalized()
	speed = minf(speed + ACCEL * dt, SPEED)
	vel = heading * speed

## A guardian object is released by the RB driver; the scythes of the Death soul live on (the holder alone ends).
func release() -> void:
	pass

## Death soul scythe struck by another player's attack (vt+0x84 0x824f08e8 -> 0x824f0a80): bursts only in Survival (flag 0x80000000), DS-3.
func struck_by_player(striker: Node) -> bool:
	if variant != 1 or spawner or state >= 4 or not EnemyBone.survival or striker == owner_node:
		return false
	state = 4
	harmful = false
	Player.attack_se(self, SE_BREAK, position)
	if get_parent() != null:
		AttackFx.spark_back(get_parent(), 0, position)
	return true

