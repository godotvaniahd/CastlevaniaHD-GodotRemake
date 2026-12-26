# Imp ("imp") per docs/enemies/imp.md. Factory 0x8232a068 (0xf49c bytes, vtable 0x821e4500), Think 0x8232b1c0 (states +0xf3b0 0..9,
# u16 jump table 0x821df430), vt+0x6c 0x8232a8e8 (shot / grab driver), param 0x82329ba0, Init 0x8232a210, OnDeath 0x8232dea8.
# A flying devil: hidden or hovering until a player is in range, then keeps a random distance band from the player and every 7 s
# picks (rand % 15) a swoop (5), a possession (6) or a Sickle Moon cast (7). Velocity integrates an acceleration (+0xf3cc) and is
# capped at 100 px/s outside the swoop. Steering read from the VMX128 decompile (lanes fixed 2026-10-30) and the listing (state 6 subs).
class_name EnemyImp extends EnemyBase
const S_INIT := 0
const S_HIDDEN := 1
const S_HOVER := 2
const S_APPEAR := 3
const S_CHASE := 4
const S_SWOOP := 5
const S_POSSESS := 6
const S_CAST := 7
const S_DEAD := 9
const S_GONE := 10

const CAP := 100.0                    # 0x821c4464, end of Think while +0xf3d4
const K := 5.0                        # 0x821f8a10 (all four lanes 5)
const PULL := 1.2                     # 0x821c0710: far pull acc = d / |d| x (1.2 |d| + PULL_EPS) - v
const PULL_EPS := -4.76837e-6         # 0x828f6ca4 (0xb6a00000)
const SIDE_ACC := 150.0               # 0x821c4468 = 150, 0x821dc080 = -150, 0x821f8fd0 = 150 (per-frame acc.y step)
const ABOVE := 48.0                   # 0x821f94b0..bc (-48 lanes)
const ATTACK_EVERY := 7.0             # 0x821d87bc
const APPEAR_T := 2.0                 # 0x821d8f38: fade +0xf3c4 at 0.5 per s (0x82103838)
const SWOOP_WIND := 0.75              # 0x82103380
const SWOOP_BACK := 160.0             # +0xf3ec = 0x821be488
const SWOOP_ACC := 2000.0             # +0xf3f0 = 0x82103664
const SWOOP_BRAKE := Vector2(3.5, 5.0) # 0x821f99e0, 0x821f8a10
const SWOOP_LIFT := 700.0             # 0x821f99d0
const BOB := 16.0                     # +0xf430 = 0x821bdd38 (bob strength; decays to 0 in wind-ups)
const BOB_SPEED := 200.0              # 0x828f6cb4: bob amplitude = strength / 200 x (200 - |v|)
const CAST_WIND := 0.5                # 0x82103838
const CAST_HOLD := 1.5                # +0xf410 = 0x821c67c8
const CAST_RECOIL := 10.0             # 0x821f89d0
const CAST_AT := 18.0                 # 0x821f8f00 along the aim, then y - 4 (0x821f8d50); vt+0x6c 0x8232a948..0x8232ab04
const POS_STOP := 1.0                 # state 6 sub 1
const POS_SHAKE := 1.2                # 0x821c0710, period 0.3 s (0x828f6cac), 12 px (0x821bf80c)
const POS_STEPS := [0.7, 1.4, 2.1]   # sub 3 step ends 0x82103bc8 / 0x821c4a98 / 0x821c0aac
const POS_ACC := 80.0                 # 0x821d64d0 (0x821c3004 = -80): sub 3 accelerations
const POS_HOME := 100.0               # 0x821f8f10: sub 4 acc = dir x 100 - v
const POS_UP := 8.0                   # 0x821f8980: sub 6 sits 8 px above the player's box top
const POS_FOLLOW := 10.0              # 0x821f89d0: sub 6 v = 10 x (anchor - old position)
const POS_GIVE_UP := 4.0              # 0x821c070c
const POS_GRAB := 10.0                # vt+0x6c: +0xf404 < 10 (0x82103b00); +0xf404 starts at 11 (0x821c3484)
const POS_HOLD := 3.0                 # 0x821be748
const STUCK := 0.2                    # control object 0x822e9f58: same position for 0.2 s (0x82103d38) flips the forced side
const SE_APPEAR := 0xbe
const SE_SWOOP := 0x41
const SE_POSSESS := 0xbc
const SE_LATCH := 0xbd
const SE_DIE := 0x38
const HARMLESS_T := 2.0               # 0x828f6cb8: state 4 clears +0xf435 after 2 s (timer +0xf438)
const BOX_FLAGS := 0x40001009         # vt+0x9c 0x8232e238: frame box 0 of part 0, dark (0x1000) body + contact
const BOX_SWOOP := 0x80               # ... | 0x80 (spear) in state 5 sub 2 (the dash); bit 0 (contact) cleared while +0xf435
const SPARK_PAL := 6                  # death spark palette shift (0x8232dc80)
const SMOKE_COLOR := Color(1.0, 0.2, 1.0)   # death blob colour 0xFF33FF99 (global 0x828f6cc0; alpha byte 0x99 = FxBlob.ALPHA)

