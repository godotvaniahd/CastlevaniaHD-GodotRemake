# Brauner (`brau`, boss of 00_05 = chapter 4; vtable 0x821e1f38, factory 0x82268c30, object size 0xf5b8; docs/enemies/brau.md). Built from the exe:
# Think 0x8226a990 over the jump table state 0 0x8226b0b0 / 1 0x8226b218 / 2 0x8226b498 / 3 0x8226e130 / 4 0x8226e780 / 5 0x8226f028 / 6 0x8226f8c0 /
# 7 0x82270168, picker 0x8226ad30, change state 0x82269360, aux update 0x82269cc0, hit 0x82270e18 / 0x82270e88, OnDeath 0x8226af80.
# The arena is baked into the exe (static init 0x827d3290): x 3169..3808, y 464..624, centre (3488.5, 544), floor line 594.
# BUILT: wait / intro (state 0), the picker (every cycle starts with the paint state 3; then a random shot state 4 / 5 / 6; then one cycle in three the flight
# state 2), paint (state 3: anims 0x14.., the picture sprite frame 0x92 + variant fading), the three shot states (charge anim, ink bits every 0.05 s, shot at the
# end of anim 9), the flight (state 2: bat form, wander with velocity targets, swoop, dive to the side point, fall to the floor line, reform), the death state.
# BUILT 2026-11-09 from the Opus Stage D spec (docs/enemies/brau.md): the picture object 0x8249f1b0 + serpent sweepers (BraunerPicture / BraunerSweeper / BraunerSparkle), the curse
# shot update 0x824a3fb8 (BraunerShot kind 0), the afterimage grid 0x82271d78 (BraunerGhost), flight dead path 10..14, sub 8 brake, sub 9 Hard, SE 0x13e on both parts.
# NOT BUILT / INFERRED (docs/enemies/brau.md, roadmap): the ink's knocked state 4 (entry unknown), online branches.
class_name EnemyBrauner extends EnemyBase

const INK_DY := -70.0                 # 0x821f93f0: the ink's start above part 0 (0x8226e780 / 0x8226f028 / 0x8226f8c0)
const ARENA := Rect2(3169.0, 464.0, 639.0, 160.0)   # 0x821dd554 / 558 / 55c / 560, 0x828f608c / 6090
const CENTER := Vector2(3488.5, 544.0)              # 0x8291f51c / 0x8291f520
const FLOOR_Y := 594.0                              # 0x821e01f4
enum {S_WAIT, S_HOVER, S_FLY, S_PAINT, S_CURSE, S_POISON, S_STONE, S_DEATH}

const SHOT_SCENE := preload("res://enemies/brauner/brauner_shot.gd")
const INK := preload("res://enemies/brauner/brauner_ink.gd")

var param := 0
var players: Array = []
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()           # stage hook: room id at a world point (the curse ghosts fade outside the start room, 0x823c3150)
signal boss_fight_started            # state 0 (0x8226b14c): 0x82599f08(0) = the boss cue (BgmPlayer.watch)
signal boss_music_stop               # OnDeath 0x8226af80: [0x8291d9d0]+0x24 = 1
var on_start: Callable = Callable()          # boss UI + event 5 (state 0 sub 2)
var on_picture: Callable = Callable()        # notification only: the picture object is fired (variant, x); the object itself is `picture` (BraunerPicture)
var spr2 := StepSprite.new()           # +0x108 part 1
var sub := 0                                 # +0xf3a8
var t := 0.0                                 # +0xf474
var t2 := 0.0                                # +0xf478
var alpha2 := 0.0                            # +0xf480 (0..255), part 1 colour alpha
var fall_acc := 0.0                          # +0xf484
var variant := 0                             # +0xf53c
var picker := 0                              # +0xf4a0
var tv := Vector2.ZERO                       # +0xf45c / +0xf460 velocity target
var acc := Vector2.ZERO                      # +0xf464 / +0xf468
var side_pt := CENTER                        # +0xf52c / +0xf530
var dead_flag := false                       # +0xf3b0
var finish_given := false                    # +0xf538 (the finish voice was played)
var voice_cue := -1                          # the finish voice played (0x10 / 0x11), -1 = none
var ink_count := 0                           # +0xf498
var _inks: Array = []                        # +0xf4c0 ink list (20 slots)
var shot_obj: Node = null                    # +0xf514 / 51c / 524
var shot_gone := false                       # +0xf4a8 / 9 / a
var tf := false                              # +0xf46d (first unpaused Think)
var fly_dead := false
var _spr2_off := Vector2.ZERO
var _fire_pending := false
var _ghost_mat: ShaderMaterial = null
var _started := false
var _ink_slots: Array = []                   # 20 random numbers 0..999 (+0xf564..)
var finished := false                        # +0x1d3 (set by OnDeath 0x8226af80: the stage's boss chest event)
var ghosts_on := true                         # +0xf46e
var _ghost_t := 0.0                          # +0xf3c0
var wall: BraunerWall = null                 # +0xf8[1..3] (brauner_wall.gd)
var picture: BraunerPicture = null           # the picture object 0x8249f1b0 (brauner_picture.gd): spawns the serpent sweepers
var pic := Sprite2D.new()                    # +0xf8[0]: brau00 frame 0x92 + variant, shown at the end of the paint stroke
var pic_alpha := 0.0

