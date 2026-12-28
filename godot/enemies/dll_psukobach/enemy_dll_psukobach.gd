# DLL_PSukobach (Extra Stage "Lord of Flies" bouncing fire spirit, sprite set `ukback`), docs/enemies/DLL_PSukobach.md. Class code = the DLC DLL (_scratch/dllpe2):
# PE base 0x88780000 (code from 0x88790000), factory name "DLL_PSukobach", vtable 0x88781d98, preload spec 0x88791648 (vt+0x4), Load 0x887916f8 (vt+0x8), set.dat param 0x887919e8
# (vt+0x10), Init 0x88791950 (vt+0xc), Update 0x88791a28 (vt+0x1c), states 0x88791c28 (1 bounce + shoot) / 0x88791f60 (2 death), face helper 0x88791b28, damaged-alive 0x88791c08
# (flag +0x44f0, unused), death 0x88791c18 (flag +0x44f1).
# Fields: +0x44c0 state, +0x44c4 sub, +0x44c8 dir x (+-1), +0x44cc dir y (+-1; set.dat param 0 = -1 up, else +1), +0x44d0 shot / death timer, +0x44d4 shot interval 1.0,
# +0x44d8 speed (59.94 / Hard 71.928), +0x44dc heading angle, +0x44e0 home room id, +0x44e4 flicker counter, +0x44e8 / +0x44ec home point, +0x44f2 "left the home room" latch.
# A flier without gravity that bounces diagonally off walls / floor / ceiling (probes 16 px from the object point), fires one shot (type 0 id 0x37) per second while the player is in its
# room, and dies into a static body frame that slides, bursts into 10 faint fire puffs and fades.
class_name EnemyDllPSukobach extends EnemyDllBase
const S_NEW := 0
const S_BOUNCE := 1
const S_DYING := 2
const S_DEAD := 3
const SPEED := 59.94              # 0x88781ce0, Hard 71.928 (0x88781d34)
const SPEED_HARD := 71.928
const SHOT_GAP := 1.0
const PROBE := 16.0               # Load: floor (0, 16), ceiling (0, -16), left wall (-16, 0), right wall (16, 0)
const TURN := PI / 2.0            # bounce turn = pi/2 + frand(0, pi/8)
const TURN_RAND := PI / 2.0 * 0.25
const SLIDE_K := 0.9              # death slide: speed x 0.9 per update until < 1.0
const FADE := 0.8                 # body frame fade 255 -> 0 over 0.8 s (x 318.75)
const BODY_FRAME := 18            # vector B part 0 = vt+0x38c(0x12, 0)
const GLOW_ALPHA := 0x80
const FLAGS_BODY := 0x40000009
const SHOT_FLAGS := 0x4000010a
const SHOT_POWER_K := 1.2
const SE_PUFF := 0x38

var sub := 0
var dir_y := -1.0                 # +0x44cc
var timer := 0.0                  # +0x44d0
var speed := SPEED
var ang := 0.0                    # +0x44dc
var home_room := 0                # +0x44e0
var out_latch := false            # +0x44f2
var flicker := 0                  # +0x44e4
var shots_requested := 0          # shot records the DLL pushed (type 0, id 0x37 = DllShotPsUkobach)
var shot_log: Array = []
var shots: Array = []             # spawned DllShotPsUkobach nodes (tests)
var spawn_shot: Callable = Callable()   # stage_objects: adds the shot to the stage and the damage list
var flame: AnimatedSprite2D = null   # vector A part 1: anim 1 looped
var glow: AnimatedSprite2D = null    # vector A part 0: anim 2 (one frame), colour alpha 0x80, flickers 0 / 0x80 per update
var body_b: Sprite2D = null          # vector B part 0: OPD frame 18, shown by the death state
var b_alpha := 1.0
var puffs := 0

func _init() -> void:
	part_layer = 3; part_depth = 10000.0   # Load: depth u16 +0x43fe x 0.002 + 10000 (0x887b14c8)
	walker = true
	dying_state = S_DYING
	drop_done = true

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir_path, enemy_json, p_target, is_hard)
	sf = OpdLoader.load_object(dir_path, true)   # per-frame pivot (44, 49) / (39, 54)
	spr.sprite_frames = sf
	set_gravity(false)
	_make_parts()

