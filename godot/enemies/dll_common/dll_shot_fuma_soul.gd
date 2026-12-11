# DLL shot (type 0, id 0x59) = `dllshotSoulFumaRyukibi` (The_Legend_of_Fuma/dll/shot, base 0x85300000; docs/DLC_ENEMIES.md "Shot DLL registry", docs/enemies/DLL_FuRyukibi.md
# "Shots"). One shot DLL, seven modes (spec word 11 & 0xf); users: DLL_FuRyukibi (jets, fan, wisps, flash), DLL_FuKyokotsu (wisps 0x24, flash), DLL_FuDokugan (wisps, flash),
# DLL_Ryukotsu (mode 0 head, pick id 0x59). Decompile re/dllshotSoulFumaRyukibi_decompiled.c (annotated _scratch/dllshot/w/ryukibi.c); vtable 0x85301e38: Init vt+0x10
# 0x85311b18, post-init vt+0x14 0x85311f90, Update vt+0x24 0x85312010, tile contact vt+0x38 0x85312c28, player contact vt+0x40 0x85312b78, player attack vt+0x48 0x85312ae8.
# Sprite lists (strings 0x85301dc0 / de8 / e10): 0 = DLL_ryukibi, 1 = DLL_fumacom, 2 = DLL_mbossoul. Spec word 11 = mode word: bits 0..3 mode, bits 4..7 sub, bit 8
# (0x100) = the vertical accel is +460 (falls) else -460 (rises), bit 9 (0x200) = fragment speed 300 instead of 250.
# Init (0x85311b18): spec velocity non-zero -> dir = +1 when vx >= 0, unit = v / |v|; zero -> unit (dir, 0) from the facing flag. Per mode:
#   0: state 0, v = 0, hit box off, part (anim 5 "ryutoukibi" 9 / 10, loop, list 0), flip 2 when dir > 0. Post-init (vt+0x14, once, INFERRED): timer = 1.0. Update: the part is
#      shown on alternate updates (toggle every update); timer -= dt, <= 0: timer += 1.0 and two jet records (below), counter + 1; counter >= 2 -> state 1; state 1: timer > 1.0 -> 9.
#   1: state 2, v = unit x 170, hit box on, part (anim 9 "ryukotuki3", loop, list 1); Update: palette row cycles 10, 11, 12, 13, 14, 15, 9 every update (owner flag 0), state 2:
#      vy += (+-1) x 460 dt; tile contact (vt+0x38): sub 1: two mode 0x2 / 0x102 fragments at +-18 deg (0.314159) around the normal, speed 250 (300 with 0x200); sub 2: two
#      mode 3 records along the tangent (-ny, nx) and (ny, -nx) x 200 at pos + normal x 8; then v = 0, hit box off.
#   2: state 4, hit box on, part (anim 8 "ryukotuki1" frame 14, loop, list 1), flags |= 8 (BREAKABLE), v from the spec; state 4: vy += (+-1) x 460 dt.
#   3: state 5, as 2 without the accel (flags |= 8, BREAKABLE).
#   4: wisp: state 6, hit box off, part (anim 5 "soul", loop, list 2), angle = atan2(unit), y offset = -16 x sub, speed 500 (post-init); homing toward the owner point + (0, offset): the
#      turn rate ramps timer x 0.6667 (1.5 s) up to 4 x 2 pi = 25.13 rad/s (statics 0x85325d48), the part blinks for the first 0.5 s, arrives within 16 px (d2 < 256) -> removed.
#   5: flash: state 7, hit box off, part (anim 4 "kao" frames 10..15, once, list 2); at frame 15 the anim speed is 0 (it holds; state 10 and no DLL code removes it: open, FLASH_HOLD_CAP stands in).
#   6: fan ball: state 8, v = unit x 250, hit box on, part (anim 9, loop, list 1); palette cycle as mode 1.
# Common life (0x853129c0): 4 s (modes 0 1 2 3 6), then a self hit (v = 0, hit box off) -> state 9 (part hidden) -> 10 removed; the wisp lives 20 s. Slots: tile contact stops modes 2 3 6
# (and bursts mode 1), player contact stops 2 3 6 (mode 1 only reacts with the owner flag vt+0x57c, enemies INFERRED 0), player attack stops 2 3 (the breakable ones).
# INFERRED (host unread): which slot is which (by what each handler does), the contact normal (vt+0x144: here the axis of the blocked move), the extents added to the burst position
# (here 0), the post-init call, the flash's removal (spec int word 14 = 5 is the draw layer, not a life), palette row = palette_offset (part record +0x5c).
class_name DllShotFumaSoul extends DllShotBase
const DIR_LISTS := [
	"res://assets/enemies_dlc/03/dll_ryukibi/ryukibi",
	"res://assets/enemies_dlc/03/dll_fumacom/fumacom",
	"res://assets/enemies_dlc/03/dll_mbossoul/mbossoul",
]
const SPEED_JET := 170.0           # UNK 0x85301d0c
const SPEED_FAN := 250.0           # UNK 0x85301d7c
const SPEED_FRAG := 250.0          # 0x85301d7c (300 = UNK 0x85301d14 with bit 0x200)
const SPEED_FRAG_STRONG := 300.0
const SPEED_TAN := 200.0           # UNK 0x85301d20
const ACCEL := 460.0               # UNK 0x85301d18
const LIFE := 4.0                  # UNK 0x85301da0
const FLASH_HOLD_CAP := 5.0        # INFERRED stand-in, NOT from the exe: Update 0x85312010 mode 5 stops at state 10 and nothing in the DLL removes it (the old "host life 5 s" was the draw layer); open item in DLL_FuRyukibi.md
const WISP_LIFE := 20.0           # UNK 0x85301d78
const WISP_SPEED := 500.0          # UNK 0x85301d74 (post-init)
const WISP_TURN := 25.132742       # 4 x 2 pi: statics 0x85325d48 (0x853311f4 x UNK 0x85301da0)
const WISP_RAMP := 1.5             # UNK 0x85301d68
const WISP_BLINK := 0.5            # UNK 0x85301d6c
const WISP_ARRIVE2 := 256.0        # UNK 0x85301d70: squared distance
const FRAG_ANGLE := 0.31415927     # table 0x8533122c: +0.314159, -0.314159
const WISP_OFF_Y := -16.0          # UNK 0x85301da8 x sub
const HEAD_PERIOD := 1.0           # 2.0 / table[5] (0x85301d2c: 1 1 1 1 2 2 2 2 2), owner flag 0 -> index 5
const HEAD_COUNT := 2
const JET_DY := 36.0               # UNK 0x85301d54
const JET2_DY := 32.0              # UNK 0x85301dbc
const JET2_DX := 8.0               # UNK 0x85301d1c
const PAL := [9, 10, 11, 12, 13, 14, 15]   # table 0x85301d80 (7 shorts)
const ANIMS := {0: [5, 0], 1: [9, 1], 2: [8, 1], 3: [8, 1], 4: [5, 2], 5: [4, 2], 6: [9, 1]}   # mode -> [anim id, list]

