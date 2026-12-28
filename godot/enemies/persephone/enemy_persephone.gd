# Persephone ("pros") per docs/enemies/pros.md. Think 0x82343830 (state +0x127dc), vt+0x6c 0x823435e8, OnDeath 0x82346150.
# She spawns with her vacuum cleaner (+0x12809 "cloaked", ctor 0x82342b28): "s" anims 11..13, dust part (anim 20) while she walks;
# close to the player she either vacuums (state 15, suction point in front) or drops the cleaner (part 3, anim 14) and fights on foot:
# welcome / walk / bow, then the swing (anim 6) or the charge (anims 15..18). Feet-origin OPD, art faces left.
class_name EnemyPersephone extends EnemyBase
const S_INIT := 0
const S_WAIT := 1           # first sight: player in the spawn room and in the (300, 300, 100) box
const S_REACQUIRE := 2      # same box, no room test
const S_WELCOME_END := 4    # anim 1 "wellcome" -> anim 2 "to walk"
const S_TO_WALK := 5
const S_WALK := 6
const S_BOW := 7
const S_APPROACH := 8       # anim 5 "wark2", attack choice
const S_CLOAK_WALK := 9
const S_SWING := 10
const S_CHARGE := 11        # anim 15 "attack2 tame"
const S_DASH := 12          # anim 16 "attack2 start"
const S_HIT := 13           # anim 17 "attack2 hit"
const S_RETURN := 14        # anim 18 "attack2 modori"
const S_VACUUM := 15        # anim 13 "s sukomi"
const S_SUCKED := 17        # a player suction point at her head: anim 9 "iya-n" for 1 s
const S_DEAD := 18
const S_FADE := 19
const S_GONE := 20

const SEE := Vector3(300, 300, 100)        # 0x82346420(left, right, up): 0x821d9470, 0x821c4464
const BOW_BOX := Vector3(120, 120, 150)    # 0x821c3110, 0x821c4468
const NEAR_BOX := Vector3(180, 180, 150)   # 0x821db888
const ATTACK_BOX := Vector3(60, 60, 150)   # 0x821c3000
const CLOAK_BOX := Vector3(80, 80, 150)    # 0x821d64d0
const SEE_DOWN := 100.0                    # 4th argument where she first sees the player (0x82343bec); 0 in every other box
const SPEED_CLOAK := 60.0                  # 0x821c3000
const SPEED_WALK := 50.0                   # 0x821c4524
const SPEED_APPROACH := 30.0               # 0x821bfa84
const SPEED_LUNGE := 120.0                 # k 1 (0x821c3110): hop velocity 120 x (dir sin 165 deg, -sin 75 deg) (listing 0x823445b4..0x823446a8)
const LUNGE_ANGLES := Vector2(2.8797933, 1.3089969)   # 0x821dfe88 / 0x821dfe8c, through the inline sin 0x822d2870
const TRAIL_ANIM := 16                     # afterimage object type 0x10 = anim 16 of her own set (load 0x82342e78)
const TRAIL := Vector3(0.3, 1.0, 0.05)     # state 11: 0x82233d28(0x821c1240, 0x82102fdc, 0x821bfa40) = life, scale0, interval
const PIECE_FRAMES := [42, 43, 44, 45]     # death pieces: part sprites +0xf8[0..3] from the table 0x821d90e4
const SPEED_SHORT_DASH := 40.0             # k 2 (0x821d8f34)
const SPEED_LONG_DASH := 200.0             # k 3 (0x821d7aa4)
const APPROACH_TICK := 36                  # state 8: still until anim 5 tick 36 (0x24)
const SWING_FX_TICK := 54                  # state 10: after anim 6 tick 54 (0x36): SE + attack effect part
const LUNGE_PAUSE := 0.2                   # k 1: 0.2 s still after the swing (0x82103d38)
const VACUUM_MIN := 2.5                    # state 15 lasts at least 2.5 s (0x821d4ac4)
const SUCKED_T := 1.0                      # state 17, solo (0x82102fdc)
const SUCK_HEAD := 32.0                    # vt+0x6c tests (x, y - 32) (0x821f8ec0)
const SUCK_AT := Vector2(48.5, -22)        # state 15 suction point (0x821f92d0 / 0x821f92e0, 0x821f92f0)
const HIT_FX_AT := Vector2(-36, -33)       # state 12: effect 2 at the centre of frame 70 box 1 (OPD, art space)
const FADE_RATE := 255.0                   # state 19: alpha per s (0x821ddf30)
const SE_CLEANER := 0x49                   # SE_EN_PUROS_CLEANER (held loop in state 15)
const SE_KICK := 0x4a                      # SE_EN_PUROS_KICK
const G := 0.5                             # +0xe8: base ctor 1.0 x 0.5 in the load 0x82342e78 (DAT_82103838): half gravity
const SE_OUT := 0x4b                       # SE_EN_PUROS_OUT

