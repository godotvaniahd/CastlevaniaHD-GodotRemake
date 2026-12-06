# DLL shot (type 0, id 0x4c) = `dllshotSoulFCmummy` (Origins/dll/shot, base 0x84380000; docs/DLC_ENEMIES.md "Shot (0, 0x4c)", docs/enemies/DLL_FCmummy.md "Shots"), thrown by
# DLL_FCmummy (1 spec on Normal, 3 on Hard: velocity (1, 0), (1, -0.3), (1, -0.6); pos (x, y - 24); facing flag dir <= 0; power ATK x 1.2; flags 0x4000000a; word 8 = 1; life 5 s).
# Decompile re/dllshotSoulFCmummy_decompiled.c. Sprite lists: 0 = data/enemy/DLL_FCmummy/p_FCmummy.opd (anim 3 "hotai", frames 6 / 7, 9 ticks each, box (-7, -3, 13, 7)), 1 = FCcommon
# (anim 2 "fire small", the pop). Vtable 0x84381db8: Init vt+0x10 0x84391af0, Update vt+0x24 0x84391df0 (dispatch on byte +0x32a: 1 -> 0x84391e08 orb, 0 -> 0x84391fe8 spawner),
# ONE handler 0x843922d8 in the contact slots vt+0x38 (tile) / vt+0x40 (player contact) / vt+0x44 / vt+0x48 (player attack): orb only (+0x32a != 0), once: v = 0, hit box off
# (vt+0x19c(0)), burst flags +0x328 / +0x329 set.
# The class has two roles chosen by spec word 8 (vt+0x160 -> +0x284): word 8 != 0 = the orb (the enemy's throw, built here); word 8 = 0 = a spawner of 1 / 2 / 3 orbs by the rank byte
# +0x204 (< 4 / < 8 / else) used by the player's soul (owner flag vt+0x57c), NOT built (no player soul here).
#   Init (orb): dir = +1, -1 when the spec facing flag is set; v = unit(spec v) (default (1, 0) when |v| < 1e-5) with vx x dir and both x 90 (UNK 0x84381d08) kept as the DLL's own
#     motion (origin +0xcc / +0xcd, velocity +0xce / +0xcf; the host v is zeroed so the host does not move it); hit box on; part 0 = vt+0x2cc(3, 1, 0) looped, flip 2 when dir <= 0
#     (the art faces right), layer 5; part 1 = vt+0x2cc(2, 0, 1) FCcommon anim 2 once, hidden, flip 2 when rand(0..1000) < 500, layer 5.
#   Update (orb, state 0): phase += dt (wraps at 1.5 s, UNK 0x84381d0c); origin += v dt; position = (origin x, origin y + 20 sin(2 pi phase x 0.6667)) (UNK 0x84381d10, 6.2832).
#     Life: clock > 3.0 s (UNK 0x84381d54) in states < 3, not yet burst: v = 0, hit box off, pending. Pending -> state 3: part 0 hidden, part 1 shown -> state 4 waits for the part 1
#     anim end -> state 5 -> removed (vt+0x158). Host life 5 s.
# Rule 9 (CLAUDE.md): BREAKABLE. Evidence: spec flags 0x4000000a have bit 3 set, and the DLL binds its burst handler to the player-attack slot vt+0x48. A broken orb pops like a contact.
# INFERRED (host unread): the host moving v (zeroed), tile contact = pop at the first solid sample of the move, the host life 5 s removes it silently, damage = ATK x 1.2.
class_name DllShotSoulFcMummy extends DllShotBase
const OWN_DIR := "res://assets/enemies_dlc/02/dll_fcmummy/fcmummy"
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const ANIM := "a003"          # fcmummy anim 3 "hotai"
const POP_ANIM := "a002"      # FCcommon anim 2 "fire small"
const SPEED := 90.0           # UNK 0x84381d08
const AMP := 20.0             # UNK 0x84381d10
const PERIOD := 1.5           # UNK 0x84381d0c
const LIFE := 3.0             # UNK 0x84381d54

