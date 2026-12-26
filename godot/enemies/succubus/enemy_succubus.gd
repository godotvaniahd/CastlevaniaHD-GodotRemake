# Succubus ("sakyu") per docs/enemies/sakyu.md. Think 0x82348210 runs a function-pointer state (+0xf3a8, sub +0xf3ac); vt+0x6c 0x82347aa8
# (the kiss on a held player), OnDeath 0x823484a8 -> 0x8234a620. Feet-origin frames. Disguised start (anim 8) that only a hit wakes (no damage),
# then flies at 60 px/s and, with a player close in front, backsteps (30 %) or closes in and claws / latches on; a latch holds the player
# and kisses (drain every 0.3 s) for 0.9 s.
class_name EnemySuccubus extends EnemyBase
enum { HIDDEN, REACT, WAKE, WAKE2, WAIT, FLY, APPROACH, CLAW, RETREAT, LATCH, KISS, DEAD, GONE }

const SIGHT_X := 150.0                # +0xf3b8 = 150 (ctor 0x821c4468): |dx| < 150 ...
const BAND_Y := 44.0                  # ... and -44 < dy < 0, both strict (0x821d8f28; listing 0x8234ab9c.., 0x8234ad54..)
const ATTACK_X := 70.0                # 0x8234ac10: 0 < dx x dir < 70 (0x821c4510)
const NEAR_X := 40.0                  # 0x8234b278 / 0x8234b138: 40 (0x821d8f34)
const FLY_V := 60.0                   # hub: |vx| < 3 -> +-60 (0x821c3000 / 0x821ec8d8)
const STILL := 3.0                    # 0x821be748
const COOLDOWN := 2.0                 # +0xf430 flag lasts 2.0 s (Think, 0x821d8f38)
const RETREAT_ODDS := 30              # 0x8234b6a0: rand(0, 100) < 30 (not twice in a row)
const APPROACH_D := 35.0              # 0x82348d98: accel = 2 (+-35 - vx x 1.3) / 1.69 (0x821d8ecc / 0x821dfbfc, 0x821f8b10, 0x821f92c0)
const APPROACH_T := 1.3               # 0x821da27c
const LUNGE_V := 112.5                # 0x828f6fa4 / 0x828f6fac
const LUNGE_A := -140.625             # 112.5 x -1.25 (static init 0x827e1e00 / 0x827e1e40)
const LUNGE_T := 0.8                  # 0x821c497c
const BACK_V := -90.0                 # 0x828f6fa8
const BACK_A := 90.0                  # static init 0x827e1e28
const BACK_T := 1.0
const CLAW_GO := 0.4                  # anim time (0x821c06c4)
const LATCH_GO := 0.27                # 0x821de1a0
const KISS_STEP := 0.3                # 0x821c1240
const KISS_T := 0.9                   # 0x828f6fb0
const KISS_SNAP := 15.0               # 0x821f8a70
const REACT_T := 0.85                 # 0x821d8eb0
const WAKE_T := 0.8                   # 0x821c497c
const DEATH_PUFFS := 1.5              # 0x821c67c8
const DEATH_T := 3.0                  # 0x821be748
const CLAW_FREEZE := 0.65             # sprite +0x4c = 0 (anim paused) once the anim time reaches it (0x821c2cb8); state 3 waits while 0.65 <= time < 0.7 (0x82103bc8)
const CLAW_END := 0.7
const LATCH_FREEZE := 0.43            # 0x821dab24 / 0x821dd6c0
const LATCH_END := 0.51
const BACK_FREEZE := 0.48             # 0x821da294 / 0x821d8ef8
const BACK_END := 0.53
const BACK_SPEED := 3.0               # vt+0xec(3.0) anim speed during the backstep (0x821be748)
const TRAIL := Vector3(0.4, 1.0, 0.08)   # 0x82233d28(0x821c06c4, 0x82102fdc, 0x821c5f20): life, scale0, interval
const GHOST_DIST := 30.0              # 0x821bfa84: the kiss snap further than this leaves a fading copy (0x8234a8d0)
const GHOST_T := 0.5                  # 0x82103838
const PUFF_STEP := 0.04285714402794838   # 0x828f6fb8: 3 petals per step
const SE_BACK := 0xbf                 # SE_EN_SACUBAS_BACKDASH
const SE_CLAW := 0xc0                 # SE_EN_SACUBAS_HIKKAKI
const SE_KISS := 0xc1                 # SE_EN_SACUBAS_KAMITSUKI
const SE_LATCH := 0xc2                # SE_EN_SACUBAS_TOBITSUKI