var param := 1              # set.dat / zone param (vt+0x4c 0x82342e58): cloaked (+0x12809) = (param & 0xf) != 0; 0 = on foot, no cleaner
var woke := false           # +0x12818: set by damaged (vt+0x84 0x82346138); state 1 then skips the room and box tests
var cloaked := true         # +0x12809
var speed := 0.0            # +0x127f0
var k := 0                  # +0x12804 attack kind of 0x82346870
var t := 0.0                # +0x12800
var hold := false           # +0x1280a: re-check state 8 every frame
var sucked := false         # +0x12810
var swing_fx := false       # +0x127e1
var fade := 255.0           # +0x127fc
var room_at: Callable = Callable()
var trail: AfterimageTrail = null   # +0x1281c afterimage object (0x82250a78)
var pieces: FxPieces = null          # the death piece emitter of OnDeath (tests)
var parts := {}             # OPD part index -> AnimatedSprite2D: 1 attack effect, 2 effect 2, 3 cleaner (world-fixed), 4 dust
var _looped := false
var _vac_se: AudioStreamPlayer2D = null

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame); the exe point is the feet (pivot (0, 0))
	exe_terrain.g = G   # +0xe8 = 0.5 (load 0x82342e78)

func _init_state() -> void:
	register_frame_box(0)   # Init 0x82343068 -> 0x82243b08(this, 0)
	cloaked = (param & 0xf) != 0   # set.dat param 0x82342e58 (the ctor 0x82342b28 default is 1)
	if trail == null:
		trail = AfterimageTrail.new()
		trail.setup(sf, TRAIL_ANIM, spr.material)
		trail.z_index = z_index - 1
		add_child(trail)
	if not spr.animation_looped.is_connected(_on_looped):
		spr.animation_looped.connect(_on_looped)
	_start(11 if cloaked else 0)
	state = S_WAIT

func _on_looped() -> void:
	_looped = true

func _start(anim: int, loop := true, speed_scale := -1.0) -> void:   # FUN_8225cec0: restarts the anim (arg 4 = loop); it keeps the part speed (-1 = keep, PS3-pros-1)
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	if speed_scale >= 0.0:
		spr.speed_scale = speed_scale
	spr.stop()
	spr.play(n)
	_looped = false

func _anim() -> int:
	return int(String(spr.animation).substr(1))

func ended() -> bool:   # body +0x4a clear: the anim ended (non-loop) or wrapped this frame (loop)
	return _looped or not spr.is_playing()

func has_target() -> bool:   # +0x1280b clear and a target handle +0x128b4
	return target != null and is_instance_valid(target)

func in_box(b: Vector3, down := 0.0) -> bool:   # 0x82346420(left, right, up, down): the target inside [x - l, x + r] x [y - up, y + down]
	if not has_target():
		return false
	var p := _tp()
	return p.x >= position.x - b.x and p.x <= position.x + b.y and p.y >= position.y - b.z and p.y <= position.y + down

func _tp() -> Vector2:   # 0x8224f358: the player's body centre
	return target.target_point() if target.has_method("target_point") else target.position