var vel := Vector2.ZERO       # host velocity: zeroed by Init
var move := Vector2.ZERO      # +0xce / +0xcf
var origin := Vector2.ZERO    # +0xcc / +0xcd
var phase := 0.0              # +0xcb
var atk := 0.0
var flags := 0x4000000a       # spec word 10: bit 3 = breakable by the player's attacks
var dir := 1.0
var state := 0                # +0x318
var timer := 0.0              # +0x320
var host_life := 5.0
var host_t := 0.0
var burst_flag := false       # +0x329
var pending := false          # +0x328
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false

# spec: {pos, vel, flags, power, face_left, life}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotSoulFcMummy:
	var s := DllShotSoulFcMummy.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4000000a))
	s.host_life = float(spec.get("life", 5.0))
	s.dir = -1.0 if bool(spec.get("face_left", false)) else 1.0
	var v: Vector2 = spec.get("vel", Vector2(1.0, 0.0))
	if absf(v.x) < 0.00001 and absf(v.y) < 0.00001:   # UNK 0x84381cdc
		v = Vector2(1.0, 0.0)
	var u := v.normalized()
	s.move = Vector2(u.x * s.dir * SPEED, u.y * SPEED)
	s.origin = s.position
	var r := p_rng if p_rng != null else RandomNumberGenerator.new()
	s._fx_mirror = r.randi_range(0, 999) < 500   # Init: callback (0, 1000) < 500 -> part 1 flip 2
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotSoulFcMummy:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.SHOT
	_sf = OpdLoader.load_object(OWN_DIR)
	_sf.set_animation_loop(ANIM, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(OWN_DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _place() -> void:   # part 0: OPD offset of the frame, flip 2 (mirrored about the shot point) when dir <= 0
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir <= 0.0, 0.0)

func box_local() -> Rect2:   # the OPD box of the shown part 0 frame, mirrored with the sprite
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, spr.frame)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir <= 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func hit_rects() -> Array:
	if dead or not harmful or state > 2:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable. The DLL's player-attack slot (vt+0x48) is the same handler as the contact slots: v = 0, hit box off, pop on the next update.
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_contact()
	return 0.0

func on_player_hit() -> void:   # vt+0x40
	_contact()

func _contact() -> void:        # 0x843922d8
	if burst_flag:
		return
	pending = true
	burst_flag = true
	vel = Vector2.ZERO
	move = Vector2.ZERO
	harmful = false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	host_t += dt
	if host_life > 0.0 and host_t >= host_life:
		_remove()
		return
	_update(dt)

func _update(dt: float) -> void:   # 0x84391e08
	if pending:
		pending = false
		state = 3
	timer += dt
	if timer > LIFE and state < 3 and not burst_flag:
		_contact()
	match state:
		0:
			phase += dt
			if phase > PERIOD:
				phase -= PERIOD
			var wave := sin(TAU * phase * 0.6666667) * AMP
			origin += move * dt
			var np := Vector2(origin.x, origin.y + wave)
			if is_solid.is_valid() and is_solid.call(np):
				_contact()   # tile contact (vt+0x38); the host response is unread: pop at the contact (INFERRED)
				return
			position = np
		3:
			vel = Vector2.ZERO
			spr.visible = false
			_pop()
			state = 4
		4:
			if _fx_done:
				if fx != null:
					fx.visible = false
				state = 5
		5:
			_remove()

func _pop() -> void:   # part 1 shown: FCcommon anim 2 once, random flip
	fx = DllPuff.new()   # co-op: a DllPuff child (enemy-script node) streams to clients as a world sprite (NetVisuals _world_root_ok)
	var fsf := OpdLoader.load_object(COMMON_DIR)
	fsf.set_animation_loop(POP_ANIM, false)
	fx.sprite_frames = fsf
	fx.material = OpdLoader.make_material(COMMON_DIR)
	fx.centered = false
	fx.z_index = 1
	add_child(fx)
	fx.frame_changed.connect(_place_fx)
	fx.animation_finished.connect(func() -> void: _fx_done = true)
	fx.play(POP_ANIM)
	_place_fx()


## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x843922d8): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