func _init() -> void:
	art_dir = -1
	boss = true
	target_ui_offset = Vector2(0.0, -80.0)   # Think 0x8226ad1c: (0, +0xf528 - 80) (0x821d64d0); +0xf528 = 30 while he flies as the picture (raised 30 px)
	exe_terrain = EnemyTerrain.new()   # BT-6: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (the man's feet)

func _se(cue: String) -> void:
	SePlayer.play_cue(cue, position)

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr2.sprite_frames = sf
	spr2.material = spr.material
	spr2.centered = false
	spr2.z_index = DrawOrder.FRONT   # Init: part 1 vt+0xb0(5) = layer 5, depth 0x8291f530 = 25000
	spr2.z_as_relative = false
	spr2.visible = false
	add_child(spr2)
	spr2.frame_changed.connect(_place2)   # with the step: placed in the own process it would show each new picture at the old one's offset
	track_passes()
	spr.animation_looped.connect(_on_loop)
	spr.animation_finished.connect(_on_loop)
	spr2.animation_looped.connect(_on_loop2)
	spr2.animation_finished.connect(_on_loop2)
	wall = BraunerWall.new()
	add_child(wall)
	picture = BraunerPicture.new()   # Load 0x82268c80: made once, lives with the boss
	picture.spawn = _spawn_node
	add_child(picture)
	pic.material = spr.material
	pic.centered = false
	pic.z_index = -1   # depth 0x8291f540 = 10196.6 < the body 10327.7
	pic.visible = false
	add_child(pic)
	play(0, true)

func _on_loop() -> void:   # body part: its anim reached its end / loop point (aux 0x8226b498 head, D9)
	_end_cue(cur_anim(), true)

func _on_loop2() -> void:   # part 1, separately
	_end_cue(int(String(spr2.animation).substr(1)), spr2.visible)

func _end_cue(a: int, shown: bool) -> void:   # D9: state 2, the part shown (vt+0x24), advance byte +0x4a == 0 (end / loop point this update), anim 0x20 / 0x22 / 0x23 / 0x25
	if state == S_FLY and shown and (a == 0x20 or a == 0x22 or a == 0x23 or a == 0x25):
		SePlayer.play(0x13e, position)

func _pivot_x() -> float:   # part sprites flip about the frame origin
	return 0.0

func part1(anim: int, loop := false) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	spr2.play(n)
	spr2.visible = true
	_place2()

func _place2() -> void:
	if spr2.sprite_frames == null or not sf.get_meta("offsets").has(spr2.animation):
		return
	var arr = sf.get_meta("offsets")[spr2.animation]
	if spr2.frame < arr.size():
		SpriteFlip.place(spr2, arr[spr2.frame] + origin_shift + _spr2_off, facing != art_dir, 0.0)

func cur_anim() -> int:
	return int(String(spr.animation).substr(1))

func fin() -> bool:   # the part's "+0x4a == 0": every body anim is started looped (0x8226b498, 0x8226e130, 0x8226e780 .., 0x82270168), so this is the frame of a wrap
	return pass_end()

func fin2() -> bool:
	return not spr2.is_playing()

func face_pt(p: Vector2) -> void:   # 0x82242a88
	facing = 1 if p.x >= position.x else -1

func _go(s: int) -> void:   # 0x82269360 offline
	if dead_flag:
		s = S_DEATH
	elif state == s:
		return
	state = s
	t = 0.0
	sub = 0
	variant = rng.randi_range(0, 999) % 3

func accepts_target() -> bool:   # vt+0x48 0x82270b78: with 2+ players the first pick after his wait stays (his own re-pick 0x82270be0 sits behind a step +0xf4a0 never reaches)
	return not in_coop() or state == S_WAIT

func _near_player() -> Node2D:   # 0x82270be0 (offline): the stored target, else the first player in the arena band
	return target

func _tpt() -> Vector2:
	return _pt_of(target) if target != null and is_instance_valid(target) else CENTER

func hittable() -> bool:
	return state != S_DEATH or sub < 2

