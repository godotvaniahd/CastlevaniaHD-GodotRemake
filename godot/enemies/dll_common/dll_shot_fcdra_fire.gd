# DLL shot (type 0xb, id 6) = `dllshotFcDraFire` (Origins/dll/shot, base 0x85600000, descriptor 0x85611980, Init 0x85611ae0, Update 0x85611c90, tile 0x85611f60;
# docs/enemies/DLL_FcDracula.md "Shots"): Dracula's arcing fireballs (cape attack fan). FCcommon OPD: anim 1 `fireball` (loop), anim 2 `fire small` (the pop), both mirrored when
# facing right. Init: speed cap = |spec velocity|, acceleration parameter = (word 8 & 0xffff) / 256 x 25, type B when word 8 bit 31, dir = +1 for facing flag 0 else -1.
# Update: life 1.5 s -> pop; type A: vx += parameter x dir x dt, type B: vy -= parameter x dt, speed clamped to the cap; "armed" once it has passed its start x along dir (A) or risen
# above its start y with vy < 0 (B); a tile contact pops it only when armed. Rule 9: BREAKABLE NO (flags 0x40020102 bit 3 clear, no player-hit slot, CONFIRMED).
# Hit box = the host's frame-box walk (0x824844b8, plain mode); a player contact does nothing (vt+0x44 is blr).
class_name DllShotFcDraFire extends DllShotBase
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const ANIM := "a001"
const POP_ANIM := "a002"
const LIFE := 1.5

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x40020102
var player_rehit := 0.2   # launch record +0x2c, 0x8bf01d8c
var dir := 1.0
var param := 0.0               # acceleration
var type_b := false
var cap := 0.0
var start := Vector2.ZERO
var armed := false
var popped := false
var life := 0.0
var is_solid: Callable = Callable()
var owner_ref: WeakRef = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false

# spec: {pos, vel, power, flags, word8, mirror (facing flag: true = facing < 0)}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotFcDraFire:
	var s := DllShotFcDraFire.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.start = s.position
	s.vel = spec.get("vel", Vector2.ZERO)
	s.cap = s.vel.length()
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x40020102))
	var w := int(spec.get("word8", 0))
	s.param = float(w & 0xffff) / 256.0 * 25.0
	s.type_b = (w & 0x80000000) != 0
	s.dir = -1.0 if bool(spec.get("mirror", false)) else 1.0
	var r := p_rng if p_rng != null else RandomNumberGenerator.new()
	s._fx_mirror = r.randi_range(0, 999) < 500
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFcDraFire:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	s.owner_ref = weakref(e)
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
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
	_sf = OpdLoader.load_object(COMMON_DIR)
	_sf.set_animation_loop(ANIM, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(COMMON_DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _mirror() -> bool:
	return dir > 0.0   # the art faces left

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], _mirror(), 0.0)

func box_local() -> Rect2:
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, spr.frame)
	if bs.is_empty():
		return Rect2(-6, -6, 12, 12)
	return Rect2(SpriteFlip.mirror_x(float(bs[0].x), float(bs[0].w), _mirror(), 0.0), bs[0].y, bs[0].w, bs[0].h)

func hit_rects() -> Array:
	if dead or not harmful or popped:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# SH-G5: vt+0x44 is blr (0x85619e88) and vt+0x40 is empty: touching a player or the guard does nothing; the shot flies on and hurts again at its re-hit.

func _pop() -> void:
	if popped:
		return
	popped = true
	harmful = false
	vel = Vector2.ZERO
	spr.visible = false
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

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	var o = owner_ref.get_ref() if owner_ref != null else null
	if owner_ref != null and (o == null or ("removed" in o and o.removed)):   # the owner's stage is gone: stage shot cleanup stand-in
		_end()
		return
	if popped:
		if _fx_done:
			_end()
		return
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v), then the DLL update, then one tile test
	life += dt
	if life > LIFE:   # clears +0x351: state 2 goes straight to the end, the pop belongs to a tile contact only
		_end()
		return
	if type_b:
		vel.y -= param * dt
	else:
		vel.x += param * dir * dt
	if vel.length() > cap:
		vel = vel.normalized() * cap
	if not armed:
		if type_b:
			armed = position.y < start.y and vel.y < 0.0
		else:
			armed = (position.x - start.x) * dir > 0.0
	if armed and _shell_tile_hit(position):
		_pop()

func _end() -> void:
	dead = true
	harmful = false
	queue_free()
