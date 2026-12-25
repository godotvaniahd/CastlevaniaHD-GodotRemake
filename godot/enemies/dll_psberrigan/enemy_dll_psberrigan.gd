# DLL_PSberrigan (Extra Stage "Lord of Flies" armoured knight, sprite set `beriga`), docs/enemies/DLL_PSberrigan.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs):
# base 0x88d00000, factory name "DLL_PSberrigan", vtable 0x88d01e20, preload spec 0x88d11648 (vt+0x4), Load 0x88d11700 (vt+0x8), Init 0x88d118e8 (vt+0xc), event-4 hit region
# 0x88d11d60 (vt+0x14), Update 0x88d119f0 (vt+0x1c), states 0x88d11ef0 (1 idle) / 0x88d12058 (2 chase) / 0x88d12360 (3 attack) / 0x88d127a8 (5 death), armor piece 0x88d12a60 /
# 0x88d12b30, anim map 0x88d11d00, detect helper 0x88d11c40, damaged-alive 0x88d11ed0 (flag +0x44e4), death 0x88d11ee0 (flag +0x44e5). Fields: +0x44c0 state, +0x44c4 sub-state,
# +0x44c8 dir, +0x44cc clock, +0x44d0 timer, +0x44d4 burst timer, +0x44d8 ARMOR flag, +0x44d9 spotted latch, +0x44da lunge flag, +0x44dc / +0x44e0 home point, +0x44e8.. armor piece.
# A walker WITHOUT gravity (+0x229 = 0): Load moves the exe position 32 px up (the set.dat point is the feet); the armour comes off at HP < 50 % (flinch state 4) and the knight
# gets faster, loses the ranged throw and switches to the second anim set.
class_name EnemyDllPSberrigan extends EnemyDllBase
const S_NEW := 0
const S_IDLE := 1
const S_CHASE := 2
const S_ATTACK := 3
const S_FLINCH := 4
const S_DYING := 5
const S_DEAD := 6
const LOAD_DY := 32.0             # Load 0x88d11700: position y -= 32 (UNK 0x88d01d38)
const BODY_RECT := [-27, -25, 12, 32]   # Init 0x88d118e8: +0x29c.. = (-27, -25, 12, 32), flag +0x2b0
const SPEED := 47.952             # 0x88d310ac (Hard 59.94 = 0x88d310b0); x 1.5 once the armour is off (0x88d01cfc)
const SPEED_HARD := 59.94
const UNARMORED_K := 1.5
const HOME_RANGE := 200.0
const SEE_X := 256.0
const SEE_Y := 80.0
const NEAR_X := 60.0              # detect box ahead of the walk
const NEAR_Y := 16.0
const FLOOR_AHEAD := 60.0         # floor probe (m x 60, 35)
const FLOOR_DY := 35.0
const WALK_TIME := 2.0            # + frand(0, 1)
const STOP_WAIT := 1.0
const RANGED_DX := 200.0          # attack: |dx| >= 200 throws (armoured only), nearer lunges
const LUNGE_V := 119.88           # armoured (0x88d310b4), decel 119.88 (0x88d310b8)
const LUNGE_V_OFF := 179.82       # armour off (0x88d310bc), decel 239.76 (0x88d310c0)
const LUNGE_DECEL_OFF := 239.76
const HAND_OFS := Vector2(72.0, -7.0)   # held projectile part (anim 0xf) and the shot start: (dir x 72, -7)
const SHOT_POWER_K := 1.2         # 0x88d01d24
const BREAK_HP := 0.5             # armour off when hp < 0.5 x max hp (checked on a hit while armoured)
const PIECE_V := 89.91            # 0x88d310c4 / c8: (dir x -89.91, -89.91)
const PIECE_G := 119.88           # 0x88d310cc
const PIECE_ROT := 26.15376       # 0x88d310d0
const PIECE_LIFE := 1.5
const PIECE_FRAME := 34           # vector B part 0 = vt+0x38c(0x22, 0)
const DEATH_FADE := 1.0
const DEATH_TICK := 0.1
const SE_DEATH := 0x38
const SE_LUNGE := 0x1e            # armoured (0xac when the armour is off)
const SE_LUNGE_OFF := 0xac
const SE_PIECE := 0x53
const FLAGS_BODY := 0x40000009
# anim map 0x88d11d00 (ids 0x11..0x1b): armoured set / armour-off set (table 0x88d01da0, -1 = none)
const MAP_ARMOR := {0x11: 0, 0x12: 1, 0x13: 2, 0x14: 3, 0x15: 4, 0x16: 5, 0x17: 6, 0x18: 7, 0x19: 8, 0x1a: 0xd, 0x1b: 0xf}
const MAP_OFF := {0x11: 9, 0x12: 0xa, 0x13: -1, 0x14: -1, 0x15: -1, 0x16: 0xc, 0x17: -1, 0x18: 0xb, 0x19: 8, 0x1a: 0xd, 0x1b: 0xf}