var param := 0                        # +0xf3a5 (stage param): 0 = disguised start (INFERRED mapping)
var sub := 0
var t := 0.0                          # +0xf3c0
var accel := Vector2.ZERO             # +0xf3b0
var cool := false                     # +0xf430
var cool_t := 0.0
var last_retreat := false             # +0xf414
var seen := false                     # +0xf3c8 (damaged 0x8235abc8)
var near_flag := false                # +0xf3d0
var kisses := 0                       # +0xf415
var held: Node2D = null               # +0xf418
var last_facing := 0
var mt := 0.0                         # anim time (+0x68 of the body part)
var _contact_flags: int = 0x40000009
var latching := false                 # +0xf3bc: set in the latch / kiss states (body boxes: no contact, both hurtable)
var frozen := false                   # sprite +0x4c = 0 (anim paused)
var anim_speed := 1.0                 # vt+0xec
var cool_idx := 0                     # +0xf428 cooldown counter of Think (0 idle, 1 counting, 2 clearing)
var trail: AfterimageTrail = null     # +0xf3c4 afterimage object (0x82250a78)
var dissolve: SuccubusDissolve = null
var puff_t := 0.0                     # +0xf41c
var hearts: BloodEffect = null        # last kiss blood emitter (tests)

# Her part depth (0x8234b588: global + id x 0.001 on every part): Init and the kiss start use 0x82920f84 = 25000 (in front of the players, layer 3
# -> DrawOrder.EFFECT_ORTHO), the latch start and the kiss push-off 0x82920f78 = 10000 (the enemy band, behind the held player). Static inits
# 0x827e1890..0x827e1908 (5000 + 5000 k); read 2026-11-09 (the doc called them zero constants).
func _set_depth(d: float) -> void:
	z_index = DrawOrder.layer_depth(3, d)

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (feet-origin frames)

# Init 0x82347758 / the kiss release: vt+0xe4(9) with the bottom forced to 0 -> 0x82243b90 (frame 9 box 0), +0x11d = 1.
func _register_probes() -> void:
	var b: Dictionary = sf.get_meta("frames")[9].boxes[0]
	exe_terrain.clear()
	register_frame_box(9, 0, -int(b.y + b.h))
	exe_terrain.gravity_on = true

func _init_state() -> void:   # Init 0x82347758 (the set.dat param byte +0xf3a5 = (param != 0), vt+0x4c 0x823485e0: 0 = disguised)
	_register_probes()
	_set_depth(25000.0)
	if trail == null:   # the afterimage object from her own sprite (0x82250a78), anim kind set per attack (+0x70)
		trail = AfterimageTrail.new()
		trail.setup(sf, 2, spr.material)
		trail.z_index = z_index - 1
		add_child(trail)
	if (param & 0xff) == 0:
		_go(HIDDEN, 8)
	else:
		_go(WAIT, 1)

func _go(s: int, anim := -1, speed := 1.0) -> void:
	state = s
	sub = 0
	t = 0.0
	if anim >= 0:
		var n := "a%03d" % anim
		sf.set_animation_loop(n, true)   # every start of the class passes loop = 1; the states end by the anim time
		spr.stop()
		frozen = false   # a new anim play (FUN_8225cec0) starts running
		anim_speed = speed
		spr.speed_scale = 0.0 if frozen else speed
		spr.play(n)
		mt = 0.0

func _freeze(on: bool) -> void:   # sprite +0x4c: 0 pauses the anim, 1 resumes it
	frozen = on
	spr.speed_scale = 0.0 if on else anim_speed

func _trail_go(kind: int) -> void:   # state 1 of the claw / latch / backstep: afterimage kind = anim index, mirror flag from the body sprite, 0x82233d28
	trail.set_anim(kind)
	trail.start(TRAIL.x, TRAIL.y, TRAIL.z)

func _process(_dt: float) -> void:
	if trail != null and trail.shown:
		trail.record(global_position, facing != art_dir, _pivot_x())

func _dir() -> int:
	return facing

