# DLL shot (type 0, id 0x56) = `dllshotSoulFumaDokugan` (The_Legend_of_Fuma/dll/shot, base 0x85200000; docs/DLC_ENEMIES.md "Shot (0, 0x56)", docs/enemies/DLL_FuDokugan.md
# "Shots"). Same skeleton as dllshotSoulFumaRyukibi (DllShotFumaSoul): vtable 0x85201e08, Init vt+0x10 0x85211af8, post-init vt+0x14 0x85212198 (leaf), Update vt+0x24 0x85212230
# (per-mode functions 0x85212270 / 0x85212560 / 0x852126e8 / 0x85212810 / 0x85212978), tile contact vt+0x38 0x85212d48, player contact vt+0x40 0x85212c48, player attack vt+0x48
# 0x85212bb8. Sprite lists (strings 0x85201d88 / d b0 / dd8): 0 = DLL_dokugan, 1 = DLL_fumacom, 2 = DLL_hibashira. Users: DLL_FuDokugan (aimed ball 1 / 0x11 / 0x21, rain 4),
# DLL_Ryukotsu (mode 0 head). Mode word = spec word 11: bits 0..3 mode, bits 4..7 sub. Life 3 s for every mode (UNK 0x85201d64), then a self hit (v = 0, hit box off) -> state 7 -> 8 -> removed.
#   0: head (dokugan anim 2 "head open", flip 2 when dir > 0, no hit box, shown on alternate updates): post-init timer 1.0 (owner flag 0); timer -= dt, <= 0: timer += 1.0 and a
#      record {id 0x56, mode 0x21, pos (x + dir x 10, y + 16), velocity = its own unit direction}, counter + 1; counter >= 2 -> state 1, > 1.0 s -> 7 -> 8.
#   1: aimed ball: v = unit x 170, hit box on, part (fumacom anim 3 "fire ball", loop, speed 2.0 post-init), flip bit 1 (mirrored) when dir <= 0, bit 0 (vertical) when vy < 0; palette
#      row cycle 10..15, 9 (owner flag 0). Tile contact (vt+0x38, state 2): the ball becomes an explosion (fumacom anim 4 once at speed 0.5, rotated to the contact normal, state 3,
#      hidden when it ends); sub >= 1: four mode 2 fragments at +-36, +-72 deg around the normal (200 px/s); sub 2 / 3: one mode 3 fire pillar (sub 3: variant 0x13) along the normal.
#   2: fragment: fumacom anim 0 "tama 1", v from the spec, vy += 460 dt (always down), flags |= 8 (BREAKABLE).
#   3: fire pillar: hibashira anim 1 "50" (sub 0) / 2 "30" (sub != 0), once, starting 0.5 s in (post-init `+0x54`), hit box = the grown frame box (rotated 90 deg steps to the normal:
#      angle 0 up, pi/2 left, pi down, 3 pi/2 right), three fumacom anim 4 flames at the base ((8, 4), (-8, 4), (0, 4) rotated); the anim end stops it (state 7 hides every part).
#   4: rain skull: dokugan anim 0 "gaikotsu" once (post-init loop off), flip 2 when dir > 0, v from the spec ((0, 40)), vy += 460 dt, flags |= 8 (BREAKABLE); state 7 (any end) spawns
#      the effect record {fumacom anim 5, layer 5, life mode 1} at its position (the splash).
# Slots: tile contact stops modes 2 4 (mode 1 bursts, 3 / 0 ignore it); player contact stops 2 3 4 (mode 1 only with the owner flag vt+0x57c, enemies INFERRED 0); player attack
# stops 2 4. INFERRED (host unread): slot roles, the contact normal (axis of the blocked step), the extents added to burst positions (0), the post-init call,
# the spec int word 14 (5) is the draw layer, not a life (host 0x82485f88; every mode ends by its own 3 s clock, PS3-dll-ryukotsu-1),
# palette row = palette_offset, anim time `+0x54` in seconds, part flip bit 0 = vertical.
class_name DllShotFumaDokugan extends DllShotBase
const DIR_LISTS := [
	"res://assets/enemies_dlc/03/dll_dokugan/dokugan",
	"res://assets/enemies_dlc/03/dll_fumacom/fumacom",
	"res://assets/enemies_dlc/03/dll_hibashira/hibashira",
]
const SPEED_BALL := 170.0          # UNK 0x85201d14
const SPEED_FRAG := 200.0          # UNK 0x85201d20
const GRAVITY := 460.0             # UNK 0x85201d24
const LIFE := 3.0                  # UNK 0x85201d64
const HEAD_PERIOD := 1.0
const HEAD_COUNT := 2
const FRAG_ANGLES := [0.6283185, -0.6283185, 1.2566371, -1.2566371]   # table 0x8523116c
const PAL := [9, 10, 11, 12, 13, 14, 15]
const PILLAR_START := 30.0 / 60.0  # post-init part anim time 0.5 s (INFERRED seconds)
const FLAME_OFFS := [Vector2(8, 4), Vector2(-8, 4), Vector2(0, 4)]
const BOOM_DIR := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"