var sub := 0
var timer := 0.0
var burst_timer := 0.0
var armor := true                 # +0x44d8
var spotted := false              # +0x44d9
var lunging := false              # +0x44da
var home := Vector2.ZERO          # +0x44dc / +0x44e0
var anim_ended := false
var shots_requested := 0          # shot records the DLL pushed ((type 0xb, id 2) = DllShotPsBerrigan)
var shot_log: Array = []
var shots: Array = []             # DllShotPsBerrigan nodes spawned
var spawn_shot: Callable = Callable()   # stage: adds the shot node to the stage and the damage list (StageObjects wires it)
var hand: AnimatedSprite2D = null # vector A part 1: anim 0xf looped, the held projectile
var piece: Sprite2D = null        # vector B part 0: OPD frame 34, the flying armour
var piece_on := false
var piece_t := 0.0
var piece_pos := Vector2.ZERO
var piece_vel := Vector2.ZERO
var piece_rot := 0.0
var scale_x := 1.0                # part record +0x38
var piece_se := 0                 # test hook: SE 0x53 pulses fired

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Load: depth u16 +0x43fe x 0.002 + 10000 (0x88d31448)
	walker = true
	dying_state = S_DYING
	drop_done = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	sf = OpdLoader.load_object(dir_path, true)   # per-frame pivot (82, 96) / (85, 97) / (83, 79): the pivot is the exe position
	spr.sprite_frames = sf
	# gravity: the DLL never calls vt+0x28c, so the host default (+0x11d = 1, copied into the DLL by the Init sync-in) stays: gravity ON under the base resolve (CONFIRMED 2026-11-09, DLC_ENEMIES.md "Gravity default and the snap list") (this is why Load lifts the object 32 px: it falls back onto its feet)
	spr.animation_finished.connect(func() -> void: anim_ended = true)
	_make_parts()

func _make_parts() -> void:
	hand = StepSprite.new()   # Load: vt+0x388(0xf, 1, 0): anim 0xf looped, hidden until the throw
	hand.sprite_frames = sf
	hand.material = spr.material
	hand.centered = false
	hand.visible = false
	hand.z_index = 1
	add_child(hand)
	hand.frame_changed.connect(_place_hand)
	hand.play("a015")
	piece = Sprite2D.new()          # Load: vt+0x38c(0x22, 0): OPD frame 34
	var f = sf.get_meta("frames")[PIECE_FRAME]
	piece.texture = load(asset_dir + "/" + f.png)
	piece.material = spr.material
	piece.centered = false
	piece.visible = false
	piece.z_index = 1
	add_child(piece)

func _place_hand() -> void:
	if hand == null or hand.sprite_frames == null:
		return
	var o: Vector2 = sf.get_meta("offsets")[hand.animation][hand.frame]
	SpriteFlip.place(hand, o, dir > 0.0, 0.0)
	hand.position += Vector2(dir * HAND_OFS.x, HAND_OFS.y)

func _init_state() -> void:      # Load 0x88d11700 (y - 32) + Init 0x88d118e8
	flags = FLAGS_BODY
	_init_common()
	position.y = spawn_pos.y - LOAD_DY   # spawn_pos = the set.dat point (the feet); the reset puts it back and Init shifts again
	_face(1.0 if facing >= 0 else -1.0)
	_set_anim(1, false)
	terrain.register_rect(BODY_RECT[0], BODY_RECT[1], BODY_RECT[2], BODY_RECT[3])
	home = position

func _face(v: float) -> void:    # 0x88d118e8 / the pick: dir and the part flip from the sign (2 = mirrored when facing right)
	dir = 1.0 if v >= 0.0 else -1.0
	facing = int(dir)
	_place_sprite()

func _place_sprite() -> void:    # part record +0x38 (x scale about the object point)
	super()
	if spr.sprite_frames == null or scale_x == 1.0:
		return
	spr.scale.x *= scale_x
	spr.position.x *= scale_x

func _set_anim(a: int, loop: bool) -> void:   # vt+0x31c(0, part 0, anim, loop)
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	anim_ended = false
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _play_id(id: int, loop: bool) -> void:   # 0x88d11d00: ids 0x11..0x1b through the armoured / armour-off table
	var a: int = (MAP_ARMOR if armor else MAP_OFF).get(id, -1)
	if a >= 0:
		_set_anim(a, loop)

func _anim_id() -> int:
	return int(String(spr.animation).substr(1))