# 0x8234a9f8: d = target +0x60 - position, where +0x60 is the player's body middle (0x82448730: feet - 20.5 standing), so a player on
# her own floor level has dy = -20.5, inside the band.
func _rel() -> Vector2:
	if target == null:
		return Vector2(9999, 9999)
	var tp: Vector2 = target.target_point() if target.has_method("target_point") else target.position + Vector2(0, -20.5)
	return tp - position

func _band(d: Vector2) -> bool:
	return d.y > -BAND_Y and d.y < 0.0

func _sees() -> bool:   # 0x8234ab38
	var d := _rel()
	return not cool and absf(d.x) < SIGHT_X and _band(d)

# 0x8234b430 line of sight: the room id (0x823c3150) at her eye point +0xf37c and at the player's +0x60 point are equal, or else the
# stage line probe 0x823c37d0 (mode 3, StageHit.ray_hit) between them finds no tile. The eye point is written every frame by vt+0x6c
# 0x82347aa8 as position + (0, -21) (`0x821f9780`; Init 0x82347758 sets the flag +0xf378 that enables it). No stage = always in sight.
const EYE := Vector2(0, -21)
func _los() -> bool:
	if hit == null or target == null:
		return true
	var eye := position + EYE
	var tp := position + _rel()
	if hit.room_px(eye) == hit.room_px(tp):
		return true
	return not hit.ray_hit(eye, tp, 3)

func _in_front(d: Vector2, r: float) -> bool:   # 0x8234ac10 / 0x8234b278 / 0x8234b138
	var x := d.x * facing
	return x > 0.0 and x < r and _band(d)

func _face_player() -> void:
	var d := _rel()
	facing = 1 if d.x > 0.0 else -1   # 0x82348600: dx <= 0 -> left

# 0x8234b7d0(this, s): only when 0x82240348(this, 1, 0) is false (not airborne). With dx = facing x s x 8 (0x821c0328): (1) ledge: the vertical segment
# (x + dx, y) -> (x + dx, y + 18) (0x8224e7c0, length 0x12, mode 3) holds no tile (the helper returns 1 when the probe found nothing, cntlzw of the hit
# byte); (2) wall: the ray from (x, y - 32) (0x821f8d20) towards (x + dx, y - 32) (0x8224eaf8, mode 2: walls only, length 8).
# Either one blocks; in the air neither is tested (0x82240348 returns +0x126). Her origin is on the floor (Init drop). Backstep and kiss end probe BEHIND (s = -1).
func _wall_ahead(side := 1) -> bool:
	if exe_terrain.in_air:
		return false
	var dx := float(facing * side) * 8.0
	if hit != null:
		var a := position + Vector2(dx, 0.0)
		if not hit.ray_hit(a, a + Vector2(0.0, 18.0), 3):
			return true
		var b := position + Vector2(0.0, -32.0)
		return hit.ray_hit(b, b + Vector2(dx, 0.0), 2)
	if not is_solid.is_valid():
		return false
	return _solid(position + Vector2(dx, -24)) or _solid(position + Vector2(dx, -4))

func _on_hit_alive() -> void:   # 0x8235abc8
	seen = true

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:   # hit hook 0x82348420
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if state == WAKE:   # 0x82348420: while the first wake state 0x82348870 runs every hit is ignored
		return 0.0
	if state == HIDDEN or state == REACT:   # disguised (+0xf3c9): a hit with the hurt bit wakes her and does no damage
		_go(WAKE, 10)
		return 0.0
	return super.receive_hit(power, flags, dragon_helm, berserker)

func _physics_process(dt: float) -> void:
	if petrified and not puppet:   # driver 0x823479d8: while petrified a held player is let go and the state falls back to the fly hub
		if held != null:
			_release()
		state = FLY
		sub = 0
		latching = false
	super._physics_process(dt)