func _make_parts() -> void:
	flame = StepSprite.new()
	flame.sprite_frames = sf
	flame.material = spr.material
	flame.centered = false
	flame.z_index = spr.z_index - 1
	add_child(flame)
	flame.frame_changed.connect(_place_parts)
	glow = StepSprite.new()
	glow.sprite_frames = sf
	glow.material = OpdLoader.make_material(asset_dir, OpdLoader.BLEND_ADD)   # Load: vt+0x2e4(0, 1) = part 0 record +0x34 = 1 -> sprite +0x8c = 1 = additive (0x823d1938; CONFIRMED 2026-11-09 from the DLL setter 0x88790a30)
	glow.centered = false
	glow.z_index = spr.z_index - 2
	add_child(glow)
	glow.frame_changed.connect(_place_parts)
	body_b = Sprite2D.new()
	body_b.texture = OpdLoader.held(asset_dir + "/" + sf.get_meta("frames")[BODY_FRAME].png)
	body_b.material = spr.material
	body_b.centered = false
	body_b.visible = false
	add_child(body_b)
	sf.set_animation_loop("a001", true)
	sf.set_animation_loop("a002", true)
	flame.play("a001")
	glow.play("a002")
	glow.modulate.a = GLOW_ALPHA / 255.0

func _place_parts() -> void:
	for p in [flame, glow]:
		if p != null and p.sprite_frames != null:
			var o: Vector2 = sf.get_meta("offsets")[p.animation][p.frame]
			SpriteFlip.place(p, o, dir > 0.0, 0.0)
	if body_b != null:
		var f = sf.get_meta("frames")[BODY_FRAME]
		var ox := float(f.ox)   # load_object(dir, true) already subtracted the frame pivot from ox / oy
		var oy := float(f.oy)
		var mirrored := dir > 0.0
		body_b.scale.x = -1.0 if mirrored else 1.0
		body_b.offset = Vector2(-ox - float(f.w) if mirrored else ox, oy)

func _set_anim(a: int, loop: bool) -> void:
	var n := "a%03d" % a
	sf.set_animation_loop(n, loop)
	spr.animation = n
	spr.speed_scale = 1.0
	spr.play(n)
	spr.set_frame_and_progress(0, 0.0)
	_place_sprite()

func _init_state() -> void:      # Load 0x887916f8 + set.dat param 0x887919e8 + Init 0x88791950
	flags = FLAGS_BODY
	_init_common()
	speed = SPEED_HARD if hard else SPEED
	p_floor = true
	p_floor_ofs = Vector2(0.0, PROBE)
	p_ceil = true
	p_ceil_ofs = Vector2(0.0, -PROBE)
	p_wall_l = true
	p_wall_l_ofs = Vector2(-PROBE, 0.0)
	p_wall_r = true
	p_wall_r_ofs = Vector2(PROBE, 0.0)
	dir_y = -1.0 if param == 0 else 1.0
	_face(float(facing) if facing != 0 else 1.0)
	if dir > 0.0:
		ang = PI / 4.0 if dir_y > 0.0 else -PI / 4.0
	else:
		ang = 3.0 * PI / 4.0 if dir_y > 0.0 else -3.0 * PI / 4.0
	home_room = _room(position)
	_set_anim(0, true)
	flame.play("a001")
	glow.play("a002")
	_place_parts()

# Online (M5/34): a puppet runs no Init / Update, so its parts never faced its way, the glow never flickered and the death body B never showed.
# The host sends the part state; the puppet places the parts for its facing.
func net_extra() -> Array:
	return [dir, state != S_DEAD, flame.visible, glow.visible, body_b.visible, b_alpha]

func net_apply_extra(a: Array) -> void:
	if a.size() < 6:
		return
	dir = float(a[0])
	_net_flicker = bool(a[1])   # the glow flickers 0 / 0x80 every update: sampled at 30 Hz it would alias, so the puppet flickers itself
	flame.visible = bool(a[2])
	glow.visible = bool(a[3])
	body_b.visible = bool(a[4])
	b_alpha = float(a[5])
	body_b.modulate = Color(1, 1, 1, b_alpha)
	_place_parts()

var _net_flicker := false

func _update_scatter(dt: float) -> void:   # the puppet's per-frame hook (EnemyBase._physics_process)
	super._update_scatter(dt)
	if puppet and _net_flicker:
		glow.modulate.a = (GLOW_ALPHA if (flicker & 1) == 1 else 0) / 255.0
		flicker += 1

func _face(v: float) -> void:    # 0x88791b28: v >= 0 -> dir +1, parts flip 2 (mirrored; art faces left); else dir -1, flip 0
	dir = 1.0 if v >= 0.0 else -1.0
	facing = int(dir)
	_place_sprite()
	_place_parts()