func _init_state() -> void:   # Init 0x82268eb8: facing from the set.dat flip, part layers; Think state 0 drops to the floor
	_think_terrain()
	if hit != null:
		position.y = BodyProbe.exe_drop(hit, position, exe_terrain.feet[0].y + 1.0)   # base first-frame drop 0x82240cb0 (probe = box bottom)
	elif is_solid.is_valid():
		position.y = BodyProbe.drop_to_floor(is_solid, position)
	play(0, true)
	for i in 20:
		_ink_slots.append(rng.randi_range(0, 999))

func _on_hit_alive() -> void:   # vt+0x84 0x82270e88: 20 % (rand(0, 10000) / 100 < 20), voice DAM1 / DAM2 by the low bit
	var r := rng.randi_range(0, 9999)
	if r / 100 < 20 and hp > 0.0:
		_se("VX_BRN_DAM1" if (r & 1) == 0 else "VX_BRN_DAM2")

func _on_death() -> void:   # vt+0x88 0x8226af80: cue WAZA_G; in state 2 the dead flag lets the flight finish, else state 7; +0x1d3 = 1 (finished: the boss chest)
	boss_music_stop.emit()
	_se("VX_BRN_WAZA_G")
	finished = true
	if state == S_FLY:
		dead_flag = true
	else:
		dead_flag = true
		_go(S_DEATH)

## PS3-brau-1 (0x8226b498 l.49539..49550 flight, 0x82270168 l.51330..51339 state 7): once per death (guard +0xf538, shared by both sites) the final hitter (+0xf534; the target
## stands in, as Gergoth / Puppet) says FINISH1 / FINISH2 = 0x10 | ((~r >> 8) & 1), 50 / 50.
func _finish_voice() -> void:
	if finish_given:
		return
	finish_given = true
	voice_cue = 0x10 | (rng.randi() & 1)
	if target != null and is_instance_valid(target) and "def" in target:
		SePlayer.voice(voice_cue, target.position, target)

## PS3-brau-4 (vt+0x30 0x82270e18 -> 0x8225afa0): a player's attack lands only when the attacker's body point is in Brauner's room (room at +0x58); no stage map: always.
func hittable_by(attacker: Node2D) -> bool:
	if not room_at.is_valid() or not is_instance_valid(attacker) or not ("def" in attacker):
		return true   # a non-player attacker (attack bit 0 clear) always lands
	return BraunerShot.room_id(room_at, _pt_of(attacker)) == BraunerShot.room_id(room_at, position)

func contact_flags() -> int:
	return 0x40000009

# Think 0x8226a990 (every update): state 0 sets +0x11d = 1 and 0x82243b08(this, 0) (frame 0 box 0 -> probes), every other state +0x11d = 0, +0x125 = 0, counts 0.
func _think_terrain() -> void:
	if state == S_WAIT:
		exe_terrain.gravity_on = true
		register_frame_box(0)
	else:
		exe_terrain.gravity_on = false
		exe_terrain.clear()

func _think(dt: float) -> void:
	tf = true
	_think_terrain()
	if wall != null:   # 0x82271420
		wall.flipped = facing != art_dir
		wall.step(dt)
	if pic.visible and ((state == S_PAINT and (cur_anim() == 0x19 or sub == 3)) or state == S_DEATH):   # 0x8226e130 / 0x82270168: alpha = (int)(alpha - 200 dt), to 0
		pic_alpha = float(int(pic_alpha - 200.0 * dt))
		if pic_alpha <= 0.0:
			pic_alpha = 0.0
			pic.visible = false
		pic.modulate.a = pic_alpha / 255.0
	_ghost_t += dt
	if _ghost_t > 0.4:
		_ghost_t -= 0.4
		_spawn_ghost()
	if state != S_FLY:   # Think: part 1 colour fades 300 / s outside state 2
		alpha2 = maxf(alpha2 - 300.0 * dt, 0.0)
		spr2.modulate.a = alpha2 / 255.0
		if alpha2 <= 0.0:
			spr2.visible = false
	if state == S_HOVER and not dead_flag:
		_picker()
	match state:
		S_WAIT: _s_wait(dt)
		S_HOVER: _s_hover(dt)
		S_FLY: _s_fly(dt)
		S_PAINT: _s_paint(dt)
		S_CURSE, S_POISON, S_STONE: _s_shot(dt)
		S_DEATH: _s_death(dt)
	_place2()