var param := 0
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()   # stage hook: the Sickle Moon (EnemySickleMoon) joins stage.bones
var starts_hidden := false            # +0xf440 (param low nibble 0)
var appear_now := false               # +0xf441 (param low nibble 2)
var range_px := 256.0                 # +0xf444 = next nibble x 16, 0 -> 256 (0x821d9a34)
var near := 50.0                      # +0xf3d8 = frand(30, 70)
var far := 100.0                      # +0xf3dc = frand(80, 120)
var acc := Vector2.ZERO               # +0xf3cc / +0xf3d0
var capped := true                    # +0xf3d4
var sub := 0                          # +0xf3b4 / +0xf3b8 / +0xf3bc
var t := 0.0                          # +0xf3c0 / +0xf3fc
var attack_t := 0.0                   # +0xf41c
var bob_t := 0.0                      # +0xf42c
var bob := BOB                        # +0xf430
var aim := Vector2.ZERO               # +0xf3f4 / +0xf414
var swoop_x := 0.0                    # +0xf3e0: target x at the swoop start
var swoop_left := false               # +0xf3e8: target x < body x at the swoop start
var appear_t := 0.0                   # +0xf3c4
var shown := true
var casts := 0
var held: Node = null                 # +0xf400 possessed player
const BODY_PIVOT := Vector2(-14, -16)   # OPD frames 0..5 pivot (14, 16)
const SMOKE_PIVOT := Vector2(-8, -8)    # OPD frames 6..17 pivot (8, 8)
const ESCAPE_PRESSES := 10            # +0xf40c reaches 10 -> release (0x8232a738)
# The 13 buttons of 0x8224fc58 in mask bit order (pad ids 0x821e186c): d-pad, A X Y B, RB LB, RT LT, Start. Back, L3 and R3 never count. Physical buttons, not the
# remapped actions; the actions beside them are for the keyboard (ours).
const ESCAPE_PAD := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_B,
	JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER, -1, -1, JOY_BUTTON_START]
const ESCAPE_TRIGGERS := {10: JOY_AXIS_TRIGGER_RIGHT, 11: JOY_AXIS_TRIGGER_LEFT}
const ESCAPE_ACTIONS := [&"left", &"right", &"up", &"down", &"jump", &"attack", &"attack2", &"soul", &"guardian", &"backdash", &"interact", &"item", &"pause"]
var force_side := 1                   # control object +0x1c
var stuck_t := 0.0
var esc_mask := 0                     # +0xf408: the pad mask of the last poll
var esc_n := 0                        # +0xf40c: fresh presses so far
var last_held_pos := Vector2.INF
var spin := 1.0                       # +0xf434 death spin sign
var home_room := -1                   # +0xf3a4 room id at the spawn
var harmless := false                 # +0xf435: box without the contact bit (hidden from Init, possession start until 2 s of chase)
var harmless_t := 0.0                 # +0xf438

func _init_state() -> void:   # Init 0x8232a210 + param 0x82329ba0 + load 0x8232a0b8
	origin_shift = BODY_PIVOT   # the object position is the OPD frame pivot of every frame (header +0x21 / +0x23, as the Une): body frames 0..5 (14, 16), smoke frames 6..17 (8, 8) (checklist 2026-11-02; was (14, 14) INFERRED)
	z_index = DrawOrder.FRONT   # Init 0x8232a210: part vt+0xb0(5) = sprite +0x78 = 5 (render layer, SRN2D_FRONT)
	spr.speed_scale = 1.0       # Init: part +0x4c = 1 = play mode (0x823d6ed0 hands it to the advance 0x823d3330: 1 advances, 0 holds, 2 backwards)
	_setup_optcam()
	var lo := param & 0xf
	starts_hidden = lo == 0
	appear_now = lo == 2
	var n := (param >> 4) & 0xf
	range_px = 256.0 if n == 0 else n * 16.0
	near = rng.randf_range(30.0, 70.0)
	far = rng.randf_range(80.0, 120.0)
	attack_t = rng.randf_range(0.0, 3.0)
	bob_t = 0.0 if starts_hidden else rng.randf_range(0.0, 1.0)   # Init: +0xf42c = frand(0, 1) for shown imps only
	harmless = starts_hidden   # Init: +0xf435 = 1 hidden, 0 shown
	harmless_t = 0.0
	bob = BOB
	capped = true
	_show(not starts_hidden)
	_set_cloak(1.0 if starts_hidden else 0.0)   # Init: part 0 sprite +0x4c = 1 hidden / 0 shown; part 1 (smoke) sprite +0x4c = 0
	_smoke(false)
	play(0, true)
	home_room = room_at.call(position) if room_at.is_valid() else 0
	vel = Vector2.ZERO
	acc = Vector2.ZERO
	state = S_HIDDEN if starts_hidden else S_HOVER   # state 0: (+0xf440 == 0) + 1 ... (LZCOUNT form): hidden imps wait in 1