func _think(dt: float) -> void:
	mt += dt * spr.speed_scale
	match state:
		HIDDEN:   # 0x82348600
			if _sees() and _los():
				_face_player()
			var d := _rel()
			if facing != last_facing and _in_front(d, NEAR_X):
				near_flag = true
			if near_flag and not _in_front(d, NEAR_X):
				near_flag = false
			if near_flag and _in_front(d, NEAR_X):
				near_flag = false
				_go(REACT, 9)
			last_facing = facing
		REACT:   # 0x823487d0: anim 9 for 0.85 s, back to the disguise
			t += dt
			if t >= REACT_T:
				_go(HIDDEN, 8)
		WAKE:   # 0x82348870 -> 0x82348910
			t += dt
			if t >= WAKE_T:
				_go(WAKE2, 11)
		WAKE2:
			t += dt
			if t >= REACT_T:
				_go(FLY, 1)
		WAIT:   # 0x823489b0
			if (_sees() and _los()) or seen:
				_face_player()
				_go(FLY, 1)
		FLY:
			_fly()
		APPROACH:
			_approach(dt)
		CLAW:
			_lunge(dt, false)
		LATCH:
			_lunge(dt, true)
		RETREAT:
			_retreat(dt)
		KISS:
			_kiss(dt)
		DEAD:
			_death(dt)
	if cool:   # Think 0x82348210 after the state function: counter +0xf428 0 -> 1 (timer 0) -> counts dt until > 2.0 -> 2 -> 0 and the flag clears
		match cool_idx:
			0:
				cool_idx = 1
				cool_t = 0.0
			1:
				cool_t += dt
				if cool_t > COOLDOWN:
					cool_idx = 2
			_:
				cool_idx = 0
				cool = false
	vel += accel * dt   # Think tail: vel += +0xf3b0 x dt

func _fly() -> void:   # 0x82348b10
	var d := _rel()
	if not cool and _in_front(d, ATTACK_X) and _los():
		_pick()
		return
	var behind := d.x * facing <= 0.0 and not cool   # not strictly in front (dx = 0 counts) (0x82348b10)
	if _wall_ahead() or (behind and _sees() and _los()):
		vel.x = 0.0
		facing = -facing
	if absf(vel.x) < STILL:
		vel.x = FLY_V * facing
	vel.y = 0.0

func _pick() -> void:   # 0x8234b6a0
	accel = Vector2.ZERO
	if not last_retreat and rng.randi_range(0, 99) < RETREAT_ODDS:
		last_retreat = true
		SePlayer.play(SE_BACK, position)
		_go(RETREAT, 5, 3.0)
	else:
		last_retreat = false
		SePlayer.play_cue("VX_SUCB_ATK3" if rng.randi() & 8 else "VX_SUCB_ATK2", position)
		state = APPROACH
		sub = 0
		t = 0.0

func _approach(dt: float) -> void:   # 0x82348d98
	match sub:
		0:
			if absf(vel.x) >= STILL:
				accel = Vector2(2.0 * (APPROACH_D * facing - vel.x * APPROACH_T) / (APPROACH_T * APPROACH_T), 0.0)
				t = 0.0
				sub = 1
			else:
				_stop()
				sub = 2
		1:
			if _wall_ahead():
				_stop()
			t += dt
			if t >= APPROACH_T:
				_stop()
				sub = 2
		2:   # 0x8234ba28: 50 / 50 claw or latch
			if rng.randi_range(0, 99) < 50:
				SePlayer.play(SE_CLAW, position)
				_go(CLAW, 2)
			else:
				SePlayer.play(SE_LATCH, position)
				_go(LATCH, 4)

func _stop() -> void:
	vel = Vector2.ZERO
	accel = Vector2.ZERO

func _lunge(dt: float, latch: bool) -> void:   # 0x82348fd0 (claw) / 0x823498b8 (latch)
	var go := LATCH_GO if latch else CLAW_GO
	var freeze_at := LATCH_FREEZE if latch else CLAW_FREEZE
	var end_at := LATCH_END if latch else CLAW_END
	match sub:
		0:   # anim 2 / 4, vel 0, timer 0 (the latch also sets +0xf3bc = 1)
			_stop()
			if latch:
				latching = true
				_set_depth(10000.0)   # 0x8234995c
			t = 0.0
			sub = 1
		1:   # at anim time > 0.4 / 0.27: afterimage (kind 2 / 4, 0x82233d28(0.4, 1.0, 0.08)), lunge v = 112.5 dir, a = -140.625 dir (statics 0x82921014 / 0x8292101c)
			if mt > go:
				_trail_go(4 if latch else 2)
				vel = Vector2(LUNGE_V * facing, 0.0)
				accel = Vector2(LUNGE_A * facing, 0.0)
				sub = 2
		2:
			if mt >= freeze_at:   # sprite +0x4c = 0 from the freeze time on
				_freeze(true)
			if latch and _touch_player() and _can_hold():
				trail.stop()   # +0x54 / +0x55 = 0: the ghosts live out their time
				_go(KISS, 6)
				return
			if _wall_ahead():
				_stop()
			t += dt
			if t >= LUNGE_T:
				_stop()
				trail.stop()
				_freeze(false)
				sub = 3
		3:   # claw: leaves once the anim time is outside [0.65, 0.7); latch: outside [0.43, 0.51)
			if not (mt >= freeze_at and mt < end_at):
				cool = true
				if latch:
					latching = false
				_go(FLY, 1)