func face_player() -> bool:   # 0x82346618: turn toward the target; true when it turned
	if not has_target():
		return false
	var f := 1 if position.x < target.position.x else -1   # my x < target x -> side 2 (right), else (incl. equal) side 0 (left)
	if f == facing:
		return false
	facing = f
	_dust_dx = -10.0 * f   # part 4 (dust) offset (-10 right / +10 left): 0x82281500(DAT_821c123c / DAT_82103b00, 0, this, part 4)
	for i in [1, 2, 4]:
		if parts.has(i):
			_place_part(i)
	return true

func _walk(s: float) -> void:
	speed = s
	vel.x = facing * speed

func _part(i: int, anim: int, loop: bool) -> void:   # show part i (+0x108[i]) with an anim
	var p: AnimatedSprite2D = parts.get(i)
	if p == null:
		p = StepSprite.new()
		p.sprite_frames = sf
		p.material = spr.material
		p.centered = false
		p.z_index = 1
		add_child(p)
		parts[i] = p
		_sort_parts()
		p.frame_changed.connect(_place_part.bind(i))
		p.animation_finished.connect(func() -> void: if not p.sprite_frames.get_animation_loop(p.animation): p.visible = false)
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	p.visible = true
	p.stop()
	p.play(n)
	_place_part(i)

# Init 0x82343068 depths (static init 0x827e1218 / 0x827e1788, read 2026-11-09): every part at 0x82920ebc = 5000 (0x828f6f38) + 5000
# (0x821dc4f8) = 10000, + id x 0.001; the cleaner (part 3) at 0x82920f58 = 10000 + 0.002 (0x821dfc38), + id x 0.001. Larger depth draws
# later; equal depths keep the list order. So: body, parts 1, 2, 4 in index order, the cleaner on top of all of them.
const PART_ORDER := [1, 2, 4, 3]
func _sort_parts() -> void:
	for i in PART_ORDER:
		if parts.has(i):
			move_child(parts[i], -1)

func part_draw_order() -> Array:   # tests: the part indices in draw order
	var out := []
	for c in get_children():
		for i in parts:
			if parts[i] == c:
				out.append(i)
	return out

func _hide_part(i: int) -> void:   # FUN_82242718(this, 0, i, 0)
	if parts.has(i):
		parts[i].visible = false
		parts[i].stop()

var _part_at := {}   # part -> extra art-space offset
var _cleaner_at := Vector2.ZERO   # +0x127f4: world position of the dropped cleaner
var _cleaner_mirror := false
var _dust_dx := 0.0   # part 4 local offset set by the last turn
func _place_part(i: int) -> void:
	var p: AnimatedSprite2D = parts[i]
	if not sf.get_meta("offsets").has(p.animation) or p.frame >= sf.get_meta("offsets")[p.animation].size():
		return
	var o: Vector2 = sf.get_meta("offsets")[p.animation][p.frame] + _part_at.get(i, Vector2.ZERO)
	if i == 3:   # the dropped cleaner stays where it fell and keeps the facing it had (0x82346618 skips part 3)
		SpriteFlip.place(p, o, _cleaner_mirror, _pivot_x())
		p.position += _cleaner_at - position
	else:
		SpriteFlip.place(p, o, facing != art_dir, _pivot_x())
		if i == 4:
			p.position.x += _dust_dx

func _drop_cleaner() -> void:   # +0x127e3 = 1, part 3 anim 14 "soujiki die" at the current position, cloak off
	_cleaner_at = position
	_cleaner_mirror = facing != art_dir
	_part(3, 14, false)
	cloaked = false

func _process(_dt: float) -> void:
	if trail != null and trail.shown:   # the trail object follows her (vt+0x18 in states 11 / 12) and records a sample each drawn frame
		trail.record(global_position, facing != art_dir, _pivot_x())
	if parts.has(3) and parts[3].visible:
		_place_part(3)