func _show(on: bool) -> void:
	shown = on
	spr.visible = on

# The target point: player method 0x82448730 = position + the centre of the player's box (+0x980..+0x98c), the body centre, not the feet
# (Think prologue, the room test of states 1 / 2, OnDeath). Godot: Player.target_point().
func _rel() -> Vector2:
	return _tp() - position if target != null else Vector2(99999, 99999)

func _in_range() -> bool:   # states 1 / 2: |dx| and |dy| under +0xf444, same room
	var d := _rel()
	if absf(d.x) >= range_px or absf(d.y) >= range_px:
		return false
	return not room_at.is_valid() or room_at.call(_tp()) == home_room

func _face_side() -> void:   # sprite vt+0x70(0 / 2) by the target side
	if target != null and _tp().x != position.x:
		facing = 1 if _tp().x > position.x else -1

func streams_late_parts() -> bool:   # the smoke layer is made in the think
	return true

func _think(dt: float) -> void:
	if state != S_DEAD and state != S_GONE and target != null and target.get("dead") == true and state != S_HIDDEN and state != S_HOVER:
		state = S_HOVER   # no living target (0x8245cd58 == 0) -> 2
	if state != S_POSSESS:
		_release()
	_update_appear(dt)
	match state:
		S_HIDDEN:
			vel = Vector2.ZERO
			acc = Vector2.ZERO
			if appear_now:
				SePlayer.play(SE_APPEAR, position)
				_start_appear()
				state = S_HOVER
			elif _in_range():
				state = S_APPEAR
		S_HOVER:
			vel = Vector2.ZERO
			acc = Vector2.ZERO
			if _in_range():
				state = S_CHASE
			_bob(dt)
		S_APPEAR:
			_face_side()
			SePlayer.play(SE_APPEAR, position)
			_start_appear()
			state = S_CHASE
		S_CHASE:
			_face_side()
			_bob(dt)
			if harmless:   # 0x8232b910: +0xf438 += dt while +0xf435; over 2 s -> 0, flag cleared
				harmless_t += dt
				if harmless_t > HARMLESS_T:
					harmless_t = 0.0
					harmless = false
			_chase(dt)
		S_SWOOP:
			_swoop(dt)
		S_POSSESS:
			_face_side()
			_possess(dt)
		S_CAST:
			_cast(dt)
		S_DEAD:
			_dying(dt)
			return
		S_GONE:
			return
	vel += acc * dt   # 0x822fd040 (acc x dt) + 0x8232e528
	if capped and vel.length() > CAP:
		vel = vel.normalized() * CAP

# 0x8232d750 mode 0 (+0xf3c8 = 0, +0xf3c4 = 2): the first update shows part 0 and clears +0xf435 (the contact bit comes back at once); part 0's sprite
# (vt+0x98 = part +4) +0x4c = clamp(timer x 0.5, 0, 1) runs 1 -> 0 over 2 s: the optcam amount (shader c6.z): the imp comes out of a see-through lens
# of the background and turns solid (palette_sprite_optcam.gdshader; was an alpha fade, 2026-11-07).
func _start_appear() -> void:
	harmless = false
	harmless_t = 0.0
	appear_t = APPEAR_T
	_show(true)
	_set_cloak(1.0)

func _update_appear(dt: float) -> void:
	if appear_t > 0.0:
		appear_t = maxf(appear_t - dt, 0.0)
		_set_cloak(clampf(appear_t * 0.5, 0.0, 1.0))

