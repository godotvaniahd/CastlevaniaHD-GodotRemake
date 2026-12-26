# Skeleton Gunman ("fu_sg"), docs/enemies/fu_sg.md (checklist 2026-11-02). Factory 0x822e2498 (0xf3e8 bytes, vtable 0x821e35a8): param vt+0x4c 0x822e2198,
# Init 0x822e2538, vt+0x6c 0x822e2768 (shot), Think 0x822e2838 -> 0x822e2840 (state +0xf3a4, sub +0xf3a8, timer +0xf3b0), OnDeath 0x822e3180.
# A squad: a set.dat gunman (param 0) spawns two more behind it (param 1 at 48 px, param 2 at 24 px, same facing; StageObjects calls `mates()`). Each one
# waits in its watch state (3 / 4 / 5) until the player is ahead within its range and the same room, then loops three modes:
# 0 shoot (crouched, anim 0) -> stand, walk back 2 s, crouch; 1 reload (anim 1, shell + load cues) -> stand, walk 1 s; 2 stand 3.67 s, walk
# forward 1 s, crouch. Param 1 starts in mode 1, param 2 in mode 2, so the squad fires in turn. Walking follows the set.dat facing (+0x78).
# The exe position (+0x58) is the frame pivot (102, 24); the box bottom (the feet, Godot position) is 16 px below it.
class_name EnemySkeletonGunman extends EnemyBase
const S_SHOOT := 0
const S_RELOAD := 1
const S_STAND := 2
const S_WATCH_SHOOT := 3
const S_WATCH_RELOAD := 4
const S_WATCH_STAND := 5
const S_DEAD := 6
const S_GONE := 7

const PIVOT := Vector2(102, 24)         # every frame 0..29: px / py of the OPD; body box (94, 10, 16, 30) (frames 23..25 (93, -7, 12, 47))
const FEET_BELOW := 16.0                # box bottom (canvas 40) - pivot y 24
const RANGE := [320.0, 368.0, 344.0]   # +0xf3b8 by mode (0x821db778, 0x821df9f0, 0x821df9f4)
const SEE_UP := 48.0                    # 0x821f89e0: target y from point.y - 48 ..
const SEE_DOWN := 24.0                  # 0x821f8950: .. to point.y + 24
const WALK := 24.0                      # 0x821f8950 x facing (+0x78) x 0x821f8a50 (-1 backwards)
const MATE_FAR := 48.0                  # 0x821c0324
const MATE_NEAR := 24.0                 # 0x821cba90
const SHOOT_T := 2.333333               # 0x821db74c
const STAND_UP_T := 0.5                 # 0x82103838
const BACK_T := 2.0                     # 0x821d8f38
const CROUCH_T := 0.5
const RELOAD_T := 3.666667              # 0x821db768
const SHELL_AT := 0.566667              # 0x821dfb68: SE 0x6e
const LOAD_AT := 1.666667               # 0x821df980: SE 0x6f
const RELOAD_STAND_T := 0.666667        # 0x821db770
const RELOAD_WALK_T := 1.0              # 0x82102fdc
const GUARD_T := 3.666667
const FORWARD_T := 1.0
const SIT_T := 0.666667
const FIRE_STEP := 6                    # anim step counter (sprite +0x58 & 0xffff) == 6 asks for the shot once; == 4 re-arms
const REARM_STEP := 4
const DEATH_T := 1.5                    # +0xf3ac = 0x821c67c8
const DEATH_SE_EVERY := 0.06            # 0x821c4cc8: SE 0x38
const DEBRIS_EVERY := 0.02              # 0x821c2cb4
const DEBRIS_X := 6.0                   # 0x821bd5bc: + when mirrored (facing right), - (0x821dacec) when not
const DEBRIS_RX := 12.0                 # frand(-12, 12) (0x821c2634 / 0x821bf80c)
const DEBRIS_RY := 24.0                 # frand(-24, 24) (0x821d62b0 / 0x821cba90)
const DEBRIS_V := Vector2(0.0, -5.0)    # vt+0x1c (0x821d8f54)
const DEBRIS_ACC := Vector2(100.0, 400.0)   # vt+0x20 (0, -frand(100, 400)) (0x821c4464 / 0x821eb7e0)
const FADE := 170.0                     # 0x821dab00: colour value = +0xf3ac x 170
const SE_SHELL := 0x6e                  # SE_EN_S_GUNMAN_SHELL
const SE_LOAD := 0x6f                   # SE_EN_S_GUNMAN_SOUTEN
const SE_RIFLE := 0x6d                  # SE_EN_S_GUNMAN_RIFLE (flash launch 0x824efa88)
const SE_DIE := 0x38                    # SE_EN_ZAKO_OUT_SMALL