var mode := 0
var sub := 0
var state := 0
var timer := 0.0
var life := 0.0
var dir := 1.0
var unit := Vector2.RIGHT
var vel := Vector2.ZERO
var atk := 0.0
var power := 0.0                   # Soma soul mode: the soul host reads `power` (= atk); player_owner skips the enemy palette cycle (row 1 from the post-init)
var player_owner := false
var flags := 0x40000042
var player_rehit := 1.0   # launch record +0x2c, 0x89181d14; the rain (mode 4) 0.0, 0x89181d5c
func _init() -> void:
	harmful = false   # hit box off until the shot arms
var hit_flag := false
var hit_once := false
var counter := 0
var pal_idx := 0
var angle := 0.0                   # part +0x50 (pillar / explosion rotation, game convention: counter-clockwise)
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var rng: RandomNumberGenerator = null
var spr: AnimatedSprite2D = null
var piv: Node2D = null
var flames: Array = []
var _sf: SpriteFrames = null
var _anim := "a000"
var _mirror := false
var _flip_v := false
var _spec_vel := Vector2.ZERO
var _left := false
var _splashed := false

# spec: {pos, vel, mode (word 11), flags, power, face_left}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotFumaDokugan:
	var word := int(spec.get("mode", 0))
	var m := word & 0xf
	var s: DllShotFumaDokugan = load("res://enemies/dll_common/dll_shot_fuma_dokugan_breakable.gd").new() if (m == 2 or m == 4) else DllShotFumaDokugan.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s._spec_vel = spec.get("vel", Vector2.ZERO)
	s._left = bool(spec.get("face_left", false))
	s.flags = int(spec.get("flags", 0x40000042))
	if int(spec.get("mode", 0)) == 4:
		s.player_rehit = 0.0
	s.atk = float(spec.get("power", 0.0))
	s.power = s.atk
	s.player_owner = bool(spec.get("player_owner", false))
	s.rng = p_rng
	s._init_spec(word)
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFumaDokugan:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	s.hit = e.get("hit")   # StageHit for the host contact normal (AT-P3-3)
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

func _init_spec(word: int) -> void:   # Init 0x85211af8
	var v := _spec_vel
	if absf(v.x) >= 0.00001 or absf(v.y) >= 0.00001:
		dir = 1.0 if v.x >= 0.0 else -1.0
		_left = v.x < 0.0
		unit = v.normalized()
	else:
		dir = -1.0 if _left else 1.0
		unit = Vector2(dir, 0.0)
	mode = word & 0xf
	sub = (word >> 4) & 0xf
	match mode:
		0:
			state = 0
			timer = HEAD_PERIOD   # post-init: owner flag 0 -> 1.0
			_mirror = dir > 0.0
		1:
			state = 2
			vel = unit * SPEED_BALL
			harmful = true
			_mirror = dir <= 0.0                       # flip bit 1
			_flip_v = vel.y < 0.0   # flip bit 0 when vy < 0
		2:
			state = 4
			vel = _spec_vel
			harmful = true
			flags |= 8
		3:
			state = 5
			harmful = true
			vel = Vector2.ZERO
			angle = _pillar_angle(unit)
		4:
			state = 6
			vel = _spec_vel
			harmful = true
			flags |= 8
			_mirror = dir > 0.0
		_:
			dead = true