func _detect(rx: float, ry: float, f3: float) -> bool:   # 0x88d11c40, as DLL_PSanfauglir
	var tp := _tp()
	if target != null and _room(position) == _room(tp):
		var dx := tp.x - position.x
		var dy := tp.y - position.y
		if f3 == 0.0:
			if spotted or (absf(dx) <= rx and absf(dy) <= ry):
				spotted = true
				return true
		elif absf(dx) <= rx and absf(dy) <= ry and dx * f3 >= 0.0:
			return true
	else:
		spotted = false
	return false

func _next(s: int) -> void:
	state = s
	clock = 0.0
	sub = 0

func _think(dt: float) -> void:  # Update 0x88d119f0
	_sync_in()
	if done:
		return
	if not death_flag:
		if hit_flag and armor and hp < max_hp * BREAK_HP:
			armor = false
			_break_armor()
			hand.visible = false
			_next(S_FLINCH)
	else:
		death_flag = false
		if armor:
			_break_armor()
		hand.visible = false
		_next(S_DYING)
	_piece_step(dt)
	match state:
		S_NEW:
			_next(S_IDLE)
		S_IDLE:
			if hit_flag or _idle(dt):
				_next(S_CHASE)
		S_CHASE:
			if _chase(dt):
				_next(S_ATTACK)
		S_ATTACK:
			if _attack(dt):
				_next(S_IDLE)
		S_FLINCH:
			if sub == 0:
				vel = Vector2.ZERO
				_play_id(0x19, false)
				sub = 1
			elif anim_ended:
				_next(S_IDLE)
		S_DYING:
			if _die(dt):
				_next(S_DEAD)
		S_DEAD:
			if not piece_on:
				done = true
				removed = true   # INFERRED: the DLL never requests removal (vt+0x29c)
	hit_flag = false

func _idle(dt: float) -> bool:   # 0x88d11ef0
	if sub == 0:
		vel = Vector2.ZERO
		var want: int = 1 if armor else 0xa
		if _anim_id() != want or anim_ended:
			_play_id(0x12, false)
		timer = rng.randf() + WALK_TIME
		sub = 1
	elif sub == 1:
		clock += dt
		if clock >= timer:
			sub = 0
			clock = 0.0
			if _detect(SEE_X, SEE_Y, 0.0):
				return true
	return false

func _chase(dt: float) -> bool:  # 0x88d12058
	if airborne:
		sub = 0
		vel = Vector2.ZERO
		return false
	var tp := _tp()
	match sub:
		0:
			var spd := SPEED_HARD if hard else SPEED
			var m := 1.0
			if absf(position.x - home.x) <= HOME_RANGE:
				if rng.randi_range(0, 999) < 500:
					m = -1.0
			elif home.x < position.x:
				m = -1.0
			var vx := m * spd
			if not armor:
				vx *= UNARMORED_K
			_face(tp.x - position.x)
			if _detect(NEAR_X, NEAR_Y, vx):
				vel = Vector2.ZERO
				return true
			_play_id(0x11, true)
			vel = Vector2(vx, 0.0)
			p_floor = true
			p_floor_ofs = Vector2(m * FLOOR_AHEAD, FLOOR_DY)
			timer = rng.randf() + WALK_TIME
			sub = 1
		1:
			clock += dt
			if clock >= timer or _detect(NEAR_X, NEAR_Y, vel.x) or r_floor == 0:
				vel = Vector2.ZERO
				if hard:
					return true
				_play_id(0x12, false)
				clock = 0.0
				timer = STOP_WAIT
				sub = 2
		2:
			clock += dt
			if clock >= timer:
				return true
	return false

func _attack(dt: float) -> bool: # 0x88d12360
	var tp := _tp()
	if sub == 0:
		lunging = false
		vel = Vector2.ZERO
		if dir * (tp.x - position.x) < 0.0:
			return true
		if absf(tp.x - position.x) >= RANGED_DX:
			if not armor:
				return true
			_play_id(0x13, false)
			sub = 1
		else:
			timer = 0.0
			_play_id(0x16, false)
			sub = 2
		return false
	if sub == 1:   # ranged throw (armoured): anim 2 with the held projectile, spec at the end, then anims 3 and 4
		var a := _anim_id()
		if a == 2:
			clock += dt
			hand.visible = true
			hand.flip_h = false
			_place_hand()
		else:
			hand.visible = false
		if not anim_ended:
			return false
		if a == 2:
			_push_shot()
			_play_id(0x14, false)
		elif a == 3:
			_play_id(0x15, false)
		else:
			return true
		return false
	if sub == 2:   # melee lunge
		var v0 := LUNGE_V if armor else LUNGE_V_OFF
		var dec := LUNGE_V if armor else LUNGE_DECEL_OFF
		if not lunging:
			clock += dt
			if clock >= timer:
				vel.x = dir * v0
				vel.y = 0.0
				lunging = true
				SePlayer.play(SE_LUNGE if armor else SE_LUNGE_OFF, position)
		elif vel.x != 0.0:
			vel.x += dir * -dec * dt
			if vel.x * dir <= 0.0:
				vel.x = 0.0
		if not anim_ended:
			return false
		if _anim_id() != 5:
			vel = Vector2.ZERO
			return true
		_play_id(0x17, false)
	return false