func _dissolve(tt: float) -> void:   # 0x82270fc8(t): blood emitter 0x822287d8 (red, 100 drops / 0.1 s, speed 250, angle -pi/2, spread pi/10, gravity 200)
	var par := get_parent()
	if par == null:
		return
	var n := int(tt * 60.0)
	var d := 2.0 * (1.0 if facing != art_dir else -1.0)   # dir x 2 (0x821d8f38): +1 when the body part is flipped
	if n % 6 == 0:   # radius 12 (0x821bf80c) at (x + 2 dir, y - 45) (0x821f8fe0)
		BloodEffect.emitter(par, position + Vector2(d, -45.0), 12.0, 250.0, -PI / 2.0, 0.3141593, 200.0)
	if n % 8 == 0:   # radius 8 (0x821c0328) at (x + 2 dir, y - 20) (0x821f8b00)
		BloodEffect.emitter(par, position + Vector2(d, -20.0), 8.0, 250.0, -PI / 2.0, 0.3141593, 200.0)

func _show_pic() -> void:   # 0x8226e130 sub 2: part +0xf8[0] colour 0xffffffff, flip = body, frame 0x92 + variant
	var f = sf.get_meta("frames")[0x92 + variant]
	pic.texture = OpdLoader.held("%s/%s" % [asset_dir, f.png])
	pic.flip_h = facing != art_dir
	pic.offset = Vector2(float(f.ox), float(f.oy))
	if pic.flip_h:
		pic.offset.x = -float(f.ox) - float(f.w)
	pic_alpha = 255.0
	pic.modulate.a = 1.0
	pic.visible = true

func _spawn_ghost() -> void:   # 0x822719a8 -> 0x82271b78: a fading copy of the body frame at the body
	if not ghosts_on or get_parent() == null or not spr.visible:
		return
	var tex: Texture2D = spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	if _ghost_mat == null:
		_ghost_mat = OpdLoader.make_material(asset_dir, OpdLoader.BLEND_ADD)   # afterimage sprite blend +0x8c = 1 (D6)
	var g := BraunerGhost.make(tex, spr.position, spr.flip_h, _ghost_mat, position, z_index - 1)
	get_parent().add_child(g)

func _picker() -> void:   # 0x8226ad30
	match picker:
		0:
			picker = 1
			_go(S_PAINT)
		1:
			var r := rng.randi_range(0, 999) % 3
			picker = 2
			_ink_slots.clear()
			for i in 20:
				_ink_slots.append(rng.randi_range(0, 999))
			_go(S_CURSE + r)
		2:
			picker = 0
			if rng.randi_range(0, 1) == 0:   # rand(0, 2), upper bound excluded: 1 in 2
				side_pt = Vector2(3696.0, 550.0) if position.x <= CENTER.x else Vector2(3281.0, 550.0)   # 0x8291f54c / 0x8291f554: the opposite side
				_go(S_FLY)
			else:
				_go(S_HOVER)

func _s_wait(dt: float) -> void:   # 0x8226b0b0
	match sub:
		0:
			sub = 1
			play(0, true)
		1:
			sub = 2
		2:
			if cur_anim() == 0:
				for p in players:
					if is_instance_valid(p) and ARENA.has_point(_pt_of(p)):
						_started = true
						boss_fight_started.emit()
						if on_start.is_valid():
							on_start.call()
						sub = 3
						break
		3:
			t += dt
			if t > 3.0:
				sub = 0
				state = S_HOVER

func _s_hover(_dt: float) -> void:   # 0x8226b218: sub 0 anim 0, stands still; the picker leaves it at once
	if sub == 0:
		play(0, true)
		vel = Vector2.ZERO
		t = 0.0
		sub = 1

func _speed_anim() -> void:   # |v| / 110 (0x82270f30)
	spr.speed_scale = vel.length() * 0.00909090880304575