func _pillar_angle(n: Vector2) -> float:   # 0x85211af8 mode 3 / burst 0x85212d48: 90 deg steps to the normal
	if n.x >= -0.00001:
		if n.y <= 0.00001:
			return PI / 2.0 * 3.0 if n.x > 0.00001 else 0.0
		return PI
	return PI / 2.0

func _ready() -> void:
	_build()

func _anim_for_mode() -> Array:   # [anim id, list, loop]
	match mode:
		0: return [2, 0, true]
		1: return [3, 1, true]
		2: return [0, 1, true]
		3: return [1 if sub == 0 else 2, 2, false]
		4: return [0, 0, false]
	return [0, 0, true]

func _make_sprite(list: int, anim: int, loop: bool) -> AnimatedSprite2D:
	var dir_path: String = DIR_LISTS[list]
	var sf := OpdLoader.load_object(dir_path)
	var a := "a%03d" % anim
	sf.set_animation_loop(a, loop)
	var s := StepSprite.new()
	s.sprite_frames = sf
	s.material = OpdLoader.make_material(dir_path)
	s.centered = false
	return s

func _build() -> void:
	if spr != null or dead:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	piv = Node2D.new()
	add_child(piv)
	var info := _anim_for_mode()
	spr = _make_sprite(int(info[1]), int(info[0]), bool(info[2]))
	_sf = spr.sprite_frames
	_anim = "a%03d" % int(info[0])
	piv.add_child(spr)
	piv.rotation = -angle
	spr.frame_changed.connect(_place)
	spr.animation_finished.connect(_on_boom_done)
	spr.play(_anim)
	if mode == 1:
		spr.speed_scale = 2.0   # post-init part speed
	if mode == 3:
		spr.frame_progress = clampf(PILLAR_START * 60.0 / 32.0, 0.0, 0.99)   # starts 0.5 s into the 32-tick first frame
		for o in FLAME_OFFS:
			var fl := _make_sprite(1, 4, true)
			fl.position = Vector2.ZERO
			fl.z_index = 1
			piv.add_child(fl)
			fl.play("a004")
			fl.frame_changed.connect(_place_flames)
			flames.append({"spr": fl, "off": o})
		_place_flames()
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	var tex := _sf.get_frame_texture(spr.animation, spr.frame)
	var w := float(tex.get_width()) if tex else 0.0
	var h := float(tex.get_height()) if tex else 0.0
	spr.flip_h = _mirror
	spr.flip_v = _flip_v
	spr.position = Vector2(-(o.x + w) if _mirror else o.x, -(o.y + h) if _flip_v else o.y)

func _place_flames() -> void:
	for f in flames:
		var s: AnimatedSprite2D = f.spr
		if s.sprite_frames == null:
			continue
		var o: Vector2 = s.sprite_frames.get_meta("offsets")[s.animation][s.frame]
		s.position = o + f.off   # in the rotated frame: the offset rotates with the pivot