var param := 0
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var sub := 0
var t := 0.0                            # +0xf3b0
var t2 := 0.0                           # +0xf3b4 reload clock
var cues := 0                           # +0xf3cc bits: 1 shell, 2 load
var fired := false                      # +0xf3bc
var range_px := 320.0                   # +0xf3b8
var walk_dir := -1.0                    # +0x78 set.dat facing (never turned)
var anim_on := true                     # sprite +0x4c
var death_t := 0.0                      # +0xf3ac
var se_t := 0.0                         # +0xf3c8
var debris_t := 0.0                     # +0xf3b0 in state 6
var shots := 0
var debris := 0
var home_facing := 0                    # +0x78 as placed (set.dat flip); the sprite facing turns, the walk direction does not
## the set.dat point is the exe position = the frame pivot (102, 24), 16 px above the feet; Init 0x822e2538 registers the floor probe (0, box bottom - 1) -> EXE_DROP
func place_at(set_point: Vector2) -> void:
	position = set_point + Vector2(0, FEET_BELOW)

func _init() -> void:
	origin_shift = Vector2(-PIVOT.x, -(PIVOT.y + FEET_BELOW))   # frame pivot = the exe position; Godot position = the feet
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame) on the exe point = the frame pivot
	exe_pt = Vector2(0.0, -FEET_BELOW)

func _pivot_x() -> float:   # sprite and boxes mirror about the frame pivot (the exe position), also for the wide frames 23..25
	return 0.0

func _pt() -> Vector2:   # part 0 point = +0x58 (the part offset vt+0x3c is 0: nothing writes it)
	return position + Vector2(0.0, -FEET_BELOW)

func _tp() -> Vector2:   # +0x60 / +0x64: the target player's body middle
	if target == null:
		return _pt()
	return target.target_point() if target.has_method("target_point") else target.position

# vt+0x4c 0x822e2198: a param 0 entry also makes two mates (set.dat coordinates, 0x8224c478): param 1 at x + d 48, param 2 at x + d 24, d = +1 when it
# faces left (+0x78 < 0, behind it), -1 facing right; the same flip; the same y.
static func mates(en: Dictionary) -> Array:
	if int(en.get("param", 0)) != 0:
		return []
	var flip := int(en.flip)
	var d := -1.0 if flip != 0 else 1.0
	var out := []
	for i in 2:
		var m: Dictionary = en.duplicate()
		m.x = int(float(en.x) + d * (MATE_FAR if i == 0 else MATE_NEAR))
		m.param = i + 1
		out.append(m)
	return out

func _init_state() -> void:   # Init 0x822e2538
	exe_terrain.clear()
	exe_terrain.add_foot(Vector2(0.0, 15.0))   # one foot (0, frame 0 box bottom 40 - pivot 24 - 1); no head / walls; +0x11d stays 1
	if home_facing == 0:
		home_facing = facing
	facing = home_facing
	walk_dir = 1.0 if facing > 0 else -1.0
	state = S_WATCH_SHOOT if param == 0 else (S_WATCH_RELOAD if param == 1 else S_WATCH_STAND)
	var mode := state - S_WATCH_SHOOT
	range_px = RANGE[mode]
	play([0, 1, 3][mode], false)   # then the mode entry below restarts anims 0 / 1; mode 2 keeps anim 3 (loop 0) paused
	spr.frame = 0
	t = 0.0
	t2 = 0.0
	cues = 0
	fired = false
	death_t = 0.0
	se_t = 0.0
	_enter(mode, true)
	facing = home_facing   # Init mirrors the sprite by +0x78 after the mode entry (0x822e2538 vt+0x70 call comes last): the set.dat facing wins
	_place_sprite()