# ---- state 2 (flight, 0x8226b498): cases 0..9, dead path 10..14 (Stage D8 / D9)
func _s_fly(dt: float) -> void:
	if dead_flag and sub < 10:
		_finish_voice()
		sub = 10 if sub == 1 else (11 if (sub == 6 or sub == 7) else 12)
		t = 0.0
		t2 = 0.0
	var a := cur_anim()
	match sub:
		0:
			_se("VX_BRN_WAZA_A")
			play(1, true)
			sub = 1
			fall_acc = 80.0
			t = 0.0
			t2 = 0.0
			alpha2 = 0.0
			spr.speed_scale = 1.0
		1:
			if a == 1 and fin():
				play(2, true)
			alpha2 = minf(alpha2 + 300.0 * dt, 255.0)
			spr2.modulate.a = alpha2 / 255.0
			var off_y := fall_acc * t + (464.0 - position.y) - 30.0
			_spr2_off = Vector2(0.0, off_y)
			if off_y + 30.0 >= 0.0:
				if fin2():
					sub = 2
					ghosts_on = false
					z_index = DrawOrder.FRONT   # body vt+0xb0(5) + depth 0x8291f530 while it is the flying picture
					play(0x21, true)
					spr2.visible = false
					position.y -= 30.0
					target_ui_offset = Vector2(0.0, -50.0)   # +0xf528 = 30 (0x821bfa84, l.49656): the label point stays put
					t = 0.0
			else:
				t += dt
				if not spr2.visible:
					part1(1, false)
		2:
			t2 += dt
			if a == 0x21 and fin():
				play(0x22, true)
			elif a == 0x22 and fin():
				sub = 3
				play(0x23, true)
				t = 0.0
				ink_count = 0
				fall_acc = 100.0
				t2 = 0.0
				tv = Vector2(0.0, -10.0)
				acc = Vector2(2.0 if position.x <= CENTER.x else -2.0, -2.0)
				t = rng.randi_range(0, 19) * 0.1 + 5.0
				t2 = rng.randi_range(0, 19) * 0.1 + 2.5
		3:
			tv.x = clampf(tv.x + acc.x * dt * 60.0, -200.0, 200.0)
			tv.y = clampf(tv.y + acc.y * dt * 60.0, -100.0, 100.0)
			var hx := 0.25 * ARENA.size.x
			var hy := 0.25 * ARENA.size.y
			if position.x > CENTER.x + hx:
				acc.x = -10.0
			elif position.x < CENTER.x - hx:
				acc.x = 10.0
			if position.y > CENTER.y + hy:
				acc.y = -5.0
			elif position.y < 504.0:
				acc.y = 5.0
			t -= dt
			t2 -= dt
			vel = tv
			_speed_anim()
			if t > 0.0 or position.y >= FLOOR_Y:
				if t > 0.0 and t2 <= 0.0 and position.y > 544.0 and position.y < CENTER.y + hy:
					sub = 8
					acc = Vector2.ZERO
					t2 = 0.0
			else:
				var r := Rect2(CENTER.x - 0.35 * ARENA.size.x, 488.0, 0.7 * ARENA.size.x, 56.0)   # FUN_822abc00 rect: x 3264.85..3712.15, y 488..544
				if r.has_point(position):
					sub = 4
					acc = Vector2.ZERO
					t = 0.0
		4:
			_speed_anim()
			var to := side_pt - position
			var d := to.length()
			var sp := tv.length()
			var nd := (tv.normalized().lerp(to.normalized(), 0.1)).normalized() if d > 0.0 else tv.normalized()
			tv = nd * sp
			var spd := sp
			if d <= sp:
				spd = maxf(d, 50.0)
			vel = nd * spd
			t += dt
			if d <= 5.0:
				sub = 5
				t = 0.0
				t2 = 0.0
				vel = Vector2.ZERO
		5:
			spr.speed_scale = 1.0
			t += dt
			var dy := t * 80.0
			if position.y < FLOOR_Y:
				position.y += dy * dt
				vel = Vector2.ZERO
			elif fin():   # on the floor he turns until the running pass ends
				t2 = 0.0
				sub = 6
				play(0x24, true)
				t = 0.0
				vel = Vector2.ZERO
		6:
			t2 += dt
			if a == 0x24 and fin():
				play(0x25, true)
			elif a == 0x25 and fin():
				_spr2_off = Vector2(0.0, -30.0)
				part1(0x20, true)
				play(2, true)
				face_pt(CENTER)
				ghosts_on = true
				z_index = DrawOrder.ENEMY   # landing: vt+0xb0(3), depth 0x8291f548
				position.y += 30.0
				target_ui_offset = Vector2(0.0, -80.0)   # +0xf528 = 0 (l.49975)
				_se("VX_BRN_WAZA_C")
			elif a == 2:
				t += dt
				if t > 2.5:
					play(3, true)
				_spr2_off = Vector2(0.0, t * -80.0 - 30.0)
				vel = Vector2.ZERO
				if t > 1.0:
					alpha2 = maxf(alpha2 - 300.0 * dt, 0.0)
					spr2.modulate.a = alpha2 / 255.0
					if alpha2 <= 0.0:
						spr2.visible = false
			elif a == 3 and fin():
				play(0, true)
				t = 0.0
				sub = 7
		7:
			t += dt
			if t > 1.0:
				t = 0.0
				_go(S_HOVER)
				ink_count = 0
		8:
			tv *= pow(0.97, dt * 60.0)   # D8: the target velocity x 0.97 per frame (0x821f9a10), every update
			t2 += dt
			if t2 >= 0.3:
				if vel.length() > 0.0:
					_speed_anim()   # anim speed |v| / 110 when |v| > 0, then v = target
				vel = tv
			if t2 >= 1.0:
				_se("VX_BRN_WAZA_B")
				sub = 9
				var tp := _tpt()
				if tp.x <= position.x:
					tv.x = -100.0
					acc.x = -20.0
				else:
					tv.x = 100.0
					acc.x = 20.0
				tv.y = 200.0
				acc.y = -5.0
		9:
			vel = tv * (1.5 if hard else 1.0)   # D8 / D10: v = target x h (0x821f8b20 on Hard)
			spr.speed_scale = vel.length() * 0.00909090880304575 * 1.2
			tv.x = clampf(tv.x + acc.x, -200.0, 300.0)
			tv.y = clampf(tv.y + acc.y, -150.0, 150.0)
			if tv.y < -120.0:
				t2 = 100.0
				sub = 3
		10:   # D8: killed while appearing: body anim 0x27, part 1 fades 300 / s, then state 7
			_dead_fade(dt)
		11:   # killed while reforming: part 1 hidden -> 12, else as 10
			if not spr2.visible:
				sub = 12
			else:
				_dead_fade(dt)
		12:   # killed in the flight form (wander / dive / fall)
			if a < 0x20:   # not in the picture form: straight to state 7
				_go(S_DEATH)
				return
			spr.speed_scale = 1.0
			spr2.speed_scale = 1.0
			if position.y < 594.0 and Rect2(CENTER.x - 0.35 * ARENA.size.x, 488.0, 0.7 * ARENA.size.x, 56.0).has_point(position):   # 0x822abc00: x 3264.85..3712.15, y 488..544
				vel = tv
				t = 0.0
				t2 = 0.0
				sub = 13
			else:   # the sub-3 wander
				tv.x = clampf(tv.x + acc.x * dt * 60.0, -200.0, 200.0)
				tv.y = clampf(tv.y + acc.y * dt * 60.0, -100.0, 100.0)
				acc.x = -10.0 if position.x > CENTER.x + 0.25 * ARENA.size.x else (10.0 if position.x < CENTER.x - 0.25 * ARENA.size.x else acc.x)
				acc.y = -5.0 if position.y > CENTER.y + 0.25 * ARENA.size.y else (5.0 if position.y < 504.0 else acc.y)
				vel = tv
		13:   # slow down (v x 0.85 per frame) while the bat anims run 0x20 -> 0x21 -> 0x22 -> 0x23
			if position.y < 594.0:
				if a == 0x20 and fin():
					play(0x21, true)
				elif a == 0x21 and fin():
					play(0x22, true)
				elif a == 0x22 and fin():
					play(0x23, true)
				vel *= pow(0.85, dt * 60.0)
				if t > 0.5:
					t = 0.0
					t2 = 0.0
					alpha2 = 255.0
					sub = 14
			else:
				vel = Vector2.ZERO
				t = 0.0
				t2 = 0.0
				sub = 14
		14:   # fall (gravity 9.8 per frame, up to 3 s), land as the man in anim 0x27, then fade -> state 7
			if position.y < 594.0 and t < 3.0:
				vel.y += 9.8 * dt * 60.0
			elif a != 0x27 and not pass_over():   # the running anim ends its first pass first (+0x49 / +0x4a)
				vel = Vector2.ZERO
			elif a != 0x27:
				vel = Vector2.ZERO
				position.y += 30.0   # the picture form's origin is 30 px above the man's feet
				target_ui_offset = Vector2(0.0, -80.0)   # +0xf528 = 0 (dead path, l.50300)
				var n := 0
				while is_solid.is_valid() and is_solid.call(position) and n < 64:   # probe 0x823c22c0: lifted out of the floor
					position.y -= 1.0
					n += 1
				z_index = DrawOrder.EFFECT_ORTHO + 1   # body layer 3, depth 25065.5 (just above the depth-25000 effects)
				ghosts_on = true
				play(0x27, true)
				# part-1 offset kept as stored (sub 14 makes no vt+0x38 call; read 2026-11-15, brau.md "Stage G"): sub 1's last value or sub 6's rise
				part1(0x24, false)
				spr2.modulate.a = alpha2 / 255.0
			if cur_anim() == 0x27 and spr2.visible:
				var a2 := int(String(spr2.animation).substr(1))
				if a2 == 0x24 and fin2():
					part1(0x25, false)
				elif a2 == 0x25 and fin2():
					part1(0x20, true)
			if cur_anim() == 0x27:
				_dead_fade(dt, false)
	if dead_flag and sub >= 10 and state == S_FLY:   # every dead sub ends with t += dt and the dissolve (D7)
		t += dt
		_dissolve(t)