func box_local() -> Rect2:   # box 0 of the current frame, in the shot's frame (rotated for the pillar)
	_build()
	if spr == null:
		return Rect2(-4, -4, 8, 8)
	var bs := HitCheck.frame_boxes(_sf, spr.animation, spr.frame)
	if bs.is_empty():
		return Rect2()
	var b = bs[0]
	var r := Rect2(float(b.x), float(b.y), float(b.w), float(b.h))
	if _mirror:
		r.position.x = -(r.position.x + r.size.x)
	if _flip_v:
		r.position.y = -(r.position.y + r.size.y)
	if angle != 0.0 and mode == 3:
		var t := Transform2D(-angle, Vector2.ZERO)
		var pts := [t * r.position, t * Vector2(r.end.x, r.position.y), t * r.end, t * Vector2(r.position.x, r.end.y)]
		var mn: Vector2 = pts[0]
		var mx: Vector2 = pts[0]
		for p in pts:
			mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
			mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
		r = Rect2(mn, mx - mn)
	return r

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var b := box_local()
	if b.size == Vector2.ZERO:
		return []
	return [Rect2(position + b.position, b.size)]

func on_hit(_e) -> void:   # CC-SO-2 (0x85212cf8, message 2 from an enemy body or a candle): the same mode-4-only stop
	on_player_hit()

func on_player_hit() -> void:   # player contact vt+0x44 `0x85212cf8` (AL-P2-3): mode 4 (rain skull) only; modes 1 / 2 / 3 fly on through the player
	if mode == 4:
		_stop()

func _stop() -> void:
	if hit_once:
		return
	hit_once = true
	hit_flag = true
	vel = Vector2.ZERO
	harmful = false

func _hold() -> bool:   # 0x85212b50: the hit flag turns into state 7
	if hit_flag:
		hit_flag = false
		state = 7
	return true

func _life_check(dt: float) -> void:
	life += dt
	if life > LIFE and state < 7 and not hit_once:
		vel = Vector2.ZERO
		hit_flag = true
		hit_once = true
		harmful = false