# Part draw vt+0x1c 0x8225cd88 -> 0x823d6ed0 forces the sheet's shader index (+0x5c) to 5 = "dchd_opd_optcam" for every part of the imp (draw 0x8232e0a8;
# a petrified imp draws through vt+0xc 0x8225c688 -> 0x823d31c8 without the override = plain palette shader). Shader constants (0x823d1938 layer 5):
# c5 = (quad centre x, y, half width, half height) in screen pixels, c6 = (1 / screen w, 1 / screen h, sprite +0x4c, sprite +0x50); the sprite ctor
# 0x823d2130 sets +0x4c = 1.0, +0x50 = 0.5 and the Imp never writes +0x50.
const OPTCAM_POWER := 0.5   # sprite +0x50 (ctor 0x823d2130: DAT_82103838 = 0.5)
var cloak := 0.0            # part 0 sprite +0x4c
var _optcam_mat: ShaderMaterial = null
var _plain_mat: Material = null
var _smoke_mat: ShaderMaterial = null
var smoke_spr: AnimatedSprite2D = null   # part 1 (sprite list part 1: anim 1 smoke, pivot (8, 8))
func _setup_optcam() -> void:
	if spr.material is ShaderMaterial and _optcam_mat == null:
		_optcam_mat = Optcam.material(spr.material, 0.0, OPTCAM_POWER)
		_plain_mat = spr.material
		_smoke_mat = _optcam_mat.duplicate()
		_smoke_mat.set_shader_parameter("amount", 0.0)
		spr.material = _optcam_mat
	if smoke_spr == null and sf != null:
		smoke_spr = StepSprite.new()
		smoke_spr.sprite_frames = sf
		smoke_spr.centered = false
		smoke_spr.material = _smoke_mat
		smoke_spr.visible = false
		add_child(smoke_spr)   # drawn after part 0 (parts list order)
		smoke_spr.frame_changed.connect(_place_smoke)

func _set_cloak(a: float) -> void:
	cloak = a
	if _optcam_mat != null:
		_optcam_mat.set_shader_parameter("amount", a)

# Think sub 5 (0x8232cb6c..0x8232cbd8): part 1 vt+0x40 at (player x, player y - 8) = the imp's own point, shown (0x82242718(this, 1, 1, 0)), anim 1 looped
# (0x8225cec0); part 0 stays shown and keeps flapping. Hidden again by the release 0x8232d528 (part 1 vt+0x20(0)). Part 1 has no flip call (Init flips part 0 only).
func _smoke(on: bool) -> void:
	if smoke_spr == null:
		return
	smoke_spr.visible = on
	if on:
		sf.set_animation_loop(&"a001", true)
		smoke_spr.play(&"a001")
		_place_smoke()
	else:
		smoke_spr.stop()

func _place_smoke() -> void:
	if smoke_spr == null or not sf.get_meta("offsets").has(smoke_spr.animation):
		return
	var offs: Array = sf.get_meta("offsets")[smoke_spr.animation]
	if smoke_spr.frame < offs.size():
		smoke_spr.position = offs[smoke_spr.frame] + SMOKE_PIVOT

# c5 per draw: the quad of the drawn frame in screen pixels (Godot: the sprite rect through the canvas and final transforms).
func _process(_dt: float) -> void:
	Optcam.update_quad(spr, _optcam_mat)
	Optcam.update_quad(smoke_spr, _smoke_mat)

func _bob(dt: float) -> void:   # 0x8232d950: body part offset (0, sin(2 pi phase) x strength / 200 x (200 - |v|)), |v| from the frame start
	bob_t += dt
	_bob_offset = Vector2(0, sin(bob_t * TAU) * bob / BOB_SPEED * (BOB_SPEED - vel.length()))
	_place_sprite()

var _bob_offset := Vector2.ZERO
func _place_sprite() -> void:
	origin_shift = SMOKE_PIVOT if spr.animation == &"a001" else BODY_PIVOT   # per-frame OPD pivot: anim 1 (smoke) frames are 8 x 8 / 16 x 16 about (8, 8)
	super()
	spr.position += _bob_offset

## vt+0x9c 0x8232e238: the frame box sits at the part's drawn point (vt+0x48 = position + offset), so it bobs and shakes with the body.
func boxes() -> Array:
	return super().map(func(b: Rect2) -> Rect2: return Rect2(b.position + _bob_offset, b.size))

# State 4 (0x8232b910): attack clock first (min(t, 7) + dt). Farther than +0xf3dc -> pull in (acc = 1.2 d - v); |dx| >= +0xf3d8 -> brake
# (acc = -5 v), acc.y = -150 while lower than 48 px above the target, pick when the clock is over 7 s; closer -> acc.x = +-150 away, and
# acc.y -= 150 every frame while low (it accumulates; the 100 px/s cap holds the speed), else acc.y = -5 vy.
func _chase(dt: float) -> void:
	var d := _rel()
	attack_t = minf(attack_t, ATTACK_EVERY) + dt
	var dist := d.length()
	if dist > far:
		acc = d / dist * (dist * PULL + PULL_EPS) - vel
		return
	var low := position.y > _tp().y - ABOVE
	if absf(d.x) >= near:
		acc = -vel * K
		if low:
			acc.y = -SIDE_ACC
		if attack_t > ATTACK_EVERY:
			_pick_attack()
			attack_t = 0.0
		return
	acc.x = -SIDE_ACC if position.x < _tp().x else SIDE_ACC
	if low:
		acc.y -= SIDE_ACC
	else:
		acc.y = -vel.y * K