func _vacuum_se(on: bool) -> void:   # SE 0x49 held as a loop handle (+0x12824)
	if not on:
		if _vac_se != null and is_instance_valid(_vac_se):
			_vac_se.queue_free()
		_vac_se = null
		return
	SePlayer.played.append(SePlayer.cue(SE_CLEANER))
	if not SePlayer.enabled or _vac_se != null:
		return
	var s := SePlayer.loop_stream(SePlayer.cue(SE_CLEANER))
	if s == null:
		return
	_vac_se = AudioStreamPlayer2D.new()
	_vac_se.stream = s
	_vac_se.playback_type = AudioServer.PLAYBACK_TYPE_STREAM   # web "Sample" playback ignores loop points (BgmPlayer.create)
	_vac_se.max_distance = SePlayer.DIST_MAX
	_vac_se.attenuation = 0.0   # the level carries the exe distance curves (SePlayer.level_db)
	_vac_se.volume_db = SePlayer.level_db(SePlayer.cue(SE_CLEANER), global_position)
	add_child(_vac_se)
	_vac_se.play()

func _lost() -> void:   # target lost: stand, wait anim, re-acquire (state 2)
	vel.x = 0.0
	_start(11 if cloaked else 0)
	state = S_REACQUIRE

func _cloak_walk() -> void:   # speed 60, anim 12 "s walk", dust part 4 anim 20, -> 9
	_walk(SPEED_CLOAK)
	_start(12)
	_part(4, 20, true)
	state = S_CLOAK_WALK

func _reveal() -> void:   # drop the cleaner, approach at 30 (states 9 / 15)
	_drop_cleaner()
	_walk(SPEED_APPROACH)
	state = S_APPROACH

func pick_attack(dx: float) -> int:   # 0x82346870 (CONFIRMED)
	var f := clampf(dx / 60.0, 0.5, 1.5)
	var v := float(rng.randi_range(0, 99)) * f
	if v < 0.0 or v <= 35.0:
		return 0
	if v <= 70.0:
		return 2
	var r := float(rng.randi_range(0, 99))
	return 3 if hold or r > 50.0 else 1

func streams_late_parts() -> bool:   # parts are made on demand in the think
	return true

func _think(dt: float) -> void:
	drop_far_target(position)   # driver 0x82343490
	# vt+0x6c 0x823435e8 (solo): a player suction point at (x, y - 32) sets +0x12810
	if not sucked and SuctionPoints.hit(true, position + Vector2(0, -SUCK_HEAD)):
		sucked = true
	if hp > 0.0 and state != S_SUCKED and state < S_DEAD and sucked:   # Think head: -> 17
		if cloaked:
			_drop_cleaner()
		vel.x = 0.0
		_start(9)
		state = S_SUCKED
		t = 0.0
		SePlayer.play_cue("VX_PROS_SKIRT", position)
	else:
		_states(dt)
	if state == S_VACUUM:   # hitboxes 0x82345818: suction point in front while vacuuming
		SuctionPoints.add(false, position + Vector2(SUCK_AT.x * facing, SUCK_AT.y))
	_looped = false