func _palette_cycle() -> void:
	pal_idx = (pal_idx + 1) % 7
	if spr != null and spr.material is ShaderMaterial:
		(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", int(PAL[pal_idx]))

func _splash() -> void:   # state 7 of the rain skull: the effect record {fumacom anim 5, layer 5, life mode 1} at the shot position
	if _splashed:
		return
	_splashed = true
	var host := get_parent()
	if host == null:
		return
	DllPuff.spawn(host, BOOM_DIR, "a005", position, DrawOrder.EFFECT)   # a DllPuff (enemy-script node): the co-op world source streams it to clients

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if dead:
		queue_free()
		return
	if mode != 0 and mode != 3:   # base tick 0x824823a0: moves by the previous update's v first (AT-P3-3)
		position += vel * dt
	match mode:
		0: _update_head(dt)
		1: _update_ball(dt)
		2: _update_frag(dt)
		3: _update_pillar(dt)
		4: _update_rain(dt)
	if dead:
		return
	if mode != 0 and mode != 3:
		_tile_test()

func _update_head(dt: float) -> void:   # 0x85212270
	_hold()
	life += dt
	if life > LIFE and state < 7 and not hit_once:
		hit_once = true
		hit_flag = true
	spr.visible = not spr.visible
	match state:
		0:
			timer -= dt
			if timer <= 0.0:
				timer += HEAD_PERIOD
				_child(position + Vector2(dir * 10.0, 16.0), unit, 0x21)
				counter += 1
			if counter >= HEAD_COUNT:
				state = 1
				timer = 0.0
		1:
			timer += dt
			if timer > 1.0:
				state = 7
				timer = 0.0
		7:
			state = 8
			timer = 0.0
		8:
			_remove()

func _child(pos: Vector2, v: Vector2, m: int) -> void:
	var c := DllShotFumaDokugan.make({"pos": pos, "vel": v, "mode": m, "flags": flags, "power": atk, "face_left": dir <= 0.0, "player_owner": player_owner}, rng)
	c.is_solid = is_solid
	c.hit = hit
	c.spawn_shot = spawn_shot
	if spawn_shot.is_valid():
		spawn_shot.call(c)
	elif get_parent() != null:
		get_parent().add_child(c)

func _update_ball(dt: float) -> void:   # 0x85212560
	_hold()
	_life_check(dt)
	match state:
		2:
			_palette_cycle()
		3:
			if spr.sprite_frames != null and _boom_done:
				spr.visible = false
				state = 8
		7:
			vel = Vector2.ZERO
			spr.visible = false
			state = 8
		8:
			_remove()

var _boom_done := false

func _update_frag(dt: float) -> void:   # 0x852126e8
	_hold()
	_life_check(dt)
	match state:
		4:
			vel.y += dt * GRAVITY
			vel = shell_cap(vel)
		7:
			vel = Vector2.ZERO
			spr.visible = false
			harmful = false
			state = 8
		8:
			_remove()

func _update_pillar(dt: float) -> void:   # 0x85212810 (life check: same 3 s, then the self hit)
	_hold()
	life += dt
	if life > LIFE and state < 7 and not hit_once:
		vel = Vector2.ZERO
		hit_flag = true
		hit_once = true
		harmful = false
	match state:
		5:
			if _pillar_done and not hit_once:
				hit_once = true
				hit_flag = true
				harmful = false
		7:
			spr.visible = false
			for f in flames:
				f.spr.visible = false
			state = 8
		8:
			_remove()

var _pillar_done := false

func _update_rain(dt: float) -> void:   # 0x85212978
	_hold()
	_life_check(dt)
	match state:
		6:
			vel.y += dt * GRAVITY
			vel = shell_cap(vel)
		7:
			vel = Vector2.ZERO
			spr.visible = false
			_splash()
			state = 8
		8:
			_remove()

func _tile_test() -> void:   # AT-P3-3: ONE point test at the final position (0x824823a0 mover gate clear), contact normal = host 0x82483d08 (y up) -> this class works in screen y (down)
	if vel == Vector2.ZERO or (hit == null and not is_solid.is_valid()):
		return
	if _shell_tile_hit(position):
		var h := host_normal(position, vel)
		_tile_contact(Vector2(h.x, -h.y))

func _tile_contact(n: Vector2) -> void:   # 0x85212d48
	if hit_once:
		return
	if mode == 1:
		if state != 2:
			return
		if absf(n.x) > 0.00001:   # the host reports an axis normal: x wins like the DLL's |x| test
			n = Vector2(n.x, 0.0)
		else:
			n = Vector2(0.0, n.y)
		var at := surface_point(position, n)
		if sub >= 1 and sub <= 3:
			for a in FRAG_ANGLES:
				var vv := Vector2(n.x * cos(a) - n.y * sin(a), n.y * cos(a) + n.x * sin(a)) * SPEED_FRAG
				_child(at, vv, 2)
		if sub == 2 or sub == 3:
			_child(at, n, 3 if sub == 2 else 0x13)
		_explode(n)
	elif mode == 2 or mode == 4:
		_stop()

func _explode(n: Vector2) -> void:   # state 3: part 0 = fumacom anim 4 once at speed 0.5, rotated to the normal, no loop
	vel = Vector2.ZERO
	hit_once = true
	harmful = false
	state = 3
	angle = _pillar_angle(n)
	var host_sf := OpdLoader.load_object(DIR_LISTS[1])
	host_sf.set_animation_loop("a004", false)
	spr.sprite_frames = host_sf
	_sf = host_sf
	spr.material = OpdLoader.make_material(DIR_LISTS[1])
	_mirror = false
	_flip_v = false
	piv.rotation = -angle
	spr.speed_scale = 0.5
	if not spr.animation_finished.is_connected(_on_boom_done):
		spr.animation_finished.connect(_on_boom_done)
	spr.play("a004")
	_place()

func _on_boom_done() -> void:
	_boom_done = true
	if mode == 3:
		_pillar_done = true

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x85212c48): the shot touched Alucard's guard region.
func on_guarded() -> void:   # guard slot vt+0x40: modes 2 3 4 stop, mode 1 only with the owner flag
	if mode == 2 or mode == 3 or mode == 4 or (mode == 1 and player_owner):
		_stop()