func _pick_attack() -> void:   # 0x8232d668: rand % 15: < 5 swoop, < 10 possess, else cast
	var r := rng.randi() % 15
	sub = 0
	t = 0.0
	state = S_SWOOP if r < 5 else (S_POSSESS if r < 10 else S_CAST)

# State 5 (0x8232bd90): faces, saves the target x (+0xf3e0) and its side (+0xf3e8), aim = normalize(d); 0.75 s back-off
# (vel = -aim x 160 x (1 - 4t/3)^2), then acc = aim x 2000 + SE 0x41 (no cap) until the body x crosses the saved target x, then 1 s brake
# (acc = (-3.5 vx, -5 vy - 700)) and back to 4. Target straight above / below (dx == 0): straight back to 4.
func _swoop(dt: float) -> void:
	match sub:
		0:
			var d := _rel()
			if d.x == 0.0:
				state = S_CHASE
				return
			_face_side()
			swoop_x = _tp().x
			swoop_left = swoop_x < position.x
			aim = d.normalized()
			acc = Vector2.ZERO
			capped = false
			t = 0.0
			sub = 1
		1:
			t += dt
			if t >= SWOOP_WIND:
				acc = aim * SWOOP_ACC
				sub = 2
				SePlayer.play(SE_SWOOP, position)
			else:
				var s := 1.0 - t / SWOOP_WIND
				vel = -aim * SWOOP_BACK * s * s
		2:
			if (swoop_x < position.x) != swoop_left:
				sub = 3
				t = 0.0
		3:
			acc = Vector2(-vel.x * SWOOP_BRAKE.x, -vel.y * SWOOP_BRAKE.y - SWOOP_LIFT)
			t += dt
			if t > 1.0:
				sub = 0
				capped = true
				state = S_CHASE

# State 7 (Sickle Moon, 0x824de900 = Charlotte's spell object): 0.5 s wind-up (bob fades, brake), aim, cast 18 px along the aim, 1.5 s hold,
# recoil -aim x 10, back to 4.
func _cast(dt: float) -> void:
	match sub:
		0:
			_face_side()
			t = 0.0
			sub = 1
		1:
			_face_side()
			t += dt
			bob = 0.0 if t >= CAST_WIND else (1.0 - 2.0 * t) * BOB
			_bob(dt)
			acc = -vel
			if t > CAST_WIND:
				vel = Vector2.ZERO
				acc = Vector2.ZERO
				aim = _rel().normalized()
				t = 0.0
				sub = 2
				_fire()
		2:
			t += dt
			if t > CAST_HOLD:
				vel = -aim * CAST_RECOIL
				sub = 3
		3:
			sub = 0
			t = 0.0
			bob = BOB
			state = S_CHASE

func _fire() -> void:   # vt+0x6c: object 0x824de900 at position + aim x 18 + (0, -4), type +0x9e = 0 (scale 1.0), heading +0x188 = aim
	casts += 1
	var s := EnemySickleMoon.make_enemy(position + aim * CAST_AT + Vector2(0, -4), aim, atk, self, is_solid)
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)
	else:
		s.free()