var mode := 0
var sub := 0
var vsign := -1.0                  # +0x33c: +1 when bit 8 (falls), else -1
var strong := false                # +0x340: bit 9
var state := 0                     # +0x318
var timer := 0.0                   # +0x31c
var life := 0.0                    # +0x320
var flash_t := 0.0                 # mode 5 only: stand-in clock for the flash's unread removal (FLASH_HOLD_CAP)
var dir := 1.0                     # +0x324
var unit := Vector2.RIGHT          # +0x74 / +0x78
var vel := Vector2.ZERO
var atk := 0.0
var power := 0.0                   # Soma soul mode: the soul host reads `power` (= atk); player_owner skips the enemy palette cycle (row 1 from the post-init)
var player_owner := false
var flags := 0x40000042
func _init() -> void:
	harmful = false   # hit box off until the shot arms
var hit_flag := false              # +0x328
var hit_once := false              # +0x329
var counter := 0                   # +0x330
var pal_idx := 0                   # +0x32a
var angle := 0.0                   # +0x344
var speed := 0.0                   # +0x348
var turn := 0.0                    # +0x34c
var off_y := 0.0                   # +0x350
var is_solid: Callable = Callable()
var owner_pos: Callable = Callable()     # host +0x48 / +0x4c: the owner's position
var spawn_shot: Callable = Callable()    # stage: adds a child shot node (jets of the head, fragments of a jet)
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames = null
var _anim := "a000"
var _mirror := false
var _last_owner := Vector2.ZERO
var _spec_vel := Vector2.ZERO
var _left := false