func _dead_fade(dt: float, set_anim := true) -> void:   # sub 10 / 14: part-1 alpha -= 300 dt; at <= 0 the colour is 0, alpha reset to 255 and state 7
	if set_anim and cur_anim() != 0x27:
		play(0x27, true)
	alpha2 -= 300.0 * dt
	spr2.modulate.a = maxf(alpha2, 0.0) / 255.0
	if alpha2 <= 0.0:
		alpha2 = 255.0
		spr2.visible = false
		vel = Vector2.ZERO
		_go(S_DEATH)

# ---- state 3 (paint, 0x8226e130 + the aux update 0x82269cc0 for sub 0 / 2)
func _s_paint(dt: float) -> void:
	var a := cur_anim()
	match sub:
		0:   # aux update sub 0: variant, cue WAZA_F, anim 0x14
			if target != null:
				face_pt(_tpt())
			_se("VX_BRN_WAZA_F")
			if wall != null:
				wall.target_x = _tpt().x   # aux: +0xf558 = the target point x
			if picture != null:   # aux sub 0: reset (+0x171), variant, power ATK, position (target x clamped to 3264.85 .. 3712.15, Brauner's y), side (body flip)
				picture.reset = true
				picture.configure(variant, atk, Vector2(clampf(_tpt().x, CENTER.x - 0.35 * ARENA.size.x, CENTER.x + 0.35 * ARENA.size.x), position.y), 1 if facing != art_dir else -1)
			ghosts_on = false
			play(0x14, true)
			sub = 1
		1:
			if a == 0x14 and fin():
				play(0x15, true)
				return
			if a != 0x15 or not fin():
				return
			match variant:
				0: play(0x16, true)
				1: play(0x17, true)
				_: play(0x18, true)
			sub = 2
		2:
			if a == 0x19 or not fin():
				if a == 0x19 and fin():
					play(0, true)
					sub = 3
				elif a == 0x19:
					t += dt
			else:   # aux: the picture object is fired when the stroke anim has ended
				_fire_pending = true
				if on_picture.is_valid():
					on_picture.call(variant, clampf(_tpt().x, CENTER.x - 0.35 * ARENA.size.x, CENTER.x + 0.35 * ARENA.size.x))
				if picture != null:   # aux sub 2: the stroke anim has ended -> fire (+0x170)
					picture.fire = true
				play(0x19, true)
				t = 0.0
				_show_pic()
				if wall != null:
					wall.pattern = variant + 1   # +0xf554
		3:   # until the painting is gone
			t += dt
			if not pic.visible:
				ghosts_on = true
				play(0, true)
				sub = 4
		4:
			t += dt
			if t > (3.0 if hard else 5.0):
				t = 0.0
				_go(S_HOVER)
				ink_count = 0