func _process_anim() -> void:
	spr.speed_scale = 1.0 if anim_on else 0.0

# 0x822e37b8 (range) / 0x822e3648 (room only): target present and in the same room (the room at its point +0x60 / +0x64 and at part 0); with the
# range test also ahead within +0xf3b8 (x from the part point toward the mirror side) and its y in point.y - 48 .. point.y + 24.
func _sees(ranged: bool) -> bool:
	if target == null or target.get("dead") == true:
		return false
	var tp := _tp()
	var p := _pt()
	if room_at.is_valid() and room_at.call(tp) != room_at.call(p):
		return false
	if not ranged:
		return true
	var x0 := p.x - range_px
	var x1 := p.x
	if facing > 0:
		x0 = p.x
		x1 = p.x + range_px
	return tp.x >= x0 and tp.x <= x1 and tp.y >= p.y - SEE_UP and tp.y <= p.y + SEE_DOWN

func _face_player() -> void:   # sprite vt+0x70(2 when target.x - part.x >= 0)
	if target != null:
		facing = 1 if _tp().x - _pt().x >= 0.0 else -1

# Mode entry 0x822e3210 / 0x822e3370 / 0x822e34f0: reset the mode's sub and clock, pick the watch or the active state.
func _enter(mode: int, ranged: bool) -> void:
	t = 0.0
	cues = 0
	match mode:
		0:
			sub = 0
			play(0, false)
			spr.frame = 0
		1:
			sub = 4
			t2 = 0.0
			play(1, false)
			spr.frame = 0
		2:
			sub = 7
			vel.x = 0.0
			anim_on = false   # +0x4c = 0 before the sight test; no anim is started here
	var seen := _sees(ranged)
	_face_player()
	if seen:
		state = mode
		if mode != 2:
			anim_on = true   # 0x8225cec0 sets +0x4c = 1 with every anim start
	else:
		state = S_WATCH_SHOOT + mode
		anim_on = false
		if mode == 2:
			vel.x = 0.0
	_process_anim()

func _think(dt: float) -> void:
	match state:
		S_SHOOT:
			_mode_shoot(dt)
		S_RELOAD:
			_mode_reload(dt)
		S_STAND:
			_mode_stand(dt)
		S_WATCH_SHOOT, S_WATCH_RELOAD, S_WATCH_STAND:
			if _sees(true):
				_enter(state - S_WATCH_SHOOT, true)
		S_DEAD:
			_dying(dt)
		S_GONE:
			vel = Vector2.ZERO
	_process_anim()

func _mode_shoot(dt: float) -> void:   # 0x822e2c30
	t += dt
	match sub:
		0:
			anim_on = true
			var step := spr.frame   # anim step counter
			if step == REARM_STEP:
				fired = false
			elif step == FIRE_STEP and not fired:
				fired = true
				_fire()
			if t >= SHOOT_T:
				sub = 1
				t = 0.0
				play(2, false)
				anim_on = true
		1:
			if t >= STAND_UP_T:
				t = 0.0
				sub = 2
				play(3, true)
				anim_on = true
				vel.x = -WALK * walk_dir
		2:
			if t >= BACK_T:
				sub = 3
				t = 0.0
				play(4, false)
				anim_on = true
				vel.x = 0.0
		3:
			if t >= CROUCH_T:
				_enter(1, false)