# State 6 (0x8232c2a0, subs from the listing): 1 s stop (acc = -v, bob fades), SE 0xbc; 1.2 s shake (body offset (0, -12 sin(t / 0.3 x 2 pi)));
# sub 3: the shake goes on for 1.2 s while acc = (-80 away, kept y) to 0.7 s, (0, -80) to 1.4 s, (80 towards, 80) to 2.1 s; sub 4: acc =
# dir x 100 - v towards the top centre of the player's box, gives up after 4 s; within 10 px (vt+0x6c): SE 0xbd, latch, sit 8 px above the
# box top while the control object forces walking to a random side for 3 s, then release -> 4.
func _possess(dt: float) -> void:
	match sub:
		0:
			if target == null or not ("possessed_by" in target) or target.possessed_by != null:
				state = S_CHASE
				return
			harmless = true   # sub 0: +0xf435 = 1
			esc_mask = 0      # +0xf408 / +0xf40c = 0
			esc_n = 0
			sub = 1
			t = 0.0
		1:
			t += dt
			bob = (1.0 - t) * BOB if t < POS_STOP else 0.0
			_bob(dt)
			acc = -vel
			if t > POS_STOP:
				acc = Vector2.ZERO
				t = 0.0
				sub = 2
				SePlayer.play(SE_POSSESS, position)
		2:
			t += dt
			if t < POS_SHAKE:
				_shake()
			else:
				_bob_offset = Vector2.ZERO
				_place_sprite()
				acc = Vector2.ZERO
				t = 0.0
				sub = 3
		3:
			t += dt
			if t < POS_SHAKE:
				_shake()
			var s := -1.0 if _tp().x - position.x < 0.0 else 1.0
			if t < POS_STEPS[0]:
				acc.x = -POS_ACC * s
			elif t < POS_STEPS[1]:
				acc = Vector2(0, -POS_ACC)
			elif t < POS_STEPS[2]:
				acc = Vector2(POS_ACC * s, POS_ACC)
			else:
				acc = Vector2.ZERO
				t = 0.0
				sub = 4
		4:
			if target.possessed_by != null or target.get("dead") == true:   # no living free target -> 4
				state = S_CHASE
				return
			var to := _box_top(target) - position
			var dist := to.length()
			acc = to / dist * POS_HOME - vel if dist > 0.0 else -vel
			t += dt
			if t > POS_GIVE_UP:
				t = 0.0
				sub = 7
			elif dist < POS_GRAB and HitCheck.grab_safe(target) and not HitCheck.petrified(target):   # vt+0x6c: +0xf404 (this distance) < 10
				_latch()
		5:
			sub = 6
		6:
			acc = Vector2.ZERO
			t += dt
			if held == null or not is_instance_valid(held):
				sub = 7
				return
			var anchor := _box_top(held) - Vector2(0, POS_UP)
			vel = (anchor - position) * POS_FOLLOW
			position = anchor
			if last_held_pos == held.position:
				stuck_t += dt
				if stuck_t > STUCK:
					force_side = -force_side
					stuck_t = 0.0
			else:
				stuck_t = 0.0
			last_held_pos = held.position
			held.forced_dir = force_side
			if not (held is Player and not (held as Player)._is_local()) and _escape_edge():   # a guest's presses count on its own console (net_escape_step)   # 0x8224fc58(+0xf408) true -> +0xf40c += 1; at 10 +0xf44c = 1 (vt+0x6c -> 0x8232a738)
				esc_n += 1
				if esc_n >= ESCAPE_PRESSES:
					_abort_possession()
					return
			if t > POS_HOLD:
				sub = 7
		7:
			_release()
			sub = 0
			t = 0.0
			bob = BOB
			state = S_CHASE

# 0x8224fc58: the local pad's mask (13 button ids from the table 0x821e186c: 3, 4, 1, 2, 13, 15, 16, 14, 8, 7, 10, 9, 5 -> bits 0..12; with none of the four
# direction buttons 3, 4, 1, 2 down the left stick adds bits 0 (x < -0.5), 1 (x > 0.5), 2 (y > 0.5), 3 (y < -0.5)); true when a bit is newly set against the
# stored mask ((old ^ new) & new != 0). Godot: the gameplay actions read raw (GameInput is replaced by the possession); which table id is which button INFERRED.
## Online, on the console of the possessed guest (this Imp is a puppet there): counts the presses, true at the one that frees it. NetSession then tells the
## host, which runs _abort_possession (exe: the console of the abort sends the stop, 0x8232a738).
func net_escape_step() -> bool:
	if not _escape_edge():
		return false
	esc_n += 1
	return esc_n >= ESCAPE_PRESSES

func net_hold_start() -> void:
	esc_mask = 0
	esc_n = 0
	_escape_edge()   # a button already down is no fresh press

func let_go(p: Node) -> void:
	if held == p:
		_abort_possession()

func _escape_edge() -> bool:
	var m := 0
	var pads := Input.get_connected_joypads()
	if not pads.has(0):
		pads.append(0)
	for d: int in pads:
		m |= _pad_mask(d)
	for i in ESCAPE_ACTIONS.size():
		var a: StringName = ESCAPE_ACTIONS[i]
		if InputMap.has_action(a) and Input.is_action_pressed(a) and not _pad_presses(a, pads):
			m |= 1 << i
	var edge := ((esc_mask ^ m) & m) != 0
	esc_mask = m
	return edge