func _can_hold() -> bool:   # 0x823498b8: the player is not dead and on the ground (posture vt+0x28c 0 or 1)
	return target != null and target.get("dead") != true and target.get("on_ground") != false

func _touch_player() -> bool:   # 0x8234adc8: her frame box 1 (only a frame with 2+ boxes) against a free player body (not held, alive)
	if target == null or not ("held_by" in target) or target.held_by != null or target.get("dead") == true or not HitCheck.grab_safe(target):
		return false
	var bs := boxes()
	if bs.size() < 2:
		return false
	var pr: Rect2 = target.body_rect() if target.has_method("body_rect") else Rect2(target.position - Vector2(8, 40), Vector2(16, 40))
	return HitCheck.overlap(bs[1] as Rect2, pr)

func _retreat(dt: float) -> void:   # 0x823493a0
	match sub:
		0:   # anim 5, anim speed 3 (vt+0xec), vel 0, timer 0
			_stop()
			t = 0.0
			sub = 1
		1:   # afterimage kind 5, v = -90 dir, a = +90 dir (static 0x82921018)
			_trail_go(5)
			vel = Vector2(BACK_V * facing, 0.0)
			accel = Vector2(BACK_A * facing, 0.0)
			sub = 2
		2:
			if mt >= BACK_FREEZE:
				_freeze(true)
			if _wall_ahead(-1):   # the probe looks behind (0x8234b7d0(-1)): vel.x and accel.x only
				vel.x = 0.0
				accel.x = 0.0
			t += dt
			if t >= BACK_T:
				_stop()
				trail.stop()
				anim_speed = 1.0   # vt+0xec(1.0), sprite +0x4c = 1
				_freeze(false)
				sub = 3
		3:   # leaves once the anim time is outside [0.48, 0.53); no cooldown after a backstep
			if not (mt >= BACK_FREEZE and mt < BACK_END):
				_go(FLY, 1)

# Kiss 0x82349da8 + vt+0x6c 0x82347aa8. Sub 0: anim 6, +0xf415 = 0, +0xf3bc = 1, +0x11d = 0 (no fall), snap beside the held player's x (her own y); a snap
# of 30 px or more (0x821bfa84) leaves a fading copy of her at the old spot (0x8234a8d0, 0.5 s); cue VX_SUCB_LAUGH. Sub 1: follows the player's (x -+ 15, y),
# every 0.3 s one kiss (blood + damage), after 0.9 s: backstep v / a, anim 1 PAUSED, +0x11d = 1 and a floor snap, sub 2. Sub 2: wall probe behind, 1 s,
# stop. Sub 3: resume the anim, +0xf3bc = 0, cooldown, fly.
func _kiss(dt: float) -> void:
	match sub:
		0:
			_stop()
			latching = true
			var sk = target.get("skill") if target != null else null
			if target == null or target.get("dead") == true or (sk != null and sk.has_method("blocks_grab") and sk.blocks_grab()):   # no player to hold (also a Puppet Master swap runs: enemy grabs are off, SO-B2-9): back to fly (0x82349da8 tail, no cooldown)
				held = null
				latching = false
				_go(FLY, 1)
				return
			held = target
			exe_terrain.clear()   # hold: +0x11d = 0, +0x125 = 0, counts 0 (0x82349da8)
			exe_terrain.gravity_on = false
			_set_depth(25000.0)   # kiss sub 0: in front of the held player
			if "held_by" in held:
				held.held_by = self   # 0x82449328: player state 0x20, locked
			_snap_to_held(false)
			SePlayer.play_cue("VX_SUCB_LAUGH", position)
			kisses = 0
			t = 0.0
			sub = 1
		1:
			t += dt
			if held != null and is_instance_valid(held):
				_snap_to_held(true)
			while float(kisses) * KISS_STEP < t:   # a kiss every 0.3 s: the enemy hit damage (0x82452198(ATK) -> 0x82452010)
				kisses += 1
				_drain()
			if t > KISS_T:
				_release()
				_set_depth(10000.0)   # 0x8234a260: the push-off
				vel = Vector2(BACK_V * facing, 0.0)
				accel = Vector2(BACK_A * facing, 0.0)
				_go(KISS, 1)
				_freeze(true)
				t = 0.0
				sub = 2
				_register_probes()   # release: re-registered, +0x11d = 1
				_snap_floor_exe()
		2:
			if _wall_ahead(-1):
				vel.x = 0.0
				accel.x = 0.0
			t += dt
			if t >= BACK_T:
				_stop()
				sub = 3
		3:
			held = null
			_freeze(false)
			latching = false
			_stop()
			cool = true
			_go(FLY, 1)