# ---- states 4 / 5 / 6 (0x8226e780 / 0x8226f028 / 0x8226f8c0)
func _s_shot(dt: float) -> void:
	var a := cur_anim()
	var last_a := 0x11 if state == S_CURSE else (0x13 if state == S_POISON else 0xf)
	var pre_a := 0x10 if state == S_CURSE else (0x12 if state == S_POISON else 0xe)
	match sub:
		0:
			play(0x27, true)
			face_pt(_tpt())
			t = 0.0
			_se("VX_BRN_WAZA_D")
			shot_gone = false
			shot_obj = null
			sub = 1
		1:
			t += dt
			if a == 0x27 and t > 0.1:
				play(8, true)
				t += dt
				return
			if a != 8 or not fin():
				return
			play(9, true)
			t = 0.0
			t2 = 0.0
			ink_count = 0
			_inks.clear()
			sub = 2
		2:
			t += dt
			t2 += dt
			if t2 >= 0.05:
				t2 -= 0.05
				_spawn_ink()
			if t > 1.0:
				t = 0.0
				sub = 3
		3:
			if a == 9 and fin():
				play(10, true)
				_fire_shot()
			elif a == 10 and fin():
				play(11, true)
			if cur_anim() != 0xb:
				return
			t += dt
			if t <= 1.1:
				return
			t = 0.0
			sub = 4
		4:
			if a == 0xb and fin():
				play(0xc, true)
			elif a == 0xc and fin():
				play(0xd, true)
			if cur_anim() != 0xd:
				return
			t += dt
			if t <= 0.2:
				return
			t = 0.0
			sub = 5
		5:
			if a == 0xd and fin():
				play(pre_a, true)
			elif a == pre_a and fin():
				_se("VX_BRN_WAZA_E")
				play(last_a, true)
			if cur_anim() != last_a:
				return
			t += dt
			if shot_obj != null and is_instance_valid(shot_obj) and not shot_obj.dead:
				shot_gone = false
			elif t > (3.0 if state == S_STONE else 1.0):
				shot_gone = true
			if t <= 6.0 and not shot_gone:
				return
			_go(S_HOVER)
			ink_count = 0