static func _pad_mask(d: int) -> int:
	var m := 0
	for i in ESCAPE_PAD.size():
		if ESCAPE_PAD[i] >= 0 and Input.is_joy_button_pressed(d, ESCAPE_PAD[i]):
			m |= 1 << i
	for i: int in ESCAPE_TRIGGERS:
		if Input.get_joy_axis(d, ESCAPE_TRIGGERS[i]) >= GameInput.ACTION_DZ:
			m |= 1 << i
	if m & 0xf == 0:   # the left stick is a direction only while no d-pad direction is down
		var s := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		m |= (1 if s.x <= -GameInput.GAMEPLAY_DIRECTION_DZ else 0) | (2 if s.x >= GameInput.GAMEPLAY_DIRECTION_DZ else 0)
		m |= (4 if s.y <= -GameInput.GAMEPLAY_DIRECTION_DZ else 0) | (8 if s.y >= GameInput.GAMEPLAY_DIRECTION_DZ else 0)
	return m

## Is this action down because of a pad button or stick? Then _pad_mask has already judged the physical button.
static func _pad_presses(a: StringName, pads: Array) -> bool:
	for e in InputMap.action_get_events(a):
		for d: int in pads:
			if e is InputEventJoypadButton and Input.is_joy_button_pressed(d, e.button_index):
				return true
			if e is InputEventJoypadMotion and Input.get_joy_axis(d, e.axis) * signf(e.axis_value) >= InputMap.action_get_deadzone(a):
				return true
	return false

func _shake() -> void:   # subs 2 / 3: body part offset (0, -12 sin(t / 0.3 x 2 pi)) (0x821bf80c, 0x828f6cac)
	_bob_offset = Vector2(0, -sin(t / 0.3 * TAU) * 12.0)
	_place_sprite()

## 0x824488d8 (PS3 Player::GetWorldTopPosition): (STANDING box centre x, standing box top) from host vt+0x290 with argument 1 (never the frame or crouch box), plus the
## draw offset (0x8244d648) when obj+0x2d (vt+0x3b8) is set; the position when the node is not a Player.
func _box_top(p: Node) -> Vector2:
	if p is Player:
		var r: Rect2 = p.def.body_box if p.def != null else Player.BODY_BOX
		return p.position + Vector2(r.get_center().x, r.position.y) + p.draw_offset
	return p.position

func _latch() -> void:
	held = target
	held.possessed_by = self
	vel = Vector2.ZERO   # sub 5: v = acc = 0
	acc = Vector2.ZERO
	force_side = 1 if rng.randi() % 255 < 0x80 else -1   # control object: rand % 255 < 128 (sides as -1 / +1 INFERRED)
	stuck_t = 0.0
	last_held_pos = Vector2.INF
	t = 0.0
	sub = 5
	SePlayer.play(SE_LATCH, position)
	_smoke(true)   # sub 5: part 1 (smoke, anim 1 looped) shown at the imp's point; part 0 keeps flapping

# Driver 0x8232a898: base driver, then while petrified (+0x220) the held player is released (0x8232d528) and the state is set to 4.
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified and not removed:
		_release()
		state = S_CHASE
	# draw 0x8232e0a8: a petrified imp draws its parts with vt+0xc (the sprite's own shader +0x5c = 1, grey), a live one with vt+0x1c (optcam)
	var want: Material = StoneLook.twin(_plain_mat) if petrified and _plain_mat != null else _optcam_mat
	if want != null and spr.material != want:
		spr.material = want

func _exit_tree() -> void:   # destructor 0x82329fe0: releases the held player (0x8232d528) before the base teardown
	_release()

func _release() -> void:   # 0x8232d528
	if held != null and is_instance_valid(held) and held.get("possessed_by") == self:
		held.possessed_by = null
		held.forced_dir = 0
	held = null
	_smoke(false)   # part 1 vt+0x20(0)

# vt+0x30 0x8232a690: hidden / hovering imps wake (1 -> 3, 2 -> 4; the target becomes the attacker (`hit_attacker`, HitCheck.mark_attack)).
# vt+0x84 0x8232a858: in state 6 from sub 2 on (shake, loop, homing, held) a hit raises +0xf44c, which vt+0x6c turns into 0x8232a738:
# release, attack clock 0, bob phase 0, bob strength 16, state 4.
func _on_hit_alive() -> void:
	if (state == S_HIDDEN or state == S_HOVER) and hit_attacker != null and is_instance_valid(hit_attacker):
		target = hit_attacker   # 0x8232a690 +0xf448: the attacker's owner becomes the target
	if state == S_HIDDEN:
		SePlayer.play(SE_APPEAR, position)
		_start_appear()
		state = S_CHASE
	elif state == S_HOVER:
		state = S_CHASE
	elif state == S_POSSESS and sub >= 2:
		_abort_possession()

func _abort_possession() -> void:   # 0x8232a738
	_release()
	_bob_offset = Vector2.ZERO
	_place_sprite()
	attack_t = 0.0
	bob_t = 0.0
	bob = BOB
	state = S_CHASE