func _snap_to_held(follow_y: bool) -> void:   # x = player x -+ 15 (0x821f8a70) by her facing; state 1 also takes the player's y
	var old := position
	var np := Vector2(held.position.x - KISS_SNAP * facing, held.position.y if follow_y else position.y)
	if (np - old).length() >= GHOST_DIST:
		_ghost(old)
	position = np

# 0x8234a8d0 (read 2026-11-09): a sprite effect 0x82233840 of her own set at depth 10000 - 1 (0x82920f78 - 0x82102fdc), its anim = the body part's
# current anim (part vt+0x08) from its start (+0x60 = 0), at the body part's point (vt+0x48) = the old position; 0x822338e0(0.5, mode 1) = alpha
# 1 -> 0 over 0.5 s, removed then.
func _ghost(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var g := StepSprite.new()
	g.sprite_frames = sf
	g.material = spr.material
	g.centered = false
	g.z_index = DrawOrder.layer_depth(3, 9999.0)
	g.play(spr.animation)
	g.frame = 0
	# PS3-sakyu-1: the exe never writes the effect's flip byte +0x5a (ctor 0x822334a8 clears it), so the copy is the art as stored, never mirrored
	var offs: Array = sf.get_meta("offsets").get(spr.animation, [])
	SpriteFlip.place(g, (offs[0] if offs.size() > 0 else Vector2.ZERO) + origin_shift, false, _pivot_x())
	g.position += at
	par.add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, GHOST_T)
	tw.tween_callback(g.queue_free)

func _snap_floor_exe() -> void:   # 0x82243b90 with the rect y1 forced to 0 (the Init drop rect): drop to the floor under her
	if hit != null:
		position.y = BodyProbe.exe_drop(hit, position, 0.0)

func _drain() -> void:
	if held == null or not is_instance_valid(held):
		return
	SePlayer.play(SE_KISS, position)
	if held is Player and (held as Player).net_drain.is_valid():
		(held as Player).net_drain.call(self)
	else:
		drain_player(held)
	if held.get("dead") != true:   # DLL vt+0xa8 false (alive): the blood emitter 0x822287d8 at her mouth (x + 7 dir, y - 40)
		_kiss_blood()

## One kiss's damage to `p`. Online it runs on the console of the held player.
func drain_player(p: Node) -> void:
	var dmg_node = p.get("damage")
	if dmg_node != null and dmg_node.has_method("drain"):
		dmg_node.drain(CvDamage.enemy_hits_player(atk, 0x40000009, p.defense(), p.magic_defense(), p.max_hp, p.elem_resist()))

func let_go(p: Node) -> void:
	if held == p:
		_release()

# Blood emitter params (0x82347aa8): radius 6 (0x821bd5bc), 0.1 s (0x821037d8), 100 drops, speed 100 (0x821c4464), centre angle -2.356 (facing right,
# 0x821df740) / -0.785 (left, 0x821df73c), spread 0.314 (0x821df950), accel 200 (0x821d7aa4), colour 0xff0000ff (ctor); layer 5 (vt+0x38).
func _kiss_blood() -> void:
	var par := get_parent()
	if par == null:
		return
	var b := BloodEffect.new()
	b.position = position + Vector2(7.0 * facing, -40.0)
	b.color = Color8(255, 0, 0, 255)
	b.center = -2.356194496154785 if facing > 0 else -0.7853981852531433
	b.speed = 100.0
	b.z_index = DrawOrder.EFFECT
	par.add_child(b)
	hearts = b