# spec: {pos, vel, mode (word 11), flags, power, face_left}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotFumaSoul:
	var word := int(spec.get("mode", 0))
	var m := word & 0xf
	var s: DllShotFumaSoul = load("res://enemies/dll_common/dll_shot_fuma_soul_breakable.gd").new() if (m == 2 or m == 3) else DllShotFumaSoul.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s._spec_vel = spec.get("vel", Vector2.ZERO)
	s._left = bool(spec.get("face_left", false))
	s.flags = int(spec.get("flags", 0x40000042))
	s.atk = float(spec.get("power", 0.0))
	s.power = s.atk
	s.player_owner = bool(spec.get("player_owner", false))
	s.rng = p_rng
	s._init_spec(word)
	return s

func _init_spec(word: int) -> void:   # Init 0x85311b18
	var v := _spec_vel
	if absf(v.x) >= 0.00001 or absf(v.y) >= 0.00001:   # UNK 0x85301cf0
		dir = 1.0 if v.x >= 0.0 else -1.0
		_left = v.x < 0.0
		unit = v.normalized()
	else:
		dir = -1.0 if _left else 1.0
		unit = Vector2(dir, 0.0)
	mode = word & 0xf
	sub = (word >> 4) & 0xf
	vsign = 1.0 if (word & 0x100) != 0 else -1.0
	strong = (word & 0x200) != 0
	vel = Vector2.ZERO
	match mode:
		0:
			state = 0
			harmful = false
			timer = HEAD_PERIOD   # post-init vt+0x14 (owner flag 0): timer = 1.0
			_mirror = dir > 0.0   # part flip 2
		1:
			state = 2
			vel = unit * SPEED_JET
			harmful = true
		2:
			state = 4
			vel = _spec_vel
			harmful = true
			flags |= 8
		3:
			state = 5
			vel = _spec_vel
			harmful = true
			flags |= 8
		4:
			state = 6
			harmful = false
			angle = atan2(unit.y, unit.x)
			off_y = float(sub) * WISP_OFF_Y
			speed = WISP_SPEED
		5:
			state = 7
			harmful = false
		6:
			state = 8
			vel = unit * SPEED_FAN
			harmful = true
		_:
			dead = true   # mode > 6: vt+0x158 at once

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null or dead:
		return
	z_index = DrawOrder.SHOT
	var info: Array = ANIMS.get(mode, [5, 0])
	var dir_path: String = DIR_LISTS[int(info[1])]
	_sf = OpdLoader.load_object(dir_path)
	_anim = "a%03d" % int(info[0])
	_sf.set_animation_loop(_anim, mode != 5)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(dir_path)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(_anim)
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], _mirror, 0.0)

func box_local() -> Rect2:   # box 0 of the current frame of the part
	_build()
	if spr == null:
		return Rect2(-4, -4, 8, 8)
	var bs := HitCheck.frame_boxes(_sf, spr.animation, spr.frame)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b = bs[0]
	return SpriteFlip.box(b, Vector2.ZERO, _mirror)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

func on_guarded() -> void:   # SH-G4 / SH-G5: guard slot vt+0x40 0x85312b78 (the player contact vt+0x44 is blr: no on_player_hit): modes 2 3 6 stop; mode 1 only with the owner flag (enemies 0)
	if mode == 2 or mode == 3 or mode == 6:
		_stop()