# vt+0x9c 0x8232e238 registers frame box 0 of part 0 in every live state, hidden too (the hit hook wakes a hidden imp that is struck).
func hurt_boxes() -> Array:
	return super()

func contact_boxes() -> Array:
	return [] if harmless else super()

func box_flags() -> int:
	if harmless:
		return BOX_FLAGS & ~1
	return BOX_FLAGS | BOX_SWOOP if state == S_SWOOP and sub == 2 else BOX_FLAGS

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], _flags := 0x40000009) -> float:
	return super(player_rect, player_def, player_mnd, player_max_hp, p_resist, box_flags())

# OnDeath 0x8232dea8: knocked away from the target (vx +-100, vy -200), acc (0, 800), spin, SE 0x38; state 9 fades over 1 s and spins
# (0x82240178: angle 2 pi x t x -5 / 5); then hidden (10). Smoke puffs 0x8232db30 / 0x8232dd80: _death_fx.
func _on_death() -> void:
	_release()
	var from_left := target == null or _tp().x <= position.x
	vel = Vector2(100.0 if from_left else -100.0, -200.0)
	spin = 1.0 if from_left else -1.0
	acc = Vector2(0, 800)
	capped = false
	t = 0.0
	spr.speed_scale = 0.0   # OnDeath 0x8232dea8: part 0 +0x4c = 0 = the part's play mode (0x823d6ed0 -> advance 0x823d3330: 1 advances, 0 holds): the flap freezes on its frame
	SePlayer.play(SE_DIE, position)
	state = S_DEAD

func _dying(dt: float) -> void:
	_death_fx()
	if t >= 1.0:
		visible = false
		removed = true
		vel = Vector2.ZERO
		state = S_GONE
		return
	var c := float(255 - int(t * 255.0)) / 255.0   # 0x8232b1c0 state 9: colour (c, c, c, c), c = 255 - int(t x 255) (0x821ddf30): RGB darkens with the alpha
	modulate = Color(c, c, c, c)   # written by the exe (part vt+0x8c) but not drawn: the optcam vertex shader has no colour output (palette_sprite_optcam.gdshader)
	_set_cloak(clampf(t, 0.0, 1.0))   # part 0 sprite (vt+0x98) +0x4c = clamp(t, 0, 1): the optcam amount, solid -> see-through lens over 1 s (was read as anim speed)
	rotation = TAU * t * 5.0 * spin
	vel += acc * dt
	t += dt

# State 9 every frame (both branches, the last one too): 0x8232db30 = burst emitter 0x82228780 at (x, y + 8) (0x828f6cbc), radius 4, 0.5 s,
# 1 + int(5 x scale +0x88) = 6 flame blobs 0x824970a0 (factory 0x8232da18: layer 5, drift (frand(-0.2, 0.2), frand(-1, -0.5)) px per tick, damping
# frand(0.85, 0.95) per axis, colour 0xFF33FF99, fade after 0.1 s); 0x8232dd80 = emitter at (x, y - 8), radius 20, 0.5 s, 1 p_com00 effect 0x8222d4d0
# type 0 (factory 0x8232dc80: layer 5, palette shift 6 (+0x58 -> sprite +0x54), velocity (0, -0.5), acceleration (0, frand(-400, -100))). Point = position (anchor INFERRED).
func _death_fx() -> void:
	var par := get_parent()
	if par == null:
		return
	var n := 1 + int(5.0 * scale.x)
	FxBurst.start(par, position + Vector2(0, 8), 4.0, 0.5, n, func(at: Vector2) -> void:
		FxBlob.spawn(par, at, Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-1.0, -0.5)),
			Vector2(rng.randf_range(0.85, 0.95), rng.randf_range(0.85, 0.95)), SMOKE_COLOR, 0.1).z_index = DrawOrder.FRONT)   # factory 0x8232da18: layer 5
	FxBurst.start(par, position + Vector2(0, -8), 20.0, 0.5, 1, func(at: Vector2) -> void:
		var f := FxSprite.spark(par, 0, at, 5, SPARK_PAL)   # 0x8232dc80: effect +0x58 = 6 = palette shift 6 on every pixel, additive (ctor 0x8222d4d0), layer 5
		if f != null:
			f.vel = Vector2(0, -0.5)
			f.accel = Vector2(0, rng.randf_range(-400.0, -100.0))
			f.z_index = DrawOrder.FRONT)   # vt+0x38(5): layer 5, as the imp

func _reset() -> void:
	_release()
	modulate = Color.WHITE
	spr.speed_scale = 1.0
	rotation = 0.0
	appear_t = 0.0
	position = spawn_pos
	sub = 0
	_init_state()