func _think(dt: float) -> void:  # Update 0x88791a28
	_sync_in()
	if done:
		return
	if state != S_DEAD:
		glow.modulate.a = (GLOW_ALPHA if (flicker & 1) == 1 else 0) / 255.0
		flicker += 1
	if death_flag:
		death_flag = false
		timer = 0.0
		state = S_DYING
		sub = 0
	match state:
		S_NEW:
			state = S_BOUNCE
			timer = 0.0
			sub = 0
		S_BOUNCE:
			_bounce(dt)
		S_DYING:
			if _die(dt):
				state = S_DEAD
				timer = 0.0
				sub = 0
		S_DEAD:
			done = true
			removed = true   # INFERRED: the DLL never requests removal (vt+0x29c)
	hit_flag = false

func _bounce(dt: float) -> void:  # 0x88791c28
	var turn := TURN + rng.randf_range(0.0, TURN_RAND)
	var handled := false
	if _room(position) == home_room:
		out_latch = false
	else:
		if not out_latch:
			out_latch = true
			ang += PI
		handled = true
	if not handled:
		if dir >= 0.0:
			if r_wall_r != 0:
				ang += turn if dir_y >= 0.0 else -turn
				handled = true
		elif r_wall_l != 0:
			ang += turn if dir_y >= 0.0 else -turn
			handled = true
	if not handled:
		if dir_y >= 0.0:
			if r_floor != 0:   # floor: right-moving turns by -turn (0x88791d88..da4)
				ang += -turn if dir >= 0.0 else turn
		elif r_ceil != 0:      # ceiling: right-moving turns by +turn (0x88791d64..d80)
			ang += turn if dir >= 0.0 else -turn
	if absf(ang) > PI:
		ang += -TAU if ang >= 0.0 else TAU
	vel = Vector2(cos(ang), sin(ang)) * speed
	dir_y = 1.0 if vel.y >= 0.0 else -1.0
	_face(1.0 if vel.x >= 0.0 else -1.0)
	var t := 0.0
	if _room(position) == _room(_tp()):
		if timer >= SHOT_GAP:
			timer = 0.0
			shots_requested += 1
			# spec {type 0, id 0x37, pos = the object point, facing flag, power = vt+0x260 x 1.2, flags 0x4000010a, life 5} -> DllShotPsUkobach (dllshotPSukobachfire): a stationary flame
			shot_log.append({"pos": position, "face_left": dir < 0.0, "flags": SHOT_FLAGS, "power": SHOT_POWER_K})
			var shot := DllShotPsUkobach.make(position, dir < 0.0, atk * SHOT_POWER_K, SHOT_FLAGS)
			shot.is_solid = is_solid
			shots.append(shot)
			if spawn_shot.is_valid():
				spawn_shot.call(shot)
			elif get_parent() != null:
				get_parent().add_child(shot)
		t = timer + dt
	timer = t

func _die(dt: float) -> bool:    # 0x88791f60
	if sub == 0:
		spr.visible = false
		flame.visible = false
		glow.visible = false
		body_b.visible = true
		b_alpha = 1.0
		body_b.modulate = Color(1, 1, 1, 1)
		_place_parts()
		sub = 1
	elif sub == 1:
		speed *= SLIDE_K
		vel = Vector2(dir * speed, dir_y * speed)   # (dir x * speed, dir y * speed)
		if speed < 1.0:
			vel = Vector2.ZERO
			sub = 2
			_burst()
	elif sub == 2:
		var prev := timer
		timer += dt
		b_alpha = float(int((FADE - prev) * 318.75) & 0xff) / 255.0
		body_b.modulate = Color(1, 1, 1, b_alpha)
		if timer >= FADE:
			body_b.visible = false
			return true
	return false

func _burst() -> void:           # 10 effect records {type 0, kind rand(0, 6), blend 1} (the colour word 0xffffff20 is not used for type 0, 0x822592e8) at x + frand(-10, 10), y + frand(-10, 10), SE 0x38
	var par := get_parent()
	if par == null:
		return
	for i in 10:
		var px := rng.randf_range(-10.0, 10.0) + position.x
		var py := rng.randf_range(-10.0, 10.0) + position.y
		DllPuff.record(par, 0, rng.randi_range(0, 5), Vector2(px, py), 0, z_index)   # [1] kind = the host rand(0, 6) callback (0x88791f60): p_com00 anims 0..5
		puffs += 1
	SePlayer.play(SE_PUFF, position)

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
	speed = SPEED_HARD if hard else SPEED
	out_latch = false
	flicker = 0
	b_alpha = 1.0
	flame.visible = true
	glow.visible = true
	body_b.visible = false