func _mode_reload(dt: float) -> void:   # 0x822e2e30
	t += dt
	match sub:
		4:
			t2 += dt
			if t2 >= SHELL_AT and cues & 1 == 0:
				cues |= 1
				SePlayer.play(SE_SHELL, _pt())
			if t2 >= LOAD_AT and cues & 2 == 0:
				cues |= 2
				SePlayer.play(SE_LOAD, _pt())
			if t >= RELOAD_T:
				sub = 5
				t = 0.0
				play(2, false)
				anim_on = true
		5:
			if t >= RELOAD_STAND_T:
				sub = 6
				t = 0.0
				play(3, true)
				anim_on = true
				vel.x = WALK * walk_dir   # 24 x +0x78 (no -1: the shoot mode's back-walk multiplies by 0x821f8a50 = -1)
		6:
			if t >= RELOAD_WALK_T:
				vel.x = 0.0
				_enter(2, false)

func _mode_stand(dt: float) -> void:   # 0x822e3018
	t += dt
	match sub:
		7:
			anim_on = false
			if t >= GUARD_T:
				sub = 8
				t = 0.0
				play(3, true)
				anim_on = true
				vel.x = WALK * walk_dir
		8:
			if t >= FORWARD_T:
				t = 0.0
				sub = 9
				play(4, false)
				anim_on = true
				vel.x = 0.0
		9:
			if t >= SIT_T:
				_enter(0, false)

# vt+0x6c 0x822e2768 -> flash 0x824ef958 at part 0 (fu_sg anim 5, SE 0x6d at its position) -> bullet 0x824efb68 at the flash position - (0, 10)
# (0x821f89d0), 500 px/s along the sprite facing, box 4 x 2 (docs/enemies/fu_sg.md "Shots").
func _fire() -> void:
	shots += 1
	var b := EnemyGunmanBullet.make(_pt(), facing, atk)
	CharlotteBound.tag(b, self)   # BS-C2: Summon Gunman 1862
	b.is_solid = is_solid
	b.hit = hit
	b.room_at = room_at
	if spawn_shot.is_valid():
		spawn_shot.call(b)

# OnDeath 0x822e3180: rewards (base), +0xf3ac = 1.5, state 6, vel 0, anim stopped (+0x4c = 0). State 6 (0x822e2840): SE 0x38 every 0.06 s, a p_com00
# anim 0 spark every 0.02 s, colour value = +0xf3ac x 170; below 0 hidden and removed (state 7).
func _on_death() -> void:
	death_t = DEATH_T
	se_t = 0.0
	debris_t = 0.0
	vel = Vector2.ZERO
	anim_on = false
	state = S_DEAD
	_process_anim()

func _dying(dt: float) -> void:
	var se_prev := se_t
	se_t += dt
	death_t -= dt
	debris_t += dt
	if DEATH_SE_EVERY < se_prev + dt:
		se_t = 0.0
		SePlayer.play(SE_DIE, _pt())
	if debris_t > DEBRIS_EVERY:
		debris_t = 0.0
		_debris()
	if death_t < 0.0:
		death_t = 0.0
		visible = false
		removed = true
		state = S_GONE
		return
	var c := clampf(death_t * FADE, 0.0, 255.0) / 255.0   # (v >> 1) x 0x1010100 + v: RGB follows the alpha, as the Une
	modulate = Color(c, c, c, c)

# p_com00 effect 0x8222d4d0 type 0 (ani_fire00) at part 0 + (+-6 by the mirror, 0) + (frand(-12, 12), frand(-24, 24)), velocity (0, -5),
# acceleration (0, -frand(100, 400)); plays once and frees itself.
func _debris() -> void:
	var parent := get_parent()
	if parent == null:
		return
	debris += 1
	var p := _pt() + Vector2((DEBRIS_X if facing > 0 else -DEBRIS_X) + rng.randf_range(-DEBRIS_RX, DEBRIS_RX), rng.randf_range(-DEBRIS_RY, DEBRIS_RY))
	var s := FxSprite.spark(parent, 0, p)
	if s != null:
		s.vel = DEBRIS_V
		s.accel = Vector2(0.0, -rng.randf_range(DEBRIS_ACC.x, DEBRIS_ACC.y))

func _reset() -> void:
	modulate = Color.WHITE
	visible = true
	position = spawn_pos
	vel = Vector2.ZERO
	_init_state()