func _states(dt: float) -> void:
	match state:
		S_INIT:
			_start(11 if cloaked else 0)
			state = S_WAIT
		S_WAIT, S_REACQUIRE:
			if not has_target():
				return
			if state == S_WAIT:
				var up := Vector2(0, -8)   # +0xe4 spawn room vs the target's room (0x823c3150); points just above the floor line
				var same_room: bool = not room_at.is_valid() or room_at.call(_tp() if target.has_method("target_point") else target.position + up) == room_at.call(spawn_pos + up)
				if not woke and (not same_room or not in_box(SEE, SEE_DOWN)):   # +0x12818 (damaged) skips both tests
					return
			elif not in_box(SEE, SEE_DOWN):
				return
			face_player()
			if cloaked:
				_cloak_walk()
			else:
				_start(1)
				SePlayer.play_cue("VX_PROS_WELCOME", position)
				state = S_WELCOME_END
		S_WELCOME_END:
			if ended():
				face_player()
				_start(2)
				state = S_TO_WALK
		S_TO_WALK:
			if ended():
				face_player()
				_walk(SPEED_WALK)
				_start(3)
				state = S_WALK
		S_WALK:
			if not ended():
				return
			if not has_target():
				_lost(); return
			if face_player():
				vel.x = facing * speed
			if in_box(BOW_BOX):
				vel.x = 0.0
				_start(4)
				SePlayer.play_cue("VX_PROS_LETSGO", position)
				state = S_BOW
		S_BOW:
			if not ended():
				return
			if not has_target():
				_lost(); return
			face_player()
			_walk(SPEED_APPROACH)
			state = S_APPROACH
		S_APPROACH:
			_approach()
		S_CLOAK_WALK:
			if not ended():
				return
			if not has_target():
				_lost(); return
			if face_player():
				vel.x = facing * speed
			if not in_box(CLOAK_BOX):
				return
			_hide_part(4)
			if float(rng.randi_range(0, 99)) > 15.0:   # 0x821c4528
				vel.x = 0.0
				t = 0.0
				_start(13)
				_vacuum_se(true)
				state = S_VACUUM
			else:
				_reveal()
		S_SWING, S_RETURN:
			if state == S_SWING and not swing_fx and _tick() > SWING_FX_TICK:
				SePlayer.play_cue("VX_PROS_ATK", position)
				SePlayer.play(SE_KICK, position)
				spr.speed_scale = 1.0
				swing_fx = true
				_part(1, 7, false)
			if not ended() or not _grounded():
				return
			if not has_target():
				vel.x = 0.0; _lost(); return
			if k == 1 and t <= LUNGE_PAUSE:
				vel.x = 0.0
				t += dt
				return
			swing_fx = false
			face_player()
			if k == 1 or float(rng.randi_range(0, 99)) > 40.0:   # 0x821d8f34
				hold = false
				_walk(SPEED_APPROACH)
			else:
				vel.x = 0.0
				hold = true
			state = S_APPROACH
		S_CHARGE:
			if not ended():
				return
			trail.start(TRAIL.x, TRAIL.y, TRAIL.z)   # afterimage on (state 11, 0x82233d28)
			vel.x = facing * speed
			_start(16, true, 1.0)   # vt+0xec(1.0) (0x82344e2c)
			SePlayer.play_cue("VX_PROS_ATK", position)
			state = S_DASH
		S_DASH:
			if not ended():
				return
			vel.x = 0.0
			trail.stop()   # +0x54 / +0x55 = 0: no new samples; the ghosts live out their 0.3 s (draw 0x82234738)
			_part_at[2] = HIT_FX_AT
			_part(2, 19, false)
			_start(17)
			state = S_HIT
		S_HIT:
			if ended():
				_start(18)
				state = S_RETURN
		S_VACUUM:
			t += dt
			if not ended() or t < VACUUM_MIN:
				return
			if not has_target():
				vel.x = 0.0
				_vacuum_se(false)
				_lost(); return
			face_player()
			_vacuum_se(false)
			if float(rng.randi_range(0, 99)) <= 50.0:   # 0x821c4524
				_reveal()
			else:
				_cloak_walk()
		S_SUCKED:
			for i in [1, 2, 4]:
				_hide_part(i)
			t += dt
			if t < SUCKED_T:
				return
			vel.x = 0.0
			sucked = false
			t = 0.0
			face_player()
			state = S_APPROACH
		S_DEAD:
			if not spr.is_playing():
				fade = 255.0
				state = S_FADE
		S_FADE:
			fade -= FADE_RATE * dt
			if fade > 0.0:
				modulate.a = fade / 255.0
			else:   # the death pieces (0x82346980 / 0x82346d28) are FxPieces
				modulate.a = 0.0
				visible = false
				removed = true
				state = S_GONE