func _shot_origin() -> Vector2:   # aux 0x82269cc0: curse / poison at (x, y - 90), stone at (x, y - 14)
	return position + Vector2(0.0, -14.0 if state == S_STONE else -90.0)

func _spawn_node(n: Node) -> void:   # stage hook (bones list) or, in tests / the render, next to the boss
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	else:
		_add_world(n)

func _add_world(n: Node) -> void:   # no stage hook (tests / render): next to the boss, not under it
	if get_parent() != null:
		get_parent().add_child(n)
	else:
		add_child(n)

func _fire_shot() -> void:
	var kind := state - S_CURSE
	var s = SHOT_SCENE.new()
	s.kind = kind
	s.position = _shot_origin()
	s.atk = atk * 1.25
	s.aim = _tpt()
	s.facing_dir = facing
	s.is_solid = is_solid
	s.room_at = room_at
	s.hard = hard
	if kind == 1:   # the poison shot's venom droplets join the shot list like the stone children
		s.spawn_child = _spawn_node
	if kind == 2:   # aux 0x82269cc0, stone: vt+0x94(ATK) -> +0x194 (unused), vt+0x98(DEF +0xb0), vt+0x9c(resist +0xc4), then the 7 child pairs; power +0x110 stays 0
		s.atk = 0.0
		s.pairs = BraunerStone.roll_pairs(facing, hard)
		s.boss_def = def
		s.boss_resist = resist.duplicate()
		s.spawn_child = _spawn_node
	shot_obj = s
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	else:
		_add_world(s)
	for i in _inks:   # 0x82271ae0: recall every live ink to the shot's spawn point
		if is_instance_valid(i) and not i.dead:
			i.recall(s.position)
	_inks.clear()

func _spawn_ink() -> void:   # aux flag +0xf4ac: ink bit at (x, y - 70), heading (cos, sin) of 250..289 degrees
	var n: int = _ink_slots[int(t * 60.0) % 20] % 20 if _ink_slots.size() >= 20 else 0
	var ang := (250 + n if int(t * 60.0) % 2 == 0 else 270 + n) * 0.01745329238474369
	ink_count += 1
	if t >= 0.5 and _inks.size() < 20:   # +0xf4ac = 1: a listed drop (+0xf498) that the shot calls back; the code runs on into the plain one (0x82269db0): two at once
		_inks.append(_add_ink(ang))
	_add_ink(ang)   # +0xf4ac = 2 makes only this one; it flies on

func _add_ink(ang: float) -> Node2D:
	var b = INK.new()
	b.position = position + Vector2(0.0, INK_DY)
	b.heading = Vector2(cos(ang), sin(ang))
	b.is_solid = is_solid
	if spawn_shot.is_valid():
		spawn_shot.call(b)
	else:
		_add_world(b)
	return b

# ---- state 7 (0x82270168)
func _s_death(dt: float) -> void:
	vel = Vector2.ZERO
	var a := cur_anim()
	match sub:
		0:
			play(0x27, true)
			ghosts_on = true
			z_index = DrawOrder.ENEMY
			_finish_voice()   # 0x82270168 l.51330: the finish voice on the first update of state 7 (once per death)
			if picture != null:   # state 7 sub 0: the picture's reset (+0x171): the trails fade
				picture.reset = true
			t = 0.0
			sub = 1
		1:
			if a == 0x27:
				spr.speed_scale = maxf(1.0 - t * 1.5, 0.2)
				if t > 1.0:
					play(0x28, true)
					spr.speed_scale = 1.0
					_se("VX_BRN_KIZU")
			elif a == 0x28 and fin():
				play(0x29, true)
				sub = 2
				t2 = 0.0
			if cur_anim() == 0x27:
				_dissolve(t)
			t += dt
		2:   # the remains keep playing anim 0x29 (looped); the exe never removes the boss in 0x82270168 (the stage does at unload)
			t2 += dt

## Death substate two closes the target even when the picture is still fading.
func net_extra() -> Array:
	return [sub, net_part(spr2), _spr2_off, variant, pic.visible, pic_alpha, origin_shift]

func net_apply_extra(a: Array) -> void:
	sub = int(a[0])
	net_apply_part(spr2, a[1])
	_spr2_off = a[2]
	origin_shift = a[6]
	_place_sprite()
	_place2()
	if bool(a[4]) and (not pic.visible or variant != int(a[3]) or pic.flip_h != (facing != art_dir)):
		variant = int(a[3])
		_show_pic()
	pic.visible = bool(a[4])
	pic_alpha = float(a[5])
	pic.modulate.a = pic_alpha / 255.0