func _stop() -> void:   # tails of 0x85312b78 / 0x85312ae8 / 0x85312c28: once; v = 0, hit flag, hit box off
	if hit_once:
		return
	hit_once = true
	hit_flag = true
	vel = Vector2.ZERO
	harmful = false

func _palette_cycle() -> void:   # owner flag 0: part record +0x5c = PAL[(n + 1) % 7] every update (INFERRED = palette_offset)
	if player_owner:   # a player owner does not cycle (the doc: it keeps its row; row 1 of p_fumacom renders black, so the sheet default row 0 is kept: INFERRED)
		return
	pal_idx = (pal_idx + 1) % 7
	if spr != null and spr.material is ShaderMaterial:
		(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", int(PAL[pal_idx]))

func _life_check(dt: float) -> void:   # 0x853129c0
	life += dt
	if life > LIFE and state < 9 and not hit_once:
		vel = Vector2.ZERO
		hit_flag = true
		hit_once = true
		harmful = false

func _hold() -> bool:   # 0x85312a80: the hit flag turns into state 9 (vt+0x1c0 "held" is INFERRED false)
	if hit_flag:
		hit_flag = false
		state = 9
	return true

func _end_states() -> bool:   # states 9 / 10 of modes 1 2 3 6: hide, then remove
	if state == 9:
		vel = Vector2.ZERO
		if spr != null:
			spr.visible = false
		harmful = false
		state = 10
	elif state == 10:
		_remove()
		return true
	return false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if dead:
		queue_free()
		return
	if mode == 5:   # the flash holds its last frame; the exe code that ends it is unread (FLASH_HOLD_CAP)
		flash_t += dt
		if flash_t >= FLASH_HOLD_CAP:
			_remove()
			return
	if mode == 1 or mode == 2 or mode == 3 or mode == 6 or mode == 4:   # base tick 0x824823a0: moves by the previous update's v first (AT-P3-3)
		position += vel * dt
	match mode:
		0:
			_update_head(dt)
		1:
			_hold()
			_life_check(dt)
			_palette_cycle()
			if state == 2:
				vel.y += vsign * dt * ACCEL
			_end_states()
		2:
			_hold()
			_life_check(dt)
			if state == 4:
				vel.y += vsign * dt * ACCEL
			_end_states()
		3:
			_hold()
			_life_check(dt)
			_end_states()
		4:
			_update_wisp(dt)
		5:
			if state == 7 and spr.frame >= 5:   # OPD frame 15 = the last step of "kao"
				spr.speed_scale = 0.0
				state = 10
		6:
			_hold()
			_life_check(dt)
			_palette_cycle()
			_end_states()
	if dead:
		return
	if mode == 1 or mode == 2 or mode == 3 or mode == 6:
		_tile_test()

func _update_head(dt: float) -> void:   # Function_85312160 (+ 0x85312a80 / 0x853129c0)
	_hold()
	_life_check(dt)
	spr.visible = not spr.visible   # LZCOUNT toggle of the part's shown byte, every update
	match state:
		0:
			timer -= dt
			if timer <= 0.0:
				timer += HEAD_PERIOD
				var m1 := 0x111 if counter % 2 == 0 else 0x11
				var m2 := 0x121 if counter % 2 == 1 else 0x21
				_child(position + Vector2(0.0, JET_DY), Vector2(dir, 0.0), m1)
				_child(position + Vector2(dir * JET2_DX, -JET2_DY), Vector2(dir, 0.0), m2)
				counter += 1
			if counter >= HEAD_COUNT:
				state = 1
				timer = 0.0
		1:
			timer += dt
			if timer > 1.0:
				state = 9
				timer = 0.0
		9:
			state = 10
			timer = 0.0
		10:
			_remove()

func _child(pos: Vector2, v: Vector2, m: int) -> void:   # 0x4b4: a spec record (id 0x59 again), power / flags inherited
	var c := DllShotFumaSoul.make({"pos": pos, "vel": v, "mode": m, "flags": flags, "power": atk, "face_left": dir <= 0.0, "player_owner": player_owner}, rng)
	c.is_solid = is_solid
	c.hit = hit
	c.spawn_shot = spawn_shot
	c.owner_pos = owner_pos
	if spawn_shot.is_valid():
		spawn_shot.call(c)
	elif get_parent() != null:
		get_parent().add_child(c)

func _update_wisp(dt: float) -> void:   # Function_85312698
	life += dt
	if life > WISP_LIFE and state < 10:
		state = 10
	if state == 6:
		if timer >= WISP_RAMP:
			turn = WISP_TURN
			spr.visible = true
		else:
			timer += dt
			turn = WISP_TURN * clampf(timer * 0.6666667, 0.0, 1.0)
			if timer < WISP_BLINK:
				spr.visible = not spr.visible
		var tgt := _owner_point()
		var dy := tgt.y + off_y - position.y
		var dx := tgt.x - position.x
		var want := atan2(dy, dx)
		var step := turn * dt
		var diff := want - angle
		if diff > PI or diff < -PI:
			if TAU - absf(diff) < step:
				angle = want
			elif diff <= 0.0:
				angle += step
			else:
				angle -= step
		elif absf(diff) < step:
			angle = want
		elif diff <= 0.0:
			angle -= step
		else:
			angle += step
		unit = Vector2(cos(angle), sin(angle))
		vel = unit * speed
		if dx * dx + dy * dy < WISP_ARRIVE2:
			vel = Vector2.ZERO
			timer = 0.0
			state = 9
	elif state == 9 or state == 10:
		_remove()

func _owner_point() -> Vector2:
	if owner_pos.is_valid():
		var p: Vector2 = owner_pos.call()
		if p != Vector2.INF:   # a freed owner keeps its last point
			_last_owner = p
	return _last_owner

# Spawns the shot a DLL enemy's spec record asks for (rec: {pos, vel, mode, flags, power, face_left}): wired to the enemy's `spawn_shot` (stage damage list) or its parent.
static func emit(e: Node2D, rec: Dictionary) -> DllShotFumaSoul:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	s.hit = e.get("hit")   # StageHit for the host contact normal (AT-P3-3)
	s.owner_pos = func() -> Vector2: return e.position if is_instance_valid(e) else Vector2.INF
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

# Host move by v dt (mode word 8 = 0), sub-stepped; the tile test is the shot's own point (INFERRED, as DllShotFireball). Modes 1 2 3 6 react to a tile contact (vt+0x38).
func _tile_test() -> void:   # AT-P3-3: ONE point test at the final position (0x824823a0 mover gate clear), contact normal = host 0x82483d08 (y up) -> this class works in screen y (down)
	if vel == Vector2.ZERO or (hit == null and not is_solid.is_valid()):
		return
	if _shell_tile_hit(position):
		var h := host_normal(position, vel)
		_tile_contact(Vector2(h.x, -h.y))

func _tile_contact(n: Vector2) -> void:   # vt+0x38 0x85312c28
	if hit_once:
		return
	if mode == 1:
		if state != 2:
			return
		if n.x != 0.0 and n.y != 0.0:
			n = n.normalized()
		if sub == 1:
			var spd := SPEED_FRAG_STRONG if strong else SPEED_FRAG
			var fm := 0x102 if vsign > 0.0 else 0x2
			for a in [FRAG_ANGLE, -FRAG_ANGLE]:
				var vv := Vector2(n.x * cos(a) - n.y * sin(a), n.y * cos(a) + n.x * sin(a)) * spd
				_child(position, vv, fm)
		elif sub == 2:
			var p := position + n * JET2_DX
			_child(p, Vector2(-n.y, n.x) * SPEED_TAN, 3)
			_child(p, Vector2(n.y, -n.x) * SPEED_TAN, 3)
		_stop()
	elif mode == 2 or mode == 3 or mode == 6:
		_stop()