func _approach() -> void:   # state 8
	if _anim() != 5:
		_start(5)
	if _tick() < APPROACH_TICK:
		vel.x = 0.0
	else:
		_walk(SPEED_APPROACH)
	if not hold and not ended():
		return
	if not has_target():
		_lost(); return
	if face_player():
		vel.x = facing * speed
	if not in_box(NEAR_BOX):
		_walk(SPEED_WALK)
		_start(3)
		state = S_WALK
		return
	if not in_box(ATTACK_BOX):
		return
	vel.x = 0.0
	k = pick_attack(absf(position.x - target.position.x))
	match k:
		0:
			_start(6, true)
			state = S_SWING
		1:
			SePlayer.play_cue("VX_PROS_ATK", position)
			speed = SPEED_LUNGE
			vel = Vector2(sin(LUNGE_ANGLES.x) * facing, -sin(LUNGE_ANGLES.y)) * SPEED_LUNGE   # a hop (31.1 dir, -115.9) px/s; state 10 waits for the floor
			t = 0.0
			_start(6, false, 1.5)   # vt+0xec(1.5) (0x821c67c8)
			state = S_SWING
		_:
			speed = SPEED_LONG_DASH if k == 3 else SPEED_SHORT_DASH
			_start(15, true, 0.5 if k == 3 else -1.0)   # k 3: vt+0xec(0.5) (0x82103838)
			state = S_CHARGE

func _on_hit_alive() -> void:   # damaged 0x82346138: +0x12818 = 1
	woke = true

func contact_boxes() -> Array:   # vt+0x9c 0x82345818: box 0 always 0x40000009 (hurt + contact), box 1 0x40000001 unless anim 13
	var bs := boxes()
	if bs.size() <= 1:
		return bs
	return [bs[0]] if _anim() == 13 else bs.slice(0, 2)

func _grounded() -> bool:   # 0x82240348(this, 1, 0): floor under the feet
	return not exe_terrain.in_air

func _on_death() -> void:   # OnDeath 0x82346150
	_vacuum_se(false)
	SePlayer.play_cue("VX_PROS_OUT", position)
	SePlayer.play(SE_OUT, position)
	vel = Vector2.ZERO
	if trail != null:
		trail.stop()   # as at the end of the dash
	_spawn_pieces()
	_start(10, false)
	if cloaked and not (parts.has(3) and parts[3].visible):
		_drop_cleaner()
	for i in [1, 2, 4]:
		_hide_part(i)
	state = S_DEAD

# OnDeath starts the base piece emitter (+0xf3a4) with the load 0x82342e78 settings: 2.5 s, a spawn every 0.2 s (first at once,
# timer 0.21), 1..3 pieces at body + (-12..12, -5..0), random spin, fade 0.5 .. 1.0 s (FxPieces). Frames 42..45 of her set.
func _spawn_pieces() -> void:
	if get_parent() == null:
		return
	var fx := FxPieces.new()
	fx.duration = 2.5; fx.interval = 0.2; fx.spawn_t = 0.21; fx.count = 3; fx.rand_count = true; fx.rand_spin = true
	fx.x_range = Vector2i(-12, 12); fx.y_range = Vector2i(-5, 0); fx.fade_from = 0.5; fx.fade_to = 1.0
	fx.origin = position
	fx.material = spr.material
	fx.z_index = z_index + 1
	var frames: Array = sf.get_meta("frames")
	for i in PIECE_FRAMES:
		if i < frames.size() and frames[i].png != null:
			fx.textures.append({"tex": OpdLoader.held(asset_dir + "/" + frames[i].png), "offset": Vector2(frames[i].ox, frames[i].oy)})
	get_parent().add_child(fx)
	pieces = fx

func _reset() -> void:
	_vacuum_se(false)
	for i in parts:
		_hide_part(i)
	modulate.a = 1.0
	fade = 255.0
	woke = false
	sucked = false
	hold = false
	swing_fx = false
	t = 0.0
	position = spawn_pos
	_init_state()

func _exit_tree() -> void:
	_vacuum_se(false)