func _release() -> void:   # 0x824493f0
	if held != null and is_instance_valid(held) and "held_by" in held and held.held_by == self:
		held.held_by = null
	held = null

# Death 0x8234a620. Sub 0: anim 7, cue VX_SUCB_OUT, vel (0, 4), accel 0, +0x125 = 0, +0xf420 = 1 (dissolve draw hook 0x8234bc68), timer 0. Sub 1: timer
# += dt; while it is < 1.5 s a step timer (0.0429 s) spawns 3 petals (delay rand(1.2, 1.8) - t) at (x, y - 5); alpha 255 (1 - t / 3); at 3 s: alpha 0, removed.
func _death(dt: float) -> void:
	t += dt
	vel = Vector2(0.0, 4.0)
	accel = Vector2.ZERO
	if t < DEATH_PUFFS:
		puff_t += dt
		if puff_t > PUFF_STEP:
			puff_t -= PUFF_STEP
			for i in 3:
				SuccubusPetal.spawn(get_parent(), sf, spr.material, asset_dir, position + Vector2(0.0, -5.0), rng.randf_range(1.2, 1.8) - t, rng, is_solid)
	if t >= DEATH_T:
		modulate.a = 0.0
		visible = false
		removed = true
		state = GONE
	else:
		modulate.a = 1.0 - t / DEATH_T

func _on_death() -> void:   # OnDeath 0x823484a8 (releases a held player first)
	exe_terrain.clear()   # 0x8234a620: +0x125 = 0 (she sinks 4 px/s by her own velocity)
	_release()
	latching = false
	if trail != null:
		trail.hide_trail()
	_freeze(false)
	_go(DEAD, 7)
	SePlayer.play_cue("VX_SUCB_OUT", position)
	puff_t = 0.0
	_start_dissolve()

func _start_dissolve() -> void:   # draw hook while dead: the die frame as 100 strips erased from the top over 3 s, squashing in x
	dissolve = SuccubusDissolve.new()
	dissolve.setup(spr)
	add_child(dissolve)
	dissolve.z_index = spr.z_index
	spr.visible = false

# Body boxes 0x8234bda8 (per frame: 1 box = box 0; 2+ boxes = box 0 + box 1). Flags: 1 box: 0x40000009 (hurt + contact), 0x40000008 (hurt only) while
# disguised (+0xf3c9) or latching (+0xf3bc). 2+ boxes: box 0 the same rule; box 1: disguised 0x40000001 (contact only), latching 0x40000008 (hurt only),
# else 0x40000029 (hurt + contact + bit 5). Power ATK (+0xa8), knock +0x208.
func _disguised() -> bool:
	return state == HIDDEN or state == REACT

func hurt_boxes() -> Array:
	var bs := boxes()
	if bs.size() <= 1:
		return bs
	if _disguised():
		return bs.slice(0, 1)
	return bs.slice(0, 2)

## The body is registered first. Overlap with both regions stays neutral.
func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], _flags: int = 0x40000009) -> float:
	if removed or not visible or hp <= 0.0 or latching:
		return 0.0
	var regions: Array = contact_boxes()
	for i: int in regions.size():
		if HitCheck.overlap(regions[i], player_rect):
			_contact_flags = 0x40000001 if _disguised() else (0x40000009 if i == 0 else 0x40000029)
			return CvDamage.enemy_hits_player(atk, _contact_flags, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

## PlayerDamage uses the selected region for feedback after the damage query.
func contact_flags() -> int:
	return _contact_flags

func contact_boxes() -> Array:
	var bs := boxes()
	if latching:
		return []
	if _disguised():
		return bs.slice(1, 2)   # box 1 only (0x40000001); a 1-box frame has no contact while disguised
	return bs.slice(0, 2)

func _reset() -> void:
	_release()
	modulate.a = 1.0
	accel = Vector2.ZERO
	cool = false
	cool_idx = 0
	latching = false
	frozen = false
	anim_speed = 1.0
	spr.visible = true
	if dissolve != null:
		dissolve.queue_free()
		dissolve = null
	if trail != null:
		trail.hide_trail()
	seen = false
	position = spawn_pos
	_init_state()

func _exit_tree() -> void:
	_release()

# EnemyAimPoint (AIM-2, 0x82347aa8): the eye point P + (0, -21).
func aim_point() -> Vector2:
	return position + EYE