func _push_shot() -> void:   # spec {type 0xb, id 2, pos (x + dir x 72, y - 7), flags 0x4000010a, power ATK x 1.2, life 5 s, facing flag dir < 0} -> DllShotPsBerrigan
	shots_requested += 1
	var rec := {"id": 2, "pos": position + Vector2(dir * HAND_OFS.x, HAND_OFS.y), "flags": 0x4000010a, "power": float(atk) * SHOT_POWER_K, "life": 5.0, "face_left": dir < 0.0}
	shot_log.append(rec)
	shots.append(DllShotPsBerrigan.emit(self, rec))

func _break_armor() -> void:     # 0x88d12a60: the piece flies off (v = (dir x -89.91, -89.91)), B part 0 shown with the part flip
	piece_on = true
	piece_t = 0.0
	piece_pos = Vector2.ZERO
	piece_vel = Vector2(dir * -PIECE_V, -PIECE_V)
	piece_rot = 0.0
	piece.visible = true
	_place_piece()

func _piece_step(dt: float) -> void:   # 0x88d12b30
	if not piece_on:
		return
	if int(piece_t * 59.94) % 20 == 0:
		piece_se += 1
		SePlayer.play(SE_PIECE, position + piece_pos)
	var f := maxf(piece_t - 1.0, 0.0)
	var a := (255.0 - 510.0 * f) / 255.0 if piece_t > 1.0 else 1.0
	piece.modulate = Color(1, 1, 1, clampf(a, 0.0, 1.0))
	_place_piece()
	piece_pos += piece_vel * dt
	piece_vel.y += PIECE_G * dt
	piece_t += dt
	piece_rot += PIECE_ROT * dt
	if piece_t >= PIECE_LIFE:
		piece.visible = false
		piece_on = false

func _place_piece() -> void:
	var f = sf.get_meta("frames")[PIECE_FRAME]
	var ox := float(f.ox)   # load_object(dir, true) already subtracted the frame pivot from ox / oy
	var oy := float(f.oy)
	var mirrored := dir > 0.0
	piece.position = piece_pos
	piece.rotation = -piece_rot   # DLL vt+0x370 angle, counter-clockwise
	piece.scale.x = -1.0 if mirrored else 1.0
	piece.offset = Vector2(-ox - float(f.w) if mirrored else ox, oy)

func _die(dt: float) -> bool:    # 0x88d127a8
	if sub == 0:
		vel = Vector2.ZERO
		_play_id(0x1a, false)
		burst_timer = 0.0
		sub = 1
	elif sub == 1:
		var c := int((DEATH_FADE - clock) * 255.0) & 0xff
		var v := float(c) / 255.0
		scale_x = DEATH_FADE - clock   # vt+0x304(0, 1 - clock)
		spr.modulate = Color(v, v, v, 1.0)   # vt+0x2f4: rgb = A, alpha 0xff
		_place_sprite()
		clock += dt
		if clock >= DEATH_FADE:
			spr.visible = false
			return true
		if burst_timer < DEATH_TICK:
			burst_timer += dt
		else:
			_burst()
			burst_timer = 0.0
	return false

func _burst() -> void:           # 3 p_com00 fire puffs (record type 1 = ctor 0x8222d5f8, anim 6 + rand(0..3)) at x + frand(-28, 28), y + frand(-28, 28), SE 0x38
	var par := get_parent()
	if par == null:
		return
	for i in 3:
		var px := rng.randf_range(-28.0, 28.0) + position.x
		var py := rng.randf_range(-28.0, 28.0) + position.y
		FxSprite.spawn(par, 6 + rng.randi_range(0, 3), Vector2(px, py))
	SePlayer.play(SE_DEATH, position)

func boxes() -> Array:
	if state >= S_DYING:
		return []
	return super.boxes()

func hurt_boxes() -> Array:
	if state >= S_DYING:
		return []
	return super.hurt_boxes()

func _reset() -> void:
	super._reset()
	sub = 0
	armor = true
	spotted = false
	lunging = false
	scale_x = 1.0
	piece_on = false
	if piece != null:
		piece.visible = false
	if hand != null:
		hand.visible = false
	spr.modulate = Color(1, 1, 1, 1)
